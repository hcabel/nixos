# Tasks

Ordered per `design.md` — Migration Plan: the shell side lands first because it
is inert until something calls it and hot-reloads through the symlink, so it can
be driven over IPC before any keybind changes. Per `CLAUDE.md`, run
`nix flake check` and `nixos-rebuild dry-build --flake .#msi-laptop` after every
`.nix` edit, never build a VM, and never `nixos-rebuild switch` without the
user's explicit go-ahead.

Every new `.qml` file needs a line in its directory's `qmldir` or Quickshell
will not see it.

## 1. Environment state and dispatch

- [x] 1.1 Add `qs/core/TaskEnv.qml` singleton with the grid arithmetic
      (`env = floor(id / 10)`, `slot = id % 10`, environments 0–9, slots 1–9)
      and the derived current-environment/current-slot properties, registered in
      `qs/core/qmldir`. Verify by temporarily binding the values into an
      existing bar module, or via the IPC `state()` added in 1.3, that focusing
      workspace 23 by hand (`hyprctl dispatch workspace 23`) reports
      environment 2, slot 3.
- [x] 1.2 Add the directory registry to `TaskEnv`: `env -> { cwd, label }` with
      `label` derived as the base name of `cwd`, persisted to
      `$XDG_STATE_HOME/hcabel-shell/envs.json` through `FileView`, and the
      occupancy view re-derived from Hyprland on read rather than stored.
      Verify that a registry entry written by hand into the JSON is reflected
      after a shell reload, and that an occupied workspace with no registry
      entry still reports its environment as existing.
- [x] 1.3 Register the `env` `IpcHandler` target in `qs/shell.qml` alongside
      `panels`/`tabs`/`osd`, exposing `focusSlot`, `moveToSlot`, `focusEnv`,
      `moveToEnv`, `create`, `destroy` and a `state()` returning JSON, following
      the existing handlers' convention. Verify each with
      `qs -c hcabel ipc call env …` against `hyprctl workspaces -j`.
- [x] 1.4 Implement environment teardown in `destroy`: drop the registry entry
      only when no workspace in the environment's decade holds windows, and
      refuse otherwise without closing anything. Verify that `destroy` on an
      occupied environment is refused and leaves every window open, and that it
      succeeds once the environment is empty.
- [x] 1.5 Implement `focusEnv`/`moveToEnv` so switching lands on a populated
      slot of the target environment rather than an arbitrary empty one, and so
      moving to the next environment and back returns to the originally focused
      one. Verify both against `hyprctl activewindow -j`.

      When nothing in the target is populated the fallback is the terminal slot,
      not the agent's. Landing launches the slot's role, so the first version
      started an agent in every empty environment the user stepped through.
- [x] 1.6 Update the `core/` singleton list and the IPC section of
      `qs/README.md` to cover `TaskEnv` and the `env` target. Verify the
      documented `qs -c hcabel ipc call env state` command runs as written.

## 2. Slot roles and launch

- [x] 2.1 Replace `Style.workspaceNames` with a slot-role table
      (`4 -> agent`, `5 -> editor`, `6 -> terminal`, each carrying its command)
      and add the environment count, keeping `workspaceCount` as the slot count.
      Verify `qs/modules/Workspaces.qml` still renders with the renamed
      property before moving on.
- [x] 2.2 Implement role launch in `TaskEnv.focusSlot`: when the target
      workspace holds no windows and the slot carries a role, launch its command
      with the environment's `cwd`, placed by the one-shot window rule
      `hl.exec_cmd(cmd, { workspace = "<id> silent" })` that
      `modules/user/hypr/autostart.nix` documents. Verify that focusing an empty
      editor slot in an environment bound to a test directory opens the editor
      there and that `hyprctl clients -j` shows it on the expected workspace.
- [x] 2.3 Make launch fall back to `$HOME` in environment 0 and when the
      registry's `cwd` no longer exists on disk. Verify by focusing a role slot
      in environment 0, and by renaming a registered directory and focusing its
      editor slot.
- [x] 2.4 Confirm role launch does not fire for a populated slot and does fire
      again after the role's window is closed. Verify by focusing the slot
      twice, then closing the window and focusing once more — exactly one
      instance each time.
- [x] 2.5 Check that the one-shot placement rule behaves with
      `initial_workspace_tracking = 0` in `modules/user/hypr/default.nix`, per
      the risk noted in `design.md`. Verify a launched role window lands on its
      slot and not on the focused workspace; if the two interact, record the
      resolution in `design.md`.

## 3. Directory picker

- [x] 3.1 Write the picker roots as JSON through `xdg.configFile` in
      `modules/user/quickshell/default.nix`, seeded with `~/aive` and `~/nixos`.
      Verify with `nixos-rebuild dry-build --flake .#msi-laptop` and by checking
      the generated file's content in the build result.
- [x] 3.2 Add `qs/tabs/EnvPicker.qml` on `TabState`, built on
      `qs/components/InputBar.qml` following `qs/tabs/AppLauncher.qml`, listing
      the git working trees found at each configured root or one level under it,
      and filtering them by the typed text. Register it in `qs/tabs/qmldir` and
      add it to `Frame`'s `tabs` in `shell.qml`. Verify with
      `qs -c hcabel ipc call tabs toggle EnvPicker` that the worktrees under the
      configured roots are listed and that nothing outside them appears.

      Changed from "directories one level under each configured root": the two
      roots are different shapes — `~/aive` holds a worktree per task, while
      `~/nixos` is a checkout itself — so a strict one-level rule offered
      `nixos/hosts`, `nixos/modules`, `nixos/openspec` and never `~/nixos`,
      which is the entry `design.md`'s own picker sketch shows. Matching on a
      `.git` entry covers both shapes with one config key.
- [x] 3.3 Wire selection to `TaskEnv.create`: allocate the lowest unused
      environment in 1–9, bind it to the directory, focus its agent slot and
      launch the agent there. Verify end to end that one selection yields a
      labelled environment with the agent running in the right directory.
- [x] 3.4 Report exhaustion when environments 1–9 are all in use, without
      reusing or overwriting one. Verify by filling the registry and invoking
      creation.
- [x] 3.5 Add `EnvPicker` to the `tabs/` section of `qs/README.md`.

## 4. Bar surfaces

- [x] 4.1 Rescope `qs/modules/Workspaces.qml` from absolute IDs to the current
      environment's decade by offsetting `workspaceFor` and the tap dispatch by
      `env * 10`, and label slots from the role table. Verify that the centre
      strip follows the environment when switching with
      `qs -c hcabel ipc call env focusEnv next`.
- [x] 4.2 Add `qs/modules/EnvStrip.qml` for `barLeft`, showing every existing
      environment, marking the current one as visually distinct and showing its
      label only. Register it in `qs/modules/qmldir` and add it to `barLeft` in
      `shell.qml`. Verify the strip tracks creation, switching and teardown, and
      that the bar still fits at 1920px with all seven right-hand modules
      present.
- [x] 4.3 Update the `modules/` section of `qs/README.md` for `EnvStrip` and
      note that `barLeft` is now populated.

## 5. Keybinds, globals and session startup

Land this group as one commit — splitting it would leave the chat client pinned
to a workspace that navigation no longer reaches.

- [x] 5.1 Replace the generated `workspaceBinds` in
      `modules/user/hypr/binds.nix` with relative dispatch: `SUPER+1..9` to
      `env focusSlot`, `SUPER+CTRL+1..9` to `env moveToSlot`,
      `SUPER+CTRL+Up/Down` to `env focusEnv`, `SUPER+SHIFT+Up/Down` to
      `env moveToEnv`, and `SUPER+0` to `tabs toggle EnvPicker`. Verify with
      `dry-build`, and confirm against the existing binds that none of
      `SUPER+ALT+arrows` (swap), `SUPER+CTRL+Left/Right` (groups) or
      `SUPER+SHIFT+Left/Right` (group move) are displaced.
- [x] 5.2 Add `SUPER+T` and `SUPER+C` toggling `special:web` and
      `special:chat`. Verify with `dry-build` and, once applied, that the
      overlay opens over the current environment and that
      `hyprctl monitors -j` still reports the underlying `activeWorkspace`.
- [x] 5.3 Point `behaviour.chat.workspace` in
      `modules/user/hypr/window-rules.nix` at `special:chat`, leaving the
      `browser` tag with no workspace effect so a browser window opened inside
      an environment stays there. Verify with `dry-build` and, once applied, by
      opening a second browser window from within an environment.
- [x] 5.4 In `modules/user/hypr/autostart.nix`, place firefox on `special:web`
      and the chat client on `special:chat` with the existing one-shot
      `silent` rules, and drop the terminal autostarted on workspace 6. Verify
      with `dry-build` and, after a session restart, that both are running in
      their overlays and that the initially focused workspace is unchanged.
- [x] 5.5 Give `hypr-terminal` in `modules/user/hypr/terminal.nix` an optional
      directory argument that overrides its `/proc` cwd inference, and point
      `SUPER+Return` at the current environment's directory. Verify that a
      terminal opened in a bound environment starts in that directory and that
      one opened in environment 0 still inherits the focused terminal's
      directory.

## 6. Integration verification

- [x] 6.1 Run `nix flake check` and
      `nixos-rebuild dry-build --flake .#msi-laptop` clean, then hand over to
      the user to apply and reboot — no VM, per `CLAUDE.md`.

      `dry-build` is not sufficient for this change. It never runs builders, so
      the `greetd-qs` check in `modules/sys/greeter/default.nix` — which fails
      when a `qmldir` names a file the flake cannot see — passed while the three
      new QML files were still untracked, and `switch` would have failed. The
      files are now staged and the full toplevel builds; verify with
      `nix build .#nixosConfigurations.msi-laptop.config.system.build.toplevel`.
- [x] 6.2 On real hardware, create two environments bound to different
      directories and confirm the `task-environments` scenarios hold end to end:
      slots of different environments do not collide, the same key reaches the
      agent in each, role slots open in the right worktree, and moving a window
      between environments works in both directions.
- [x] 6.3 Confirm the restart scenario: with three environments in use, restart
      the shell (`systemctl --user restart quickshell`) and verify the same
      environments, windows and directory bindings are reported by
      `qs -c hcabel ipc call env state`.
- [x] 6.4 Confirm the `global-overlays` scenarios: the browser and chat are
      absent from every environment's slots, reachable by one key from any
      environment, return focus to where they were invoked from, and survive an
      environment being removed.
- [x] 6.5 Run `openspec validate task-environments --strict` and confirm it
      passes.
