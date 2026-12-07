{ inputs, ... }:
{
  flake.modules.nixos.gaming = { pkgs, ... }: {
    imports = [ inputs.nix-flatpak.nixosModules.nix-flatpak ];

    # Enable the Feral GameMode daemon properly
    programs.gamemode.enable = true;

    programs.steam = {
      enable = true;
      package = pkgs.steamWithMillennium;
    };

    # FSR 1.0 + forcing older games to launch at specified resolution
    programs.gamescope.enable = true;

    services.flatpak = {
      enable = true;
      uninstallUnused = true;

      # Flathub is added by default, but being explicit is fine
      remotes = [
        {
          name = "flathub";
          location = "https://dl.flathub.org/repo/flathub.flatpakrepo";
        }
      ];

      packages = [
        "org.vinegarhq.Sober" # Sober from Flathub
        # add more apps here later if you want
      ];

      update.onActivation = false;
    };
  };

  flake.modules.homeManager.gaming = { pkgs, ... }:
  let
    material-theme-steam = pkgs.stdenvNoCC.mkDerivation {
      pname = "steam-material-theme";
      version = "1.5.22";
      src = pkgs.fetchFromGitHub {
        owner = "kuska1";
        repo = "Material-Theme";
        rev = "0773d675851369f1bae2277749787079f2b9cea8";
        hash = "sha256-iTgLI8j8UNY0yOUMFF4EZAbShpwSGVEf8zKOoHhsovM=";
      };
      dontBuild = true;
      installPhase = ''
        mkdir -p $out
        cp -r . $out/
        # Leave css/main/colors/matugen.css unmanaged so matugen writes it directly
        rm -f $out/css/main/colors/matugen.css
      '';
    };
  in
  {
    # Steam Millennium Material-Theme (static assets symlinked; matugen.css left writable for live updates)
    xdg.dataFile."Steam/millennium/themes/Material-Theme" = {
      source = material-theme-steam;
      recursive = true;
    };

    home.packages = with pkgs; [
      lutris
      wineWow64Packages.stagingFull
    ];
  };
}