{ inputs, config, ... }:
{
  flake.nixosConfigurations.nixos-laptop = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    specialArgs = { inherit inputs; };
    modules = [
      # Overlays (CachyOS pinned kernel + XLibre stripDamagePatch workaround)
      config.flake.modules.nixos.overlays

      # Include the results of the hardware scan.
      ./_hardware-configuration.nix

      ../../configuration.nix

      # Dendritic feature modules
      config.flake.modules.nixos.core
      config.flake.modules.nixos.boot
      config.flake.modules.nixos.graphics
      config.flake.modules.nixos.hardware
      config.flake.modules.nixos.power
      config.flake.modules.nixos.session
      config.flake.modules.nixos.browsers
      config.flake.modules.nixos.desktop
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
          extraSpecialArgs = { inherit inputs; };
          backupFileExtension = "backup";
          users.smalldog.imports = [
            ../../home.nix
            config.flake.modules.homeManager.suckless
            config.flake.modules.homeManager.core
            config.flake.modules.homeManager.graphics
            config.flake.modules.homeManager.hardware
            config.flake.modules.homeManager.power
            config.flake.modules.homeManager.browsers
            config.flake.modules.homeManager.desktop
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