{
  flake.modules.nixos.theming = { pkgs, ... }: {
    environment.sessionVariables.QT_QPA_PLATFORMTHEME = "qt5ct";

    environment.systemPackages = [ pkgs.papirus-icon-theme ];
  };

  flake.modules.homeManager.theming = { config, lib, pkgs, ... }:
  let
    dotfiles = "${config.home.homeDirectory}/nixos-dotfiles/config";
  in
  {
    home.packages = with pkgs; [
      # required for pcmanfm-qt
      (symlinkJoin {
        name = "pcmanfm-qt";
        paths = [
          (writeShellScriptBin "pcmanfm-qt" ''
            export QT_QPA_PLATFORMTHEME="qt5ct"
            QSS="''${XDG_CACHE_HOME:-$HOME/.cache}/matugen/pcmanfm-qt.qss"
            if [ -f "$QSS" ]; then
              exec ${pcmanfm-qt}/bin/pcmanfm-qt -stylesheet "$QSS" "$@"
            else
              exec ${pcmanfm-qt}/bin/pcmanfm-qt "$@"
            fi
          '')
          pcmanfm-qt
        ];
      })
      anki
      matugen
      xsettingsd
    ];

    home.sessionVariables = {
      QT_QPA_PLATFORMTHEME = "qt5ct";
    };

    # Matugen theme switch shortcut
    programs.zsh.shellAliases.themeswitch = "$HOME/nixos-dotfiles/scripts/theme-switch.sh";

    services.redshift = {
      # enable = true;

      # Displays temperature settings (in Kelvin)
      temperature = {
        day = 6500;
        night = 3500;
      };

      # Schedule Settings
      dawnTime = "6:00-7:00";
      duskTime = "19:00-21:00";

      # Coordinates based location
      provider = "manual";

      latitude = "49.94229149005969";
      longitude = "-119.39626552344195";
    };

    services.udiskie = {
      enable = true;
      settings = {
        # workaround for
        # https://github.com/nix-community/home-manager/issues/632
        program_options = {
          # replace with your favorite file manager
          file_manager = "pcmanfm-qt";
        };
      };
    };

    # Set pcmanfm-qt as the default file manager for directories
    xdg.mimeApps = {
      enable = true;
      defaultApplications = {
        "inode/directory" = [ "pcmanfm-qt.desktop" ];
      };
    };

    # Icon & GTK theme configuration
    gtk = {
      enable = true;
      theme = {
        name = "matugen-a";
      };
      iconTheme = {
        name = "Papirus-Dark";
        package = pkgs.papirus-icon-theme;
      };
      gtk3.enable = false;
      gtk4.enable = false;
    };

    # DConf / GSettings interface configuration
    dconf.settings."org/gnome/desktop/interface" = {
      gtk-theme = "matugen-a";
      icon-theme = "Papirus-Dark";
      color-scheme = "prefer-dark";
    };

    # Global Qt5 & Qt6 Material You palette via qt5ct / qt6ct
    qt = {
      enable = true;
      platformTheme.name = "qtct";
      qt5ctSettings.Appearance = {
        style = "Fusion";
        custom_palette = true;
        color_scheme_path = "${config.home.homeDirectory}/.config/qt5ct/colors/matugen.conf";
        icon_theme = "Papirus-Dark";
        standard_dialogs = "gtk3";
      };
      qt6ctSettings.Appearance = {
        style = "Fusion";
        custom_palette = true;
        color_scheme_path = "${config.home.homeDirectory}/.config/qt6ct/colors/matugen.conf";
        icon_theme = "Papirus-Dark";
        standard_dialogs = "gtk3";
      };
    };

    # Broadcast GTK & icon theme to running X11 apps via xsettings
    services.xsettingsd = {
      enable = true;
      settings = { };
    };

    systemd.user.services.xsettingsd.Service.ExecStart = lib.mkForce "${pkgs.xsettingsd}/bin/xsettingsd -c %h/.config/xsettingsd/xsettingsd.conf";

    # Dynamic Matugen GTK themes (matugen-a & matugen-b for live hot-reloading)
    xdg.dataFile."themes/matugen-a/gtk-3.0/gtk.css".text = ''
      @import url("resource:///org/gtk/libgtk/theme/Adwaita/gtk-contained-dark.css");
      @import url("file://${config.home.homeDirectory}/.cache/matugen/colors-gtk.css");
    '';
    xdg.dataFile."themes/matugen-a/gtk-4.0/gtk.css".text = ''
      @import url("file://${config.home.homeDirectory}/.cache/matugen/colors-gtk.css");
    '';
    xdg.dataFile."themes/matugen-a/index.theme".text = ''
      [Desktop Entry]
      Type=X-GNOME-Metatheme
      Name=matugen-a
      Comment=Matugen Dynamic Theme A
      Encoding=UTF-8

      [X-GNOME-Metatheme]
      GtkTheme=matugen-a
      IconTheme=Papirus-Dark
    '';

    xdg.dataFile."themes/matugen-b/gtk-3.0/gtk.css".text = ''
      @import url("resource:///org/gtk/libgtk/theme/Adwaita/gtk-contained-dark.css");
      @import url("file://${config.home.homeDirectory}/.cache/matugen/colors-gtk.css");
    '';
    xdg.dataFile."themes/matugen-b/gtk-4.0/gtk.css".text = ''
      @import url("file://${config.home.homeDirectory}/.cache/matugen/colors-gtk.css");
    '';
    xdg.dataFile."themes/matugen-b/index.theme".text = ''
      [Desktop Entry]
      Type=X-GNOME-Metatheme
      Name=matugen-b
      Comment=Matugen Dynamic Theme B
      Encoding=UTF-8

      [X-GNOME-Metatheme]
      GtkTheme=matugen-b
      IconTheme=Papirus-Dark
    '';

    # Legacy & Flatpak / user icon & theme compatibility
    home.file.".themes/matugen-a".source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.local/share/themes/matugen-a";
    home.file.".themes/matugen-b".source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.local/share/themes/matugen-b";
    home.file.".icons/Papirus-Dark".source = "${pkgs.papirus-icon-theme}/share/icons/Papirus-Dark";
    home.file.".icons/Papirus".source = "${pkgs.papirus-icon-theme}/share/icons/Papirus";
    xdg.dataFile."icons/Papirus-Dark".source = "${pkgs.papirus-icon-theme}/share/icons/Papirus-Dark";
    xdg.dataFile."icons/Papirus".source = "${pkgs.papirus-icon-theme}/share/icons/Papirus";

    # Anki matugen theme addon integration
    home.file.".local/share/Anki2/addons21/matugen".source = config.lib.file.mkOutOfStoreSymlink "${dotfiles}/anki/addons21/matugen";

    # symlink ~/.config entries owned by the theming feature to the repo trees
    xdg.configFile = {
      pcmanfm-qt.source = config.lib.file.mkOutOfStoreSymlink "${dotfiles}/pcmanfm-qt";
      matugen.source = config.lib.file.mkOutOfStoreSymlink "${dotfiles}/matugen";
      dusky_sites.source = config.lib.file.mkOutOfStoreSymlink "${dotfiles}/dusky_sites";
      "gtk-3.0".source = config.lib.file.mkOutOfStoreSymlink "${dotfiles}/gtk-3.0";
      "gtk-4.0".source = config.lib.file.mkOutOfStoreSymlink "${dotfiles}/gtk-4.0";
    };
  };
}