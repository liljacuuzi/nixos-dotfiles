{
  flake.modules.nixos.networking = { config, lib, pkgs, ... }:
  let
    mkPskWifi = n: {
      connection = {
        id = "wifi-psk-${toString n}";
        type = "wifi";
      };
      wifi = {
        mode = "infrastructure";
        ssid = "$WIFI_PSK_${toString n}_SSID";
      };
      wifi-security = {
        key-mgmt = "wpa-psk";
        psk = "$WIFI_PSK_${toString n}_PSK";
      };
      ipv4.method = "auto";
      ipv6.method = "auto";
    };
  in
  {
    # Configure network connections declaratively (with ad-hoc nmcli/nmtui still supported).
    # Both SSIDs and credentials stay inside encrypted sops secrets (zero leakage in Git or /nix/store).
    sops.secrets."wifi/env" = {
      sopsFile = ../../secrets/common.yaml;
      owner = "root";
      mode = "0400";
      restartUnits = [ "NetworkManager-ensure-profiles.service" ];
    };

    networking.networkmanager = {
      enable = true;
      ensureProfiles = {
        environmentFiles = [ config.sops.secrets."wifi/env".path ];
        profiles = {
          wifi-psk-1 = mkPskWifi 1;
          wifi-psk-2 = mkPskWifi 2;
          wifi-psk-3 = mkPskWifi 3;
          wifi-psk-4 = mkPskWifi 4;
          wifi-eap-1 = {
            connection = {
              id = "wifi-eap-1";
              type = "wifi";
            };
            wifi = {
              mode = "infrastructure";
              ssid = "$WIFI_EAP_1_SSID";
            };
            wifi-security = {
              key-mgmt = "wpa-eap";
            };
            "802-1x" = {
              eap = "peap;";
              phase2-auth = "mschapv2";
              identity = "$WIFI_EAP_1_IDENTITY";
              password = "$WIFI_EAP_1_PASSWORD";
              system-ca-certs = false;
            };
            ipv4.method = "auto";
            ipv6.method = "auto";
          };
        };
      };
    };

    # Open ports in the firewall (Syncthing, LocalSend, and UxPlay -p fixed AirPlay ports).
    networking.firewall.trustedInterfaces = [ "tailscale0" ];
    networking.firewall.allowedTCPPorts = [ 53317 22000 8384 7000 7001 7100 ];
    networking.firewall.allowedUDPPorts = [ 53317 22000 21027 6000 6001 7011 ];

    # Always-on mDNS discovery for AirPlay (UxPlay), LocalSend, and LAN services
    services.avahi = {
      enable = true;
      nssmdns4 = true;
      openFirewall = true;
      settings.publish = {
        disable-publishing = false;
        disable-user-service-publishing = false;
        publish-addresses = true;
      };
    };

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
      extraSetFlags = [ "--operator=${config.my.user.name}" ];
    };

    # Keep Tailscale, Syncthing and RustDesk on-demand (ollama pattern: never
    # start at boot or on AC plug-in; stopped automatically by battery-mode if
    # left running when unplugged). The wantedBy overrides themselves live in
    # flake.modules.nixos.profile-laptop.
    my.power.batteryStopSystemServices = [
      "syncthing.service"
      "tailscaled.service"
      "rustdesk.service"
    ];
    my.power.batteryStopUserServices = [
      "uxplay.service"
    ];

    # Host-scoped Syncthing device identity & GUI password (preserves Device ID across reinstalls)
    sops.secrets."syncthing/key" = {
      sopsFile = ../../secrets/${config.my.host.name}.yaml;
      owner = config.my.user.name;
      group = "users";
      mode = "0400";
    };
    sops.secrets."syncthing/cert" = {
      sopsFile = ../../secrets/${config.my.host.name}.yaml;
      owner = config.my.user.name;
      group = "users";
      mode = "0444";
    };
    sops.secrets."syncthing/gui_password" = {
      sopsFile = ../../secrets/${config.my.host.name}.yaml;
      owner = config.my.user.name;
      group = "users";
      mode = "0400";
    };

    services.syncthing = {
      enable = true;
      user = config.my.user.name;
      configDir = "/home/${config.my.user.name}/.config/syncthing";
      dataDir = "/home/${config.my.user.name}";
      key = config.sops.secrets."syncthing/key".path;
      cert = config.sops.secrets."syncthing/cert".path;
      guiPasswordFile = config.sops.secrets."syncthing/gui_password".path;
      overrideDevices = false;
      overrideFolders = false;
      settings.gui = {
        user = "pignoblade";
      };
    };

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
        users = [ config.my.user.name ];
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

  flake.modules.homeManager.networking = { config, pkgs, ... }:
  let
    uxplay-daemon = pkgs.writeShellApplication {
      name = "uxplay-daemon";
      runtimeInputs = with pkgs; [
        uxplay
        mpv
        jq
        libnotify
        coreutils
        gnugrep
        gawk
      ];
      text = ''
        export LIBVA_DRIVER_NAME="iHD"
        export UXPLAY_AIRPLAY_NAME="${config.my.host.name}"
        export UXPLAY_ALLOWED_DEVICES="16:61:6F:57:D5:6B"
        export UXPLAY_RTP_PORT="5012"
        exec ${pkgs.bash}/bin/bash ${../../scripts/uxplay-daemon.sh}
      '';
    };

    ipad-status = pkgs.writeShellApplication {
      name = "ipad-status";
      runtimeInputs = with pkgs; [
        jq
        iproute2
        gawk
        systemd
        coreutils
      ];
      text = ''
        status_file="''${XDG_RUNTIME_DIR:-/tmp}/uxplay/status.json"
        audio_flag="''${XDG_CONFIG_HOME:-$HOME/.config}/uxplay/audio-disabled"

        local_ip="$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for (i=1;i<=NF;i++) if ($i=="src") {print $(i+1); exit}}' || true)"
        [ -n "$local_ip" ] || local_ip="Offline"

        audio_label="PipeWire (On)"
        [ -f "$audio_flag" ] && audio_label="Muted (Off)"

        if ! systemctl --user is-active --quiet uxplay.service; then
          printf 'Status:   Off\n'
          printf 'Local IP: %s\n' "$local_ip"
          printf 'AirPlay:  %s\n' "${config.my.host.name}"
          printf 'Audio:    %s\n' "$audio_label"
          exit 0
        fi

        state="waiting"
        client=""
        width=""
        height=""
        fps=""
        target_w="2560"
        target_h="1600"
        target_fps="30"
        airplay_name="${config.my.host.name}"
        pin=""

        if [ -f "$status_file" ] && jq -e . "$status_file" >/dev/null 2>&1; then
          state="$(jq -r '.state // "waiting"' "$status_file")"
          client="$(jq -r '.client // ""' "$status_file")"
          width="$(jq -r '.width // ""' "$status_file")"
          height="$(jq -r '.height // ""' "$status_file")"
          fps="$(jq -r '.fps // ""' "$status_file")"
          target_w="$(jq -r '.target_width // 2560' "$status_file")"
          target_h="$(jq -r '.target_height // 1600' "$status_file")"
          target_fps="$(jq -r '.target_fps // 30' "$status_file")"
          airplay_name="$(jq -r '.airplay_name // "${config.my.host.name}"' "$status_file")"
          pin="$(jq -r '.pin // ""' "$status_file")"
          if [ "$(jq -r '.audio_enabled' "$status_file")" = "false" ]; then
            audio_label="Muted (Off)"
          else
            audio_label="PipeWire (On)"
          fi
        fi

        if [ "$state" = "mirroring" ]; then
          if [ -n "$client" ]; then
            printf 'Status:   Mirroring (%s)\n' "$client"
          else
            printf 'Status:   Mirroring\n'
          fi
          printf 'Stream:   %sx%s @ %s fps\n' "''${width:-$target_w}" "''${height:-$target_h}" "''${fps:-$target_fps}"
        else
          printf 'Status:   Waiting for connection\n'
          printf 'Stream:   Target %sx%s @ %s fps\n' "$target_w" "$target_h" "$target_fps"
        fi
        printf 'Local IP: %s\n' "$local_ip"
        printf 'AirPlay:  %s\n' "$airplay_name"
        printf 'Audio:    %s\n' "$audio_label"
        if [ -n "$pin" ]; then
          printf 'PIN:      %s\n' "$pin"
        fi
      '';
    };
  in
  {
    home.packages = [
      pkgs.localsend
      pkgs.uxplay
      uxplay-daemon
      ipad-status
    ];

    # On-demand AirPlay mirroring receiver (stopped automatically on battery)
    systemd.user.services.uxplay = {
      Unit = {
        Description = "UxPlay AirPlay Mirroring Receiver";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" "pipewire.service" ];
      };
      Service = {
        Type = "simple";
        ExecStart = "${uxplay-daemon}/bin/uxplay-daemon";
        Environment = [ "LIBVA_DRIVER_NAME=iHD" ];
        Restart = "on-failure";
        RestartSec = "3s";
      };
    };

    # on-demand remote & sync services (ollama pattern: not started at boot or on AC plug-in)
    programs.zsh.shellAliases = {
      remote-start    = "sudo systemctl start tailscaled.service rustdesk.service && systemctl --user start antigravity-cli-daemon.service agy-acp.service t3code.service && echo 'Remote stack active (tailscale + rustdesk + t3code + acp + agy)'";
      remote-stop     = "systemctl --user stop t3code.service agy-acp.service antigravity-cli-daemon.service; sudo systemctl stop rustdesk.service tailscaled.service && echo 'Remote stack stopped'";
      tailscale-start = "sudo systemctl start tailscaled.service && echo 'Tailscale active'";
      tailscale-stop  = "sudo systemctl stop tailscaled.service && echo 'Tailscale stopped'";
      syncthing-start = "sudo systemctl start syncthing.service && echo 'Syncthing active'";
      syncthing-stop  = "sudo systemctl stop syncthing.service && echo 'Syncthing stopped'";
      ipad-start      = "systemctl --user start uxplay.service && sleep 0.3 && ipad-status";
      ipad-stop       = "systemctl --user stop uxplay.service && echo 'UxPlay stopped'";
      ipad-toggle     = "if systemctl --user is-active --quiet uxplay.service; then systemctl --user stop uxplay.service && echo 'UxPlay stopped'; else systemctl --user start uxplay.service && sleep 0.3 && ipad-status; fi";
    };
  };
}
