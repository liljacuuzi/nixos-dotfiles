{ inputs, ... }:
{
  flake.modules.nixos.desktop = { config, lib, pkgs, ... }:

let
  # Crisp chime for terminal (st / AGY CLI) notifications (mpv allows >100% gain over background audio)
  dunst-terminal-chime = pkgs.writeShellApplication {
    name = "dunst-terminal-chime";
    runtimeInputs = with pkgs; [ mpv ];
    text = ''
      sound="${pkgs.sound-theme-freedesktop}/share/sounds/freedesktop/stereo/complete.oga"
      [ -r "$sound" ] || exit 0
      mpv --no-config --no-video --really-quiet --volume=160 "$sound" >/dev/null 2>&1 &
    '';
  };

  # Patched Dunst:
  #  1. Converts Markdown (**bold**, *italic*, `code`, ~~strike~~, headings, bullets, links)
  #     into Pango markup with pango_parse_markup() fallback validation.
  #  2. Invokes oxwm-focus-firefox when a Firefox notification action is triggered so oxwm
  #     switches to Firefox's tag while Firefox switches to the originating tab.
  dunstPatched = pkgs.dunst.overrideAttrs (old: {
    patches = (old.patches or []) ++ [ ../../config/dunst/dunst-firefox-markdown.patch ];
  });
in

{
  imports = [
    inputs.xlibre-overlay.nixosModules.overlay-xlibre-xserver
    inputs.xlibre-overlay.nixosModules.overlay-all-xlibre-drivers
  ];

  # Enable the X11 windowing system.
  services.xserver = {
    enable = true;
    autoRepeatDelay = 200;
    autoRepeatInterval = 35;
    windowManager.oxwm.enable = true;

    dpi = config.my.display.dpi; # 150% scaling (96 is default 100%)
    # This avoids the xrandr issue with oxwm, keep this until oxwm fixes it
    displayManager.sessionCommands = ''
      # Allow local root and the primary user to interact with X11 (required for systemd battery/AC hooks and rustdesk --server)
      ${pkgs.xhost}/bin/xhost +SI:localuser:root || true
      ${pkgs.xhost}/bin/xhost +SI:localuser:${config.my.user.name} || true

      sleep 2
      ${pkgs.xrandr}/bin/xrandr --auto

      # Pick 60 Hz on battery, 165 Hz on AC (matches AC, ACAD, and Legion ADP1)
      if ${pkgs.gnugrep}/bin/grep -q '^0$' /sys/class/power_supply/{AC*,ADP*}/online 2>/dev/null; then
        RATE=60
      else
        RATE=165
      fi

      # Sync mode names (NVIDIA sync / docked profile)
      if ${pkgs.xrandr}/bin/xrandr | ${pkgs.gnugrep}/bin/grep -q "HDMI-0 connected"; then
        ${pkgs.xrandr}/bin/xrandr \
          --output eDP-1-1 --mode 2560x1600 --rate "$RATE" --pos 0x0 --primary \
          --output HDMI-0  --mode 1920x1080 --pos 2560x0 --right-of eDP-1-1

      # Offload / on-the-go mode names (PRIME offload with external screen)
      elif ${pkgs.xrandr}/bin/xrandr | ${pkgs.gnugrep}/bin/grep -q "HDMI-1-0 connected"; then
        ${pkgs.xrandr}/bin/xrandr \
          --output eDP-1 --mode 2560x1600 --rate "$RATE" --pos 0x0 --primary \
          --output HDMI-1-0 --mode 1920x1080 --pos 2560x0 --right-of eDP-1

      else
        # Fallback – internal laptop panel only
        ${pkgs.xrandr}/bin/xrandr --output eDP-1 --mode 2560x1600 --rate "$RATE" 2>/dev/null \
          || ${pkgs.xrandr}/bin/xrandr --auto
      fi
    '';
  };

  # Picom: GLX backend with scoped dual-kawase frosted glass for st, Rofi, and Dunst.
  # Uses a native picom v13 libconfig file because NixOS's services.picom.settings
  # serializes lists as [...] arrays instead of (...) lists required by v13 rules.
  services.picom = {
    enable = true;
    backend = "glx";
  };

  systemd.user.services.picom.unitConfig.ConditionEnvironment = "!WAYLAND_DISPLAY";

  systemd.user.services.picom.serviceConfig =
    let
      picomConfig = pkgs.writeText "picom.conf" ''
        backend = "glx";
        vsync = true;
        use-damage = true;
        unredir-if-possible = true;

        blur-method = "dual_kawase";
        blur-strength = 9;

        rules = (
          {
            match = "window_type = 'normal' || window_type = 'dialog' || window_type = 'utility' || window_type = 'menu' || window_type = 'popup_menu' || window_type = 'dropdown_menu' || window_type = 'combo' || window_type = 'toolbar' || window_type = 'tooltip' || window_type = 'notification' || window_type = 'dock' || window_type = 'desktop' || window_type = 'dnd' || window_type = 'splash' || window_type = 'unknown'";
            blur-background = false;
            corner-radius = 0;
            shadow = false;
            fade = false;
          },
          {
            match = "class_g = 'St' || class_g = 'st-256color'";
            blur-background = true;
            corner-radius = 0;
          },
          {
            match = "class_g = 'Rofi'";
            blur-background = true;
            corner-radius = 28;
          },
          {
            match = "class_g = 'Dunst' || name = 'Dunst'";
            blur-background = true;
            corner-radius = 20;
            fade = false;
            shadow = false;
          },
          {
            match = "class_g = 'quickshell' || class_g = 'Quickshell'";
            fade = false;
            blur-background = false;
          }
        );
      '';
    in
    {
      ExecStart = lib.mkForce "${pkgs.picom}/bin/picom --config ${picomConfig}";
      # Keep picom on the Intel iGPU (Mesa GLX) in PRIME offload mode so the
      # NVIDIA RTX 5060 stays in D3cold on battery. Automatically omitted in docked sync mode.
      Environment = lib.mkIf config.hardware.nvidia.prime.offload.enable [
        "__GLX_VENDOR_LIBRARY_NAME=mesa"
        "__NV_PRIME_RENDER_OFFLOAD=0"
      ];
    };

  # Virtual filesystem support (trash, USB mounting, network shares)
  services.gvfs.enable = true;
  services.udisks2.enable = true;

  xdg.portal = {
    enable = true;
    extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
    config.common.default = "*";
  };

  # Enable dconf service for declarative GSettings/Dconf and portal integration
  programs.dconf.enable = true;

  programs.yazi = {
    plugins = {
      clipboard = pkgs.yaziPlugins.clipboard;
    };
  };

  fonts = {
    packages = with pkgs; [
      inter
      liberation_ttf
      nerd-fonts.jetbrains-mono
      nerd-fonts.symbols-only
      noto-fonts-color-emoji
      noto-fonts-cjk-sans
    ];
    fontconfig.defaultFonts = {
      sansSerif = [ "Inter" "Noto Sans CJK SC" "Noto Color Emoji" ];
      monospace = [ "JetBrainsMono Nerd Font" "Noto Color Emoji" ];
      emoji = [ "Noto Color Emoji" ];
    };
  };

  environment.systemPackages = with pkgs; [
    featherpad
    vscodium
    brightnessctl
    picom
    oxwm
    feh
    (mpv.override { scripts = [ mpvScripts.mpris ]; })
    # terminal file manager
    yazi
    ripdrag
    # copy/pasting text and screenshots
    xclip
    wl-clipboard
    slop
    maim
    # required for notifications
    dunstPatched
    dunst-terminal-chime
    libnotify
    # required for pcmanfm-qt
    lxmenu-data
    shared-mime-info
    # required for ligatures in st
    harfbuzz
    # manage app images (ankiengine)
    gearlever
    # Terminal emulator for umbriel + noctalia
    foot
    keepassxc
  ];
};

  flake.modules.homeManager.desktop = { config, lib, pkgs, ... }:
let
  # Volume notification package
  volume-notify = pkgs.writeShellApplication {
    name = "volume-notify";
    runtimeInputs = with pkgs; [
      wireplumber
      gawk
      gnugrep
      libnotify
      coreutils
    ];
    text = ''
      # Throttle: ignore calls closer than ~90 ms
      state="/tmp/volume-notify.throttle"
      now=$(date +%s%3N)
      if [ -f "$state" ]; then
        last=$(cat "$state")
        if [ $((now - last)) -lt 90 ]; then
          exit 0
        fi
      fi
      echo "$now" > "$state"
      case "''${1:-}" in
        up)
          wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+
          ;;
        down)
          wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-
          ;;
        mute)
          wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle
          ;;
        *)
          echo "Usage: volume-notify {up|down|mute}"
          exit 1
          ;;
      esac
      out=$(wpctl get-volume @DEFAULT_AUDIO_SINK@)
      vol=$(awk '{print int($2 * 100 + 0.5)}' <<< "$out")
      category="volume"
      if [[ "$out" == *"[MUTED]"* ]]; then
        category="volume-muted"
      fi

      dunstify -a "volume" -c "$category" -r 9991 -t 1500 -u low \
        -h string:x-dunst-stack-tag:volume \
        -h int:value:"$vol" \
        "Volume" "$vol%"
    '';
  };

  # Brightness notification package (xrandr version – hardened)
  brightness-notify = pkgs.writeShellApplication {
    name = "brightness-notify";
    runtimeInputs = with pkgs; [
      xrandr
      brightnessctl
      gawk
      gnugrep
      coreutils
      libnotify
    ];
    text = ''
      # Throttle: ignore calls closer than ~90 ms
      state="/tmp/brightness-notify.throttle"
      now=$(date +%s%3N)
      if [ -f "$state" ]; then
        last=$(cat "$state")
        if [ $((now - last)) -lt 90 ]; then
          exit 0
        fi
      fi
      echo "$now" > "$state"

      case "''${1:-}" in
        up|down) ;;
        *)
          echo "Usage: brightness-notify {up|down}" >&2
          exit 1
          ;;
      esac

      # Hardware path: i915 eDP DPCD AUX backlight via the intel_backlight sysfs device
      hw_ok=0
      if grep -q 'i915.enable_dpcd_backlight=' /proc/cmdline 2>/dev/null \
        && [ -e /sys/class/backlight/intel_backlight/max_brightness ]; then
        hw_ok=1
      fi

      bright=""
      if [ "$hw_ok" = "1" ]; then
        if [ "''${1:-}" = "up" ]; then
          brightnessctl -d intel_backlight set 5%+ >/dev/null 2>&1 && hw_applied=1 || hw_applied=0
        else
          brightnessctl -d intel_backlight set 5%- >/dev/null 2>&1 && hw_applied=1 || hw_applied=0
        fi
        if [ "$hw_applied" = "1" ]; then
          cur_val=$(cat /sys/class/backlight/intel_backlight/brightness 2>/dev/null || echo "")
          max_val=$(cat /sys/class/backlight/intel_backlight/max_brightness 2>/dev/null || echo "")
          if [ -n "$cur_val" ] && [ -n "$max_val" ] && [ "$max_val" -gt 0 ]; then
            bright=$(awk -v b="$cur_val" -v m="$max_val" 'BEGIN { print int(b * 100 / m + 0.5) }')
          fi
        fi
      fi

      # xrandr fallback: DPCD not active in /proc/cmdline (pre-reboot) or brightnessctl failed
      if [ -z "$bright" ]; then
        # Find the connected eDP* output (handles eDP-1, eDP-1-1, eDP1, …)
        output=$(xrandr 2>/dev/null | awk '/eDP.*connected/ {print $1; exit}' || true)
        if [ -z "$output" ]; then
          # last-ditch fallback
          output="eDP-1"
        fi

        # Read current software brightness (0.0–1.0). Never fail the script.
        curr=$(xrandr --verbose --current 2>/dev/null | awk -v out="$output" '
          $0 ~ "^" out " " { found = 1 }
          found && /Brightness:/ { print $2; exit }
        ' || true)
        curr="''${curr:-1.0}"

        if [ "''${1:-}" = "up" ]; then
          new=$(awk -v c="$curr" 'BEGIN {
            v = c + 0.05
            if (v > 1.0) v = 1.0
            printf "%.2f", v
          }')
        else
          new=$(awk -v c="$curr" 'BEGIN {
            v = c - 0.05
            if (v < 0.0) v = 0.0
            printf "%.2f", v
          }')
        fi

        # Apply (ignore errors so notification still fires)
        xrandr --output "$output" --brightness "$new" 2>/dev/null || true

        # Integer percent for the notification (same logic as before)
        bright=$(awk -v b="$new" 'BEGIN { print int(b * 100 + 0.5) }')
      fi

      # Sync keyboard RGB brightness to screen brightness (non-blocking, AC only)
      if [ -x /run/current-system/sw/bin/oxwm-rgb-sync ]; then
        /run/current-system/sw/bin/oxwm-rgb-sync brightness "$bright" >/dev/null 2>&1 &
      fi

      # Exactly the same dunstify call you already had
      dunstify -a "brightness" -r 9991 -t 1500 -u low \
        -h string:x-dunst-stack-tag:brightness \
        -h int:value:"$bright" \
        "Brightness" "''${bright}%" &
    '';
  };

  # Opacity notification package
  opacity-notify = pkgs.writeShellApplication {
    name = "opacity-notify";
    runtimeInputs = with pkgs; [
      picom
      libnotify
      xprop
      gawk
      coreutils
    ];
    text = ''
      # Throttle: ignore calls closer than ~90 ms
      state="/tmp/opacity-notify.throttle"
      now=$(date +%s%3N)
      if [ -f "$state" ]; then
        last=$(cat "$state")
        if [ $((now - last)) -lt 90 ]; then
          exit 0
        fi
      fi
      echo "$now" > "$state"
      # Identify the active window ID.
      win_id=$(xprop -root _NET_ACTIVE_WINDOW 2>/dev/null | awk '{print $NF}')
      if [ -z "$win_id" ] || [ "$win_id" = "0x0" ]; then
        state_file="/tmp/opacity_default"
      else
        state_file="/tmp/opacity_''${win_id}"
      fi
      # Read saved opacity state or default to 100%
      if [ -f "$state_file" ]; then
        curr=$(cat "$state_file")
      else
        curr=100
      fi
      # Ensure valid integer format
      curr="''${curr//[!0-9]/}"
      if [ -z "$curr" ]; then
        curr=100
      fi
      case "''${1:-}" in
        up)
          new_opacity=$((curr + 5))
          if [ "$new_opacity" -gt 100 ]; then
            new_opacity=100
          fi
          ;;
        down)
          new_opacity=$((curr - 5))
          if [ "$new_opacity" -lt 10 ]; then
            new_opacity=10
          fi
          ;;
        *)
          echo "Usage: opacity-notify {up|down}"
          exit 1
          ;;
      esac
      # Save state for the current active window
      echo "$new_opacity" > "$state_file"
      # Apply explicit opacity percentage
      picom-trans -c "$new_opacity"
      # Send notification to Dunst
      dunstify -a "opacity" -r 9991 -t 1500 -u low \
        -h string:x-dunst-stack-tag:opacity \
        -h int:value:"$new_opacity" \
        "Opacity" "''${new_opacity}%" &
    '';
  };

  # Media control CLI (hardware keys, Super+Alt shortcuts, on-demand status)
  media-notify = pkgs.writeShellApplication {
    name = "media-notify";
    runtimeInputs = with pkgs; [ playerctl ]
      # wnpcli lives in browsers.nix; only pull in its package when enabled so
      # desktop evaluates cleanly without the browsers module.
      ++ lib.optionals (config.programs.wnpcli.enable or false) [ config.programs.wnpcli.package ]
      ++ [
        dunst
        libnotify
        curl
        coreutils
      ];
    text = ''
      # Throttle: ignore calls closer than ~90 ms
      state="/tmp/media-notify.throttle"
      now=$(date +%s%3N)
      if [ -f "$state" ]; then
        last=$(cat "$state" 2>/dev/null || echo 0)
        if [ $((now - last)) -lt 90 ]; then
          exit 0
        fi
      fi
      echo "$now" > "$state"

      resolve_art() {
        local url="$1"
        local cache_dir="''${XDG_CACHE_HOME:-$HOME/.cache}/music-notify"
        mkdir -p "$cache_dir"
        if [[ "$url" == file://* ]]; then
          local path="''${url#file://}"
          path="''${path//%20/ }"
          if [ -f "$path" ]; then
            printf '%s\n' "$path"
            return
          fi
        elif [[ "$url" == http://* || "$url" == https://* ]]; then
          local cached_url=""
          [ -f "$cache_dir/art_url.txt" ] && cached_url=$(cat "$cache_dir/art_url.txt" 2>/dev/null || true)
          if [ "$cached_url" = "$url" ] && [ -s "$cache_dir/cover.img" ]; then
            printf '%s\n' "$cache_dir/cover.img"
            return
          fi
          if curl -fsSL --max-time 3 -o "$cache_dir/cover.tmp" "$url" 2>/dev/null && [ -s "$cache_dir/cover.tmp" ]; then
            mv -f "$cache_dir/cover.tmp" "$cache_dir/cover.img"
            printf '%s' "$url" > "$cache_dir/art_url.txt"
            printf '%s\n' "$cache_dir/cover.img"
            return
          fi
          rm -f "$cache_dir/cover.tmp"
        fi
        printf '%s\n' "audio-x-generic"
      }

      find_wnp_ytm_player() {
        local idx plat name
        for idx in 0 1 2 3 4 5 6 7; do
          plat=$(wnpcli -p "$idx" metadata platform 2>/dev/null || true)
          if [ "$plat" = "web" ]; then
            name=$(wnpcli -p "$idx" metadata name 2>/dev/null || true)
            if [ "$name" = "YouTube Music" ]; then
              printf '%s\n' "$idx"
              return 0
            fi
          fi
        done
        return 1
      }

      is_blocked_firefox() {
        local p u
        p=$(playerctl metadata --format '{{playerName}}' 2>/dev/null || true)
        u=$(playerctl metadata --format '{{xesam:url}}' 2>/dev/null || true)
        [[ "$p" == firefox* && "$u" != https://music.youtube.com/* ]]
      }

      wnp_ytm_id=$(find_wnp_ytm_player || true)

      case "''${1:-}" in
        play-pause)
          if [ -n "$wnp_ytm_id" ]; then
            wnpcli -p "$wnp_ytm_id" play-pause 2>/dev/null || true
          elif ! is_blocked_firefox; then
            playerctl play-pause 2>/dev/null || true
          fi
          ;;
        next)
          if [ -n "$wnp_ytm_id" ]; then
            wnpcli -p "$wnp_ytm_id" skip-next 2>/dev/null || true
          elif ! is_blocked_firefox; then
            playerctl next 2>/dev/null || true
          fi
          ;;
        prev|previous)
          if [ -n "$wnp_ytm_id" ]; then
            wnpcli -p "$wnp_ytm_id" skip-previous 2>/dev/null || true
          elif ! is_blocked_firefox; then
            playerctl previous 2>/dev/null || true
          fi
          ;;
        stop)
          if [ -n "$wnp_ytm_id" ]; then
            wnpcli -p "$wnp_ytm_id" set-state STOPPED 2>/dev/null || true
          elif ! is_blocked_firefox; then
            playerctl stop 2>/dev/null || true
          fi
          ;;
        loop)
          if [ -n "$wnp_ytm_id" ]; then
            wnpcli -p "$wnp_ytm_id" toggle-repeat 2>/dev/null || true
            sleep 0.35
            new_rep=$(wnpcli -p "$wnp_ytm_id" metadata repeat 2>/dev/null || echo "")
            case "''${new_rep,,}" in
              all)  label="Loop: All" ;;
              one)  label="Loop: Single Track" ;;
              none) label="Loop: Off" ;;
              *)    label="Loop: Toggled" ;;
            esac
            dunstify -a "media" -r 9992 -t 2000 -u low \
              -h string:x-dunst-stack-tag:media \
              -i "audio-x-generic" \
              "󰑖 Media" "$label"
            exit 0
          fi
          if ! is_blocked_firefox; then
            cur=$(playerctl loop 2>/dev/null || true)
            if [ -n "$cur" ]; then
              case "$cur" in
                None)     next_loop="Playlist"; label="Loop: Playlist" ;;
                Playlist) next_loop="Track";    label="Loop: Single Track" ;;
                *)        next_loop="None";     label="Loop: Off" ;;
              esac
              playerctl loop "$next_loop" 2>/dev/null || true
              dunstify -a "media" -r 9992 -t 2000 -u low \
                -h string:x-dunst-stack-tag:media \
                -i "audio-x-generic" \
                "󰑖 Media" "$label"
              exit 0
            fi
          fi
          dunstify -a "media" -r 9992 -t 2500 -u low \
            -h string:x-dunst-stack-tag:media \
            -i "audio-x-generic" \
            "󰑖 Loop" "YouTube Music not active"
          ;;
        shuffle)
          if [ -n "$wnp_ytm_id" ]; then
            cur_wnp=$(wnpcli -p "$wnp_ytm_id" metadata shuffle 2>/dev/null || true)
            if [ "$cur_wnp" = "1" ] || [ "''${cur_wnp,,}" = "true" ]; then
              wnpcli -p "$wnp_ytm_id" set-shuffle 0 2>/dev/null || true
              label="Shuffle: Off"
            else
              wnpcli -p "$wnp_ytm_id" set-shuffle 1 2>/dev/null || true
              label="Shuffle: On"
            fi
            dunstify -a "media" -r 9992 -t 2000 -u low \
              -h string:x-dunst-stack-tag:media \
              -i "audio-x-generic" \
              "󰒟 Media" "$label"
            exit 0
          fi
          if ! is_blocked_firefox; then
            cur=$(playerctl shuffle 2>/dev/null || true)
            if [ -n "$cur" ]; then
              playerctl shuffle Toggle 2>/dev/null || true
              new_shuf=$(playerctl shuffle 2>/dev/null || echo "Toggled")
              dunstify -a "media" -r 9992 -t 2000 -u low \
                -h string:x-dunst-stack-tag:media \
                -i "audio-x-generic" \
                "󰒟 Media" "Shuffle: ''${new_shuf}"
              exit 0
            fi
          fi
          dunstify -a "media" -r 9992 -t 2500 -u low \
            -h string:x-dunst-stack-tag:media \
            -i "audio-x-generic" \
            "󰒟 Shuffle" "YouTube Music not active"
          ;;
        status)
          if [ -n "$wnp_ytm_id" ]; then
            raw_state=$(wnpcli -p "$wnp_ytm_id" metadata state 2>/dev/null || true)
            case "''${raw_state,,}" in
              playing) status="Playing" ;;
              paused)  status="Paused" ;;
              *)       status="Stopped" ;;
            esac
            title=$(wnpcli -p "$wnp_ytm_id" metadata title 2>/dev/null || true)
            artist=$(wnpcli -p "$wnp_ytm_id" metadata artist 2>/dev/null || true)
            art_url=$(wnpcli -p "$wnp_ytm_id" metadata cover 2>/dev/null || true)
          elif ! is_blocked_firefox; then
            status=$(playerctl status 2>/dev/null || true)
            title=$(playerctl metadata title 2>/dev/null || true)
            artist=$(playerctl metadata artist 2>/dev/null || true)
            art_url=$(playerctl metadata mpris:artUrl 2>/dev/null || true)
          else
            status=""
          fi
          if [ -z "$status" ]; then
            dunstify -a "media" -r 9992 -t 2000 -u low \
              -h string:x-dunst-stack-tag:media \
              -i "audio-x-generic" \
              "Media" "No active player"
            exit 0
          fi
          icon=$(resolve_art "$art_url")
          [ -n "$title" ] || title="Unknown Track"
          case "$status" in
            Playing) prefix="󰐊 " ;;
            Paused)  prefix="󰏤 " ;;
            *)       prefix="󰓛 " ;;
          esac
          body="''${artist:-$status}"
          dunstify -a "media" -r 9992 -t 4000 -u normal \
            -h string:x-dunst-stack-tag:media \
            -i "$icon" \
            "''${prefix}''${title}" "$body"
          ;;
        *)
          echo "Usage: media-notify {play-pause|next|prev|stop|loop|shuffle|status}" >&2
          exit 1
          ;;
      esac
    '';
  };

  # Event-driven MPRIS watcher: sends M3 Dunst cards on track change & play/pause (0% idle CPU)
  music-notify-daemon = pkgs.writeShellApplication {
    name = "music-notify-daemon";
    runtimeInputs = with pkgs; [ playerctl ]
      # wnpcli lives in browsers.nix; only pull in its package when enabled so
      # desktop evaluates cleanly without the browsers module.
      ++ lib.optionals (config.programs.wnpcli.enable or false) [ config.programs.wnpcli.package ]
      ++ [
        dunst
        libnotify
        curl
        coreutils
      ];
    text = ''
      cache_dir="''${XDG_CACHE_HOME:-$HOME/.cache}/music-notify"
      mkdir -p "$cache_dir"

      resolve_art() {
        local url="$1"
        if [[ "$url" == file://* ]]; then
          local path="''${url#file://}"
          path="''${path//%20/ }"
          if [ -f "$path" ]; then
            printf '%s\n' "$path"
            return
          fi
        elif [[ "$url" == http://* || "$url" == https://* ]]; then
          local cached_url=""
          [ -f "$cache_dir/art_url.txt" ] && cached_url=$(cat "$cache_dir/art_url.txt" 2>/dev/null || true)
          if [ "$cached_url" = "$url" ] && [ -s "$cache_dir/cover.img" ]; then
            printf '%s\n' "$cache_dir/cover.img"
            return
          fi
          if curl -fsSL --max-time 3 -o "$cache_dir/cover.tmp" "$url" 2>/dev/null && [ -s "$cache_dir/cover.tmp" ]; then
            mv -f "$cache_dir/cover.tmp" "$cache_dir/cover.img"
            printf '%s' "$url" > "$cache_dir/art_url.txt"
            printf '%s\n' "$cache_dir/cover.img"
            return
          fi
          rm -f "$cache_dir/cover.tmp"
        fi
        printf '%s\n' "audio-x-generic"
      }

      initialized=0
      last_track=""
      last_status=""
      last_art=""

      while true; do
        while IFS=$'\t' read -r player status title artist art_url url; do
          # Skip empty/uninitialized frames
          if [ -z "$title" ]; then
            continue
          fi

          # For Firefox, only notify on YouTube Music (ignore regular YouTube & other sites)
          if [[ "$player" == firefox* && "$url" != https://music.youtube.com/* ]]; then
            continue
          fi

          track_key="''${title}|''${artist}"

          # Seed state on the very first event at daemon startup without popping a notification
          if [ "$initialized" -eq 0 ]; then
            initialized=1
            last_track="$track_key"
            last_status="$status"
            last_art="$art_url"
            continue
          fi

          # Ignore duplicate events unless cover art arrived late for the current Playing track
          if [ "$track_key" = "$last_track" ] && [ "$status" = "$last_status" ]; then
            if [ "$status" = "Playing" ] && [ -n "$art_url" ] && [ "$art_url" != "$last_art" ]; then
              last_art="$art_url"
              icon=$(resolve_art "$art_url")
              dunstify -a "media" -r 9992 -t 4000 -u normal \
                -h string:x-dunst-stack-tag:media \
                -i "$icon" \
                "󰐊 ''${title}" "''${artist:-Playing}"
            fi
            continue
          fi

          last_track="$track_key"
          last_status="$status"
          last_art="$art_url"

          icon=$(resolve_art "$art_url")

          case "$status" in
            Playing)
              dunstify -a "media" -r 9992 -t 4000 -u normal \
                -h string:x-dunst-stack-tag:media \
                -i "$icon" \
                "󰐊 ''${title}" "''${artist:-Playing}"
              ;;
            Paused)
              if [ -n "$artist" ]; then
                body="''${title} — ''${artist}"
              else
                body="$title"
              fi
              dunstify -a "media" -r 9992 -t 2500 -u low \
                -h string:x-dunst-stack-tag:media \
                -i "$icon" \
                "󰏤 Paused" "$body"
              ;;
            Stopped)
              dunstify -a "media" -r 9992 -t 2000 -u low \
                -h string:x-dunst-stack-tag:media \
                -i "audio-x-generic" \
                "󰓛 Stopped" "$title"
              ;;
          esac
        done < <(playerctl --follow metadata --format $'{{playerName}}\t{{status}}\t{{title}}\t{{artist}}\t{{mpris:artUrl}}\t{{xesam:url}}' 2>/dev/null)

        sleep 2
      done
    '';
  };
in
{
  # Add binaries to user PATH
  home.packages = [
    volume-notify
    brightness-notify
    opacity-notify
    media-notify
    music-notify-daemon
  ] ++ (with pkgs; [
    rofi-power-menu
    rofi
    haskellPackages.greenclip
    imagemagick
    xdotool
    glib
    gsettings-desktop-schemas
  ]);

  # Event-driven MPRIS notification daemon (D-Bus --follow, 0% idle CPU)
  systemd.user.services.music-notify = {
    Unit = {
      Description = "MPRIS track-change and playback Dunst notification daemon";
      After = [ "graphical-session.target" "playerctld.service" ];
      PartOf = [ "graphical-session.target" ];
      ConditionEnvironment = "!WAYLAND_DISPLAY";
    };
    Service = {
      Type = "simple";
      ExecStart = "${music-notify-daemon}/bin/music-notify-daemon";
      Restart = "on-failure";
      RestartSec = "3s";
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # X11 clipboard history daemon for Rofi clipboard applet
  systemd.user.services.greenclip = {
    Unit = {
      Description = "Greenclip X11 clipboard manager daemon";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
      ConditionEnvironment = "!WAYLAND_DISPLAY";
    };
    Service = {
      Type = "simple";
      ExecStart = "${pkgs.haskellPackages.greenclip}/bin/greenclip daemon";
      Restart = "on-failure";
      RestartSec = "3s";
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  programs.zsh.shellAliases.yazi = "$HOME/nixos-dotfiles/scripts/yazi-matugen.sh";

  # symlink ~/.config entries owned by the desktop feature to the repo trees,
  # plus the dynamic Yazi theme
  xdg.configFile = {
    rofi.source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nixos-dotfiles/config/rofi";
    oxwm.source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nixos-dotfiles/config/oxwm";
    dunst.source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nixos-dotfiles/config/dunst";
    "greenclip.toml".source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nixos-dotfiles/config/greenclip.toml";
    "yazi/keymap.toml".source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nixos-dotfiles/config/yazi/keymap.toml";
    "yazi/yazi.toml".source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nixos-dotfiles/config/yazi/yazi.toml";
    "yazi/theme.toml".source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.cache/matugen/yazi-theme.toml";
    # foot: symlink ONLY foot.ini, so Noctalia's runtime theme at
    # ~/.config/foot/themes/noctalia (written by its builtin foot template)
    # stays a plain runtime file outside the git repo. The include= line in
    # foot.ini matches apply.sh's expectation exactly, keeping it a no-op.
    "foot/foot.ini".source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nixos-dotfiles/config/foot/foot.ini";
  };
};
}
