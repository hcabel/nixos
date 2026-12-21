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
  Singletons (`Audio`, `Backlight`, `Bluetooth`, `Notifications`, `OsdState`,
  `PanelState`, `PowerMode`, `RailPath`, `Style`, `SystemStats`, `TabState`,
  `TaskEnv`) are each the one place that owns a piece of hardware/daemon state
  or UI state — callers read them, they don't track anything themselves. The
  non-singleton pieces (`Background`, `Bar`, `ExclusionZone`, `Frame`,
  `Fullscreen`, `Panel`, `RailShadow`, `Tab`) are the composable building
  blocks the rest of the tree assembles into a screen.
- **`components/`** — small stateless leaf widgets (`Button`, `Switch`,
  `Meter`, `BarChip`, notification rows/cards, `OsdGauge`, …) built from
  `core/Style` tokens. No daemon access, no singletons.
- **`modules/`** — the bar's actual content. One file per chip
  (`Battery`, `BluetoothButton`, `Clock`, `EnvStrip`, `Performance`,
  `PowerButton`, `PowerModeButton`, `Volume`, `Workspaces`), dropped into
  `Frame`'s `barLeft`/`barCenter`/`barRight` slots in `shell.qml`. `EnvStrip`
  holds `barLeft` — a bead per task environment, named only for the current
  one — while `Workspaces` in `barCenter` draws that environment's nine slots.
- **`panels/`** — side-docked drawers built on `core/Panel`
  (`DemoPanel`, `NotificationCentre`, `BluetoothPanel`, `PowerModePanel`).
  At most one open per edge, arbitrated by the `PanelState` singleton.
- **`tabs/`** — bubbles carved into the rail itself rather than drawn as
  separate surfaces, built on `core/Tab` (`AppLauncher`, `EnvPicker`, `Power`,
  `Osd`). Mutually exclusive via `TabState`, except `Osd`, which opens itself
  straight off `OsdState` instead of going through `TabState`. `EnvPicker`
  creates a task environment from a worktree, scanning the roots that
  `modules/user/quickshell/default.nix` writes to
  `$XDG_CONFIG_HOME/hcabel-shell/env-roots.json`.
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

**IPC.** `shell.qml` registers four `IpcHandler` targets — `panels`, `tabs`,
`osd`, `env` — reachable as `qs -c hcabel ipc call <target> <fn> …`. This is
what Hyprland keybinds use to toggle a panel/tab, nudge volume/brightness or
move around the task grid (see `modules/user/hypr/binds.nix`). Calls that can
be refused, such as `env remove`, return the reason as a string rather than
failing silently, since a keybind has nowhere to show an error.

Editing a file under `qs/` hot-reloads the shell, but **changing `shell.qml`'s
own structure needs `systemctl --user restart quickshell`**. A new `IpcHandler`
target stays missing from `qs -c hcabel ipc show`, and a tab or panel added to
one of `Frame`'s lists never draws — `TabState` still reports it as open, since
that only tracks a name, which makes this look like a broken component rather
than a stale shell. Editing inside an existing component file hot-reloads
normally.

**Style and the wallpaper.** `core/Style.qml` is the one place design
tokens live — colors, spacing, durations, and the Saturn-stage lockup
geometry shared with the Plymouth splash and GRUB theme. Its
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
