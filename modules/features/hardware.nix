{
  flake.modules.nixos.hardware = { config, lib, pkgs, ... }:

let
  # Patched OpenRGB: adds Lenovo Legion 5 Gen 11 (15IAX11, 048d:c615, 1-zone Spectrum)
  # to LenovoUSBController_Gen7_8.
  openrgbPatched = pkgs.openrgb.overrideAttrs (old: {
    patches = (old.patches or []) ++ [ ../../config/openrgb/legion-15iax11-c615.patch ];
  });

  # Sync Lenovo Legion keyboard RGB with Matugen primary color + screen brightness (AC only),
  # or turn off on battery.
  oxwm-rgb-sync = pkgs.writeShellApplication {
    name = "oxwm-rgb-sync";
    runtimeInputs = [ openrgbPatched pkgs.jq pkgs.gnugrep pkgs.gawk pkgs.xrandr pkgs.coreutils pkgs.systemd ];
    text = ''
      cmd="''${1:-sync}"
      arg2="''${2:-}"
      color_json="/home/smalldog/.cache/matugen/qylock-colors.json"

      run_openrgb() {
        if systemctl is-active --quiet openrgb.service 2>/dev/null; then
          openrgb "$@" >/dev/null 2>&1
        else
          openrgb --noautoconnect "$@" >/dev/null 2>&1
        fi
      }

      get_screen_brightness() {
        local out curr pct cur_val max_val

        # Hardware path: intel_backlight sysfs when DPCD is enabled or under Wayland
        if [ -e /sys/class/backlight/intel_backlight/max_brightness ] \
          && { grep -q 'i915.enable_dpcd_backlight=' /proc/cmdline 2>/dev/null || [ -n "''${WAYLAND_DISPLAY:-}" ]; }; then
          cur_val=$(cat /sys/class/backlight/intel_backlight/brightness 2>/dev/null || echo "")
          max_val=$(cat /sys/class/backlight/intel_backlight/max_brightness 2>/dev/null || echo "")
          if [ -n "$cur_val" ] && [ -n "$max_val" ] && [ "$max_val" -gt 0 ]; then
            pct="$(awk -v b="$cur_val" -v m="$max_val" 'BEGIN {
              p = int(b * 100 / m + 0.5)
              if (p < 0) p = 0
              if (p > 100) p = 100
              if (p > 0 && p < 12) p = 12
              print p
            }')"
            echo "$pct"
            return
          fi
        fi

        out="$(DISPLAY="''${DISPLAY:-:0}" XAUTHORITY="''${XAUTHORITY:-/home/smalldog/.Xauthority}" \
          xrandr 2>/dev/null | awk '/eDP.*connected/ {print $1; exit}' || true)"
        out="''${out:-eDP-1}"
        curr="$(DISPLAY="''${DISPLAY:-:0}" XAUTHORITY="''${XAUTHORITY:-/home/smalldog/.Xauthority}" \
          xrandr --verbose --current 2>/dev/null | awk -v o="$out" '
            $0 ~ "^" o " " { found = 1 }
            found && /Brightness:/ { print $2; exit }
          ' || true)"
        if [ -z "$curr" ]; then
          echo "50"
          return
        fi
        pct="$(awk -v b="$curr" 'BEGIN {
          p = int(b * 100 + 0.5)
          if (p < 0) p = 0
          if (p > 100) p = 100
          if (p > 0 && p < 12) p = 12
          print p
        }')"
        echo "$pct"
      }

      # Boost saturation and apply LED gamma (1.8) so Material You dark-mode
      # pastels render with vivid, true hue on linear physical RGB LEDs.
      vivid_led_hex() {
        awk -v hex="$1" 'BEGIN {
          r = strtonum("0x" substr(hex, 1, 2)) / 255.0
          g = strtonum("0x" substr(hex, 3, 2)) / 255.0
          b = strtonum("0x" substr(hex, 5, 2)) / 255.0

          maxc = r; if (g > maxc) maxc = g; if (b > maxc) maxc = b
          minc = r; if (g < minc) minc = g; if (b < minc) minc = b
          delta = maxc - minc
          s = (maxc == 0) ? 0 : (delta / maxc)

          if (s <= 0.02) {
            print "FFFFFF"
            exit
          }

          if (maxc == r) {
            h = (g - b) / delta
            if (h < 0) h += 6.0
          } else if (maxc == g) {
            h = 2.0 + (b - r) / delta
          } else {
            h = 4.0 + (r - g) / delta
          }

          s = s * 1.8
          if (s < 0.80) s = 0.80
          if (s > 1.0) s = 1.0
          v = 1.0

          hi = int(h) % 6
          f = h - int(h)
          p = v * (1.0 - s)
          q = v * (1.0 - f * s)
          t = v * (1.0 - (1.0 - f) * s)

          if (hi == 0)      { r1 = v; g1 = t; b1 = p }
          else if (hi == 1) { r1 = q; g1 = v; b1 = p }
          else if (hi == 2) { r1 = p; g1 = v; b1 = t }
          else if (hi == 3) { r1 = p; g1 = q; b1 = v }
          else if (hi == 4) { r1 = t; g1 = p; b1 = v }
          else              { r1 = v; g1 = p; b1 = q }

          r2 = int((r1 ^ 1.8) * 255.0 + 0.5)
          g2 = int((g1 ^ 1.8) * 255.0 + 0.5)
          b2 = int((b1 ^ 1.8) * 255.0 + 0.5)
          printf "%02X%02X%02X\n", r2, g2, b2
        }'
      }

      if [ "$cmd" = "off" ]; then
        run_openrgb -d 0 -b 0 || true
        exit 0
      fi

      # Respect battery power-saving: never turn RGB on while unplugged
      if grep -q '^0$' /sys/class/power_supply/{AC*,ADP*}/online 2>/dev/null; then
        exit 0
      fi

      if [ "$cmd" = "brightness" ]; then
        pct="''${arg2:-$(get_screen_brightness)}"
        pct="$(awk -v p="$pct" 'BEGIN {
          v = int(p + 0.5)
          if (v < 0) v = 0
          if (v > 100) v = 100
          if (v > 0 && v < 12) v = 12
          print v
        }')"
        run_openrgb -d 0 -b "$pct" || true
        exit 0
      fi

      hex="7aa2f7"
      if [ -f "$color_json" ]; then
        parsed="$(jq -r '.primary // empty' "$color_json" 2>/dev/null | tr -d '#' || true)"
        if [[ "$parsed" =~ ^[0-9A-Fa-f]{6}$ ]]; then
          hex="$parsed"
        fi
      fi
      led_hex="$(vivid_led_hex "$hex")"
      bright_pct="$(get_screen_brightness)"

      # If openrgb.service was just started (e.g. ac-mode), wait briefly for SDK server readiness
      if systemctl is-active --quiet openrgb.service 2>/dev/null; then
        for _ in 1 2 3 4 5 6; do
          if openrgb --list-devices 2>/dev/null | grep -q '0: Lenovo Legion'; then
            break
          fi
          sleep 0.5
        done
      fi

      run_openrgb -d 0 -m Static -c "$led_hex" -b "$bright_pct" || true
    '';
  };
in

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
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = false;
  };

  # Touchpad support
  services.libinput = {
    enable = true;
    touchpad.middleEmulation = true;
  };

  # Enable CUPS printing service (on-demand only; toggled via cups-start / cups-stop)
  services.printing.enable = true;
  systemd.services.cups.wantedBy = lib.mkForce [ ];
  systemd.sockets.cups.wantedBy = lib.mkForce [ ];
  systemd.paths.cups.wantedBy = lib.mkForce [ ];

  # Enable OpenRGB service for hardware control
  services.hardware.openrgb = {
    enable = true;
    package = openrgbPatched;
  };

  # Enable I2C & Lenovo Legion kernel modules
  hardware.i2c.enable = true;
  boot.kernelModules = [ "i2c-dev" "i2c-i801" "coretemp" "legion-laptop" ];
  boot.extraModulePackages = [ config.boot.kernelPackages.lenovo-legion-module ];

  services.udev.extraRules = ''
    # ITE Tech Lenovo Legion RGB Controller
    SUBSYSTEM=="usb", ATTR{idVendor}=="048d", MODE="0666"
    SUBSYSTEM=="hidraw", ATTRS{idVendor}=="048d", MODE="0666"
  '';

  # Grant CAP_PERFMON to btop so Intel iGPU PMU (i915 + power RAPL) works without sudo
  security.wrappers.btop = {
    owner = "root";
    group = "wheel";
    permissions = "u+rx,g+x";
    capabilities = "cap_perfmon+ep";
    source = "${pkgs.btop-cuda}/bin/btop";
  };

  environment.systemPackages = with pkgs; [
    # legion tools
    lenovo-legion
    openrgbPatched
    oxwm-rgb-sync
    lm_sensors
    # resource monitor with NVIDIA NVML RUNPATH (wrapped with cap_perfmon above)
    btop-cuda
  ];

  # Passwordless sudo for on-demand hardware control (CUPS / Bluetooth / Legion)
  security.sudo.extraRules = [
    {
      users = [ "smalldog" ];
      commands = [
        { command = "/run/current-system/sw/bin/legion_cli"; options = [ "NOPASSWD" ]; }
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
