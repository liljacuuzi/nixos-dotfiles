{
  flake.modules.nixos.graphics = { config, lib, pkgs, ... }:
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
    };

  flake.modules.homeManager.graphics = { pkgs, ... }:
    {
      programs.autorandr = {
        enable = true;
        hooks = {
          postswitch = {
            "wallpaper" = "test -f ~/.fehbg && ~/.fehbg || ${pkgs.feh}/bin/feh --bg-scale ~/nixos-dotfiles/walls/2560x1600p/tokyo-text.png";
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