{
  flake.modules.nixos.networking = { lib, pkgs, ... }:

  {
    # Configure network connections interactively with nmcli or nmtui.
    networking.networkmanager.enable = true;
    networking.networkmanager.wifi.powersave = true;

    # Open ports in the firewall (including Syncthing ports and trusted tailscale0).
    networking.firewall.trustedInterfaces = [ "tailscale0" ];
    networking.firewall.allowedTCPPorts = [ 53317 22000 8384 ];
    networking.firewall.allowedUDPPorts = [ 53317 22000 21027 ];

    # SSH & Mosh servers reachable only over trusted interfaces (tailscale0); ports stay closed on public Wi-Fi
    services.openssh = {
      enable = true;
      openFirewall = false;
      startWhenNeeded = true;
      settings = {
        PermitRootLogin = "no";
        PasswordAuthentication = true;
        KbdInteractiveAuthentication = false;
      };
    };

    programs.mosh = {
      enable = true;
      openFirewall = false;
    };

    services.tailscale = {
      enable = true;
      openFirewall = true;
      useRoutingFeatures = "client";
      extraSetFlags = [ "--operator=smalldog" ];
    };

    # Keep Tailscale on-demand (ollama pattern: never start at boot or on AC plug-in;
    # stopped automatically by battery-mode if left running when unplugged).
    systemd.services.tailscaled.wantedBy = lib.mkForce [ ];
    systemd.services.tailscaled-set.wantedBy = lib.mkForce [ ];

    services.syncthing = {
      enable = true;
      user = "smalldog";
      configDir = "/home/smalldog/.config/syncthing";
      dataDir = "/home/smalldog";
      settings.gui = {
        apiKey = "big boys in paris";
      };
    };
    systemd.services.syncthing.wantedBy = lib.mkForce [ ];

    # Remote desktop client (unattended access backed by systemd.services.rustdesk)
    environment.systemPackages = with pkgs; [
      rustdesk-flutter
    ];

    # RustDesk background service for remote access (on-demand; stopped by battery-mode if left running)
    systemd.services.rustdesk = {
      description = "RustDesk Remote Desktop";
      requires = [ "network-online.target" ];
      after = [ "network-online.target" "display-manager.service" ];
      wantedBy = [ ];
      path = with pkgs; [
        rustdesk-flutter
        bash
        coreutils
        findutils
        gawk
        gnugrep
        procps
        systemd
        util-linux
        "/run/wrappers"
        "/run/current-system/sw"
      ];
      serviceConfig = {
        Type = "simple";
        ExecStart = "${pkgs.rustdesk-flutter}/bin/rustdesk --service";
        PIDFile = "/run/rustdesk.pid";
        KillMode = "mixed";
        TimeoutStopSec = 30;
        User = "root";
        LimitNOFILE = 100000;
        Restart = "on-failure";
        RestartSec = "5s";
      };
    };

    # Passwordless sudo for the on-demand remote & sync services
    security.sudo.extraRules = [
      {
        users = [ "smalldog" ];
        commands = [
          { command = "/run/current-system/sw/bin/systemctl start tailscaled.service rustdesk.service"; options = [ "NOPASSWD" ]; }
          { command = "/run/current-system/sw/bin/systemctl stop rustdesk.service tailscaled.service"; options = [ "NOPASSWD" ]; }
          { command = "/run/current-system/sw/bin/systemctl start tailscaled.service"; options = [ "NOPASSWD" ]; }
          { command = "/run/current-system/sw/bin/systemctl stop tailscaled.service"; options = [ "NOPASSWD" ]; }
          { command = "/run/current-system/sw/bin/systemctl start rustdesk.service"; options = [ "NOPASSWD" ]; }
          { command = "/run/current-system/sw/bin/systemctl stop rustdesk.service"; options = [ "NOPASSWD" ]; }
          { command = "/run/current-system/sw/bin/systemctl start syncthing.service"; options = [ "NOPASSWD" ]; }
          { command = "/run/current-system/sw/bin/systemctl stop syncthing.service"; options = [ "NOPASSWD" ]; }
        ];
      }
    ];
  };

  flake.modules.homeManager.networking = { pkgs, ... }:

  {
    home.packages = [ pkgs.localsend ];

    # on-demand remote & sync services (ollama pattern: not started at boot or on AC plug-in)
    programs.zsh.shellAliases = {
      remote-start    = "sudo systemctl start tailscaled.service rustdesk.service && systemctl --user start antigravity-cli-daemon.service agy-acp.service t3code.service && echo 'Remote stack active (tailscale + rustdesk + t3code + acp + agy)'";
      remote-stop     = "systemctl --user stop t3code.service agy-acp.service antigravity-cli-daemon.service; sudo systemctl stop rustdesk.service tailscaled.service && echo 'Remote stack stopped'";
      tailscale-start = "sudo systemctl start tailscaled.service && echo 'Tailscale active'";
      tailscale-stop  = "sudo systemctl stop tailscaled.service && echo 'Tailscale stopped'";
      syncthing-start = "sudo systemctl start syncthing.service && echo 'Syncthing active'";
      syncthing-stop  = "sudo systemctl stop syncthing.service && echo 'Syncthing stopped'";
    };
  };
}
