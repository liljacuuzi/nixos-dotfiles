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

      boot.kernelParams = [
        # Force PCIe Active State Power Management (ASPM)
        "pcie_aspm=force"
        # ...and prefer the most aggressive ASPM policy available
        "pcie_aspm.policy=powersupersave"
        # Enable deep sleep for NVMe drives
        "nvme_core.default_ps_max_latency_us=5000"
        # Intel i915 power saving features
        "i915.enable_fbc=1"
        "i915.enable_psr=1"
        # Hardware eDP DPCD AUX OLED backlight control (intel_backlight sysfs device)
        "i915.enable_dpcd_backlight=1"
        "acpi_backlight=native"

        "intel_pstate=active"

        # silent boot
        "quiet"
        "splash"
        "loglevel=3"
        "rd.systemd.show_status=false"
        "rd.udev.log_level=3"
        "udev.log_priority=3"
      ];

      # Intel HDA audio codec power management (powers down audio chip after 1s silence)
      boot.extraModprobeConfig = ''
        options snd_hda_intel power_save=1 power_save_controller=Y
        options snd_ac97_codec power_save=1
        # Force runtime D3 (D3cold) on the dGPU; threshold 0 lets it suspend
        # even with a non-zero VRAM allocation.
        options nvidia NVreg_DynamicPowerManagement=0x02
        options nvidia NVreg_DynamicPowerManagementVideoMemoryThreshold=0
      '';
    };
}