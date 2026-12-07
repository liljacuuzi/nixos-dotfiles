{ pkgs, ... }:

{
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
}
