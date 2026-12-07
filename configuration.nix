# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (`nixos-help`).

{ pkgs, ... }:

{
  imports = [
    # Include the results of the hardware scan.
    ./modules/hosts/_hardware-configuration.nix
    # Categorized system modules
    ./units-nix
  ];

  networking.hostName = "nixos-laptop";
  time.timeZone = "America/Vancouver";
  i18n.defaultLocale = "en_CA.UTF-8";

  # Allow unfree packages, necessary for steam and NVIDIA drivers
  nixpkgs.config.allowUnfree = true;

  nix.settings = {
    substituters = [
      "https://cache.nixos.org"
    ];
    trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
    ];
    experimental-features = [ "nix-command" "flakes" ];
    auto-optimise-store = true;
  };

  # Polkit authentication agent / privilege escalation support
  security.polkit.enable = true;

  # Enable Zsh system-wide (registers in /etc/shells and sets up /etc/zshrc & /etc/zprofile)
  programs.zsh.enable = true;

  # Define a user account. Don't forget to set a password with 'passwd'.
  users.users.smalldog = {
    isNormalUser = true;
    linger = true;
    shell = pkgs.zsh;
    initialPassword = "changeme";
    extraGroups = [ "wheel" "video" "audio" "networkmanager" "i2c" ];
    packages = with pkgs; [
      tree
    ];
  };

  security.sudo.extraRules = [
    {
      users = [ "smalldog" ];
      commands = [
        { command = "/run/current-system/sw/bin/legion_cli"; options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/nixos-rebuild"; options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/systemctl start cups.service cups.socket"; options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/systemctl stop cups.service cups.socket"; options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/systemctl start tailscaled.service rustdesk.service"; options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/systemctl stop rustdesk.service tailscaled.service"; options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/systemctl start tailscaled.service"; options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/systemctl stop tailscaled.service"; options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/systemctl start rustdesk.service"; options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/systemctl stop rustdesk.service"; options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/systemctl start syncthing.service"; options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/systemctl stop syncthing.service"; options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/systemctl start bluetooth.service"; options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/systemctl stop bluetooth.service"; options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/rfkill unblock bluetooth"; options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/rfkill block bluetooth"; options = [ "NOPASSWD" ]; }
      ];
    }
  ];

  # Set Neovim as the system-wide default editor (without NixOS programs.neovim wrapper,
  # which overrides ~/.config/nvim/init.lua)
  programs.nano.defaultEditor = false;
  environment.variables = {
    EDITOR = "nvim";
    VISUAL = "nvim";
  };

  # Base CLI utilities that don't belong to a single feature module
  # (Neovim is provided declaratively with plugins via modules/_legacy/neovim.nix)
  environment.systemPackages = with pkgs; [
    vim
    wget
    git
    psmisc
    jq
    dua
  ];

  # Cap systemd crash coredumps so /var/lib/systemd/coredump never piles up
  systemd.coredump.settings.Coredump = {
    MaxUse = "256M";
  };

  programs.nh = {
    enable = true;
    flake = "/home/smalldog/nixos-dotfiles";
    clean = {
      enable = true;
      extraArgs = "--keep-since 7d --keep 3";
    };
  };

  # This option defines the first version of NixOS you have installed on this particular machine,
  # and is used to maintain compatibility with application data (e.g. databases) created on older NixOS versions.
  # Do NOT change this value unless you have manually inspected all the changes it would make to your configuration.
  system.stateVersion = "26.05";
}
