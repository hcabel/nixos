---
name: nixos-machine
description: How this NixOS machine (msi-laptop) is configured and how to change it — where the flake lives, where a package or service goes, how to rebuild and verify safely, which dotfiles are generated and must not be edited directly, and why an expected binary is missing. Use when a task needs a tool that isn't installed, when installing or configuring anything that must persist, when a config file under ~/.config seems to revert or be read-only, or when working in ~/nixos.
---

# This machine

NixOS `msi-laptop`, an MSI Cyborg 15 A13VFK. One host, one flake, in a worktree
under `~/nixos`. Hyprland/Wayland, greetd, fish, home-manager.

## The config

`~/nixos` is not a checkout. It is a project directory holding a bare repository
and one worktree per task:

```
~/nixos/
  .bare/          the repository — holds no working tree of its own
  .live -> dev    which worktree the machine is built from
  dev/            a worktree, with one directory per task beside it
```

Each worktree is a full checkout:

```
~/nixos/<worktree>/
  flake.nix                      nixpkgs 26.05 + unstable, home-manager, sops-nix
  hosts/msi-laptop/default.nix   the host — imports every modules/sys/ file
  home.nix                       the user — imports every modules/user/ file
  modules/sys/                   system: boot, network, audio, greeter, nix, …
  modules/user/                  session: hypr, terminal, git, nvim, ai, quickshell
  secrets.yaml                   sops-encrypted
```

home-manager runs as a NixOS module (`flake.nix:36`), so one build covers both
halves — there is no separate `home-manager switch`.

### `.live` decides which worktree is the real one

`programs.nh.flake`, `~/.claude` and `~/.config/quickshell/hcabel` all resolve
through `~/nixos/.live`, so it governs both which branch the machine builds and
which one the running desktop shell and this context are read from. Nix cannot
work out which worktree a rebuild was invoked from — a flake's `self.outPath` is
a store path, not a working directory — so the choice is named rather than
inferred.

```bash
task-env live                  # where it points, as JSON
task-env live <worktree>       # point it somewhere else
```

Always that command, never a hand-typed `ln`: the flip has to be `ln -sfn`, and
without `-n` a `.live` that already resolves to a directory is followed rather
than replaced, so the new link lands inside its own target.

The consequence worth remembering: an edit to the Claude context or the QML tree
only takes effect in the worktree `.live` points at. Made anywhere else it is a
normal source change that does nothing until that worktree is live.

A new module file does nothing until it's listed in the `imports` of
`hosts/msi-laptop/default.nix` (system) or `home.nix` (user). Forgetting that
line is the most common reason a change appears to do nothing.

## Where a change goes

| What | Where |
| --- | --- |
| A CLI tool for the user | `home.packages` in the matching `modules/user/*.nix` |
| A GUI app | same, grouped by topic |
| A daemon, service, kernel or hardware option | `modules/sys/*.nix` |
| A program with a home-manager module (`programs.foo`) | prefer that over raw `home.packages` |
| A tool only neovim needs | `programs.neovim.extraPackages`, `modules/user/nvim.nix` |

Group by topic, not by package type — `modules/user/terminal.nix` owns kitty,
fish and the CLI replacements together.

## Rebuilding

`os` is `nh os` with the flake preset to `~/nixos/.live`, so it needs no path
argument — and it refuses to build at all when `.live` is some other worktree
than the one you are in, naming both. That refusal is the point of the wrapper:
without it a switch from a task branch builds the live branch and reports
success. It also pins `NH_FLAKE` itself, so a terminal older than the last
rebuild can't send `nh` at a path that no longer holds a flake.

Safe to run freely — these only evaluate or build, they never touch the
running system:

```bash
nix flake check                                # evaluate everything
nixos-rebuild dry-build --flake .#msi-laptop   # build this worktree
nixfmt <file>.nix                              # format
```

`dry-build` never runs the builder, so it won't catch a file that was added but
not staged, and it won't execute a `writeShellApplication`'s shellcheck. When a
change adds files, build the real thing instead:

```bash
nix build --no-link .#nixosConfigurations.msi-laptop.config.system.build.toplevel
```

Activating commands — **never run these without explicit go-ahead**:

```bash
os switch    # activate + make boot default
os test      # activate, don't touch the bootloader
os boot      # boot default only, no activation
os rollback  # previous generation
```

Default workflow: get `dry-build` clean, then hand it over and let the user apply
and test it — they also decide which worktree is live, which `os switch` needs
pointed at theirs first. `os info` lists generations.

Never build or boot a VM (`os build-vm`, `nixos-rebuild build-vm`), even for
login/greeter/boot work — testing on real hardware is cheap enough here.

## Generated dotfiles — do not edit these directly

Everything on the left is produced by the config. Editing it is either
impossible (read-only store symlink) or silently reverted on the next rebuild.
Edit the source on the right instead.

| Live path | Source |
| --- | --- |
| `~/.config/fish/*` | `modules/user/terminal.nix` |
| `~/.config/kitty/*` | `modules/user/terminal.nix` |
| `~/.config/hypr/*` | `modules/user/hypr/` |
| `~/.config/git/*`, `~/.config/lazygit/*` | `modules/user/git.nix` |
| `~/.config/quickshell/hcabel` | symlink → `modules/user/quickshell/qs` |
| `~/.claude/CLAUDE.md`, `settings.json`, `skills/*`, `agents/*` | symlink → `modules/user/ai/claude/` |
| `~/.config/nvim` | **a separate repo** — `github:hcabel/neovim-config`, cloned on activation, not part of this one |

The last two rows of that table are live out-of-store symlinks, and they point
through `.live`: edits to the QML tree or the Claude context apply immediately
with no rebuild, but only in the live worktree. Everything else needs a rebuild.
Adding a *new* skill or agent file still needs one, so its symlink gets created —
while iterating, write it straight into `~/.claude/skills/` and move it into the
repo once it's settled.

`~/.claude/skills/` also holds seven `openspec*` symlinks into
`~/.agents/skills/`, regenerated by the openspec CLI. They are not managed
here; leave them alone.

## Secrets

`secrets.yaml` is sops-encrypted (age key at `/var/lib/sops-nix/key.txt`, rules
in `.sops.yaml`). Stay fully hands-off: never run `sops`/`age`, never read or
decrypt it. In modules, only reference secrets via
`config.sops.secrets."name".path` — see `modules/sys/secrets.nix`. Creating or
editing the encrypted values is always the user's job.

## Hardware and session

Two GPUs, and which one owns which output is the fact everything follows from
(`hosts/msi-laptop/gpu.nix`):

- Intel UHD drives `eDP-1` (laptop panel) and `HDMI-A-1`. The whole desktop
  runs here, which lets the dGPU stay powered down.
- NVIDIA RTX 4060 drives `DP-1`, which is therefore **unreachable** — use HDMI
  for an external monitor. Run one program on the 4060 with
  `nvidia-offload <prog>`; CUDA and NVENC (ffmpeg, DaVinci Resolve) reach it
  directly without that.

Check the dGPU is actually asleep:

```bash
cat /sys/bus/pci/devices/0000:01:00.0/power/runtime_status   # -> suspended
nvtop                                                        # live, both GPUs
```

Wayland only, no X11. `hyprctl` talks to the compositor. The desktop shell is
a hand-rolled Quickshell/QML tree — read
`modules/user/quickshell/qs/README.md` before touching it. Its IPC:

```bash
qs -c hcabel ipc call <target> <fn>     # targets: panels, tabs, osd
```

## Conventions in this repo

The worktree's own `CLAUDE.md` carries the repo's rules (comment wrapping width,
commit style, the verification policy above). Read it when working there.
