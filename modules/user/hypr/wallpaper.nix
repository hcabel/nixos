{ ... }:

{
  services.hyprpaper = {
    enable = true;
    settings = {
      splash = false;

      wallpaper = [
        {
          monitor = "*";
          path = "${import ../quickshell/wallpaper.nix}";
        }
      ];
    };
  };
}
