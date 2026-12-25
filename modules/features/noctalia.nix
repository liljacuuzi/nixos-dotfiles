{ inputs, ... }:
{
  flake.modules.nixos.noctalia = { config, lib, ... }: {
    imports = [
      inputs.umbriel.nixosModules.default
      inputs.noctalia.nixosModules.default
      inputs.luciole.nixosModules.default
    ];

    programs.umbriel.enable = true;

    # Luciole: native Wayland file manager (desktop id dev.noctalia.luciole.desktop)
    programs.luciole.enable = true;

    # Keep Noctalia's systemd service disabled so it never starts inside oxwm (X11);
    # Umbriel launches it exclusively via general.autostart = [ "noctalia" ].
    programs.noctalia = {
      enable = true;
      systemd.enable = false;
      recommendedServices.enable = true;
    };

    # Enable native Wayland Firefox inside Umbriel (browsers.nix keeps
    # MOZ_ENABLE_WAYLAND=0 globally for OXWM/X11).
    systemd.user.services.umbriel.environment = {
      MOZ_ENABLE_WAYLAND = "1";
      NIXOS_OZONE_WL = "1";
      XCURSOR_THEME = "Bibata-Modern-Classic";
      XCURSOR_SIZE = "24";
    };
  };

  flake.modules.homeManager.noctalia = { config, lib, pkgs, ... }:
    let
      dotfilesDir = config.my.user.dotfilesDir;
      templatesDir = "${dotfilesDir}/config/noctalia/templates";

      # Blended semantic ANSI hues for terminal & shell programs. Single source
      # for theme.templates.custom_colors (Noctalia GUI) and the generated
      # ~/.local/share/noctalia/cli-templates.toml ([config.custom_colors], CLI).
      customColors = {
        red = { color = "#e06c75"; blend = true; };
        green = { color = "#98c379"; blend = true; };
        yellow = { color = "#e5c07b"; blend = true; };
        blue = { color = "#61afef"; blend = true; };
        magenta = { color = "#c678dd"; blend = true; };
        cyan = { color = "#56b6c2"; blend = true; };
      };

      # All 25 user templates rendered by both the Noctalia GUI engine and the
      # `noctalia theme -c` CLI (via the generated cli-templates.toml).
      userTemplates = {
        # Regular Material You templates: Shell & Terminal Programs
        xresources = {
          input_path = "${templatesDir}/colors.Xresources";
          output_path = "~/.cache/matugen/colors.Xresources";
        };
        sequences = {
          input_path = "${templatesDir}/sequences";
          output_path = "~/.cache/matugen/sequences";
        };
        foot = {
          input_path = "${templatesDir}/foot-noctalia.ini";
          output_path = "~/.cache/matugen/foot-noctalia.ini";
        };
        neovim = {
          input_path = "${templatesDir}/nvim-colors.json";
          output_path = "~/.cache/matugen/nvim-colors.json";
        };
        neovim_term = {
          input_path = "${templatesDir}/colors-nvim-term.lua";
          output_path = "~/.cache/matugen/colors-nvim-term.lua";
        };
        yazi = {
          input_path = "${templatesDir}/yazi-theme.toml";
          output_path = "~/.cache/matugen/yazi-theme.toml";
        };
        fzf = {
          input_path = "${templatesDir}/fzf-colors.sh";
          output_path = "~/.cache/matugen/fzf-colors.sh";
        };
        bat = {
          input_path = "${templatesDir}/matugen-bat.tmTheme";
          output_path = "~/.cache/matugen/bat.tmTheme";
        };
        tmux = {
          input_path = "${templatesDir}/tmux-colors.conf";
          output_path = "~/.cache/matugen/tmux-colors.conf";
        };
        qylock = {
          input_path = "${templatesDir}/qylock-colors.json";
          output_path = "~/.cache/matugen/qylock-colors.json";
        };

        # SilentSDDM, dunst, rofi, oxwm, Firefox, Obsidian, Anki,
        # PCManFM-Qt, Steam Millennium, Chrome policy
        sddm = {
          input_path = "${templatesDir}/silent.conf";
          output_path = "~/.cache/matugen/silent.conf";
        };
        dunst = {
          input_path = "${templatesDir}/dunstrc";
          output_path = "~/.cache/matugen/dunstrc";
        };
        rofi = {
          input_path = "${templatesDir}/rofi-colors.rasi";
          output_path = "~/.cache/matugen/rofi-colors.rasi";
        };
        oxwm = {
          input_path = "${templatesDir}/colors.lua";
          output_path = "~/.cache/matugen/colors.lua";
        };
        firefox = {
          input_path = "${templatesDir}/firefox_websites.css";
          output_path = "~/.config/matugen/generated/firefox_websites.css";
        };
        firefox_homepage = {
          input_path = "${templatesDir}/firefox-homepage.html";
          output_path = "~/.cache/matugen/firefox-homepage.html";
        };
        Obsidian = {
          input_path = "${templatesDir}/obsidian-minimal-matugen-colors.css";
          output_path = "~/.cache/matugen/obsidian-matugen-colors.css";
        };
        anki_qt = {
          input_path = "${templatesDir}/anki-qt.qss";
          output_path = "~/.cache/matugen/anki-qt.qss";
        };
        anki_webview = {
          input_path = "${templatesDir}/anki-webview.css";
          output_path = "~/.cache/matugen/anki-webview.css";
        };
        pcmanfm_qt = {
          input_path = "${templatesDir}/pcmanfm-qt.qss";
          output_path = "~/.cache/matugen/pcmanfm-qt.qss";
        };
        steam_millennium = {
          input_path = "${templatesDir}/steam-millennium.css";
          output_path = "~/.local/share/Steam/millennium/themes/Material-Theme/css/main/colors/matugen.css";
        };
        chrome = {
          input_path = "${templatesDir}/chrome-policy.json";
          output_path = "~/.cache/matugen/chrome-policy.json";
        };
        gtk3_m3 = {
          input_path = "${templatesDir}/gtk3-m3.css";
          output_path = "~/.cache/matugen/gtk3-m3.css";
        };
        gtk4_m3 = {
          input_path = "${templatesDir}/gtk4-m3.css";
          output_path = "~/.cache/matugen/gtk4-m3.css";
        };
        qt_m3 = {
          input_path = "${templatesDir}/qt-m3.qss";
          output_path = "~/.cache/matugen/qt-m3.qss";
        };
      };
    in
    {
    imports = [
      inputs.umbriel.homeModules.default
      inputs.noctalia.homeModules.default
    ];

    programs.noctalia = {
      enable = true;
      systemd.enable = false;
      checkConfig = true;
      settings = {
        # Portable Noctalia UI defaults (~/.config/noctalia/config.toml).
        # Live GUI edits persist in ~/.local/state/noctalia/settings.toml, which
        # Noctalia deep-merges on top of this file without requiring `nrs`.
        bar = {
          order = [ "default" ];
          default = {
            auto_hide_reserve_space = true;
            background_opacity = 0.60;
            capsule = true;
            capsule_opacity = 0.75;
            radius = 17;
            radius_top_left = 17;
            radius_top_right = 17;
            radius_bottom_left = 17;
            radius_bottom_right = 17;
            border_width = 0.0;
            capsule_border_width = 0.0;
            compositor_blur = true;
            margin_edge = 7;
            margin_ends = 3;
            panel_overlap = -2;
            scale = 1.25;
            shadow = false;
            start = [ "group:g2" "active_window" ];
            center = [ "group:g3" ];
            end = [ "ai_control" "uxplay" "network" "battery" "volume" "group:g1" "clock" "group:g4" ];
            capsule_group = [
              {
                id = "g2";
                enabled = true;
                accordion = true;
                accordion_direction = "end";
                border_width = 0.0;
                fill = "surface_container";
                members = [ "media" "widget" ];
                opacity = 0.75;
                padding = 6.0;
              }
              {
                id = "g3";
                enabled = true;
                accordion = false;
                accordion_direction = "end";
                border_width = 0.0;
                fill = "surface_container";
                members = [ "workspaces" ];
                opacity = 0.75;
                padding = 6.0;
              }
              {
                id = "g1";
                enabled = true;
                accordion = true;
                accordion_direction = "end";
                border_width = 0.0;
                fill = "surface_container";
                members = [ "sysmon" "wallhaven" "widget_2" "theme-switcher" ];
                opacity = 0.75;
                padding = 6.0;
              }
              {
                id = "g4";
                enabled = true;
                accordion = true;
                accordion_direction = "end";
                border_width = 0.0;
                fill = "surface_container";
                members = [ "indicator" "gamermode" "shaders-bar" ];
                opacity = 0.75;
                padding = 6.0;
              }
            ];
          };
        };

        # Dock shares the bar's M3 tonal elevation language (rounded, translucent,
        # blurred). `enabled` stays owned by user state so live toggles persist.
        dock = {
          radius = 24;
          radius_top_left = 24;
          radius_top_right = 24;
          radius_bottom_left = 24;
          radius_bottom_right = 24;
          background_opacity = 0.35;
          compositor_blur = true;
          border_width = 0.0;
          shadow = true;
        };

        # idle.behavior is owned by profile-oled.

        audio.enable_screenshot_sounds = false;

        notification = {
          background_opacity = 0.75;
          border = true;
          border_color = "outline_variant";
          border_width = 1.0;
          colorize_icons = true;
        };

        osd = {
          background_opacity = 0.80;
          border = true;
          border_color = "outline_variant";
          border_width = 1.0;
        };

        plugins = {
          source = [
            {
              name = "official";
              kind = "git";
              location = "https://github.com/noctalia-dev/official-plugins";
            }
            {
              name = "community";
              kind = "git";
              location = "https://github.com/noctalia-dev/community-plugins";
            }
            {
              name = "local";
              kind = "path";
              location = "${dotfilesDir}/config/noctalia/plugins";
            }
          ];
          enabled = [
            "aabidk20/yt-music"
            "detluck/performance-plus"
            "noctalia/wallhaven"
            "dmopp/nixos-updates"
            "notfinaldev/web-search"
            "jinliu/imagemagick-clock"
            "ayagmar/headroom"
            "nomadcxx/gamer-mode"
            "barrulus/umbriel-shaders"
            "theblackdon/theme-switcher"
            "ashmitw/wallpaper-station"
            "local/ai-control"
            "local/uxplay"
          ];
        };

        widget.ai_control = {
          type = "local/ai-control:widget";
          capsule = true;
        };

        widget.uxplay = {
          type = "local/uxplay:widget";
          capsule = true;
        };

        shell = {
          font_family = "Inter";
          umbriel_overview_type_to_launch_enabled = true;
          greeter_sync.auto_sync = true;
          settings_window_translucent = true;
          corner_radius_scale = 1.5;
          button_borders = false;
          card_borders = false;
          input_borders = false;
          popup_borders = false;
          panel = {
            transparency_mode = "glass";
            list_item_background = true;
            open_near_click_control_center = true;
            borders = true;
            border_color = "outline_variant";
            border_width = 1.0;
            shadow = true;
          };
        };

        # Wallpaper-driven theming: Noctalia's native palette engine replaces matugen
        wallpaper = {
          directory = "${dotfilesDir}/walls";
          automation.recursive = true;
        };

        theme = {
          source = "wallpaper";
          wallpaper_scheme = "m3-tonal-spot";
          mode = "dark";
          pure_black_dark = config.my.theming.pureBlackDark;
          terminal_colors = "standard";
          sync_color_scheme = true;

          templates = {
            enable_builtin_templates = true;
            builtin_ids = [ "umbriel" "luciole" "gtk3" "gtk4" "qt" "btop" ];
            # Only the community templates that don't collide with the user
            # templates below (neovim/obsidian/fzf/yazi stay user-owned).
            community_ids = [ "antigravity" "opencode" ];

            # Single-source template registry (let-bound above); the same values
            # are exported to ~/.local/share/noctalia/cli-templates.toml for
            # `noctalia theme -c` CLI runs (scripts/theme-switch.sh).
            custom_colors = customColors;
            user = userTemplates;
          };
        };

        # Live reload bridge across Noctalia, oxwm, and X11/Wayland apps (Task 5)
        hooks = {
          wallpaper_changed = "${dotfilesDir}/scripts/theme-reload.sh";
          colors_changed = "${dotfilesDir}/scripts/theme-reload.sh";
          theme_mode_changed = "${dotfilesDir}/scripts/theme-reload.sh";
        };

        brightness = {
          minimum_brightness = 0.0;
        } // lib.optionalAttrs (config.my.display.backlightDevice != null) {
          monitor.${config.my.display.primary} = {
            backend = "backlight";
            backlight_device = config.my.display.backlightDevice;
          };
        };
      };
    };

    programs.umbriel = {
      enable = true;
      settings = {
        general = {
          autostart = [
            "noctalia"
            "/run/current-system/sw/bin/umbriel-display-power sync"
          ];
          # Expose native 2560x1600 to XWayland apps instead of logical 1706x1066
          xwayland_native_resolution = true;
        };

        # Noctalia's builtin umbriel template writes ~/.config/umbriel/noctalia.toml
        # at runtime; loading it here declaratively keeps the template's apply.sh a
        # clean no-op (the relative entry mirrors what apply.sh writes, resolving
        # against this config's directory; a duplicate absolute entry would trigger
        # Umbriel's "include cycle or duplicate skipped" warning).
        include = {
          optional = {
            files = [ "noctalia.toml" ];
          };
        };

        output.${config.my.display.primary} = {
          mode = config.my.display.mode;
          position = [ 0 0 ];
          scale = config.my.display.scale;
          bit_depth = config.my.display.bitDepth;
          vrr = config.my.display.vrr;
          hdr = config.my.display.hdr;
          workspaces = config.my.display.workspaces;
        };

        appearance = {
          prefer_no_csd = true;
          opaque_fullscreen = false;
          border_width = 2;
          corner_radius = 16;
          blur = {
            enabled = true;
            optimized = true;
            passes = 4;
            radius = 6;
            noise = 0.015;
            brightness = 0.92;
            contrast = 0.92;
            saturation = 1.25;
          };
          shadow = {
            enabled = true;
            offset_x = 0;
            offset_y = 4;
            softness = 18;
          };
          tab_bar = {
            corner_radius = 12;
            height = 28;
            padding = 10;
            tab_gap = 4;
            font = "Inter 10";
          };
          title_bar = {
            # 100 is Umbriel's max; effectively a fully-rounded pill button.
            button_corner_radius = 100;
            button_background = true;
            font = "Inter 10";
          };
        };

        overview.background_blur = true;

        input = {
          keyboard.numlock_toggle = true;
          focus.follows_mouse = "sloppy";
          cursor = {
            theme = "Bibata-Modern-Classic";
            size = 24;
          };
        };

        layout = {
          mode = "scrolling";
          gap = 5;
          extent_presets = [ 0.333 0.5 0.667 ];
          scrolling.default_extent_fraction = 0.5;
        };

        window_rule = [
          {
            blur = true;
            blur_optimized = true;
          }
          {
            # Real live frosted-glass backdrop blur behind terminals (blurs windows
            # underneath too, not only the wallpaper, matching macOS Terminal).
            match.app_id = [ "^foot$" "^footclient$" "^[Ss]t$" "^st-256color$" ];
            blur = true;
            blur_optimized = false;
            blur_ignore_alpha = 0.0;
          }
          {
            # Luciole live frosted-glass backdrop blur (blurs windows underneath).
            match.app_id = "^dev\\.noctalia\\.luciole(-chooser)?$";
            blur = true;
            blur_optimized = false;
            blur_ignore_alpha = 0.0;
          }
          {
            # M3 modal dialogs: rounded corners with a dimmed backdrop.
            match.is_dialog = true;
            corner_radius = 24;
            dim_behind = 0.35;
          }
          {
            match.app_id = "^dev.noctalia.Noctalia$";
            default_floating = true;
          }
          {
            match.app_id = "^firefox$";
            default_workspace = "WEB";
          }
          {
            match.app_id = "^obsidian$";
            default_workspace = "WORK1";
          } 
          {
            match.app_id = "^anki$";
            default_workspace = "WORK2";
          }
          {
            match.app_id = "^steam$";
            default_workspace = "GAME";
          }
          {
            match.app_id = "^lutris$";
            default_workspace = "GAME";
          }
          {
            match.app_id = "^sober$";
            default_workspace = "GAME";
          }
          {
            match.app_id = "^mpv$";
            default_workspace = "VIDEO";
          }
          {
            # UxPlay mirrored iPad window (mpv with --wayland-app-id=uxplay-mirror):
            # keep on current workspace and disable 4-pass Kawase blur behind video.
            match.app_id = "^uxplay-mirror$";
            blur = false;
          }
          {
            match.app_id = "^feh-preview$";
            default_floating = true;
          }
          {
            match.is_alone = true;
            default_maximize = true;
          }
        ];

        layer_rule = [
          {
            match.namespace = "^noctalia-(bar-[^\"]+|notification|dock|panel|attached-panel|osd)$";
            blur = true;
            # Low alpha threshold so Noctalia's frosted-glass surfaces keep the
            # live blur instead of falling back to a flat backdrop.
            blur_ignore_alpha = 0.05;
            blur_optimized = false;
            blur_popups = true;
          }
        ];

        keybinds = {
          # Applications, Noctalia panels, and session (matched to OXWM keybinds)
          "Mod+Return" = { action = "spawn foot"; repeat = false; };
          "Mod+E" = { action = "spawn luciole"; repeat = false; };
          "Mod+D" = "spawn noctalia msg panel-toggle launcher";
          "Mod+C" = "spawn noctalia msg panel-toggle control-center";
          "Mod+V" = { action = "spawn noctalia msg panel-toggle clipboard"; repeat = false; };
          "Mod+W" = { action = "spawn noctalia msg panel-toggle wallpaper"; repeat = false; };
          "Mod+M" = { action = "spawn noctalia msg panel-toggle aabidk20/yt-music:panel"; repeat = false; };
          "Mod+Alt+M" = { action = "spawn noctalia msg panel-toggle aabidk20/yt-music:panel"; repeat = false; };
          "Mod+S" = { action = "spawn noctalia msg screenshot-annotate"; repeat = false; };
          "Mod+Shift+S" = { action = "spawn noctalia msg screenshot-fullscreen"; repeat = false; };
          "Mod+Shift+L" = { action = "spawn noctalia msg session lock"; repeat = false; };
          "Mod+Shift+Slash" = { action = "cheatsheet-toggle"; repeat = false; };
          "Alt+Tab" = "spawn noctalia msg window-switcher hold";
          "Alt+Shift+Tab" = "spawn noctalia msg window-switcher hold reverse";
          "Mod+Q" = { action = "window-close"; repeat = false; };
          "Mod+Shift+Q" = "session-quit";
          "Mod+Shift+R" = { action = "config-reload"; repeat = false; };
          "Mod+Shift+Escape" = { action = "shortcuts-inhibit-toggle"; allow_when_inhibited = true; repeat = false; };

          # Media, volume, and brightness keys (OXWM Mod+Alt media parity + Noctalia OSDs)
          "XF86AudioRaiseVolume" = { action = "spawn noctalia msg volume-up"; allow_when_locked = true; };
          "XF86AudioLowerVolume" = { action = "spawn noctalia msg volume-down"; allow_when_locked = true; };
          "XF86AudioMute" = { action = "spawn noctalia msg volume-mute"; allow_when_locked = true; repeat = false; };
          "XF86AudioPlay" = { action = "spawn noctalia msg media toggle"; allow_when_locked = true; repeat = false; };
          "XF86AudioNext" = { action = "spawn noctalia msg media next"; allow_when_locked = true; };
          "XF86AudioPrev" = { action = "spawn noctalia msg media previous"; allow_when_locked = true; };
          "Mod+Alt+Space" = { action = "spawn noctalia msg media toggle"; repeat = false; };
          "Mod+Alt+Right" = "spawn noctalia msg media next";
          "Mod+Alt+Left" = "spawn noctalia msg media previous";
          "Mod+Alt+L" = { action = "spawn media-notify loop"; repeat = false; };
          "Mod+Alt+S" = { action = "spawn media-notify shuffle"; repeat = false; };
          "XF86MonBrightnessUp" = { action = "spawn sh -c 'noctalia msg brightness-up && (command -v oxwm-rgb-sync >/dev/null 2>&1 && oxwm-rgb-sync brightness >/dev/null 2>&1 &)'"; allow_when_locked = true; };
          "XF86MonBrightnessDown" = { action = "spawn sh -c 'noctalia msg brightness-down && (command -v oxwm-rgb-sync >/dev/null 2>&1 && oxwm-rgb-sync brightness >/dev/null 2>&1 &)'"; allow_when_locked = true; };

          # Focus, movement, and master-area controls (matched to OXWM)
          "Mod+Left" = "window-focus-left";
          "Mod+Down" = "window-focus-down";
          "Mod+Up" = "window-focus-up";
          "Mod+Right" = "window-focus-right";
          "Mod+J" = "window-focus-next";
          "Mod+K" = "window-focus-previous";
          "Mod+F1" = "window-focus-next";
          "Mod+Shift+Left" = "column-move-left";
          "Mod+Shift+Down" = "window-move-down";
          "Mod+Shift+Up" = "window-move-up";
          "Mod+Shift+Right" = "column-move-right";
          "Mod+Shift+J" = "column-move-right";
          "Mod+Shift+K" = "column-move-left";
          "Mod+H" = "window-modify-primary-extent -0.05";
          "Mod+L" = "window-modify-primary-extent +0.05";
          "Mod+I" = { action = "layout-master-count-increase"; repeat = false; };
          "Mod+P" = { action = "layout-master-count-decrease"; repeat = false; };

          # Multi-monitor (matched to OXWM)
          "Mod+Comma" = "output-focus-previous";
          "Mod+Period" = "output-focus-next";
          "Mod+Shift+Comma" = "workspace-move-to-output-previous";
          "Mod+Shift+Period" = "workspace-move-to-output-next";

          # Window state, layout switching, and Umbriel extras
          "Mod+N" = { action = "workspace-set-layout toggle scrolling master"; repeat = false; };
          "Mod+Shift+M" = { action = "workspace-set-layout master"; repeat = false; };
          "Mod+Shift+B" = { action = "workspace-set-layout scrolling"; repeat = false; };
          "Mod+Shift+Space" = { action = "window-toggle-floating"; repeat = false; };
          "Mod+Shift+F" = { action = "window-toggle-fullscreen"; repeat = false; };
          "Mod+T" = { action = "window-toggle-maximize-to-edges"; repeat = false; };
          "Mod+Shift+T" = { action = "window-toggle-pinned"; repeat = false; };
          "Mod+Ctrl+F" = { action = "window-toggle-maximize"; repeat = false; };
          "Mod+Alt+F" = { action = "window-toggle-windowed-fullscreen"; repeat = false; };
          "Mod+R" = "window-cycle-primary-extent";
          "Mod+Ctrl+Minus" = "window-modify-secondary-extent -0.02";
          "Mod+Ctrl+Equal" = "window-modify-secondary-extent +0.02";
          "Mod+Ctrl+Comma" = "window-consume-left";
          "Mod+Ctrl+Period" = "window-consume-right";
          "Mod+Shift+W" = { action = "column-toggle-tabbed"; repeat = false; };
          "Mod+Ctrl+Left" = "column-focus-tab-previous";
          "Mod+Ctrl+Right" = "column-focus-tab-next";
          "Mod+WheelUp" = "window-focus-left";
          "Mod+WheelDown" = "window-focus-right";
          "Mod+Ctrl+WheelUp" = "zoom-in";
          "Mod+Ctrl+WheelDown" = "zoom-out";
          "Mod+Shift+O" = { action = "overview-toggle"; repeat = false; };

          # Workspaces
          "Mod+1" = "workspace-switch 1";
          "Mod+2" = "workspace-switch 2";
          "Mod+3" = "workspace-switch 3";
          "Mod+4" = "workspace-switch 4";
          "Mod+5" = "workspace-switch 5";
          "Mod+6" = "workspace-switch 6";
          "Mod+7" = "workspace-switch 7";
          "Mod+8" = "workspace-switch 8";
          "Mod+9" = "workspace-switch 9";
          "Mod+Shift+1" = "window-move-to-workspace 1";
          "Mod+Shift+2" = "window-move-to-workspace 2";
          "Mod+Shift+3" = "window-move-to-workspace 3";
          "Mod+Shift+4" = "window-move-to-workspace 4";
          "Mod+Shift+5" = "window-move-to-workspace 5";
          "Mod+Shift+6" = "window-move-to-workspace 6";
          "Mod+Shift+7" = "window-move-to-workspace 7";
          "Mod+Shift+8" = "window-move-to-workspace 8";
          "Mod+Shift+9" = "window-move-to-workspace 9";

          # Scratchpad (moved off Mod+Shift+Space to preserve OXWM floating toggle)
          "Mod+Ctrl+Space" = { action = "window-move-to-scratchpad"; repeat = false; };
          "Mod+Space" = "scratchpad-toggle";
          "Mod+Tab" = "scratchpad-focus-next";
        };
      };
    };

    # Nix-generated CLI template registry consumed by scripts/theme-switch.sh
    # (`noctalia theme -c ~/.local/share/noctalia/cli-templates.toml`). Kept
    # under XDG_DATA_HOME (not ~/.config/noctalia/) so `noctalia config validate`
    # does not scan it as a Noctalia config fragment. Single source:
    # the let-bound customColors/userTemplates above.
    xdg.dataFile."noctalia/cli-templates.toml".source =
      (pkgs.formats.toml { }).generate "cli-templates.toml" {
        config.custom_colors = customColors;
        templates = userTemplates;
      };

    # Luciole is the default file manager strictly inside Umbriel:
    # Umbriel reads ~/.config/umbriel-mimeapps.list when XDG_CURRENT_DESKTOP=umbriel,
    # while oxwm keeps pcmanfm-qt.desktop via xdg.mimeApps in theming.nix.
    xdg.configFile."umbriel-mimeapps.list".text = ''
      [Default Applications]
      inode/directory=dev.noctalia.luciole.desktop
    '';

    # Luciole base config: M3 geometry scale + frosted-glass browser opacity.
    # Live GUI edits persist in ~/.config/luciole/settings.toml, which
    # Luciole deep-merges on top of this file.
    xdg.configFile."luciole/config.toml".text = ''
      schema_version = 1

      [browser]
      background_opacity = 0.80
      corner_radius_scale = 1.5
    '';
  };
}
