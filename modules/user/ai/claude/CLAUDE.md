# hcabel's machine

NixOS `msi-laptop` — Hyprland/Wayland session, fish as the login shell, config in
a worktree under `~/nixos`. The points below are the ones agents get wrong by
default; for anything that changes what's installed or configured, use the
`nixos-machine` skill.

## This is NixOS

There is no FHS. `/usr/bin` holds almost nothing, `apt`/`dnf`/`pacman`/`brew`
don't exist, and anything that installs by writing into system directories —
`pip install`, `npm -g`, `curl … | sh`, a downloaded release binary — either
fails outright or produces a binary whose interpreter isn't there.

To use a tool you don't have:

```bash
nix run nixpkgs#<pkg> -- <args>    # one command
nix shell nixpkgs#<pkg>            # a shell with it on PATH
```

`nixpkgs` in the flake registry is pinned to this system's own nixpkgs, so
these resolve against the exact package set the machine is built from and
don't fetch a second copy. Treat them as cheap.

The attribute name often differs from the command name (`rg` is `ripgrep`,
`difft` is `difftastic`). Search with `nix search nixpkgs <term>` — it takes a
minute or two, so it's a good fit for the `nix-package-finder` subagent.

Anything that should still be installed tomorrow goes in the config, not in a
command.

## Your shell is not the user's shell

Your Bash tool runs `bash`. The user's interactive shell is fish, and every
alias, abbreviation and function it defines sits behind `status is-interactive`
— so none of them exist for you. `ls` is not `eza`, `cat` is not `bat`, `g` is
not `git`. Run the real command yourself; when you tell the user to run
something, give them the fish form. `os` used to belong on that list and no
longer does: it is a real command on PATH now, so you have the same one they do.

## What's on PATH

`git` `gh` `nvim` `lazygit` `delta` `difft` `rg` `fd` `bat` `eza` `dust` `jq`
`fzf` `tldr` `node` `npm` `nh` `os` `task-env` `nix` `nixfmt` `openspec`
`claude` `ffmpeg` `hyprctl` `qs` `systemctl` `journalctl` `sudo` `curl` `tar`

Not installed, despite being the obvious reach:

- **`python3`** — there is no system Python at all.
- **No C toolchain** — no `gcc`, no `cc`, no `make`. Anything that compiles on
  install (an `npm install` with native modules, a `pip` wheel built from
  source, a `./configure && make`) fails here until you put a compiler in
  scope.
- **Every language server and formatter except `nixfmt`** (`nixd`,
  `rust-analyzer`, `lua-language-server`, `stylua`, `gopls`,
  `typescript-language-server`, `clang-tools`, …). These exist, but only inside
  neovim's wrapper, so they're on *its* PATH and not on yours.
- Smaller gaps: `wget` (use `curl`), `unzip`.

A missing binary here is normal and is not evidence that the project is
misconfigured or that a dependency step was skipped. Reach it with
`nix run nixpkgs#<pkg>`, or for a build, `nix shell nixpkgs#gcc nixpkgs#gnumake`.

## Comments
- Default to no comment. Good names and small functions come first.
- Write a comment only for: why a choice was made, a non-obvious
constraint or workaround, or a public API contract.
- Never narrate what the next line does.
- Never describe the edit you just made ("Updated to...", "Now uses...").
That belongs in the commit message.
- Never leave commented-out code.
- A sentence can only start at the start of a new line or at the middle of the previous one.
- A sentence can never end at the begging of a new line.
 Never wrap a sentence just before the end, it's best to inline it and make this line a bit longer.
- It can never be longer that 5 line unless it's a doc comment. If so this should be a decision written somewhere else.

## Commit messages

Lowercase, imperative, describing the user-facing behaviour or the *why* — not
a `feat:`/`fix:` prefix. E.g. `make a greeter that fails to load say why`,
`stop the boot handover flashing black between stages`.

## Spec-driven work

`openspec` is installed. If a project has an `openspec/` directory, its specs
and changes are live and the `openspec*` skills apply — read
`openspec/AGENTS.md` before proposing or implementing anything there.
