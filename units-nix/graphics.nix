{ config, lib, pkgs, ... }:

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

  # Enable hardware accelerated graphics
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
    extraPackages = with pkgs; [
      intel-media-driver
      intel-vaapi-driver
      mesa
      libva
      libva-utils
    ];
  };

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
}
