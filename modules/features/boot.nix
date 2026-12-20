{
  flake.modules.nixos.boot = { pkgs, ... }:
    {
      # Use the systemd-boot EFI boot loader.
      boot.loader.systemd-boot.enable = true;
      boot.loader.efi.canTouchEfiVariables = true;

      # ===== CachyOS kernel – BORE + ThinLTO (best pure AC performance) =====
      boot.kernelPackages = pkgs.cachyosKernels.linuxPackages-cachyos-bore-lto;

      # Disable initrd and console output
      boot.consoleLogLevel = 0;

      # silent boot
      boot.kernelParams = [
        "quiet"
        "splash"
        "loglevel=3"
        "rd.systemd.show_status=false"
        "rd.udev.log_level=3"
        "udev.log_priority=3"
      ];
    };
}
