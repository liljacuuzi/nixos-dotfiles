{
  flake.modules.nixos.power = { lib, pkgs, ... }:

let
  # Toggle the panel between 60 Hz (battery) and 165 Hz (AC) at runtime.
  oxwm-battery-rate = pkgs.writeShellScriptBin "oxwm-battery-rate" ''
    set -eu

    # Use the rate passed as an argument ($1), defaulting to 60 if not specified
    RATE="''${1:-60}"

    # Skip gracefully if no authorized X11 user session is active yet
    # (e.g., at boot or at the SDDM greeter before sessionCommands runs xhost).
    if ! ${pkgs.xrandr}/bin/xrandr --query >/dev/null 2>&1; then
      echo "X11 display ''${DISPLAY:-:0} not accessible (no active user session); skipping refresh rate switch."
      exit 0
    fi

    # Identify the active internal eDP panel (eDP-1 or eDP-1-1)
    PANEL=$(${pkgs.xrandr}/bin/xrandr | ${pkgs.gnugrep}/bin/grep ' connected' | ${pkgs.gnugrep}/bin/grep 'eDP' | ${pkgs.coreutils}/bin/cut -d' ' -f1)

    if [ -n "$PANEL" ]; then
      echo "Switching $PANEL to 2560x1600 @ ''${RATE}Hz"
      ${pkgs.xrandr}/bin/xrandr --output "$PANEL" --mode 2560x1600 --rate "$RATE"
    else
      echo "No eDP panel detected." >&2
      exit 1
    fi

    # Repaint wallpaper after rate switch adhering to active theme-switch wallpaper
    if [ -f "/home/smalldog/.fehbg" ]; then
      ${pkgs.su}/bin/su - smalldog -c "DISPLAY=:0 XAUTHORITY=/home/smalldog/.Xauthority /home/smalldog/.fehbg" 2>/dev/null || true
    fi
  '';

  # Toggle Umbriel eDP-1 HDR (auto/off) and refresh rate (165Hz/60Hz) on AC/battery.
  # Accepts: ac | battery | sync (default: sync, reads Mains power_supply online state).
  umbriel-display-power = pkgs.writeShellScriptBin "umbriel-display-power" ''
    set -eu

    MODE="''${1:-sync}"

    if [ "$MODE" = "sync" ]; then
      HAS_MAINS=0
      MODE="battery"
      for psy in /sys/class/power_supply/*; do
        if [ -f "$psy/type" ] && [ "$(cat "$psy/type" 2>/dev/null)" = "Mains" ]; then
          HAS_MAINS=1
          if [ -f "$psy/online" ] && [ "$(cat "$psy/online" 2>/dev/null)" = "1" ]; then
            MODE="ac"
            break
          fi
        fi
      done
      if [ "$HAS_MAINS" -eq 0 ]; then
        echo "No ACPI Mains power supply detected (desktop); skipping battery/AC display power switch."
        exit 0
      fi
    fi

    USER_UID="$(${pkgs.coreutils}/bin/id -u smalldog)"
    SOCK=""
    for candidate in "/run/user/$USER_UID"/umbriel-*.sock; do
      if [ -S "$candidate" ]; then
        SOCK="$candidate"
        break
      fi
    done

    if [ -z "$SOCK" ]; then
      echo "No active Umbriel IPC socket under /run/user/$USER_UID; skipping Wayland display power switch."
      exit 0
    fi

    UMBRIEL_BIN="/run/current-system/sw/bin/umbriel"
    if [ ! -x "$UMBRIEL_BIN" ]; then
      echo "umbriel binary not found at $UMBRIEL_BIN; skipping."
      exit 0
    fi

    run_umbriel_set() {
      local key="$1"
      local toml_val="$2"
      if [ "$(${pkgs.coreutils}/bin/id -u)" -eq 0 ]; then
        ${pkgs.su}/bin/su -s /bin/sh smalldog -c "UMBRIEL_SOCKET=\"\$1\" \"\$2\" config set \"\$3\" \"\$4\"" -- _ "$SOCK" "$UMBRIEL_BIN" "$key" "$toml_val"
      else
        UMBRIEL_SOCKET="$SOCK" "$UMBRIEL_BIN" config set "$key" "$toml_val"
      fi
    }

    case "$MODE" in
      battery)
        echo "Umbriel battery mode: eDP-1 HDR off, 2560x1600@60"
        run_umbriel_set output.eDP-1.hdr '"off"'
        run_umbriel_set output.eDP-1.mode '"2560x1600@60"'
        ;;
      ac)
        echo "Umbriel AC mode: eDP-1 2560x1600@165, HDR auto"
        run_umbriel_set output.eDP-1.mode '"2560x1600@165"'
        run_umbriel_set output.eDP-1.hdr '"auto"'
        ;;
      *)
        echo "Usage: umbriel-display-power <ac|battery|sync>" >&2
        exit 1
        ;;
    esac
  '';
in

{
  # Enable power-profiles-daemon
  services.power-profiles-daemon.enable = true;
  services.tlp.enable = lib.mkForce false;

  # Apply powertop's tunables (USB/PCI/SATA runtime PM) at boot.
  # CAVEAT: occasionally breaks touchpads, USB DACs and BT audio -- test it.
  powerManagement.powertop.enable = true;

  environment.systemPackages = [
    oxwm-battery-rate
    umbriel-display-power
  ];

  # Drop GPU/network-heavy services when unplugged.
  # Bring only the always-wanted ones back when AC returns (ollama, open-webui,
  # syncthing, tailscaled, rustdesk, t3code, agy-acp, and antigravity-cli-daemon stay on-demand:
  # start them by hand when needed, and battery-mode still stops them if left running).
  systemd.services.battery-mode = {
    description = "Drop GPU/network-heavy services on battery";
    serviceConfig = {
      Type = "oneshot";
    };
    script = ''
      ${pkgs.util-linux}/bin/rfkill block bluetooth || true

      # Turn off keyboard RGB before stopping OpenRGB to save battery
      /run/current-system/sw/bin/oxwm-rgb-sync off || true

      ${pkgs.systemd}/bin/systemctl --no-block stop \
        bluetooth.service \
        ollama.service \
        strata.service \
        open-webui.service \
        syncthing.service \
        openrgb.service \
        tailscaled.service \
        rustdesk.service || true

      ${pkgs.systemd}/bin/systemctl --machine=smalldog@.host --user --no-block stop \
        antigravity-cli-daemon.service \
        agy-acp.service \
        humanizer.service \
        t3code.service || true

      DISPLAY=:0 ${oxwm-battery-rate}/bin/oxwm-battery-rate 60
      ${umbriel-display-power}/bin/umbriel-display-power battery || true
    '';
  };

  systemd.services.ac-mode = {
    description = "Restore services on AC";
    serviceConfig = {
      Type = "oneshot";
    };
    script = ''
      ${pkgs.util-linux}/bin/rfkill unblock bluetooth || true

      ${pkgs.systemd}/bin/systemctl --no-block start \
        bluetooth.service \
        openrgb.service || true

      /run/current-system/sw/bin/oxwm-rgb-sync sync --restore || true

      DISPLAY=:0 ${oxwm-battery-rate}/bin/oxwm-battery-rate 165
      ${umbriel-display-power}/bin/umbriel-display-power ac || true
    '';
  };

  # Ensure Powertop's auto-tune doesn't force sleep on input or audio devices at boot
  systemd.services.powertop.postStart = ''
    for dev in /sys/bus/usb/devices/*; do
      if [ -f "$dev/power/control" ]; then
        # Class 03 = HID (keyboards/mice), Class 01 = Audio (Apple dongle/DACs)
        if ${pkgs.gnugrep}/bin/grep -rq -E '^(03|01)$' "$dev"/*/bInterfaceClass 2>/dev/null; then
          echo on > "$dev/power/control"
        fi
      fi
    done
  '';

  services.udev.extraRules = ''
    # --- USB Autosuspend Prevention ---
    # Disable autosuspend on plug-in for HID devices (Keyboards, Mice)
    ACTION=="add", SUBSYSTEM=="usb", ATTR{bInterfaceClass}=="03", TEST=="../power/control", ATTR{../power/control}="on"
    ACTION=="add", SUBSYSTEM=="usb", ATTR{bInterfaceClass}=="03", TEST=="power/control", ATTR{power/control}="on"

    # Disable autosuspend for USB Audio (Apple 3.5mm dongle / DACs)
    ACTION=="add", SUBSYSTEM=="usb", ATTR{bInterfaceClass}=="01", TEST=="../power/control", ATTR{../power/control}="on"
    ACTION=="add", SUBSYSTEM=="usb", ATTR{bInterfaceClass}=="01", TEST=="power/control", ATTR{power/control}="on"

    # --- Battery / AC Triggers ---
    # Battery mode: ONLY trigger on Mains wall disconnect (ignores USB-C dongles)
    ACTION=="change", SUBSYSTEM=="power_supply", ATTR{type}=="Mains", ATTR{online}=="0", \
      RUN+="${pkgs.systemd}/bin/systemctl --no-block start battery-mode.service", \
      RUN+="${pkgs.power-profiles-daemon}/bin/powerprofilesctl set power-saver", \
      RUN+="${pkgs.lenovo-legion}/bin/legion_cli quiet"

    # AC mode: ONLY trigger on Mains wall connect (ignores USB-C dongles)
    ACTION=="change", SUBSYSTEM=="power_supply", ATTR{type}=="Mains", ATTR{online}=="1", \
      RUN+="${pkgs.systemd}/bin/systemctl --no-block start ac-mode.service", \
      RUN+="${pkgs.power-profiles-daemon}/bin/powerprofilesctl set performance", \
      RUN+="${pkgs.lenovo-legion}/bin/legion_cli balanced"
  '';
};

  flake.modules.homeManager.power = { ... }:
    {
      programs.zsh.shellAliases = {
        displaypowersave = "PANEL=$(xrandr | awk '/eDP.*connected/ {print $1; exit}'); xrandr --output \"\${PANEL:-eDP-1}\" --mode 1920x1200 --rate 60 && (test -f ~/.fehbg && ~/.fehbg || feh --bg-scale ~/nixos-dotfiles/walls/1920x1200p/tokyo-text.png)";
        displaybalanced = "PANEL=$(xrandr | awk '/eDP.*connected/ {print $1; exit}'); xrandr --output \"\${PANEL:-eDP-1}\" --mode 2560x1600 --rate 60 && (test -f ~/.fehbg && ~/.fehbg || feh --bg-scale ~/nixos-dotfiles/walls/2560x1600p/tokyo-text.png)";
        displayperformance = "PANEL=$(xrandr | awk '/eDP.*connected/ {print $1; exit}'); xrandr --output \"\${PANEL:-eDP-1}\" --mode 2560x1600 --rate 165 && (test -f ~/.fehbg && ~/.fehbg || feh --bg-scale ~/nixos-dotfiles/walls/2560x1600p/tokyo-text.png)";
        gamma = "xrandr --output eDP-1 --brightness";

        # battery conservation
        batenable = "sudo legion_cli --donotexpecthwmon batteryconservation-enable";
        batdisable = "sudo legion_cli --donotexpecthwmon batteryconservation-disable";
        batstatus = "sudo legion_cli --donotexpecthwmon batteryconservation-status";
      };
    };
}
