# Design

## Context

See `proposal.md` — Why. The constraints that shape the approach:

- **Hyprland 0.55.4 with the Lua config parser.** Workspace IDs are arbitrary
  integers, dispatches are Lua expressions (`hl.dsp.focus({ workspace = 23 })`),
  and `modules/user/hypr/lib.nix` already wraps them with `bind`/`bindOpts`/`on`.
- **One 1920x1080 monitor** (`eDP-1`). Nothing can be delegated to a second
  screen, and permanent screen-edge chrome is expensive.
- **The shell reloads constantly.** `modules/user/quickshell/default.nix` links
  `qs/` out of store for hot reload, so any QML edit restarts the shell. State
  that only lives in QML memory is lost several times an hour during
  development.
- **Nix cannot pass values into QML.** `qs/core/Style.qml` documents this: its
  `wallpaperSource` is hand-synced with `wallpaper.nix` because "QML can't
  import a Nix value".
- **Keybinds are static strings** generated at build time, so they cannot
  compute "slot 2 of whatever environment is current" themselves.

## Goals / Non-Goals

**Goals:**

- Keep environment structure recoverable from the compositor, so a shell reload
  cannot scatter a running task.
- One mental model for navigation: an environment is a row, a slot is a column.
- Keep the Quickshell tree's existing shape — singletons own state, views only
  read, one `IpcHandler` target per concern.

**Non-Goals:**

- Creating, removing or switching git worktrees. The picker only offers
  directories that already exist.
- Per-environment layout memory beyond which slot was last focused. Window
  arrangement within a slot stays Hyprland's business.
- Changing how groups, floating, fullscreen or the existing panels/tabs behave.

## Decisions

### Encode the grid in the workspace ID: `id = env * 10 + slot`

Environments 0–9, slots 1–9, so environment 2's slots are workspaces 21–29.
Hyprland creates a numeric workspace on first use, so nothing needs allocating
up front.

Environment 0 is the decade holding workspaces 1–9 and is where the session
starts. It always exists, carries no directory binding, and is never offered by
the picker — it is the home for anything that belongs to no task. That is what
the `task-environments` requirement "outside any environment the previous
behavior is kept" refers to: in environment 0 a terminal inherits the focused
terminal's directory as it does today, and a role slot falls back to `$HOME`.
Environments 1–9 are the ones the picker allocates.

The point is that **the grid needs no stored geometry**: the current
environment is `floor(activeWorkspaceId / 10)`, the slot is `id % 10`, and an
environment is occupied iff any workspace in its decade has windows. Hyprland is
already the source of truth for all of it. This is what satisfies "environment
state survives a shell restart" almost for free — the only thing left to
persist is the directory binding.

*Alternatives considered.* Named workspaces (`2:editor`) read better in
`hyprctl` output but make arithmetic on them string surgery, and the existing
`Workspaces.qml` indexes by integer ID. A separate registry mapping arbitrary
workspace IDs to (env, slot) pairs would allow prettier numbering, but
reintroduces exactly the stored state this avoids, and desynchronises the moment
a workspace is created outside the shell.

*Consequence.* `SUPER+0` is freed, since slot 0 does not exist. It becomes the
picker key.

### Quickshell owns the dispatch, reached over IPC

`qs/shell.qml` gains a fourth `IpcHandler` target, `env`, alongside
`panels`/`tabs`/`osd`, and binds call `qs -c hcabel ipc call env …` exactly as
they already do for the others. A new `qs/core/TaskEnv.qml` singleton holds the
registry and does the arithmetic.

This follows the tree's own rule — `qs/README.md`: "New state shared by more
than one view: add a singleton in `core/`" — and the bar has to render this
state regardless, so putting it anywhere else would mean two owners.

*Alternative considered.* A `writeShellApplication` shim calling `hyprctl`,
matching `hypr-terminal`. It survives a shell reload, which the IPC route does
not, but it duplicates state the bar needs anyway and pays a `hyprctl`
round-trip per keypress. The reload gap is a few hundred milliseconds and only
occurs while editing the shell.

### Persist only the directory binding

`env -> { cwd, label }` as JSON under `$XDG_STATE_HOME/hcabel-shell/envs.json`,
read and written through Quickshell's `FileView`. `label` is the base name of
`cwd`, computed rather than stored separately.

Occupancy is deliberately *not* persisted — it is re-derived from Hyprland on
every read, so the file cannot disagree with reality about which windows exist.
An environment is listed if it has a registry entry **or** any occupied
workspace in its decade, which means a workspace created by hand outside the
shell still shows up rather than vanishing.

State lives outside the repo because it is machine state, not configuration —
the same reason `hypr-window-logger` writes its log to `$XDG_STATE_HOME`.

### Role commands as a table, with the launch pinned by a one-shot rule

Slot roles live in a table in `Style.qml` (`4 -> agent`, `5 -> editor`,
`6 -> terminal`), replacing `workspaceNames`. Keeping them in a table rather
than inline in the dispatch is what lets slot 5 become a GUI editor later
without touching the navigation path — the user explicitly wants that door
open.

Because landing in a slot launches its role, *which* slot an arrival falls back
to decides what gets started. Creating an environment lands on the agent — that
is the point of creating one — but merely stepping through the environments
lands on the terminal, so walking past an empty one does not start an agent
nobody asked for.

Launching uses the one-shot window rule `autostart.nix` already documents: it
matches the spawned process via an env token its process tree inherits, applies
the rule to the first window it maps, then drops it. That places the window
without pinning the application forever, which matters because the same
applications are also opened by hand elsewhere.

The dispatched form is `hl.dsp.exec_cmd(cmd, { workspace = "25 silent" })`, not
the `hl.exec_cmd` that `autostart.nix` uses — the `hl.dsp.` namespace is the one
available to a runtime dispatch, while the bare name only exists inside a
config-side `on` handler.

### Globals as Hyprland special workspaces

`special:web` and `special:chat`, toggled by their own binds. A special
workspace overlays the current view, so the browser is reachable from every
environment while living in exactly one place.

Crucially this does not break environment derivation: Hyprland tracks
`activeWorkspace` and `specialWorkspace` separately per monitor, so the
underlying environment stays known while an overlay is up — which is what the
`global-overlays` requirement "showing a global window preserves the current
environment" depends on.

*Alternative considered.* A reserved "row 0" of ordinary workspaces. It permits
tiling the browser beside an editor, which special workspaces do not, but
visiting it means leaving the current environment and needing a way back.

*Consequence.* `window-rules.nix` currently pins the `chat` tag to
`"7 silent"`; that becomes `special:chat`. The `browser` tag stays a plain tag
with no workspace effect, and firefox is placed on `special:web` by the
one-shot rule in `autostart.nix` instead — that is what keeps "a new browser
window is not captured" true.

Two Hyprland defaults are wrong for this use and are changed in
`hypr/default.nix`. `dwindle:special_scale_factor` insets a special workspace
to 0.8, which suits a scratchpad peeked at briefly; these overlays are where
the windows *live*, so it goes to 1.0 and they fill the work area exactly as a
tiled window does. `binds:hide_special_on_workspace_change` defaults to false,
which leaves the browser floating over every task switched to afterwards; true
makes leaving for a workspace put the overlay away.

### Picker roots as a config file, not a hand-synced QML literal

Nix writes the list of project roots (`~/aive`, `~/nixos`) through
`xdg.configFile`, and the picker reads it with `FileView`.

`Style.wallpaperSource` shows the alternative — a QML literal with a comment
warning that it must be hand-synced — and that is tolerable for one value that
never changes. Project roots will change as work moves around, and a silent
desync here means the picker quietly stops offering a directory. A file keeps
Nix the single source of truth.

The picker itself is a rail tab on `TabState`, built on `components/InputBar.qml`
following `tabs/AppLauncher.qml`, so it inherits the existing
search-and-select behavior rather than inventing a second one.

A root is offered if it is a git working tree, and so is any directory one level
under it. The two roots are different shapes — `~/aive` holds a worktree per
task, `~/nixos` is a checkout itself — and listing children unconditionally
offers `nixos/hosts` and `nixos/modules` while hiding `~/nixos`. Keying on a
`.git` entry covers both shapes without a second config key, and `-e` rather
than `-d` because a worktree's `.git` is a file.

### Bar: environment strip left, slots centre

`barLeft` is unused in `shell.qml` today. The environment strip goes there;
`Workspaces.qml` stays in `barCenter` and is rescoped from absolute IDs to the
current environment's decade — a small change to `workspaceFor`, since the
widget already draws all nine slots whether or not Hyprland has created them.

Only the current environment shows its label; the others are bare indicators.
Three `STB-123-…` labels do not fit beside the nine slot indicators and the
seven status modules on a 1920px bar, and the full list is one keypress away in
the left panel.

## Risks / Trade-offs

- **The browser cannot be tiled beside an editor.** → Accepted deliberately; it
  is the cost of the overlay model the user chose. Moving the window out of
  `special:web` into a slot remains possible for the occasional side-by-side.
- **Binds are dead while the shell reloads.** → A few hundred milliseconds, and
  only while editing `qs/`. Hyprland's own window management is unaffected, so
  nothing is stuck.
- **Ten environments x nine slots is more workspaces than Hyprland users
  normally create.** → Workspaces are created lazily on first use, so the cost
  is only for slots actually visited.
- **`SUPER+ALT+W` for the browser sat one modifier from `SUPER+W`, which closes
  the focused window.** → Retuned to `SUPER+T` and `SUPER+C` after first use.
  This keyboard is a Corne running Colemak-DH, where the digits and arrows are
  both on a layer, so an unshifted letter is the cheapest key there is — and
  neither is adjacent to anything destructive.
- **The registry can outlive its directory** if a worktree is deleted while its
  environment exists. → Role launch falls back to `$HOME` and the strip shows
  the stale label; the user removes the environment. Not worth watching the
  filesystem for.
- **`initial_workspace_tracking = 0`** in `hypr/default.nix` disables Hyprland's
  own tracking of where a process's first window belongs. Confirmed during
  implementation that the two do not interact: a role launched with
  `hl.dsp.exec_cmd(cmd, { workspace = "45 silent" })` landed on workspace 45
  while focus stayed where it was, with the setting in force.

- **A role's launch command runs through a shell**, so the environment's
  directory needs quoting at two levels — once for that shell and once for the
  Lua string the dispatch payload is parsed as. Verified against a path
  containing a space (`/tmp/demo wt`), which reaches the editor intact.

- **Hyprland's Lua dispatchers accept wrong arguments silently**, returning
  `ok` while doing something else or nothing at all. Two cases were hit here:
  `hl.dsp.workspace.toggle_special({ name = "web" })` toggles the *unnamed*
  default special workspace rather than `web` — the name is positional — and
  `hl.dsp.window.move({ address = …, workspace = … })` is a no-op, so a window
  has to be focused before it can be moved. Neither reports an error, so a bind
  that looks like it works can quietly do the wrong thing; check the resulting
  state rather than the return value.

## Migration Plan

The breaking part is the keymap, and it turns out to be nearly a no-op:
`SUPER+1..9` addresses slots of environment 0, whose workspaces are 1–9 — where
today's windows already live. So every existing window stays exactly where it
is and stays reachable by the same key it uses today. What changes is that the
keys become *relative*, and that workspace 10 is no longer addressable.

1. Land the shell side first (`TaskEnv`, IPC target, bar strip, picker). It is
   inert until something calls it, and QML hot-reloads, so it can be verified
   with `qs -c hcabel ipc call env state` before any bind changes.
2. Land the bind, autostart and window-rule changes together — splitting them
   would leave the chat client pinned to a workspace that navigation no longer
   reaches.
3. Rollback is `nixos-rebuild switch` to the previous generation; the only
   artifact left behind is `envs.json`, which the old configuration ignores.
