{ config, ... }:

{
  programs.quickshell = {
    enable = true;
    activeConfig = "hcabel";
    systemd.enable = true;
  };

  # Use symlink for hot reload
  xdg.configFile."quickshell/hcabel".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nixos/modules/user/quickshell/qs";

  # Quickshell's FileView writes the task-environment registry here but cannot
  # create a parent directory, so the first write on a fresh machine would fail
  # silently. A .keep is the same trick home-manager uses to realise a directory
  # it only needs to exist.
  xdg.stateFile."hcabel-shell/.keep".text = "";

  # Where the task-environment picker looks for worktrees. A file rather than a
  # QML literal like Style.wallpaperSource: that one names a wallpaper that never
  # moves, whereas these roots change as work does, and a silent desync here
  # would just make the picker stop offering a directory.
  xdg.configFile."hcabel-shell/env-roots.json".text = builtins.toJSON {
    # A root may be a checkout itself or a directory of them; both shapes are
    # offered, so this list is "where work lives", not "what a project is". A
    # root that does not exist is skipped silently, which is what lets the work
    # machine's path sit here harmlessly.
    roots = [
      "${config.home.homeDirectory}/aive"
      "${config.home.homeDirectory}/Projects"
      "${config.home.homeDirectory}/nixos"
    ];
  };
}
