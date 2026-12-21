# Tasks

Blocked on the `task-environments` change: environment identity, the registry
and the `env` IPC target all come from it. Do not start group 2 before that
change's group 1 is done.

Per `CLAUDE.md`, run `nix flake check` and
`nixos-rebuild dry-build --flake .#msi-laptop` after every `.nix` edit, never
build a VM, and never `nixos-rebuild switch` without the user's explicit
go-ahead. Every new `.qml` file needs a line in its directory's `qmldir`.

## 1. Event resolver

- [ ] 1.1 Add `modules/user/ai/attention.nix` with a `claude-attention`
      `writeShellApplication` that reads a hook event as JSON on stdin and
      extracts `hook_event_name` and `notification_type`, following the shape of
      `modules/user/hypr/window-rules.nix`. Import it from
      `modules/user/ai/default.nix`. Verify with `dry-build` and by piping a
      synthetic event in and checking the parsed values are echoed.
- [ ] 1.2 Implement the event-to-level mapping from `design.md` — Decisions,
      including `idle_prompt` as an explicit no-op. Verify by piping one
      synthetic event per table row and confirming the level each resolves to;
      cover `idle_prompt` and `Stop` specifically.
- [ ] 1.3 Implement environment resolution: walk `/proc` ancestry until a PID
      matches an entry in `hyprctl clients -j`, read that client's workspace and
      derive the environment, reusing the approach documented in
      `modules/user/hypr/terminal.nix`. Verify by running the resolver from a
      terminal in a known environment and confirming it reports that
      environment, then by moving the window to another environment and
      confirming it reports the new one.
- [ ] 1.4 Discard unattributable events without surfacing an error, and log
      failures to `$XDG_STATE_HOME/hcabel-shell/attention.log` while exiting
      zero, per the risk in `design.md`. Verify by running the resolver from a
      process with no Hyprland window and confirming it exits zero, changes
      nothing, and leaves a log line.
- [ ] 1.5 Forward the resolved environment and level over
      `qs -c hcabel ipc call agent set`. Verify against the handler added in
      2.2 that a synthetic event changes the reported state.

## 2. Attention state

- [ ] 2.1 Add `qs/core/AgentState.qml` holding `env -> level`, persisted
      alongside the environment registry under `$XDG_STATE_HOME/hcabel-shell/`,
      registered in `qs/core/qmldir`. Verify that a level set over IPC is still
      reported after `systemctl --user restart quickshell`.
- [ ] 2.2 Register the `agent` `IpcHandler` target in `qs/shell.qml` with `set`,
      `clear` and a `state()` returning JSON, following the existing handlers'
      convention. Verify each with `qs -c hcabel ipc call agent …`.
- [ ] 2.3 Make repeated events idempotent: setting the same level twice leaves
      the state unchanged and raises nothing. Verify by calling `set` three
      times with the same arguments and diffing `state()` between calls.
- [ ] 2.4 Clear an environment's level when it becomes current, by watching
      `TaskEnv`'s current environment rather than clearing from a view, and
      suppress flagging the environment that is already current. Verify both
      scenarios: switching to a flagged environment clears it, and an event for
      the current environment does not flag it.
- [ ] 2.5 Update the `core/` singleton list and the IPC section of
      `qs/README.md` for `AgentState` and the `agent` target. Verify the
      documented command runs as written.

## 3. Shell surfaces

- [ ] 3.1 Give `qs/modules/EnvStrip.qml` level-dependent form from `AgentState`
      — blocked as a filled chip with a pulsing ring in `Style.danger`, finished
      as an accent-outlined chip, working as a dim chip with a slow sweep, none
      as a bare bead. Verify by setting each level over IPC that the four are
      distinguishable with colour disregarded.
- [ ] 3.2 Add `qs/panels/AgentPanel.qml` on the left edge via `PanelState`,
      listing every environment with its label and current level, registered in
      `qs/panels/qmldir` and added to `Frame`'s `panels` in `shell.qml`. Verify
      with `qs -c hcabel ipc call panels toggle left agent`.
- [ ] 3.3 Bind the panel to a key in `modules/user/hypr/binds.nix`, checked
      against the binds that `task-environments` group 5.1 and 5.2 established.
      Verify with `dry-build` that no existing bind is displaced.
- [ ] 3.4 Update the `panels/` and `modules/` sections of `qs/README.md`.

## 4. Silence the duplicate channels

- [ ] 4.1 Add the hooks block to `modules/user/ai/claude/settings.json` for the
      events in the `design.md` mapping, referring to the resolver by the bare
      name `claude-attention` and not by store path. Verify with
      `claude doctor` that the hooks load without a settings warning, and that
      `/status` reports user settings as a loaded source.
- [ ] 4.2 Set `preferredNotifChannel` to `bell` in the same file. Verify that an
      agent requesting permission flags its environment and produces no toast
      and no notification-centre entry, while a notification from another
      application still appears normally.
- [ ] 4.3 Add `claude` to `__done_exclude` in `modules/user/terminal.nix`.
      Verify with `dry-build`, and that exiting an agent session after more than
      15 seconds no longer produces a notification.

## 5. Integration verification

- [ ] 5.1 Run `nix flake check` and
      `nixos-rebuild dry-build --flake .#msi-laptop` clean, then hand over to
      the user to apply — no VM, per `CLAUDE.md`.
- [ ] 5.2 On real hardware, run agents in two environments at once and confirm
      the attribution scenarios: an event in one flags only that one, and
      attribution follows a window moved between environments.
- [ ] 5.3 Confirm the no-re-announce scenarios with a real session: let an agent
      finish and sit idle past its idle reminder, and verify the environment
      stays *finished* rather than being promoted to *blocked*.
- [ ] 5.4 Confirm clearing: with a flagged environment, switch to it and verify
      the flag clears; then confirm an event raised for the already-current
      environment does not flag it.
- [ ] 5.5 Confirm persistence: flag an environment, restart the shell, and
      verify the flag is still shown.
- [ ] 5.6 Run `openspec validate agent-attention --strict` and confirm it
      passes.

## Workflow follow-up

- Resolve the `design.md` open question on whether `Stop` should always mean
  *finished*, once the mapping has been lived with.
- Archive `task-environments` before this change, since it is the dependency.
