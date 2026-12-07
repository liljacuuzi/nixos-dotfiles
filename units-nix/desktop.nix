{ config, lib, pkgs, ... }:

let
  # Focus Firefox across oxwm tags when a Firefox notification is clicked
  oxwm-focus-firefox = pkgs.writeShellApplication {
    name = "oxwm-focus-firefox";
    runtimeInputs = with pkgs; [ xdotool xprop gawk coreutils ];
    text = ''
      ff_win=$(xdotool search --class "firefox" 2>/dev/null | head -n 1 || true)
      if [ -z "$ff_win" ]; then
        ff_win=$(xdotool search --class "Navigator" 2>/dev/null | head -n 1 || true)
      fi
      [ -n "$ff_win" ] || exit 0

      # oxwm hides windows on inactive tags off-screen (X < 0); switch to tag 1 if hidden
      X=0
      eval "$(xdotool getwindowgeometry --shell "$ff_win" 2>/dev/null || true)"
      if [ "''${X:-0}" -lt 0 ]; then
        xdotool key --clearmodifiers super+1 2>/dev/null || true
        sleep 0.05
      fi

      # Focus Firefox if another window on the tag currently has focus
      active_hex=$(xprop -root _NET_ACTIVE_WINDOW 2>/dev/null | awk '{print $NF}' || true)
      active_dec=0
      if [[ "$active_hex" =~ ^0x[0-9a-fA-F]+$ ]]; then
        active_dec=$(( active_hex ))
      fi
      if [ "$active_dec" != "$ff_win" ]; then
        xdotool windowactivate "$ff_win" 2>/dev/null || true
        xdotool windowfocus "$ff_win" 2>/dev/null || true
      fi
    '';
  };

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
    patches = (old.patches or []) ++ [ ../config/dunst/dunst-firefox-markdown.patch ];
  });
in

{
  # Enable the X11 windowing system.
  services.xserver = {
    enable = true;
    autoRepeatDelay = 200;
    autoRepeatInterval = 35;
    windowManager.awesome.enable = true;
    windowManager.oxwm.enable = true;

    dpi = 144; # 150% scaling (96 is default 100%)
    # This avoids the xrandr issue with oxwm, keep this until oxwm fixes it
    displayManager.sessionCommands = ''
      # Export Qt platform theme so all X11 GUI apps follow qt5ct / qt6ct Material You palette
      export QT_QPA_PLATFORMTHEME=qt5ct

      # Allow local root and smalldog to interact with X11 (required for systemd battery/AC hooks and rustdesk --server)
      ${pkgs.xhost}/bin/xhost +SI:localuser:root || true
      ${pkgs.xhost}/bin/xhost +SI:localuser:smalldog || true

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

  environment.sessionVariables = {
    MOZ_X11_EGL = "1";                 # Critical for good X11 performance + VA-API
    MOZ_ENABLE_WAYLAND = "0";          # Force X11 path under OXWM
    LIBVA_DRIVER_NAME = "iHD";         # Explicit Mesa VA-API driver
    QT_QPA_PLATFORMTHEME = "qt5ct";    # Qt5 & Qt6 apps follow qt5ct/qt6ct Material You palette
  };

  # Shared cache for Matugen Google Chrome managed policy (BrowserThemeColor)
  # Exposing /var/cache/matugen-chrome directly as /etc/opt/chrome/policies/managed
  # lets Chrome's inotify watcher live-reload BrowserThemeColor on every themeswitch.
  systemd.tmpfiles.rules = [
    "d /var/cache/matugen-chrome 0755 smalldog users -"
  ];

  environment.etc."opt/chrome/policies/managed".source = "/var/cache/matugen-chrome";

  system.activationScripts.chrome-matugen-init.text = ''
    mkdir -p /var/cache/matugen-chrome
    if [ -f /home/smalldog/.cache/matugen/chrome-policy.json ]; then
      cp -f /home/smalldog/.cache/matugen/chrome-policy.json /var/cache/matugen-chrome/matugen.json 2>/dev/null || true
    elif [ ! -f /var/cache/matugen-chrome/matugen.json ]; then
      printf '{}\n' > /var/cache/matugen-chrome/matugen.json
    fi
    chmod 755 /var/cache/matugen-chrome
    chmod 644 /var/cache/matugen-chrome/matugen.json 2>/dev/null || true
    chown -R smalldog:users /var/cache/matugen-chrome 2>/dev/null || true
  '';

  # Firefox 137 removed media.ffmpeg.vaapi.enabled; these are the current
  # equivalents for hardware decoding on X11.
  programs.firefox.preferences = {
    "media.hardware-video-decoding.force-enabled" = true;
    "gfx.x11-egl.force-enabled"                   = true;
    "widget.dmabuf.force-enabled"                 = true;
    "media.av1.enabled"                           = true;
  };

  fonts.packages = with pkgs; [
    liberation_ttf
    nerd-fonts.jetbrains-mono
    nerd-fonts.symbols-only
  ];

  environment.systemPackages = with pkgs; [
    featherpad
    brightnessctl
    picom
    oxwm
    feh
    mpv
    # terminal file manager
    yazi
    ripdrag
    # copy/pasting text and screenshots
    xclip
    slop
    maim
    # required for notifications
    dunstPatched
    oxwm-focus-firefox
    dunst-terminal-chime
    libnotify
    # required for pcmanfm-qt
    lxmenu-data
    shared-mime-info
    # required for ligatures in st
    harfbuzz
    # manage app images (ankiengine)
    gearlever
    # system-wide icon theme
    papirus-icon-theme
  ];
}
