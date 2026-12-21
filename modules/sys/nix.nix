{ ... }:
{
  nix = {
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      trusted-users = [
        "root"
        "hcabel"
      ];
      auto-optimise-store = true;

      substituters = [
        "https://cache.nixos.org"
      ];
      trusted-public-keys = [
        "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      ];
    };
  };

  programs.nh = {
    enable = true;

    # Through .live rather than naming a worktree: ~/nixos is a project
    # directory holding one directory per worktree, and .live is the symlink
    # that says which of them the machine is built and hot-reloaded from. Nix
    # cannot work that out on its own — a flake's self.outPath is a store path,
    # not the working directory it was invoked from — so the choice is named
    # here instead of falling to whichever worktree ran switch last.
    flake = "/home/hcabel/nixos/.live/";
    clean = {
      enable = true;
      extraArgs = "--keep-since 21d --keep 5";
    };
  };

  nixpkgs.config.allowUnfree = true;
}
