{ pkgs, ... }:

let
  # The same weight the splash and the greeter use. GRUB gets its own .pf2
  # conversions of it — see theme.nix.
  font = "${pkgs.nerd-fonts.space-mono}/share/fonts/truetype/NerdFonts/SpaceMono/SpaceMonoNerdFont-Regular.ttf";

  sprites = pkgs.callPackage ../saturn-stage/sprites.nix {
    wallpaper = import ../../user/quickshell/wallpaper.nix;
    inherit font;
    # BOOT rather than a SELECT of its own: the splash opens on this same badge,
    # so reusing it keeps the lockup pixel-identical across the handover rather
    # than changing word under the user.
    badges = [ "BOOT" ];
  };

  saturn = pkgs.callPackage ./theme.nix { inherit sprites font; };
in
{
  # GRUB rather than systemd-boot for one reason: systemd-boot cannot be themed
  # at all, being a UEFI text console with no background, font or colour of its
  # own, so the generation menu stayed white-on-black while everything else did
  # not. The price, paid knowingly: the flat generation list becomes "NixOS"
  # plus an "All configurations" submenu, and boot counting and `bootctl`'s
  # one-shot controls go away. `systemctl reboot --firmware-setup` still works,
  # being an EFI variable rather than a bootloader feature.
  boot.loader.grub = {
    enable = true;
    efiSupport = true;

    # EFI: there is no boot sector to install into.
    device = "nodev";

    theme = "${saturn}/share/grub/themes/saturn";

    # Not a splash in the usual sense: this is what gfxterm clears to, and what
    # keeps the black box off the screen. gfxterm owns the display whenever the
    # menu does not, and on a clear it either blits a background bitmap or fills
    # with default_bg_color. install-grub.pl emits this image as a top-level
    # `background_image`, so it becomes that bitmap — and the blit uses matching
    # source and destination coordinates, so the window is repainted with
    # exactly its own slice of the stage rather than a squashed copy.
    #
    # Paired with the full-screen terminal rect in theme.txt, which widens that
    # repaint to cover the menu furniture too.
    splashImage = "${sprites}/background.png";

    # default_bg_color, the fallback if that bitmap ever fails to load.
    # Style.scrim rather than black, so the failure mode is a dark navy that
    # nearly matches the stage while still being distinguishable from it.
    backgroundColor = "#05070a";

    # The panel is 1920x1080, which is also Style.designWidth/Height, so the
    # theme lands at native scale. Named explicitly because the default "auto"
    # is whatever the firmware offers first.
    gfxmodeEfi = "1920x1080,auto";

    # gfxpayloadEfi defaults to "keep", which is what makes the handover to
    # Plymouth seamless: the kernel inherits this framebuffer, and the splash
    # draws the same background into it.

    configurationLimit = 20;
    timeoutStyle = "menu";

    # systemd-boot synthesised this entry; GRUB does not.
    extraEntries = ''
      menuentry "UEFI Firmware Settings" --class efi {
        fwsetup
      }
    '';
  };
}
