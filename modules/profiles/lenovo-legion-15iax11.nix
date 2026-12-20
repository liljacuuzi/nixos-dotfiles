# Lenovo Legion 15IAX11 (15ARP9/15IAH9-class, 048d:c615) profile: patched-EDID
# HDR firmware for the internal OLED panel, patched OpenRGB with the Legion
# Spectrum zone, legion-laptop kernel module + legion_cli tooling, and the
# battery-conservation zsh aliases.
{
  flake.modules.nixos.profile-lenovo-legion-15iax11 = { config, pkgs, ... }:
  let
    # Patched EDID for the internal Lenovo Legion OLED panel (EDO EF25QBA63.E).
    # The panel advertises BT.2020 / SMPTE ST 2084 (PQ) and its luminance range
    # (1100 cd/m² 10% peak, 507.5 cd/m² full, 0.00017 cd/m² min) solely inside
    # DisplayID 2.0 extension blocks, which neither i915 nor libdisplay-info 0.4.0
    # parses for HDR. Appending a CTA-861 Rev 3 extension block with Colorimetry
    # (BT2020RGB) + HDR Static Metadata Type 1 (SDR + PQ) enables 10-bit HDR10
    # in both i915 and wlroots/Umbriel while preserving all original timing blocks.
    edp1-hdr-edid = pkgs.runCommand "edp1-hdr-edid" {
      nativeBuildInputs = [ pkgs.python3 ];
    } ''
      mkdir -p "$out/lib/firmware/edid"
      python3 - "${../../config/edid/edp1-factory.bin}" "$out/lib/firmware/edid/edp1-hdr.bin" <<'PY'
      import sys

      with open(sys.argv[1], "rb") as f:
          edid = bytearray(f.read())

      assert len(edid) == 384, f"Expected 384-byte factory EDID, got {len(edid)}"
      assert edid[0:8] == b"\x00\xff\xff\xff\xff\xff\xff\x00", "Invalid EDID header"
      assert edid[128] == 0x70 and sum(edid[128:256]) % 256 == 0, "Invalid Block 1 (DisplayID)"
      assert edid[256] == 0x70 and sum(edid[256:384]) % 256 == 0, "Invalid Block 2 (DisplayID)"

      # Increment base block extension count (2 -> 3) and recompute base checksum
      edid[0x7e] = 3
      edid[0x7f] = (-sum(edid[0:127])) & 0xff

      # Build CTA-861 Rev 3 extension block:
      #   Colorimetry Data Block (ext tag 0x05): BT2020RGB (0x80)
      #   HDR Static Metadata Data Block (ext tag 0x06):
      #     EOTF = 0x05 (Traditional gamma SDR + SMPTE ST 2084 PQ)
      #     Static Metadata Type 1 = 0x01
      #     MaxLum = 0x8f (143 -> 1107.128 cd/m², matches DisplayID 1100 cd/m² 10% peak)
      #     MaxFALL = 0x6b (107 -> 507.500 cd/m², matches DisplayID 507.5 cd/m² full)
      #     MinLum = 0x01 (1 -> 0.00017 cd/m², matches DisplayID min luminance)
      data_blocks = bytes([
          0xe3, 0x05, 0x80, 0x00,
          0xe6, 0x06, 0x05, 0x01, 0x8f, 0x6b, 0x01,
      ])
      dtd_offset = 4 + len(data_blocks)
      cta = bytearray(128)
      cta[0] = 0x02  # CTA-861 extension tag
      cta[1] = 0x03  # Revision 3
      cta[2] = dtd_offset
      cta[3] = 0x00  # No native DTDs / basic audio flags
      cta[4:dtd_offset] = data_blocks
      cta[127] = (-sum(cta[0:127])) & 0xff

      patched = bytes(edid + cta)
      assert len(patched) == 512
      expected_tags = [0x00, 0x70, 0x70, 0x02]
      for idx, tag in enumerate(expected_tags):
          blk = patched[idx * 128 : (idx + 1) * 128]
          assert blk[0] == tag, f"Block {idx} tag mismatch: 0x{blk[0]:02x} != 0x{tag:02x}"
          assert sum(blk) % 256 == 0, f"Block {idx} checksum invalid"

      with open(sys.argv[2], "wb") as f:
          f.write(patched)
      PY
    '';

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
        color_json="/home/${config.my.user.name}/.cache/matugen/qylock-colors.json"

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

          out="$(DISPLAY="''${DISPLAY:-:0}" XAUTHORITY="''${XAUTHORITY:-/home/${config.my.user.name}/.Xauthority}" \
            xrandr 2>/dev/null | awk '/eDP.*connected/ {print $1; exit}' || true)"
          out="''${out:-eDP-1}"
          curr="$(DISPLAY="''${DISPLAY:-:0}" XAUTHORITY="''${XAUTHORITY:-/home/${config.my.user.name}/.Xauthority}" \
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
            else if (hi == 3) { r1 = v; g1 = p; b1 = q }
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

    # Patch LenovoLegionLinux GUI so all hardware writes (fan curves, power
    # limits, battery conservation, etc.) invoke passwordless `sudo -n legion_cli`
    # instead of `pkexec` (polkit), and default to `--use_legion_cli_to_write`
    # whenever launched as a non-root user (both desktop entry and terminal).
    lenovoLegionPatched = pkgs.lenovo-legion.overrideAttrs (old: {
      postPatch = (old.postPatch or "") + ''
        substituteInPlace ./legion_linux/legion.py \
          --replace-fail 'cmd_list = ["pkexec", "legion_cli", "set-feature", name]' \
                         'cmd_list = ["/run/wrappers/bin/sudo", "-n", "/run/current-system/sw/bin/legion_cli", "set-feature", name]'
        substituteInPlace ./legion_linux/legion_gui.py \
          --replace-fail 'use_legion_cli_to_write = "--use_legion_cli_to_write" in sys.argv' \
                         'use_legion_cli_to_write = ("--use_legion_cli_to_write" in sys.argv) or (os.geteuid() != 0)'
      '';
    });
  in
    {
      # Override eDP-1 EDID with CTA-861 HDR Static Metadata + BT2020RGB block
      hardware.firmware = [ edp1-hdr-edid ];
      boot.kernelParams = [ "drm.edid_firmware=eDP-1:edid/edp1-hdr.bin" ];

      # Enable OpenRGB service for hardware control (patched for Legion c615)
      services.hardware.openrgb = {
        enable = true;
        package = openrgbPatched;
      };

      # Lenovo Legion kernel module
      boot.kernelModules = [ "legion-laptop" ];
      boot.extraModulePackages = [ config.boot.kernelPackages.lenovo-legion-module ];

      services.udev.extraRules = ''
        # ITE Tech Lenovo Legion RGB Controller
        SUBSYSTEM=="usb", ATTR{idVendor}=="048d", MODE="0666"
        SUBSYSTEM=="hidraw", ATTRS{idVendor}=="048d", MODE="0666"

        # Battery conservation mode via legion_cli on Mains wall connect/disconnect
        ACTION=="change", SUBSYSTEM=="power_supply", ATTR{type}=="Mains", ATTR{online}=="0", \
          RUN+="${lenovoLegionPatched}/bin/legion_cli quiet"
        ACTION=="change", SUBSYSTEM=="power_supply", ATTR{type}=="Mains", ATTR{online}=="1", \
          RUN+="${lenovoLegionPatched}/bin/legion_cli balanced"
      '';

      environment.systemPackages = [
        # legion tools
        lenovoLegionPatched
        openrgbPatched
        oxwm-rgb-sync
      ];

      # Passwordless sudo for Legion hardware control
      security.sudo.extraRules = [
        {
          users = [ config.my.user.name ];
          commands = [
            { command = "/run/current-system/sw/bin/legion_cli"; options = [ "NOPASSWD" ]; }
          ];
        }
      ];

      # OpenRGB is only wanted on AC; battery-mode stops it when unplugged.
      my.power.batteryStopSystemServices = [ "openrgb.service" ];
    };

  flake.modules.homeManager.profile-lenovo-legion-15iax11 = { ... }:
    {
      programs.zsh.shellAliases = {
        # battery conservation
        batenable = "sudo legion_cli --donotexpecthwmon batteryconservation-enable";
        batdisable = "sudo legion_cli --donotexpecthwmon batteryconservation-disable";
        batstatus = "sudo legion_cli --donotexpecthwmon batteryconservation-status";
      };
    };
}
