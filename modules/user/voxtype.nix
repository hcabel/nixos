{
  config,
  inputs,
  pkgs,
  ...
}:

# Push-to-talk dictation, bound in modules/user/hypr/binds.nix.
#
# The hotkey deliberately lives in the compositor rather than in voxtype's own
# evdev listener: the built-in one needs membership of the `input` group, which
# would let every process on this machine read every keystroke. `hotkey.enabled`
# already defaults to false, so there is nothing to turn off here.

{
  imports = [ inputs.voxtype.homeManagerModules.default ];

  programs.voxtype = {
    enable = true;

    # The CPU build, not `vulkan`. Voxtype's Vulkan variant probes the GPUs with
    # lspci and could wake the 4060 on every utterance, which is the one thing
    # hosts/msi-laptop/gpu.nix exists to avoid. whisper.cpp on this i7's 16
    # threads keeps up with dictation-length audio.
    package = inputs.voxtype.packages.${pkgs.stdenv.hostPlatform.system}.default;

    # Fetched into the store by the module, so there is no imperative
    # `voxtype setup --download` step. base.en is the faster fallback if this
    # ever feels slow.
    model.name = "small.en";

    service.enable = true;

    settings = {
      # Pinned rather than left on "auto", whose probe would pick the same
      # frontend only as long as `qs` stays on the daemon's PATH.
      osd.frontend = "quickshell";

      # Up from the default 60. The toggle bind is there to talk a long prompt
      # through hands-off, and that runs past a minute.
      audio.max_duration_secs = 300;

      output.fallback_to_clipboard = true;
    };
  };

  # The OSD launcher searches $VOXTYPE_OSD_QML_PATH, two FHS paths,
  # $XDG_DATA_HOME and its own cwd — never a path relative to its own binary,
  # despite what upstream's quickshell/README.md claims. So on NixOS it finds
  # nothing, exits 3, and after five tries the daemon gives up on the OSD while
  # dictation itself keeps working. Naming the store path is what fixes it;
  # `voxtype setup quickshell` would instead copy the tree into ~/.local/share
  # for the XDG candidate to hit.
  systemd.user.services.voxtype.Service.Environment = [
    "VOXTYPE_OSD_QML_PATH=${config.programs.voxtype.package}/share/voxtype/quickshell"
  ];
}
