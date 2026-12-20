# NVIDIA dGPU + Intel iGPU PRIME offload profile (Legion RTX 5060 / i915).
# NixOS side: driver stack, PRIME offload, docked specialisation, i915 power
# saving params, intel-igpu udev symlink and the btop-cuda wrapper. HM side:
# the autorandr mobile/docked output profiles.
{
  flake.modules.nixos.profile-gpu-nvidia-prime = { config, lib, pkgs, ... }:
    {
      services.xserver.videoDrivers = [ "nvidia" ];

      # Prevent XLibre from auto-binding modesetting_drv.so (modeset(G0)) to the
      # NVIDIA GPU if nvidia_drv.so ever fails to initialize (e.g. NVRM API mismatch
      # after `nrs` upgrades the NVIDIA driver before a reboot). That fallback
      # segfaults in modesetting_drv.so PreInit+0x1b9 and breaks SDDM restarts on
      # `pkill oxwm`. Both GPUs are already declared explicitly via BusID.
      services.xserver.serverFlagsSection = ''
        Option "AutoAddGPU" "off"
      '';

      # Intel VAAPI stack for the iGPU (universal Mesa/VA-API stays in graphics)
      hardware.graphics.extraPackages = with pkgs; [
        intel-media-driver
        intel-vaapi-driver
      ];

      hardware.nvidia = {
        package = config.boot.kernelPackages.nvidiaPackages.latest;
        modesetting.enable = true;
        open = true;
        nvidiaSettings = false;

        powerManagement = {
          enable = true;
          finegrained = true; # Requires prime.offload.enable = true below
        };

        prime = {
          sync.enable = lib.mkForce false;

          offload = {
            enable = lib.mkForce true;
            enableOffloadCmd = lib.mkForce true;
          };

          intelBusId  = "PCI:0:2:0";
          nvidiaBusId = "PCI:1:0:0";
        };
      };

      # Docked specialisation (sync mode for external monitors)
      specialisation = {
        docked.configuration = {
          system.nixos.tags = [ "docked" ];

          hardware.nvidia = {
            powerManagement.finegrained = lib.mkVMOverride false;

            prime = {
              offload.enable = lib.mkVMOverride false;
              offload.enableOffloadCmd = lib.mkVMOverride false;
              sync.enable = lib.mkVMOverride true;
            };
          };
        };
      };

      # Intel i915 power saving + hardware eDP DPCD AUX OLED backlight control
      # (intel_backlight sysfs device)
      boot.kernelParams = [
        "i915.enable_fbc=1"
        "i915.enable_psr=1"
        "i915.enable_dpcd_backlight=1"
        "acpi_backlight=native"
      ];

      boot.extraModprobeConfig = ''
        # Force runtime D3 (D3cold) on the dGPU; threshold 0 lets it suspend
        # even with a non-zero VRAM allocation.
        options nvidia NVreg_DynamicPowerManagement=0x02
        options nvidia NVreg_DynamicPowerManagementVideoMemoryThreshold=0
      '';

      # Explicit Mesa VA-API driver for the Intel media engine
      environment.sessionVariables.LIBVA_DRIVER_NAME = "iHD";

      # Stable colon-free symlink for the Intel iGPU so wlroots WLR_DRM_DEVICES
      # (which splits on ':') never breaks on PCI bus-ID colons.
      services.udev.extraRules = ''
        SUBSYSTEM=="drm", KERNEL=="card[0-9]*", SUBSYSTEMS=="pci", KERNELS=="0000:00:02.0", SYMLINK+="dri/intel-igpu"
      '';

      # Seed /dev/dri/intel-igpu immediately on switch without triggering a live DRM uevent
      system.activationScripts.umbriel-intel-drm.text = ''
        if [ ! -e /dev/dri/intel-igpu ] && [ -e /dev/dri/by-path/pci-0000:00:02.0-card ]; then
          target="$(basename "$(readlink -f /dev/dri/by-path/pci-0000:00:02.0-card)")"
          ln -sfn "$target" /dev/dri/intel-igpu
        fi
      '';

      # Pin Umbriel to the Intel iGPU in PRIME offload mode so the RTX 5060 stays
      # off for desktop compositing on battery (automatically omitted in docked
      # sync mode where offload.enable = false).
      systemd.user.services.umbriel.environment =
        lib.mkIf config.hardware.nvidia.prime.offload.enable {
          WLR_DRM_DEVICES = "/dev/dri/intel-igpu";
        };

      # Resource monitor with NVIDIA NVML RUNPATH, wrapped with cap_perfmon so
      # the Intel iGPU PMU (i915 + power RAPL) works without sudo
      environment.systemPackages = [ pkgs.btop-cuda ];

      # Grant CAP_PERFMON to btop so Intel iGPU PMU (i915 + power RAPL) works without sudo
      security.wrappers.btop = {
        owner = "root";
        group = "wheel";
        permissions = "u+rx,g+x";
        capabilities = "cap_perfmon+ep";
        source = "${pkgs.btop-cuda}/bin/btop";
      };
    };

  flake.modules.homeManager.profile-gpu-nvidia-prime = { pkgs, ... }:
    {
      programs.autorandr = {
        enable = true;
        hooks = {
          postswitch = {
            "wallpaper" = "test -f ~/.fehbg && ~/.fehbg || ${pkgs.feh}/bin/feh --bg-scale ~/nixos-dotfiles/walls/tokyo-text.png";
          };
        };
        profiles = {
          mobile = {
            fingerprint = {
              "eDP-1" = "00ffffffffffff00148f15340000000019230104b521147803d045ae513cbc230b505400000001010101010101010101010101010101000000100000000000000000000000000000000000fd0c30a52e2f52010a202020202020000000fe0045444f2053480a202020202020000000fc004546323551424136332e450a2002f9702079020020001738ec1115340000000019190b4546323551424136332e4521001dd50c0508000a400600ee2a51bee3bb35020b024554ee5f4c6492092378260009040000000000400000220028b27d0c85ff099f0007001f003f06df00c3800700b27d0c05ff099f0007001f003f06570d3b8d07000000000000000000439070207900002b000c27003ca400002700303b00002e00060044ee5f5364810015741a0000030330a500a08f016b02a5000000008d00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000004d90";  # from `autorandr --fingerprint`
            };
            config = {
              "eDP-1" = {
                enable = true;
                primary = true;
                mode = "2560x1600";
                position = "0x0";
                rate = "165";  # or whatever your panel reports
              };
            };
          };
          docked = {
            fingerprint = {
              "eDP-1" = "00ffffffffffff00148f15340000000019230104b521147803d045ae513cbc230b505400000001010101010101010101010101010101000000100000000000000000000000000000000000fd0c30a52e2f52010a202020202020000000fe0045444f2053480a202020202020000000fc004546323551424136332e450a2002f9702079020020001738ec1115340000000019190b4546323551424136332e4521001dd50c0508000a400600ee2a51bee3bb35020b024554ee5f4c6492092378260009040000000000400000220028b27d0c85ff099f0007001f003f06df00c3800700b27d0c05ff099f0007001f003f06570d3b8d07000000000000000000439070207900002b000c27003ca400002700303b00002e00060044ee5f5364810015741a0000030330a500a08f016b02a5000000008d00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000004d90";
              "HDMI-1-0" = "00ffffffffffff001e6d555b01010101011a010380301b78ea3135a5554ea1260c5054a54b00714f81809500b300a9c0810081c09040023a801871382d40582c4500e00e1100001e000000fd00384b1e5512000a202020202020000000fc004c472046554c4c2048440a2020000000ff000a202020202020202020202020016102031bf14890040301121f1013230907078301000065030c001000023a801871382d40582c4500e00e1100001e2a4480a07038274030203500e00e1100001e011d007251d01e206e285500e00e1100001e8c0ad08a20e02d10103e9600e00e11000018000000000000000000000000000000000000000000000000000000004b";
            };
            config = {
              "eDP-1" = {
                enable = true;
                primary = true;
                mode = "2560x1600";
                position = "0x0";
              };
              "HDMI-1-0" = {
                enable = true;
                mode = "1920x1080";
                position = "2560x0";  # right of laptop
              };
            };
          };
        };
      };
    };
}
