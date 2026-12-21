{ lib, pkgs, ... }:

# Steam on a machine whose desktop deliberately does not touch the dGPU.
#
# hosts/msi-laptop/gpu.nix runs the whole session on the Intel iGPU and leaves
# the 4060 behind prime.offload, so nothing reaches the NVIDIA card unless it
# asks to — a bare `programs.steam.enable = true` would run every game on the
# Intel UHD. The offload environment is therefore baked into the Steam package
# rather than typed into each game's launch options: the client exports it and
# every game it spawns inherits it.
let
  # The variables `nvidia-offload` exports in hosts/msi-laptop/gpu.nix, with one
  # difference — see VK_DRIVER_FILES.
  nvidiaOffload = {
    __NV_PRIME_RENDER_OFFLOAD = "1";
    __NV_PRIME_RENDER_OFFLOAD_PROVIDER = "NVIDIA-G0";
    __GLX_VENDOR_LIBRARY_NAME = "nvidia";
    __VK_LAYER_NV_optimus = "NVIDIA_only";

    # Both architectures, unlike the single path in gpu.nix: nvidia_icd.json
    # hardcodes an absolute library_path into the 64-bit driver's store path, so
    # a 32-bit loader cannot use the 64-bit file. The Steam client binary is
    # 32-bit and Proton runs 32-bit Wine components, so naming only the 64-bit
    # ICD leaves them with no Vulkan driver at all. The loader walks this list
    # and skips entries whose library will not load.
    VK_DRIVER_FILES = lib.concatStringsSep ":" [
      "/run/opengl-driver/share/vulkan/icd.d/nvidia_icd.json"
      "/run/opengl-driver-32/share/vulkan/icd.d/nvidia_icd.json"
    ];
  };
in
{
  programs.steam = {
    enable = true;

    # extraEnv composes: the module merges its own
    # STEAM_EXTRA_COMPAT_TOOLS_PATHS into whatever the override set.
    package = pkgs.steam.override { extraEnv = nvidiaOffload; };

    # Steam runs inside an FHS sandbox, so these have to be *inside* it to be
    # reachable as `mangohud %command%` / `gamemoderun %command%` launch options.
    extraPackages = with pkgs; [
      mangohud
      gamemode
    ];

    # Community Proton build: extra media codecs and per-game fixes that
    # upstream Proton ships without. Picked per game in the compatibility tab.
    extraCompatPackages = [ pkgs.proton-ge-bin ];
    protontricks.enable = true;

    remotePlay.openFirewall = true;
    localNetworkGameTransfers.openFirewall = true;

    # Registers share/wayland-sessions/steam.desktop, which the greeter picks
    # up on its own (modules/sys/greeter/default.nix scans that directory), so
    # Big Picture shows up as a session chip at login.
    gamescopeSession.enable = true;
  };

  programs.gamescope = {
    enable = true;

    # Off on purpose, and it has to stay off. With it on the module registers
    # `security.wrappers.gamescope` instead of installing to systemPackages, and
    # that wrapper unsets every glibc "unsecure" variable — LD_LIBRARY_PATH,
    # LD_PRELOAD, LD_AUDIT — whether or not privilege was gained. Steam's launch
    # chain (steam-launch-wrapper -> reaper -> SteamLinuxRuntime -> proton) is
    # built around those, so `gamescope -- %command%` dies before the game
    # starts. Renaming does not help: the Steam FHS puts /run/wrappers/bin first
    # on PATH, so a second uncapped gamescope is shadowed.
    #
    # This gives up gamescope reniceing itself and `--rt`; gamemode's
    # enableRenice below is what actually prioritises the game.
    capSysNice = false;

    # Without this the nested compositor itself would come up on the iGPU and
    # drag every game it hosts along with it.
    env = nvidiaOffload;
  };

  programs.gamemode = {
    enable = true;
    enableRenice = true;
  };
}
