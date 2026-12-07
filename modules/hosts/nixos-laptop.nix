{ inputs, config, ... }:
{
  flake.nixosConfigurations.nixos-laptop = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    specialArgs = { inherit inputs; };
    modules = [
      # Overlays (CachyOS pinned kernel + XLibre stripDamagePatch workaround)
      config.flake.modules.nixos.overlays

      # XLibre modules
      inputs.xlibre-overlay.nixosModules.overlay-xlibre-xserver
      inputs.xlibre-overlay.nixosModules.overlay-all-xlibre-drivers

      ../../configuration.nix

      # Flatpak support
      inputs.nix-flatpak.nixosModules.nix-flatpak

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
          ];
        };
      }
    ];
  };
}