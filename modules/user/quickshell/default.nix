{ config, ... }:

{
  programs.quickshell = {
    enable = true;
    activeConfig = "hcabel";
    systemd.enable = true;
  };

  # Use symlink for hot reload. Through .live, the symlink naming which worktree
  # of the ~/nixos project this machine reads from — see modules/sys/nix.nix.
  # Flipping it changes which branch's QML the running bar loads, which is why
  # it is moved by hand and never by task-env.
  xdg.configFile."quickshell/hcabel".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nixos/.live/modules/user/quickshell/qs";

  # Quickshell's FileView writes the task-environment registry here but cannot
  # create a parent directory, so the first write on a fresh machine would fail
  # silently. A .keep is the same trick home-manager uses to realise a directory
  # it only needs to exist.
  xdg.stateFile."hcabel-shell/.keep".text = "";

  # Where `task-env` looks for working trees, for both the picker's list and the
  # placement of a new tree. A file rather than a QML literal like
  # Style.wallpaperSource: that one names a wallpaper that never moves, whereas
  # these roots change as work does, and a silent desync here would just make
  # the picker stop offering a directory.
  #
  # A sibling `name-hook` in this same directory is the other half of the
  # configuration, and is deliberately not generated here: it is an optional
  # executable that turns what the user types into a branch name, absent on this
  # machine so the typed text is used unchanged. The work checkout drops in a
  # version that resolves a ticket key, and leaving it out of Nix is what lets
  # that be a file swap instead of a rebuild.
  xdg.configFile."hcabel-shell/env-roots.json".text = builtins.toJSON {
    # Where work lives, not what a project is. A root may be a project directory
    # itself — a bare repository beside one directory per working tree, which is
    # what ~/nixos becomes — or a directory holding several of them, like
    # ~/Projects. `task-env` walks two levels under each and groups whatever it
    # finds by repository, so neither shape has to be declared. A root that does
    # not exist is skipped silently, which is what lets the work machine's path
    # sit here harmlessly.
    roots = [
      "${config.home.homeDirectory}/aive"
      "${config.home.homeDirectory}/Projects"
      "${config.home.homeDirectory}/nixos"
    ];
  };
}
