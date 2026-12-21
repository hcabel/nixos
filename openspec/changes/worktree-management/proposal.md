# Proposal

## Why

A task usually starts before the directory it lives in does. The picker that
`task-environments` added creates an environment only from a working tree that
already exists, so the first step of any new task happens outside the shell: open
a terminal, work out where the worktree should go, `git worktree add`, then come
back and press `SUPER+0`. The one action the shell was built to make cheap is the
one it cannot do.

The other end is worse, because nothing reclaims anything. Dropping an
environment unbinds a directory and leaves the directory, the worktree
registration and the local branch exactly where they were, so the picker's list
only ever grows — finished tasks sit in it indefinitely and are indistinguishable
from live ones until you look. Cleaning up means remembering which of three
places a task left state in, which is why it does not happen.

## What Changes

- Turn the picker from *create an environment here* into the place worktrees are
  managed: `Enter` goes to a working tree's environment, `Shift+Enter` branches a
  new worktree from it, `Delete` destroys one.
- **BREAKING**: `task-environments` guarantees that selecting in the picker never
  creates a directory or a git worktree. That guarantee narrows to cover entering
  a working tree only; branching is a second action on the same list, and it
  creates both.
- **BREAKING**: removing an environment closes the windows it holds instead of
  refusing while any are open. The refusal was meant to protect open work; with a
  worktree behind the environment, the work that needs protecting is the
  uncommitted kind, and that is now checked directly.
- Adopt one project layout — a bare repository alongside one directory per
  worktree — and derive a new worktree's path from where git says the repository
  is, rather than from a rule the shell applies to the directory it was given.
  Under that layout no working tree is the primary one, so every row in the
  picker is equally disposable.
- Take the name for a new worktree from a configurable command: what the user
  types is the command's input, its output is the branch and directory name. The
  default passes the input through unchanged; a work checkout replaces it with a
  ticket lookup without touching the shell.
- Refuse to destroy a worktree holding uncommitted changes or commits that are on
  no remote, unless the user confirms after being told what is at risk. The
  remote is never touched — deleting a published branch stays a GitHub concern.
- Refuse to destroy a project's last worktree, so a project never ends up with a
  repository and no row in the picker to branch from.
- Convert `~/nixos` to the same layout. Because its tree is the source of two
  out-of-store symlinks, which worktree is live becomes a thing to name rather
  than assume, and gets named explicitly instead of being whichever one was built
  from last.

## Capabilities

### New Capabilities

- `worktree-lifecycle`: how a project's working trees come into being and go
  away — the layout a project has, where a new worktree is placed, how it is
  named, and what must be true before one can be destroyed. This is git state on
  disk, durable and meaningful with the desktop shell not running at all, which
  is why it is not folded into `task-environments`: that capability is about
  workspaces, slots and window placement, and would otherwise grow a second
  subject it shares no requirements with.

### Modified Capabilities

- `task-environments`: one requirement is modified and one is replaced.
  - *Environment creation* is **modified**. It allocates an unused environment
    unconditionally, so a directory that already has one is silently given a
    second; it should go to the existing environment instead. Its scenario "Only
    existing directories are offered" survives, with its guarantee scoped to
    entering a working tree rather than to every action on the list.
  - *Environment teardown* is **removed and replaced** by a new *Environment
    removal*, rather than modified. Its premise is inverted, not adjusted:
    emptiness was a precondition of removal, and removal now closes the windows
    instead. Editing it in place would leave a scenario named "Refusing to remove
    an occupied environment" asserting that nothing is refused. Where removal can
    still be refused moves to `worktree-lifecycle`, which is where the
    uncommitted, unpushed and last-worktree checks live.

## Impact

- **New helper** — a packaged `task-env` command in the mould of
  `modules/user/hypr/terminal.nix`, owning every git invocation (scan, branch,
  inspect, remove) and answering in JSON. The alternative is chaining `Process`
  objects and parsing stdout inside QML, which puts multi-step error handling in
  the least suited place; it is also the seam the work checkout overrides.
- **Shell** — `qs/tabs/EnvPicker.qml` is reworked from a directory list into the
  managed list with three actions; `qs/core/TaskEnv.qml` gains environment lookup
  by directory, window closing on teardown and the landing rule for deleting the
  current environment; `qs/shell.qml` grows the IPC those need. The name and
  confirmation prompts become modes of the picker rather than tabs of their own,
  since the picker's own input is the search field and `TabState` allows one tab
  at a time.
- **Configuration** — `modules/user/quickshell/default.nix`: the roots file
  follows the new layout, and the name command joins it under
  `$XDG_CONFIG_HOME/hcabel-shell/` rather than becoming a Nix option, so
  replacing it does not need a rebuild.
- **The `~/nixos` conversion** — one-off and manual, but it moves every path that
  names the checkout: `nix.flake` in `modules/sys/nix.nix`, `claudeSrc` in
  `modules/user/ai/default.nix`, and both the QML symlink and the env root in
  `modules/user/quickshell/default.nix`.
- **Keybinds** — `modules/user/hypr/binds.nix` is untouched: `SUPER+0` already
  opens the picker, and the three new actions are keys inside it.
- No new packages — `git` and `jq` are already installed, and no system-level
  (`modules/sys/`) change beyond the one-line flake path.
