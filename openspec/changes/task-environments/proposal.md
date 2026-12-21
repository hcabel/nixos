# Proposal

## Why

Working several agentic tasks at once means scattering windows across flat
Hyprland workspaces — 1/2/3 for one task, 5/6 for the next, 8/9 for a third —
with nothing grouping them and nothing tying a group to the worktree it belongs
to. `modules/user/hypr/binds.nix` binds `SUPER+1..9` to absolute workspace IDs,
so one task's terminal and another's editor compete for the same nine numbers.
Past three concurrent tasks the layout stops being memorable, and every new task
means re-deciding where its windows go.

The workspace space needs a second dimension: one axis for *which task*, one for
*which window within it*, so muscle memory works the same in every task and
opening an editor lands in the right worktree without being told.

## What Changes

- **BREAKING**: `SUPER+1..9` and `SUPER+CTRL+1..9` stop addressing absolute
  workspaces and address slots within the current environment instead. Existing
  windows on workspaces 1–10 are no longer where those binds lead.
- Introduce *task environments*: each owns a contiguous block of Hyprland
  workspaces and is bound to a working directory, labelled from that directory.
- Give each environment the same set of slots, three of which carry roles (agent,
  editor, terminal) and launch their app in the environment's directory when
  focused while empty.
- Add environment lifecycle: create one from a directory picker, switch between
  them, move windows between them, and drop one when it empties.
- Move the browser and chat client out of the numbered workspaces entirely, onto
  overlays reachable from any environment, so they stay in one place no matter
  which task is in front.
- Surface the environment list in the bar's unused left slot, showing which
  exist and which is current.

## Capabilities

### New Capabilities

- `task-environments`: task environments as a two-dimensional workspace grid —
  how an environment is identified, what directory and label it carries, how its
  slots and roles behave, and how environments are created, navigated and
  destroyed.
- `global-overlays`: windows that live outside the grid and stay reachable from
  every environment, independent of which task is in front.

### Modified Capabilities

None — this is the project's first change; `openspec list --specs` reports no
existing capabilities.

## Impact

- **Keybinds** — `modules/user/hypr/binds.nix`: the generated `workspaceBinds`
  block is replaced by relative dispatch, and `SUPER+0` is freed from workspace
  10 to open the picker.
- **Session startup** — `modules/user/hypr/autostart.nix` and
  `modules/user/hypr/window-rules.nix`: firefox and the chat client move to
  overlays; the `chat` tag stops pinning to workspace 7, and the terminal
  autostarted on workspace 6 goes away.
- **Shell** — `modules/user/quickshell/qs/`: a new singleton owns environment
  state, a new rail tab picks the directory, a new bar module renders the list,
  and `Workspaces.qml` is rescoped from absolute IDs to the current
  environment's slots. `Style.workspaceNames` becomes a slot-role table.
- **Terminal helper** — `modules/user/hypr/terminal.nix` gains an explicit
  directory argument, so an environment can open a terminal in its own directory
  rather than inheriting the focused terminal's.
- **New persisted state** — the environment-to-directory mapping is the one part
  of the model that cannot be derived from Hyprland, so it is written outside
  the repo under `$XDG_STATE_HOME`.
- No system-level (`modules/sys/`) changes, and no new packages beyond what is
  already installed.
