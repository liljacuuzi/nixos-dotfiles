{
  flake.modules.nixos.hardware = { config, pkgs, ... }:

  {
    # Firmware (Wi-Fi, microcode, etc.)
    hardware.enableRedistributableFirmware = true;

    # Enable Sound / PipeWire
    services.pulseaudio.enable = false;
    security.rtkit.enable = true;
    services.pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
      wireplumber.enable = true;
    };

    # Bluetooth
    hardware.bluetooth.enable = true;

    # Enable CUPS printing service (on-demand only; toggled via cups-start / cups-stop)
    services.printing.enable = true;

    # I2C
    hardware.i2c.enable = true;
    boot.kernelModules = [ "i2c-dev" ];

    environment.systemPackages = with pkgs; [
      lm_sensors
      pciutils
      usbutils
    ];

    # Passwordless sudo for on-demand hardware control (CUPS / Bluetooth)
    security.sudo.extraRules = [
      {
        users = [ config.my.user.name ];
        commands = [
          { command = "/run/current-system/sw/bin/systemctl start cups.service cups.socket"; options = [ "NOPASSWD" ]; }
          { command = "/run/current-system/sw/bin/systemctl stop cups.service cups.socket"; options = [ "NOPASSWD" ]; }
          { command = "/run/current-system/sw/bin/systemctl start bluetooth.service"; options = [ "NOPASSWD" ]; }
          { command = "/run/current-system/sw/bin/systemctl stop bluetooth.service"; options = [ "NOPASSWD" ]; }
          { command = "/run/current-system/sw/bin/rfkill unblock bluetooth"; options = [ "NOPASSWD" ]; }
          { command = "/run/current-system/sw/bin/rfkill block bluetooth"; options = [ "NOPASSWD" ]; }
        ];
      }
    ];
  };

  flake.modules.homeManager.hardware = { config, ... }:
    {
      # Per-file symlink only: btop rewrites ~/.config/btop/btop.conf at runtime,
      # and a whole-dir symlink would pin it into the store.
      xdg.configFile."btop/btop.conf".source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nixos-dotfiles/config/btop/btop.conf";

      programs.zsh.shellAliases = {
        # printing support
        cups-start  = "sudo systemctl start cups.socket cups.service && echo 'CUPS active'";
        cups-stop   = "sudo systemctl stop cups.service cups.socket && echo 'CUPS stopped'";
        cups-status = "systemctl status cups.service";
      };
    };
}
