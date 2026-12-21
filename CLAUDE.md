# hcabel's NixOS config

A flake-based NixOS + home-manager setup for a single host, `msi-laptop`. System
config lives in `modules/sys/` (imported by `hosts/msi-laptop/default.nix`);
user/session config lives in `modules/user/` (imported by `home.nix`). The
desktop itself (bar, panels, greeter, lock screen) is a hand-rolled Quickshell/
QML tree under `modules/user/quickshell/qs/` — see that directory's
`README.md` for how it's structured before making changes there.

## Verifying changes

- `nix flake check` and `nixos-rebuild dry-build --flake .#msi-laptop` are safe
  to run freely — they only evaluate/build, they don't touch the running
  system. Use them after any `.nix` edit before saying a change is done.
- Never build or boot a VM (`nixos-rebuild build-vm`) to test a change, even
  for login/greeter/boot work. Testing on real hardware (including a reboot)
  is cheap enough here that the VM isn't worth it.
- Never run `nixos-rebuild switch` without explicit go-ahead. Default to: once
  `dry-build` is clean, tell the user it looks ready and let them apply and
  test it themselves. Only run `switch` yourself if they explicitly ask you to.
- `os` builds `~/nixos/.live`, not the worktree you are in, and refuses outright
  when those differ — so `os build` is not a substitute for the `dry-build`
  above, which does build the current tree. Pointing `.live` somewhere is the
  user's call: it also moves `~/.claude` and the running desktop's QML.

## Secrets

`secrets.yaml` is sops-encrypted (age key at `/var/lib/sops-nix/key.txt`, rules
in `.sops.yaml`). Stay fully hands-off: never run `sops`/`age` commands, never
read or decrypt `secrets.yaml`. In modules, only ever reference secrets via
`config.sops.secrets."name".path` (see `modules/sys/secrets.nix`) — creating or
editing the actual encrypted values is always on the user.

## Comments

The general rule — comment only a non-obvious *why*, inline for a clause,
filled prose paragraph above the code for anything longer — lives in
`~/.claude/CLAUDE.md`. What's specific to this repo:

- Comments here run **80–90 cols**. See `hosts/msi-laptop/vm.nix` or
  `modules/sys/plymouth/default.nix` for the house style.
- A trailing inline comment looks like
  `pull.rebase = true; # rebase instead of merge on pull`.
- Fill each line to use the available width before wrapping to the next one.
  Don't leave a short orphan line dangling at the end of a paragraph:

  ```
  # Bad — wrapped too early, leaves an orphan word on its own line
  # Pinned rather than changed: this is already the default in nixpkgs, and
  # this
  # machine has been booting on the systemd initrd all along.

  # Good — each line filled before wrapping
  # Pinned rather than changed: this is already the default in nixpkgs, and
  # this machine has been booting on the systemd initrd all along.
  ```

- When editing an existing comment paragraph, reflow the whole block instead
  of only touching the line you're adding to — appending a word or clause to
  just the last line is what produces the ragged wrap above.

## Agent context

`modules/user/ai/claude/` is the source of `~/.claude` — the global
`CLAUDE.md` loaded into every session on this machine, plus the shared skills
and agents. It's linked out-of-store, so edits there apply to the next
session without a rebuild, but a *new* skill or agent file needs one before
its symlink exists. The commit-message rule and the general comment rule both
live in that global file.
