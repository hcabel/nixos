# Quickshell shell (`qs/`)

The desktop chrome — bar, panels, tabs — and the login screen, as one
Quickshell/QML tree. Two entry points share it:

- `shell.qml` — the session shell. Wired in by
  `modules/user/quickshell/default.nix`, which symlinks this directory into
  `~/.config/quickshell/hcabel` for hot reload.
- `greeter.qml` — the login screen. Published into the store and run by
  greetd as `/etc/greetd/qs/greeter.qml` (see `modules/sys/greeter`), since
  the greeter user can't read `/home/hcabel` for the symlink `shell.qml`
  gets. It also runs standalone under `qs -p` on a live desktop for design
  work — `qs.greeter`'s `Session` singleton detects greetd is unreachable
  and falls back to a non-authenticating dev mode (password `"test"`).

Both resolve `import qs.core`, `qs.components`, etc. against this same
directory, so a component written once is shared by the bar and the login
screen rather than forked.

## Directories

- **`core/`** — the layout engine and the state everything else reads.
  Singletons (`AgentState`, `Audio`, `Backlight`, `Bluetooth`, `ClaudeUsage`,
  `Notifications`, `OsdState`, `PanelState`, `PowerMode`, `RailPath`, `Style`,
  `SystemStats`, `TabState`, `TaskEnv`) are each the one place that owns a piece
  of hardware/daemon state
  or UI state — callers read them, they don't track anything themselves. The
  non-singleton pieces (`Background`, `Bar`, `ExclusionZone`, `Frame`,
  `Fullscreen`, `Panel`, `RailShadow`, `Tab`) are the composable building
  blocks the rest of the tree assembles into a screen. `Ease` and `ColorEase`
  are the house transition — every `Behavior` in the tree is one of them, so
  the whole desktop settles on one curve.
- **`components/`** — small stateless leaf widgets (`Button`, `Switch`,
  `Meter`, `BarChip`, `DismissButton`, notification rows/cards, `OsdGauge`, …)
  built from `core/Style` tokens. No daemon access, no singletons.
- **`modules/`** — the bar's actual content. One file per chip
  (`Battery`, `BluetoothButton`, `Clock`, `Credit`, `EnvStrip`, `Performance`,
  `PowerButton`, `Volume`, `Workspaces`), dropped into
  `Frame`'s `barLeft`/`barCenter`/`barRight` slots in `shell.qml`. `EnvStrip`
  holds `barLeft` — a bead per task environment, named only for the current
  one — while `Workspaces` in `barCenter` draws that environment's nine slots.
  A bead also carries its environment's agent state from `AgentState`, as form
  rather than colour: a ring pulsing out of a filled chip for an agent blocked
  on the user, an accent outline for one that has only finished, a mark
  travelling inside a dim chip for one still working, and the bare bead for an
  environment with nothing waiting.
  `Battery` carries the power-mode glyph as well as the charge, and is what
  opens `PowerModePanel` — there is no separate chip for the profile.
- **`panels/`** — side-docked drawers built on `core/Panel`
  (`AgentPanel`, `DemoPanel`, `NotificationCentre`, `BluetoothPanel`,
  `PowerModePanel`). At most one open per edge, arbitrated by the `PanelState`
  singleton. `AgentPanel` opens on the **left** (`SUPER + A`), beside the
  environment beads it is the long form of: it names every environment and the
  state of the agent in it, which the beads deliberately do not. It shares that
  edge with the env picker, so the two close each other — which is the right way
  round, since both are about the same list of environments.
- **`tabs/`** — bubbles carved into the rail itself rather than drawn as
  separate surfaces, built on `core/Tab` (`AppLauncher`, `EnvPicker`, `Power`,
  `Osd`). Mutually exclusive via `TabState`, except `Osd`, which opens itself
  straight off `OsdState` instead of going through `TabState`. `EnvPicker` is
  where worktrees are managed, listing one row per working tree from
  `task-env list` (see `modules/user/hypr/task-env.nix`, which owns every git
  invocation and the roots it walks):

  | key | on the selected row |
  |---|---|
  | `Enter` | go to its environment, creating one only if it has none |
  | `Shift+Enter` | branch a new worktree from it, then enter that |
  | `Delete` | close its windows, remove the worktree and its local branch |

  The name prompt and the deletion confirmation are **modes of this tab**, not
  tabs of their own — `TabState` allows one open at a time, so a second tab
  would close the picker and take the selected row with it. While a prompt is up
  it owns the search field, and the query is held back so typing a name does not
  re-filter the list underneath.

  `Delete` rather than `Backspace`: `Backspace` is needed to edit the query, and
  in a fuzzy finder the cursor sits at the end so `Delete` is otherwise unused.
- **`overlays/`** — layers anchored above everything, for the one case
  `Frame` can't cover: a fullscreen client. `OsdOverlay` mirrors the `Osd`
  tab's gauge; `Toasts` floats notification cards.
- **`greeter/`** — the login screen's own views (`GreeterSurface`,
  `Lockup`, `Scrim`, `PasswordField`, `SessionChips`, `StatusRow`) plus the
  `Session` singleton, which owns the entire greetd conversation so the
  views never touch PAM directly.

## How it fits together

**Masking.** A layer-shell surface is click-through everywhere outside an
explicit `mask` `Region`. `Frame` (`core/Frame.qml`) rebuilds that mask every
frame from whatever panels/tabs are actually open — `Region` is a plain
`QObject`, so this is done with fixed `PanelMask`/`TabMask`/`BarMask` slots
rather than a `Repeater`. Two depths are tracked per panel: a `liveDepth`
that animates (what's drawn) and a `targetDepth` that snaps instantly
(what's told to Hyprland as the exclusive zone), so tiled windows reflow the
moment a panel opens instead of waiting out its slide animation.

**The rail.** `RailPath` (`core/RailPath.qml`) builds the single SVG path
that is both the chrome's fill (`Frame`'s `Shape`) and the contact-shadow
rings (`RailShadow`). An open tab isn't a separate shape laid over the rail —
it's a detour carved into this same outline, because the rail is translucent
and a second shape on top would composite to a visibly darker patch.

**Fullscreen handoff.** `core/Fullscreen.qml` watches Hyprland per screen;
when a client goes fullscreen, Hyprland draws it above every layer-shell
surface, so the whole `Frame` (bar, rail, tabs) disappears underneath it.
`overlays/OsdOverlay.qml` is what keeps the volume/brightness readout
visible in that case — it lives on its own `Overlay`-layer surface instead
of inside `Frame`.

**The task grid.** `TaskEnv` (`core/TaskEnv.qml`) treats a workspace id as a
pair of coordinates — `id = env * 10 + slot` — so environment 2's slots are
workspaces 21–29 and environment 0 is the decade holding 1–9. Nothing about the
layout is stored: the current position comes from the focused workspace and
occupancy from Hyprland, which is what lets the grid survive a shell reload. The
one exception is which directory an environment belongs to, kept in
`$XDG_STATE_HOME/hcabel-shell/envs.json`; the directory itself is created by
`modules/user/quickshell/default.nix`, because `FileView` will not create a
parent and the first write would otherwise fail silently.

Entering a directory that already has an environment goes to that environment
rather than allocating a second one for the same worktree. Removing an
environment **closes the windows it holds** — open windows do not block it, since
what protects unfinished work is `task-env`'s check on the worktree's
uncommitted and unpushed state, run before the shell is asked to remove
anything. The binding is dropped even if a close fails, because `launchDir()`
degrades a missing directory to `$HOME` and a stale binding would quietly start
the next agent in the wrong place. Removing the environment you are standing in
lands you in the one before it in `envs` order; removing any other leaves the
view alone.

An environment also removes **itself** once its last window closes — a task with
nothing open in it is over, and the alternative is a bead in the bar and an
environment number spent on a task that has finished. Only the binding goes; the
worktree is untouched, and is still only ever removed from the picker. An
environment that has never held a window is exempt, because that is also what a
freshly created one looks like until the terminal it opens on maps its first
window.

**Claude usage.** `ClaudeUsage` (`core/ClaudeUsage.qml`) is the one piece of
state the shell does not source itself. Claude Code exposes the subscription's
five-hour and weekly rate-limit windows only to its status-line command, so
`claude-usage` (`modules/user/ai/usage.nix`) is both that status line and this
sensor: it folds every session's report into
`$XDG_STATE_HOME/hcabel-shell/claude-usage.json`, beside `envs.json`, and the
singleton watches that file. Nothing here reaches for the network or for a
credential.

Two consequences shape the singleton. Nothing writes between sessions, so a
window reaching its `resets_at` is something it has to notice on its own clock
rather than wait to be told — hence the timer. And its `FileView` sets
`preload: true`: a `FileView` only loads when something calls `text()`, blocks
on the first load, or is preloaded, and reading in `onLoaded` is none of those,
so without it `loaded` never fires and the chip silently stays hidden.

**Agent attention.** `AgentState` (`core/AgentState.qml`) holds one level per
environment — *blocked on the user*, *finished*, *working*, or nothing — and is
the only state in the tree pushed in from outside rather than read from a daemon
or the compositor. `claude-attention` (`modules/user/ai/attention.nix`) is what
pushes it: Claude Code runs it as a hook with the lifecycle event on stdin, it
walks `/proc` until an ancestor matches a `hyprctl clients` entry, and forwards
that window's environment with the level the event maps to. Attribution is
recomputed from the compositor on every event rather than stamped into the
terminal at spawn, which is what makes it follow a window moved between
environments.

It is a level and not a stream, and that is the whole point: the same event
arriving again leaves the environment in the state it is already in, and
`idle_prompt` — the reminder an agent sends while it waits — maps to no change
at all, so a finished environment is never promoted to needing a decision just
for having been left alone. Focusing an environment clears it, watched from
`TaskEnv.currentEnv` here rather than cleared by whichever view was on screen,
and for the same reason the environment in front never accumulates a flag in the
first place. It persists to `agent.json` beside `envs.json` because a lost flag
means an agent waits unnoticed, where a lost grid is re-derived on the next
read. The agent's own notifications are silenced at the source
(`preferredNotifChannel`), not filtered in `Notifications.qml`: they reach the
daemon through the terminal, so they arrive carrying the terminal's identity and
filtering on that would suppress every other terminal program's notifications
too.

**IPC.** `shell.qml` registers five `IpcHandler` targets — `panels`, `tabs`,
`osd`, `env`, `agent` — reachable as `qs -c hcabel ipc call <target> <fn> …`.
This is what Hyprland keybinds use to toggle a panel/tab, nudge
volume/brightness or move around the task grid (see
`modules/user/hypr/binds.nix`). Calls that can be refused, such as `env remove`
— bound to `SUPER + CTRL + W`, which closes the current environment — return the
reason as a string rather than failing silently, since a keybind has nowhere to
show an error.

`env` additionally answers two questions about a directory rather than about the
environment in front, because the picker acts on a selected row and not on
wherever the view happens to be:

```
qs -c hcabel ipc call env envForDir /home/hcabel/nixos   # -> 1, or -1 if none
qs -c hcabel ipc call env removeAt 7                     # remove a named one
```

`agent` is the one target whose caller is not a keybind but a hook — the
resolver in `modules/user/ai/attention.nix`, run by Claude Code with a lifecycle
event on stdin:

```
qs -c hcabel ipc call agent set 2 blocked  # none | working | finished | blocked
qs -c hcabel ipc call agent clear 2
qs -c hcabel ipc call agent state
```

`state` answers the environment in front and the flagged ones, as
`{"current":1,"levels":{"2":"blocked"}}`. `clear` is not `set … none`: clearing
is exactly the case that has to reach the environment in front, which `set`
refuses.

So this target breaks the convention above and returns nothing even from a call
it refuses: `qs` reports a call it could not place by *printing* to the caller
rather than by failing, so a reason returned from here would read in the
resolver's log as the call never having landed. A level the shell refuses is a
developer error and goes to `journalctl --user -u quickshell` instead.

A new target, **or a new function on an existing one**, stays missing from
`qs -c hcabel ipc show` until `systemctl --user restart quickshell` — editing
`shell.qml` is the structural case that does not hot-reload.

Editing a file under `qs/` hot-reloads the shell, but **adding a new object to a
component needs `systemctl --user restart quickshell`** — not just in
`shell.qml`. A `Process` or `IpcHandler` added to a component that already
exists is missing after the reload, and the reload still logs
`Configuration Loaded`, so the only symptom is a `ReferenceError: <id> is not
defined` at the moment something first reaches for it. Editing *inside* an
object that already exists — a function body, a binding, a property — reloads
normally. **Changing `shell.qml`'s own structure needs a restart** for the same
reason. A new `IpcHandler`
target stays missing from `qs -c hcabel ipc show`, and a tab or panel added to
one of `Frame`'s lists never draws — `TabState` still reports it as open, since
that only tracks a name, which makes this look like a broken component rather
than a stale shell. Editing inside an existing component file hot-reloads
normally.

**Style and the wallpaper.** `core/Style.qml` is the one place design
tokens live — colors, spacing, durations, and the Saturn-stage lockup
geometry shared with the Plymouth splash and GRUB theme. `Style.fade(tint,
alpha)` is how nearly every surface, border and dimmed glyph is derived from
one of those colours rather than respelling it as a `Qt.rgba` of components. Its
`wallpaperSource` is a QML string literal that has to be kept in sync by
hand with `modules/user/quickshell/wallpaper.nix`, the Nix-side source of
truth consumed by hyprpaper/GRUB/Plymouth/the greeter — QML can't import a
Nix value, so this one path is the one place the two sides can drift.

The image itself has to live inside this directory. Quickshell interns the
config tree rooted where it was launched, so a relative source climbing above
that root resolves to nothing: the `Image` fails and the bar falls back to a
flat `Style.surface`, with the only trace a `Cannot open: qrc:/qs-blackhole`
line in `journalctl --user -u quickshell`.

## Adding something new

- New bar content: add it to `modules/`, register it in its directory's
  `qmldir`, drop it into `Frame`'s `barLeft`/`barCenter`/`barRight` in
  `shell.qml`.
- New state shared by more than one view: add a singleton in `core/`,
  following the pattern in `Audio`/`Backlight`/`Bluetooth`/`PowerMode` — one
  file owns the daemon connection, every view only reads it.
- Any new file needs a line in its directory's `qmldir`, or Quickshell won't
  see it. A new file also has to be `git add`ed before the flake can see it —
  the bar reads the tree through a symlink and works either way, but the
  greeter is published into the store, so an unstaged file leaves its `qmldir`
  entry pointing at nothing. The check in `modules/sys/greeter/default.nix`
  turns that into a failed build, **but only on a real build**:
  `nixos-rebuild dry-build` never runs the builder, so it reports success and
  the failure surfaces at `switch`. After adding a file, build the toplevel
  (`nix build .#nixosConfigurations.msi-laptop.config.system.build.toplevel`)
  rather than trusting `dry-build`.
