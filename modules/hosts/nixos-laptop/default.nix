{ inputs, config, ... }:
{
  flake.nixosConfigurations.nixos-laptop = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [
      # Overlays (CachyOS pinned kernel + XLibre stripDamagePatch workaround)
      config.flake.modules.nixos.overlays

      # Include the results of the hardware scan. (_-prefixed, so import-tree
      # skips it and we import it explicitly here.)
      ./_hardware-configuration.nix

      # Thin my.* options schema (NixOS side; HM mirrors via osConfig)
      config.flake.modules.nixos.options

      # Hardware profiles
      config.flake.modules.nixos.profile-cpu-intel
      config.flake.modules.nixos.profile-gpu-nvidia-prime
      config.flake.modules.nixos.profile-oled
      config.flake.modules.nixos.profile-laptop
      config.flake.modules.nixos.profile-lenovo-legion-15iax11

      # Host-specific my.* values — set exactly once at the NixOS level; the
      # home-manager options mirror picks them up via osConfig.
      {
        my = {
          host.name = "nixos-laptop";
          user.name = "smalldog";
          display = {
            primary = "eDP-1";
            mode = "2560x1600@165";
            scale = 1.5;
            dpi = 144;
            hdr = "on";
            vrr = "fullscreen";
            bitDepth = 10;
            backlightDevice = "intel_backlight";
          };
        };
      }

      # Dendritic feature modules
      config.flake.modules.nixos.core
      config.flake.modules.nixos.secrets
      config.flake.modules.nixos.boot
      config.flake.modules.nixos.graphics
      config.flake.modules.nixos.hardware
      config.flake.modules.nixos.power
      config.flake.modules.nixos.session
      config.flake.modules.nixos.browsers
      config.flake.modules.nixos.desktop
      config.flake.modules.nixos.noctalia
      config.flake.modules.nixos.theming
      config.flake.modules.nixos.gaming
      config.flake.modules.nixos.networking
      config.flake.modules.nixos.shell
      config.flake.modules.nixos.ai

      inputs.home-manager.nixosModules.home-manager
      {
        home-manager = {
          useGlobalPkgs = true;
          useUserPackages = true;
          backupFileExtension = "backup";
          users.smalldog.imports = [
            config.flake.modules.homeManager.options
            config.flake.modules.homeManager.profile-gpu-nvidia-prime
            config.flake.modules.homeManager.profile-oled
            config.flake.modules.homeManager.profile-laptop
            config.flake.modules.homeManager.profile-lenovo-legion-15iax11
            config.flake.modules.homeManager.suckless
            config.flake.modules.homeManager.core
            config.flake.modules.homeManager.secrets
            config.flake.modules.homeManager.hardware
            config.flake.modules.homeManager.browsers
            config.flake.modules.homeManager.desktop
            config.flake.modules.homeManager.noctalia
            config.flake.modules.homeManager.theming
            config.flake.modules.homeManager.gaming
            config.flake.modules.homeManager.networking
            config.flake.modules.homeManager.shell
            config.flake.modules.homeManager.ai
          ];
        };
      }
    ];
  };
}
