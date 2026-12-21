# Tasks

## 1. The `task-env` helper

- [x] 1.1 Add `modules/user/hypr/task-env.nix` with a `writeShellApplication`
      skeleton taking a subcommand, `runtimeInputs = [ git jq ]`, and import it
      alongside `terminal.nix`; verify `nixos-rebuild dry-build --flake
      .#msi-laptop` is clean and the built derivation runs with no subcommand and
      exits non-zero with a usage line.
- [x] 1.2 Implement `task-env list`: walk each configured root two levels deep
      skipping dot-entries, resolve every working tree's `git rev-parse
      --git-common-dir`, and emit projects keyed by that directory's parent with
      an `inLayout` flag from `git -C <common-dir> rev-parse
      --is-bare-repository`; verify running it reports `~/Projects/web-monorepo`
      as one project with its trees grouped under it, reports `~/nixos` with
      `inLayout` false while it is still a plain checkout, and lists no `.bare` or
      `.live` entry as a tree.
- [x] 1.3 Implement `task-env inspect <tree>` reporting `branch`, `dirty` from
      `git status --porcelain`, and `unpushed` for commits present on no remote;
      verify it reports `dirty` true for a tree with a modified file, `unpushed`
      true for a tree with a local-only commit and a clean working directory, and
      both false for a clean pushed tree.
- [x] 1.4 Implement `task-env branch <from> <name>`: run the naming command at
      `$XDG_CONFIG_HOME/hcabel-shell/name-hook` when present and fall back to the
      input unchanged, refuse when the resulting branch or directory already
      exists, refuse when the source project is not `inLayout`, flatten path
      separators for the directory while leaving the branch name verbatim, and
      create the tree at `<project>/<flattened-name>` starting at the source
      tree's HEAD; verify in a throwaway project that branching from a
      non-default branch starts there, that `feature/x` yields directory
      `feature-x` and branch `feature/x`, that a duplicate name creates nothing,
      and that an unconverted checkout is refused without writing inside it.
- [x] 1.5 Implement `task-env remove <tree> [--force]`: refuse the project's last
      remaining tree, refuse when `inspect` reports dirty or unpushed unless
      `--force` is given, then `git worktree remove` and `git branch -D` and
      report which traces were removed; verify the last tree cannot be removed,
      that a dirty tree is refused and reports why, that `--force` removes it, and
      that a branch pushed to a remote still exists on the remote afterwards.
- [x] 1.6 Document the helper's subcommands and JSON shape in a comment header in
      `task-env.nix`, following the house style in `terminal.nix`; verify each
      documented invocation runs as written.

## 2. Configuration

- [x] 2.1 Update `env-roots.json` in `modules/user/quickshell/default.nix` for
      the project layout and document the naming-command path beside it; verify
      `nixos-rebuild dry-build --flake .#msi-laptop` is clean and the generated
      `~/.config/hcabel-shell/env-roots.json` lists the intended roots.

## 3. Environment state in `TaskEnv`

- [x] 3.1 Add directory lookup to `qs/core/TaskEnv.qml` — given a path, return the
      environment already bound to it or none — and make `create(cwd)` switch to
      that environment instead of allocating a second; verify selecting a working
      tree that already has an environment focuses it and `env state` reports no
      new binding.
- [x] 3.2 Replace the occupancy refusal in `removeEnv` with closing every toplevel
      in the environment's workspaces, dropping the binding unconditionally even
      if a close fails; verify removing an environment holding two windows closes
      both and frees the environment, and that `env state` no longer lists it.
- [x] 3.3 Add the landing rule: removing the environment that is current focuses
      the previous one in `envs` order, while removing any other environment
      leaves the current environment and focused slot untouched; verify both from
      `qs -c hcabel ipc call env state` before and after each case.
- [x] 3.4 Extend the `env` IPC target in `qs/shell.qml` with the calls the picker
      needs, returning a refusal reason as a string where one is possible; verify
      `qs -c hcabel ipc show` lists them after `systemctl --user restart
      quickshell`, since a new handler does not hot-reload.
- [x] 3.5 Update the task-grid and IPC sections of
      `modules/user/quickshell/qs/README.md` for the new teardown behaviour and
      the added calls; verify the documented IPC invocations run as written.

## 4. The picker

- [x] 4.1 Replace `EnvPicker`'s inline scan script with one `task-env list` call,
      rendering a flat list of working trees that shows each tree's project and
      marks the ones that already have an environment; verify the list matches
      `task-env list` output and that a project's trees are distinguishable from
      another project's identically named tree.
- [x] 4.2 Keep `Enter` on a row entering that tree's environment via the switching
      `create()` from 3.1; verify entering a tree with no environment allocates
      one in its agent slot and entering a tree that has one switches to it
      without creating a directory or worktree.
- [x] 4.3 Add the name prompt as a mode of the picker rather than a second tab,
      showing the selected row's project directory as static context and no
      leaf-path preview; verify `Shift+Enter` opens it with the search field
      taking the name, `Escape` returns to the list with the row still selected,
      and nothing is shown as decided before submission.
- [x] 4.4 Wire submission to `task-env branch` and then into the new environment,
      surfacing a refusal — collision, out-of-layout, failed naming command — in
      the picker's notice line without closing it; verify each refusal is shown
      and leaves the list intact, and that a successful branch lands in the new
      tree's agent slot.
- [x] 4.5 Add `Delete` on a row: call `task-env remove`, and on a dirty-or-unpushed
      refusal show a confirmation mode naming which of the two applies, retrying
      with `--force` only on confirmation; verify declining leaves the tree,
      branch and environment in place, confirming removes all three, and the last
      tree of a project is refused with no confirmation offered.
- [x] 4.6 Update the `tabs/` section of `qs/README.md` to describe the picker's
      three actions and its prompt modes; verify the description matches the
      keys actually bound in the component.

## 5. Converting `~/nixos`

- [x] 5.1 Point `nix.flake` in `modules/sys/nix.nix`, `claudeSrc` in
      `modules/user/ai/default.nix`, and the QML symlink in
      `modules/user/quickshell/default.nix` through `~/nixos/.live`. The env
      root in that same file stays `~/nixos`: a root is where projects live, and
      after conversion `~/nixos` is the project directory itself — pointing it
      at `.live` would make the root a worktree, so the walk would surface only
      the live worktree and never its siblings. Verify
      `rg 'homeDirectory\}/nixos|/home/hcabel/nixos'` reports exactly those
      three through `.live` plus the bare env root.
- [x] 5.2 Build the new layout beside the current checkout per design.md's
      migration plan — `.bare` from the existing `.git`, a `dev` worktree,
      `.live -> dev` — and set `remote.origin.fetch` to
      `+refs/heads/*:refs/remotes/origin/*` and fetch, since a bare repository
      has no remote-tracking refs and without them every commit counts as
      unpushed. The plan's "commit or stash first" is not taken: committing is
      the user's call, so the uncommitted work is carried across instead and the
      new worktree is expected to be dirty. Verify `diff -r --exclude=.git`
      reports the two working trees byte-identical, `git worktree list` reports
      the one tree, `task-env list` reports the project as `inLayout`, and
      `task-env inspect <new>/dev` reports `unpushed` false.
- [x] 5.3 Verify the new layout builds before anything is swapped: `nix flake
      check` and `nix build
      .#nixosConfigurations.msi-laptop.config.system.build.toplevel` from the new
      worktree both succeed, building the toplevel rather than trusting
      `dry-build` because `qs/` has gained files.
- [x] 5.4 Swap the directories, then `git worktree repair` — registration records
      absolute paths on both sides, so the move leaves every tree unresolvable
      until repaired — and hand over to the user to `switch` and test, keeping
      the old tree until they confirm; verify `task-env list` reports the project
      as `inLayout` after the repair, and after their switch that
      `~/.claude/CLAUDE.md` and `~/.config/quickshell/hcabel` both resolve through
      `.live` and that the bar still draws its wallpaper rather than a flat
      surface.

## 6. Integration

- [x] 6.1 Walk one task end to end: open the picker, branch a new tree from an
      existing one, land in its agent slot, open windows in two slots, then delete
      the tree from the picker; verify the windows close, the directory, worktree
      registration and local branch are all gone, the remote branch still exists,
      and focus lands in the previous environment.
- [x] 6.2 Restart the shell with environments bound to worktrees and confirm the
      grid's reload-survival property still holds; verify `env state` reports the
      same environments, windows and directory bindings as before the restart.
