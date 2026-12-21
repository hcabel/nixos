{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (import ./lib.nix lib) on;

  # The second argument to hl.exec_cmd is a one-shot window rule bound to the
  # spawned process only: Hyprland matches it via an env token the process tree
  # inherits, applies it to the first window that process maps, then drops it.
  # So this places the window launched here without pinning the app forever —
  # SUPER+Return still opens a terminal on the current workspace.
  # "silent" puts the window on the workspace without switching the view to it.
  firefox = "${config.programs.firefox.finalPackage}/bin/firefox";
  discord = "${pkgs.vesktop}/bin/vesktop";

  # The bluetooth pairing agent, not a window: quickshell drives pairing but
  # has no way to answer a PIN request, and services.blueman only ships an XDG
  # autostart file, which Hyprland does not read.
  blueman = "${pkgs.blueman}/bin/blueman-applet";
in
{
  wayland.windowManager.hyprland.settings.on = [
    # Both go to overlays rather than numbered workspaces: they belong to no
    # task, so they stay reachable from every environment instead of occupying a
    # slot in one. No terminal is started — a task environment opens its own in
    # the right worktree when its slot is first focused.
    (on "hyprland.start" ''
      hl.exec_cmd("${firefox}", { workspace = "special:web silent" })
      hl.exec_cmd("${discord}", { workspace = "special:chat silent" })
      hl.exec_cmd("${blueman}")
    '')
  ];
}
