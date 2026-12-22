{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:

let
  # Through .live, the symlink naming which worktree of the ~/nixos project is
  # the one this machine reads from. See modules/sys/nix.nix for why the choice
  # is named rather than derived.
  claudeSrc = "${config.home.homeDirectory}/nixos/.live/modules/user/ai/claude";
  claudeDir = "${config.home.homeDirectory}/.claude";

  # Out-of-store so the context files stay writable and editing one takes effect
  # in the next session with no rebuild — the same reason the QML tree is linked
  # this way in modules/user/quickshell/default.nix.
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
  imports = [
    ./attention.nix
    ./usage.nix
  ];

  # openspec comes from unstable because 26.05 pins it to 1.4.1, a major version
  # behind upstream. The v1 CLI has a different command set from the one the
  # openspec.dev docs describe, so the release branch version is effectively
  # undocumented.
  home.packages = [
    pkgs.claude-code
    pkgs.nixfmt
    inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.openspec
  ];

  home.file = linkEach "skills" // linkEach "agents";

  # settings.json and CLAUDE.md are linked by hand rather than through home.file
  # because Claude Code writes to both at runtime — /effort, /theme and /model
  # rewrite settings.json, `#` appends to CLAUDE.md — and it does so by creating
  # a temp file beside the path one readlink deep, then renaming that over the
  # target. home.file's own link resolves that one step into the store, so the
  # temp file lands in /nix/store and the write dies with EROFS; pointing
  # straight at the repo copy puts it in a writable directory instead and the
  # runtime change persists into the config.
  #
  # The cost is that home.file no longer tracks these two paths, so a stray real
  # file at either one is replaced rather than backed up to .hm-bak.
  home.activation.claudeWritableFiles = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    run mkdir -p "${claudeDir}"
    run ln -sfn "${claudeSrc}/settings.json" "${claudeDir}/settings.json"
    run ln -sfn "${claudeSrc}/CLAUDE.md" "${claudeDir}/CLAUDE.md"
  '';
}
