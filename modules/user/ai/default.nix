{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:

let
  claudeSrc = "${config.home.homeDirectory}/nixos/modules/user/ai/claude";

  # Out-of-store so the context files stay writable and editing one takes effect
  # in the next session with no rebuild — the same reason the QML tree is linked
  # this way in modules/user/quickshell/default.nix. settings.json in particular
  # has to stay writable: Claude Code writes the UI preferences back into it at
  # runtime, which a read-only store symlink would break outright rather than
  # merely revert.
  link = path: { source = config.lib.file.mkOutOfStoreSymlink "${claudeSrc}/${path}"; };

  # Linked leaf by leaf rather than as one symlink per directory, so that
  # ~/.claude/skills itself stays a real directory. The openspec CLI drops its
  # own skills in there as symlinks with relative targets, and a relative target
  # resolves against the directory physically holding it — so if that directory
  # were a link into this repo they would all point at
  # modules/user/ai/.agents/skills/ and break on the next `openspec update`.
  #
  # The cost is that adding a new skill needs a rebuild for its link to appear.
  linkEach =
    subdir:
    lib.mapAttrs' (name: _: lib.nameValuePair ".claude/${subdir}/${name}" (link "${subdir}/${name}")) (
      builtins.readDir (./claude + "/${subdir}")
    );
in
{
  # openspec comes from unstable because 26.05 pins it to 1.4.1, a major version
  # behind upstream. The v1 CLI has a different command set from the one the
  # openspec.dev docs describe, so the release branch version is effectively
  # undocumented.
  home.packages = [
    pkgs.claude-code
    pkgs.nixfmt
    inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.openspec
  ];

  home.file = {
    ".claude/CLAUDE.md" = link "CLAUDE.md";
    ".claude/settings.json" = link "settings.json";
  }
  // linkEach "skills"
  // linkEach "agents";
}
