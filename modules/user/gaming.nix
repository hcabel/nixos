{ ... }:

{
  programs.mangohud = {
    enable = true;

    # Per-game, not an overlay stapled onto every GL/Vulkan app on the system.
    enableSessionWide = false;

    settings = {
      fps = true;
      frametime = false;
      gpu_name = true;
      gpu_temp = true;
      vram = true;
      cpu_temp = true;
      ram = true;
    };
  };
}
