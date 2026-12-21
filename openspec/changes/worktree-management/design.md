# Design

## Context

See `proposal.md` — Why, and `specs/` for the requirements. What shapes the
approach:

- **`EnvPicker` already scans for working trees**, with a shell script built in
  QML that tests `[ -e <dir>/.git ]` at each root and one level under it. The
  scan exists; what it cannot do is tell two trees of the same project apart from
  two unrelated projects, which is the fact every action here needs.
- **`TaskEnv` keeps nothing but the directory binding.** Position and occupancy
  are read back from Hyprland on every access, which is what lets the grid
  survive a shell reload. Anything added here has to stay derivable, or it
  becomes the first piece of state a reload can lose.
- **`TabState` allows one tab open at a time** (`qs/README.md` — the rail). A
  prompt opened as its own `Tab` would close the picker behind it, taking the
  selected row with it.
- **QML has no synchronous filesystem access.** `TaskEnv.launchCommand` already
  works around this by letting the shell that runs the command do the `[ -d ]`
  test. Anything needing to know git state must go out to a process and come
  back asynchronously.
- **`~/nixos` is the source of two out-of-store symlinks** — `~/.claude` and
  `~/.config/quickshell/hcabel` — plus `nix.flake`. Its checkout path is load
  bearing for the machine in a way no other repository's is.
- **No new packages.** `git` and `jq` are installed; `hyprctl` and `qs` are the
  existing IPC surfaces.

## Goals / Non-Goals

**Goals:**

- Keep every git invocation in one place that can be run by hand, so the
  behaviour can be checked without a desktop session.
- Make the project layout a consequence of where git says the repository is,
  rather than a convention the shell has to recognise.
- Keep the picker's existing shape — one list, fuzzy filter, keyboard only — and
  add actions to it rather than screens.
- Leave the grid's reload-survival property intact: nothing new may be stored in
  QML memory that cannot be re-derived.

**Non-Goals:**

- Converting repositories to the layout. `~/nixos` is converted by hand once;
  there is no `task-env convert`, because a one-off migration does not earn a
  command that would be run approximately never and tested less.
- Anything touching a remote — no fetch, no push, no remote branch deletion.
- Pruning worktrees that disappeared from disk, or repairing a project whose
  registration and directories disagree. `git worktree prune` already exists.
- Multi-select or bulk deletion. One row, one action.

## Decisions

### A packaged `task-env` helper, not `Process` chains in QML

Every git operation goes through one `writeShellApplication` in the mould of
`modules/user/hypr/terminal.nix`, answering on stdout in JSON:

```
task-env list                      -> { projects: [ { dir, trees: [ … ] } ] }
task-env inspect <tree>            -> { dirty, unpushed, branch, last }
task-env branch <from> <name>      -> { tree, branch } | { error }
task-env remove <tree> [--force]   -> { removed } | { error, dirty, unpushed }
```

The alternative is chaining `Process` objects with `StdioCollector` inside
`EnvPicker`, which is what the current scan does with a single glob. That holds
for one read-only command; branching is four sequential git calls each of which
can fail in a way the user must be told about, and deletion is five with a
confirmation in the middle. Expressing that as nested QML signal handlers puts
the error handling in the one place it cannot be tested.

A single process call per action also keeps the QML honest about asynchrony:
the picker fires one command and renders whatever comes back, rather than
holding a half-finished git state machine across signals.

It is also the override seam the proposal depends on. A work checkout that needs
different behaviour replaces one package, not a QML file that hot-reloads into
the running bar.

### Derive the project directory from `git rev-parse --git-common-dir`

A working tree's project is the parent of its common git directory:

```
  tree         ~/Projects/web-monorepo/fix-login
  common dir   ~/Projects/web-monorepo/.bare
  project      ~/Projects/web-monorepo
  new tree     ~/Projects/web-monorepo/<name>
```

Considered and rejected: **looking for a directory named `.bare`**, which makes
the shell responsible for recognising a convention and breaks the moment a
project uses `.git` as the bare directory's name instead. And **a per-root path
template in `env-roots.json`**, which was the earlier shape of this design — it
gives flexibility the two root shapes here do not need, and every root would
carry a template that is identical in practice.

Deriving it has a property neither alternative does: grouping trees by common
directory is the same operation as finding the project, so discovery and
placement cannot disagree about which project a tree belongs to.

It also decides the out-of-layout case for free. A project is in the layout iff
`git -C <common-dir> rev-parse --is-bare-repository` is true. For an unconverted
checkout the common directory is `~/foo/.git`, the repository is not bare, and
branching would place the new tree at `~/foo/<name>` — inside the existing
working tree. One test, and the refusal the spec requires falls out of it rather
than being a separate check that could drift.

### Scan two levels deep, skipping dot-entries

One depth-2 walk per root covers both shapes the roots have: a root that *is* a
project directory (`~/nixos`, whose trees are one level down) and a root that
holds project directories (`~/Projects`, whose trees are two). Grouping by
common directory collapses whatever the walk finds into projects, so the depth
only has to be generous enough, not exact.

Dot-entries are skipped. This is not tidiness: `.bare` is a valid git directory
and `.live` resolves to a real working tree, so without the filter the picker
would offer the repository as a tree and list the live worktree twice under two
paths. The spec states both as scenarios because they are the kind of bug that
presents as a mystery duplicate row rather than as an error.

### The naming command is a file at a known path, run on submit

An executable at `$XDG_CONFIG_HOME/hcabel-shell/name-hook`, invoked as
`name-hook <input>`, whose stdout is the name. Absent means identity. Non-zero
exit, or empty output, aborts and creates nothing.

A path rather than a Nix option, following `env-roots.json` in the same
directory: replacing the command is then a file swap, not a rebuild. A Nix
option would be the obvious alternative and is the wrong one here — the work
checkout's version calls out to Jira, and iterating on it through
`nixos-rebuild` makes a five-second edit a two-minute one.

Run on submit, never while typing. The `worktree-lifecycle` spec requires that
nothing is presented as decided before submission, which rules out a live path
preview: a network call per keystroke is both slow and wrong, and showing a
pure-local guess that the command then overrides would be showing the user a
path they are not going to get. What the prompt can show is the project
directory the tree will land in, which is known from the selected row — only the
leaf is in question.

### The name is the branch verbatim; only the directory flattens

A name containing `/` gives branch `feature/fix-login` and directory
`feature-fix-login`. Slashes are idiomatic in branch names and meaningless in a
flat project directory, and flattening the branch too would quietly rewrite what
the naming command returned. The directory has to flatten or the tree nests one
level deeper and leaves the depth-2 walk, which is the requirement the specs
state.

### Prompts are modes of `EnvPicker`, not separate tabs

Both the name prompt and the deletion confirmation render inside the picker,
replacing its list area while the search field becomes the prompt's input. A
separate `Tab` is the obvious structure and `TabState`'s mutual exclusion
forbids it: opening one closes the picker, losing the selected row that the
prompt is about.

This supersedes the proposal's earlier note about a new `Tab`.

### Order of operations for deletion

```
  inspect  ->  confirm (only if dirty or unpushed)  ->  close windows
           ->  git worktree remove  ->  git branch -D  ->  unbind env
           ->  focus previous environment (only if it was current)
```

Windows close before the directory goes, so an editor with the file still open
is not left pointing at a path that has vanished. The git state is inspected
first, before anything is closed, because that is the only point at which the
user can still decline.

The environment binding is dropped last and unconditionally, even if a git step
failed. A binding to a directory that is half-removed is worse than no binding:
`TaskEnv.launchDir` already degrades a missing directory to `$HOME`, so a stale
binding silently launches the next agent in the wrong place.

### `~/nixos/.live` names the live worktree

The config stops naming a worktree and names a symlink:

```
  ~/nixos/.bare
  ~/nixos/dev
  ~/nixos/.live -> dev
```

`nix.flake`, `claudeSrc` and the quickshell symlink all go through
`~/nixos/.live/…`. Nix cannot derive "the worktree I ran `switch` from" — a
flake's `self.outPath` is a store path, not a working directory — so the choice
is between pinning one worktree in the config and naming the choice explicitly.
Explicit wins because the thing being chosen is which branch the running desktop
shell and the agent context are read from, and that deserves to be a visible act
rather than a side effect of whichever rebuild ran last.

Never repointed as a side effect. Doing it on environment switch was considered
and rejected outright: switching tasks would reload the bar from another branch's
QML, which is a spectacular way to break the desktop while doing something
unrelated. The flip is its own deliberate act — `task-env live <tree>`, added
later, which exists because `ln -sfn` is the only correct form and a missing `-n`
nests the new link inside its own target with no feedback at all.

## Risks / Trade-offs

- **Destroying the worktree `.live` points at breaks `~/.claude` and the
  quickshell config** → the last-worktree rule does not protect it; `.live` can
  point at any tree, and destroying that tree leaves two dangling out-of-store
  symlinks and a shell that falls back to a flat surface. Accepted rather than
  mitigated: refusing to destroy a tree that a link resolves to was considered and
  deliberately not taken, on the grounds that the failure is immediate and
  unmissable and the repair is one `ln -sfn`. Guarding it would cost a requirement
  and a check to prevent something self-evident the moment it happens.
- **A window that refuses to close** (an editor prompting to save) leaves the
  environment removed and a stray window behind → mitigated by inspecting git
  state first, so the user has already been told about unsaved *files*; an
  application-level save prompt is beyond what the shell can see. The stray
  window lands in whatever workspace it was in, which the grid treats as an
  environment that exists because it is occupied.
- **`git branch -D` rather than `-d`** discards an unmerged branch without
  argument → the unpushed check is what stands in for `-d`'s refusal, and it is
  strictly stronger: `-d` accepts a branch merged locally but never pushed, which
  is exactly the case the user asked to be stopped on.
- **The depth-2 walk visits every child of every root** → cheap at the current
  size (three roots, a handful of projects) and rescanned per open, but a root
  with hundreds of children would be felt. Not worth indexing until it is.
- **The naming command runs arbitrary code from a config path** → it is the
  user's own file in their own config directory, the same trust level as
  `env-roots.json`; worth stating only because the path is not obvious from the
  shell's code.

## Migration Plan

Converting `~/nixos` is the one irreversible-looking step, so it is staged to
keep the old tree until a rebuild has succeeded from the new one.

1. Commit or stash everything in `~/nixos`; confirm `git status` is clean and the
   branch is pushed.
2. Build the new layout beside it, leaving the current checkout untouched:
   `~/nixos-new/.bare` from the existing `.git`, marked bare, with a `dev`
   worktree and `.live -> dev`. Set `remote.origin.fetch` to
   `+refs/heads/*:refs/remotes/origin/*` and fetch: a bare repository carries no
   remote-tracking refs, and the unpushed check compares against them, so
   without this every commit in every tree counts as unpushed and the deletion
   prompt fires every time.
3. In the new worktree, update the four references — `nix.flake` in
   `modules/sys/nix.nix`, `claudeSrc` in `modules/user/ai/default.nix`, and the
   QML symlink and env root in `modules/user/quickshell/default.nix` — to go
   through `.live`. Commit.
4. `nixos-rebuild dry-build --flake ~/nixos-new/.live#msi-laptop`, then build the
   toplevel, since `qs/` gains files and `dry-build` never runs the builder that
   would catch an unstaged one (`qs/README.md` — Adding something new).
5. Swap the directories, then `git worktree repair` every tree. Worktree
   registration records absolute paths on both sides — `dev/.git` names the
   admin directory and `.bare/worktrees/dev/gitdir` names the tree — so moving
   the project leaves both stale and every tree stops being a git repository at
   all. Then `switch`. Rollback is swapping back and switching to the previous
   generation; the old tree is untouched until step 5 and can be restored
   wholesale.
6. Only then point `env-roots.json` at the new layout and delete the old tree.

The other roots need no migration: `~/Projects/web-monorepo` is converted the
same way when it is next branched from, or left alone and simply refused by the
out-of-layout check until then.
