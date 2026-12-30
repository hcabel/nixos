{ pkgs, ... }:

{
  imports = [
    modules/user/video-production.nix
    modules/user/git.nix
    modules/user/nvim.nix
    modules/user/ai
    modules/user/hypr
    modules/user/cursor.nix
    modules/user/terminal.nix
    modules/user/firefox.nix
    modules/user/quickshell
    modules/user/gaming.nix
    modules/user/voxtype.nix
  ];

  gtk = {
    enable = true;
    # Dark everywhere, not just in GTK: home-manager also turns this into dconf's
    # color-scheme key, and that key is what xdg-desktop-portal-gtk serves as the
    # org.freedesktop.appearance setting Firefox and the Electron apps read from.
    colorScheme = "dark";
    font = {
      name = "SpaceMono Nerd Font";
      size = 11;
    };
  };

  home.packages = with pkgs; [
    libnotify
    vesktop
    plex-desktop
  ];

  # This value determines the Home Manager release that your
  # configuration is compatible with. This helps avoid breakage
  # when a new Home Manager release introduces backwards
  # incompatible changes.
  #
  # You can update Home Manager without changing this value. See
  # the Home Manager release notes for a list of state version
  # changes in each release.
  home.stateVersion = "26.05";
  programs.home-manager.enable = true; # Home manager manage itself
}
