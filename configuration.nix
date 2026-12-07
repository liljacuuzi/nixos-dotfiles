# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (`nixos-help`).

{ pkgs, ... }:

{
  imports = [
    # Categorized system modules
    ./units-nix
  ];

  # Enable Zsh system-wide (registers in /etc/shells and sets up /etc/zshrc & /etc/zprofile)
  programs.zsh.enable = true;

  security.sudo.extraRules = [
    {
      users = [ "smalldog" ];
      commands = [
        { command = "/run/current-system/sw/bin/legion_cli"; options = [ "NOPASSWD" ]; }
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
}