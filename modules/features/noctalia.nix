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

    # Stable colon-free symlink for the Intel iGPU so wlroots WLR_DRM_DEVICES
    # (which splits on ':') never breaks on PCI bus-ID colons.
    services.udev.extraRules = ''
      SUBSYSTEM=="drm", KERNEL=="card[0-9]*", SUBSYSTEMS=="pci", KERNELS=="0000:00:02.0", SYMLINK+="dri/intel-igpu"
    '';

    # Seed /dev/dri/intel-igpu immediately on switch without triggering a live DRM uevent
    system.activationScripts.umbriel-intel-drm.text = ''
      if [ ! -e /dev/dri/intel-igpu ] && [ -e /dev/dri/by-path/pci-0000:00:02.0-card ]; then
        target="$(basename "$(readlink -f /dev/dri/by-path/pci-0000:00:02.0-card)")"
        ln -sfn "$target" /dev/dri/intel-igpu
      fi
    '';

    # Pin Umbriel to the Intel iGPU in PRIME offload mode so the RTX 5060 stays
    # off for desktop compositing on battery (automatically omitted in docked sync mode).
    # Also enable native Wayland Firefox inside Umbriel (browsers.nix keeps
    # MOZ_ENABLE_WAYLAND=0 globally for OXWM/X11).
    systemd.user.services.umbriel.environment = {
      MOZ_ENABLE_WAYLAND = "1";
      NIXOS_OZONE_WL = "1";
      XCURSOR_THEME = "Bibata-Modern-Classic";
      XCURSOR_SIZE = "24";
    } // lib.optionalAttrs config.hardware.nvidia.prime.offload.enable {
      WLR_DRM_DEVICES = "/dev/dri/intel-igpu";
    };
  };

  flake.modules.homeManager.noctalia = { ... }: {
    imports = [
      inputs.umbriel.homeModules.default
      inputs.noctalia.homeModules.default
    ];

    programs.noctalia = {
      enable = true;
      systemd.enable = false;
      checkConfig = true;
      settings = {
        shell = {
          font_family = "Inter";
          umbriel_overview_type_to_launch_enabled = true;
          greeter_sync.auto_sync = true;
        };

        # Wallpaper-driven theming: Noctalia's native palette engine replaces matugen
        wallpaper = {
          directory = "/home/smalldog/nixos-dotfiles/walls";
          automation.recursive = true;
        };

        theme = {
          source = "wallpaper";
          wallpaper_scheme = "m3-tonal-spot";
          mode = "dark";
          pure_black_dark = true;
          terminal_colors = "standard";
          sync_color_scheme = true;

          templates = {
            enable_builtin_templates = true;
            builtin_ids = [ "umbriel" "luciole" "gtk3" "gtk4" "qt" "btop" ];
            # Only the community templates that don't collide with the user
            # templates below (neovim/obsidian/fzf/yazi stay user-owned).
            community_ids = [ "antigravity" "opencode" ];

            # Blended semantic ANSI hues for terminal & shell programs
            # (mirrors [config.custom_colors] in config/noctalia/cli-templates.toml)
            custom_colors = {
              red = { color = "#e06c75"; blend = true; };
              green = { color = "#98c379"; blend = true; };
              yellow = { color = "#e5c07b"; blend = true; };
              blue = { color = "#61afef"; blend = true; };
              magenta = { color = "#c678dd"; blend = true; };
              cyan = { color = "#56b6c2"; blend = true; };
            };

            # Mirrors all 20 templates from config/noctalia/cli-templates.toml
            user = {
              # Regular Material You templates: Shell & Terminal Programs
              xresources = {
                input_path = "/home/smalldog/nixos-dotfiles/config/noctalia/templates/colors.Xresources";
                output_path = "~/.cache/matugen/colors.Xresources";
              };
              sequences = {
                input_path = "/home/smalldog/nixos-dotfiles/config/noctalia/templates/sequences";
                output_path = "~/.cache/matugen/sequences";
              };
              foot = {
                input_path = "/home/smalldog/nixos-dotfiles/config/noctalia/templates/foot-noctalia.ini";
                output_path = "~/.cache/matugen/foot-noctalia.ini";
              };
              neovim = {
                input_path = "/home/smalldog/nixos-dotfiles/config/noctalia/templates/nvim-colors.json";
                output_path = "~/.cache/matugen/nvim-colors.json";
              };
              neovim_term = {
                input_path = "/home/smalldog/nixos-dotfiles/config/noctalia/templates/colors-nvim-term.lua";
                output_path = "~/.cache/matugen/colors-nvim-term.lua";
              };
              yazi = {
                input_path = "/home/smalldog/nixos-dotfiles/config/noctalia/templates/yazi-theme.toml";
                output_path = "~/.cache/matugen/yazi-theme.toml";
              };
              fzf = {
                input_path = "/home/smalldog/nixos-dotfiles/config/noctalia/templates/fzf-colors.sh";
                output_path = "~/.cache/matugen/fzf-colors.sh";
              };
              bat = {
                input_path = "/home/smalldog/nixos-dotfiles/config/noctalia/templates/matugen-bat.tmTheme";
                output_path = "~/.cache/matugen/bat.tmTheme";
              };
              tmux = {
                input_path = "/home/smalldog/nixos-dotfiles/config/noctalia/templates/tmux-colors.conf";
                output_path = "~/.cache/matugen/tmux-colors.conf";
              };
              qylock = {
                input_path = "/home/smalldog/nixos-dotfiles/config/noctalia/templates/qylock-colors.json";
                output_path = "~/.cache/matugen/qylock-colors.json";
              };

              # SilentSDDM, dunst, rofi, oxwm, Firefox, Obsidian, Anki,
              # PCManFM-Qt, Steam Millennium, Chrome policy
              sddm = {
                input_path = "/home/smalldog/nixos-dotfiles/config/noctalia/templates/silent.conf";
                output_path = "~/.cache/matugen/silent.conf";
              };
              dunst = {
                input_path = "/home/smalldog/nixos-dotfiles/config/noctalia/templates/dunstrc";
                output_path = "~/.cache/matugen/dunstrc";
              };
              rofi = {
                input_path = "/home/smalldog/nixos-dotfiles/config/noctalia/templates/rofi-colors.rasi";
                output_path = "~/.cache/matugen/rofi-colors.rasi";
              };
              oxwm = {
                input_path = "/home/smalldog/nixos-dotfiles/config/noctalia/templates/colors.lua";
                output_path = "~/.cache/matugen/colors.lua";
              };
              firefox = {
                input_path = "/home/smalldog/nixos-dotfiles/config/noctalia/templates/firefox_websites.css";
                output_path = "~/.config/matugen/generated/firefox_websites.css";
              };
              firefox_homepage = {
                input_path = "/home/smalldog/nixos-dotfiles/config/noctalia/templates/firefox-homepage.html";
                output_path = "~/.cache/matugen/firefox-homepage.html";
              };
              Obsidian = {
                input_path = "/home/smalldog/nixos-dotfiles/config/noctalia/templates/obsidian-minimal-matugen-colors.css";
                output_path = "/home/smalldog/Documents/2026-2027 Term 1/.obsidian/snippets/matugen-colors.css";
              };
              anki_qt = {
                input_path = "/home/smalldog/nixos-dotfiles/config/noctalia/templates/anki-qt.qss";
                output_path = "~/.cache/matugen/anki-qt.qss";
              };
              anki_webview = {
                input_path = "/home/smalldog/nixos-dotfiles/config/noctalia/templates/anki-webview.css";
                output_path = "~/.cache/matugen/anki-webview.css";
              };
              pcmanfm_qt = {
                input_path = "/home/smalldog/nixos-dotfiles/config/noctalia/templates/pcmanfm-qt.qss";
                output_path = "~/.cache/matugen/pcmanfm-qt.qss";
              };
              steam_millennium = {
                input_path = "/home/smalldog/nixos-dotfiles/config/noctalia/templates/steam-millennium.css";
                output_path = "~/.local/share/Steam/millennium/themes/Material-Theme/css/main/colors/matugen.css";
              };
              chrome = {
                input_path = "/home/smalldog/nixos-dotfiles/config/noctalia/templates/chrome-policy.json";
                output_path = "~/.cache/matugen/chrome-policy.json";
              };
            };
          };
        };

        # Live reload bridge across Noctalia, oxwm, and X11/Wayland apps (Task 5)
        hooks = {
          wallpaper_changed = "/home/smalldog/nixos-dotfiles/scripts/theme-reload.sh";
          colors_changed = "/home/smalldog/nixos-dotfiles/scripts/theme-reload.sh";
          theme_mode_changed = "/home/smalldog/nixos-dotfiles/scripts/theme-reload.sh";
        };

        brightness = {
          minimum_brightness = 0.0;
          monitor."eDP-1" = {
            backend = "backlight";
            backlight_device = "intel_backlight";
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

        output."eDP-1" = {
          mode = "2560x1600@165";
          position = [ 0 0 ];
          scale = 1.5;
          bit_depth = 10;
          vrr = "fullscreen";
          hdr = "on";
          workspaces = [
            "WEB"
            "WORK1"
            "WORK2"
            "GAME"
            "VIDEO"
          ];
        };

        appearance = {
          prefer_no_csd = true;
          opaque_fullscreen = false;
          border_width = 2;
          corner_radius = 10;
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
            blur_ignore_alpha = 0.6;
            blur_optimized = false;
            blur_popups = true;
          }
        ];

        keybinds = {
          # Applications, Noctalia panels, and session
          "Mod+Return" = { action = "spawn foot"; repeat = false; };
          "Mod+E" = { action = "spawn luciole"; repeat = false; };
          "Mod+D" = "spawn noctalia msg panel-toggle launcher";
          "Mod+C" = "spawn noctalia msg panel-toggle control-center";
          "Mod+Shift+L" = { action = "spawn noctalia msg session lock"; repeat = false; };
          "Mod+S" = { action = "spawn noctalia msg screenshot-annotate"; repeat = false; };
          "Alt+Tab" = "spawn noctalia msg window-switcher hold";
          "Alt+Shift+Tab" = "spawn noctalia msg window-switcher hold reverse";
          "Mod+Q" = { action = "window-close"; repeat = false; };
          "Mod+Escape" = "session-quit";
          "Mod+Shift+Escape" = { action = "shortcuts-inhibit-toggle"; allow_when_inhibited = true; repeat = false; };
          "Mod+Y" = { action = "spawn noctalia msg panel-toggle aabidk20/yt-music:panel"; repeat = false; };
          "Mod+V" = { action = "spawn noctalia msg panel-toggle clipboard"; repeat = false; };
          "Mod+W" = { action = "spawn noctalia msg panel-toggle wallpaper"; repeat = false; };

          # Media, volume, and brightness keys routed through Noctalia OSDs
          "XF86AudioRaiseVolume" = { action = "spawn noctalia msg volume-up"; allow_when_locked = true; };
          "XF86AudioLowerVolume" = { action = "spawn noctalia msg volume-down"; allow_when_locked = true; };
          "XF86AudioMute" = { action = "spawn noctalia msg volume-mute"; allow_when_locked = true; repeat = false; };
          "XF86AudioPlay" = { action = "spawn noctalia msg media toggle"; allow_when_locked = true; repeat = false; };
          "XF86AudioNext" = { action = "spawn noctalia msg media next"; allow_when_locked = true; };
          "XF86AudioPrev" = { action = "spawn noctalia msg media previous"; allow_when_locked = true; };
          "XF86MonBrightnessUp" = { action = "spawn sh -c 'noctalia msg brightness-up && (/run/current-system/sw/bin/oxwm-rgb-sync brightness >/dev/null 2>&1 &)'"; allow_when_locked = true; };
          "XF86MonBrightnessDown" = { action = "spawn sh -c 'noctalia msg brightness-down && (/run/current-system/sw/bin/oxwm-rgb-sync brightness >/dev/null 2>&1 &)'"; allow_when_locked = true; };

          # Focus and movement
          "Mod+Left" = "window-focus-left";
          "Mod+Down" = "window-focus-down";
          "Mod+Up" = "window-focus-up";
          "Mod+Right" = "window-focus-right";
          "Mod+J" = "window-focus-left";
          "Mod+O" = "window-focus-down";
          "Mod+Shift+P" = "window-focus-up";
          "Mod+K" = "window-focus-right";
          "Mod+F1" = "window-focus-next";
          "Mod+Shift+Left" = "column-move-left";
          "Mod+Shift+Down" = "window-move-down";
          "Mod+Shift+Up" = "window-move-up";
          "Mod+Shift+Right" = "column-move-right";

          # Window state, layout switching (scrolling vs oxwm-style master), and overview
          "Mod+Shift+M" = { action = "workspace-set-layout master"; repeat = false; };
          "Mod+Shift+S" = { action = "workspace-set-layout scrolling"; repeat = false; };
          "Mod+T" = { action = "window-toggle-floating"; repeat = false; };
          "Mod+Shift+T" = { action = "window-focus-switch-floating"; repeat = false; };
          "Mod+P" = { action = "window-toggle-pinned"; repeat = false; };
          "Mod+M" = { action = "window-toggle-maximize-to-edges"; repeat = false; };
          "Mod+Shift+F" = { action = "window-toggle-fullscreen"; repeat = false; };
          "Mod+Ctrl+F" = { action = "window-toggle-maximize"; repeat = false; };
          "Mod+Alt+F" = { action = "window-toggle-windowed-fullscreen"; repeat = false; };
          "Mod+R" = "window-cycle-primary-extent";
          "Mod+Shift+R" = "window-cycle-primary-extent-back";
          "Mod+Shift+J" = "window-modify-primary-extent -0.01";
          "Mod+Shift+K" = "window-modify-primary-extent +0.01";
          "Mod+Ctrl+Minus" = "window-modify-secondary-extent -0.02";
          "Mod+Ctrl+Equal" = "window-modify-secondary-extent +0.02";
          "Mod+Comma" = "window-consume-left";
          "Mod+Period" = "window-consume-right";
          "Mod+Ctrl+Comma" = "window-consume-from-left";
          "Mod+Ctrl+Period" = "window-consume-from-right";
          "Mod+Shift+W" = { action = "column-toggle-tabbed"; repeat = false; };
          "Mod+Alt+Right" = "column-focus-tab-next";
          "Mod+Alt+Left" = "column-focus-tab-previous";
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

          # Scratchpad
          "Mod+Shift+Space" = { action = "window-move-to-scratchpad"; repeat = false; };
          "Mod+Space" = "scratchpad-toggle";
          "Mod+Ctrl+Space" = { action = "window-restore-from-scratchpad"; repeat = false; };
          "Mod+Tab" = "scratchpad-focus-next";
        };
      };
    };

    # Luciole is the default file manager strictly inside Umbriel:
    # Umbriel reads ~/.config/umbriel-mimeapps.list when XDG_CURRENT_DESKTOP=umbriel,
    # while oxwm keeps pcmanfm-qt.desktop via xdg.mimeApps in theming.nix.
    xdg.configFile."umbriel-mimeapps.list".text = ''
      [Default Applications]
      inode/directory=dev.noctalia.luciole.desktop
    '';
  };
}
