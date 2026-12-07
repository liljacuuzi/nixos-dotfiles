{ config, pkgs, lib, inputs, ... }: 
let
  dotfiles = "${config.home.homeDirectory}/nixos-dotfiles/config";
  create_symlink = path: config.lib.file.mkOutOfStoreSymlink path;
  configs = {
    awesome = "awesome";
    rofi = "rofi";
    pcmanfm-qt = "pcmanfm-qt";
    alacritty = "alacritty";
    nvim = "nvim";
    picom = "picom";
    oxwm = "oxwm";
    st = "st";
    dunst = "dunst";
    btop = "btop";
    "bat/config" = "bat/config";
    "yazi/keymap.toml" = "yazi/keymap.toml";
    "yazi/yazi.toml" = "yazi/yazi.toml";
    matugen = "matugen";
    dusky_sites = "dusky_sites";
    "gtk-3.0" = "gtk-3.0";
    "gtk-4.0" = "gtk-4.0";
    "greenclip.toml" = "greenclip.toml";
  };

  matugenfox-src = pkgs.fetchFromGitHub {
    owner = "Ubaidullah-Web-Dev";
    repo = "MatugenFox";
    rev = "1eb7365ff03c859a5be18f422e2b630e4a248ab9";
    hash = "sha256-+sDvETSmJLrLNY6jnHNpUeScC+H3Brbhc+DE2lJn1cM=";
  };

  matugenfox-native = pkgs.stdenv.mkDerivation {
    pname = "matugenfox-native";
    version = "unstable-2026-07-28";
    src = matugenfox-src;
    dontBuild = true;
    installPhase = ''
      mkdir -p $out/bin $out/share/matugenfox/websites $out/lib/mozilla/native-messaging-hosts

      cp matugenfox_host.py $out/share/matugenfox/matugenfox_host.py
      substituteInPlace $out/share/matugenfox/matugenfox_host.py \
        --replace-fail \
          "(\"Firefox\",   os.path.join(home, '.mozilla', 'firefox'))," \
          "(\"Firefox (XDG)\", os.path.join(home, '.config', 'mozilla', 'firefox')), (\"Firefox\", os.path.join(home, '.mozilla', 'firefox')),"
      cp "Website Templates/"*.css $out/share/matugenfox/websites/

      printf '#!%s\nexec %s/bin/python3 %s/share/matugenfox/matugenfox_host.py "$@"\n' \
        "${pkgs.runtimeShell}" "${pkgs.python3}" "$out" > $out/bin/matugenfox-host
      chmod +x $out/bin/matugenfox-host

      cat > $out/lib/mozilla/native-messaging-hosts/matugenfox.json <<EOF
      {
        "name": "matugenfox",
        "description": "MatugenFox native messaging host for dynamic Material You Firefox theming",
        "path": "$out/bin/matugenfox-host",
        "type": "stdio",
        "allowed_extensions": [ "matugenfox@ubaid.com" ]
      }
      EOF
    '';
  };

  matugen-chrome-native = pkgs.stdenvNoCC.mkDerivation {
    pname = "matugen-chrome-native";
    version = "1.0.0";
    src = ./config/chrome/matugen-host;
    dontBuild = true;
    installPhase = ''
      mkdir -p $out/bin $out/share/matugen-chrome
      cp matugen_chrome_host.py $out/share/matugen-chrome/matugen_chrome_host.py
      printf '#!%s\nexec %s/bin/python3 %s/share/matugen-chrome/matugen_chrome_host.py "$@"\n' \
        "${pkgs.runtimeShell}" "${pkgs.python3}" "$out" > $out/bin/matugen-chrome-host
      chmod +x $out/bin/matugen-chrome-host
    '';
  };

  material-theme-steam = pkgs.stdenvNoCC.mkDerivation {
    pname = "steam-material-theme";
    version = "1.5.22";
    src = pkgs.fetchFromGitHub {
      owner = "kuska1";
      repo = "Material-Theme";
      rev = "0773d675851369f1bae2277749787079f2b9cea8";
      hash = "sha256-iTgLI8j8UNY0yOUMFF4EZAbShpwSGVEf8zKOoHhsovM=";
    };
    dontBuild = true;
    installPhase = ''
      mkdir -p $out
      cp -r . $out/
      # Leave css/main/colors/matugen.css unmanaged so matugen writes it directly
      rm -f $out/css/main/colors/matugen.css
    '';
  };
in
  {
    imports = [
      inputs.wnpcli.homeManagerModules.wnpcli
      ./scripts/notify.nix
      ./modules/neovim.nix
      ./modules/suckless.nix
      ./modules/koharu.nix
      ./modules/browse.nix
      ./modules/t3code.nix
    ];
  home.username = "smalldog";
  home.homeDirectory = "/home/smalldog";
  home.stateVersion = "26.05";
  # Both nixpkgs (nixos-unstable) and home-manager (master) track unstable,
  # but nixos-unstable bumps its release number a few days before home-manager's release.json.
  home.enableNixpkgsReleaseCheck = false;
    
  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;

    shellAliases = {
      btw = "echo i use nixos btw";
      nrs = "sudo nixos-rebuild switch --flake \"$HOME/nixos-dotfiles#nixos-laptop\"";
      nrsu = "sudo nixos-rebuild switch --flake \"$HOME/nixos-dotfiles#nixos-laptop\" --upgrade";
      sncgd = "sudo nix-collect-garbage -d";
      ncg = "nix-collect-garbage";
      displaypowersave = "PANEL=$(xrandr | awk '/eDP.*connected/ {print $1; exit}'); xrandr --output \"\${PANEL:-eDP-1}\" --mode 1920x1200 --rate 60 && (test -f ~/.fehbg && ~/.fehbg || feh --bg-scale ~/nixos-dotfiles/walls/1920x1200p/tokyo-text.png)";
      displaybalanced = "PANEL=$(xrandr | awk '/eDP.*connected/ {print $1; exit}'); xrandr --output \"\${PANEL:-eDP-1}\" --mode 2560x1600 --rate 60 && (test -f ~/.fehbg && ~/.fehbg || feh --bg-scale ~/nixos-dotfiles/walls/2560x1600p/tokyo-text.png)";
      displayperformance = "PANEL=$(xrandr | awk '/eDP.*connected/ {print $1; exit}'); xrandr --output \"\${PANEL:-eDP-1}\" --mode 2560x1600 --rate 165 && (test -f ~/.fehbg && ~/.fehbg || feh --bg-scale ~/nixos-dotfiles/walls/2560x1600p/tokyo-text.png)";
      gamma = "xrandr --output eDP-1 --brightness";

      # restore nvim shellAliases
      vi = "nvim";
      vim = "nvim";

      # printing support
      cups-start  = "sudo systemctl start cups.socket cups.service && echo 'CUPS active'";
      cups-stop   = "sudo systemctl stop cups.service cups.socket && echo 'CUPS stopped'";
      cups-status = "systemctl status cups.service";

      # on-demand remote & sync services (ollama pattern: not started at boot or on AC plug-in)
      remote-start    = "sudo systemctl start tailscaled.service rustdesk.service && systemctl --user start antigravity-cli-daemon.service agy-acp.service t3code.service && echo 'Remote stack active (tailscale + rustdesk + t3code + acp + agy)'";
      remote-stop     = "systemctl --user stop t3code.service agy-acp.service antigravity-cli-daemon.service; sudo systemctl stop rustdesk.service tailscaled.service && echo 'Remote stack stopped'";
      t3-start        = "systemctl --user start t3code.service && echo 'T3 Code server active (https://nixos-laptop.tail900a7d.ts.net — run t3-pair for iPhone QR)'";
      t3-stop         = "systemctl --user stop t3code.service && echo 'T3 Code server stopped'";
      t3-pair         = "t3 pair --tailscale";
      t3-status       = "systemctl --user status t3code.service --no-pager";
      acp-start       = "systemctl --user start agy-acp.service && echo 'AGY ACP WebSocket bridge active (ws://<tailscale-ip>:8765)'";
      acp-stop        = "systemctl --user stop agy-acp.service && echo 'AGY ACP WebSocket bridge stopped'";
      tailscale-start = "sudo systemctl start tailscaled.service && echo 'Tailscale active'";
      tailscale-stop  = "sudo systemctl stop tailscaled.service && echo 'Tailscale stopped'";
      syncthing-start = "sudo systemctl start syncthing.service && echo 'Syncthing active'";
      syncthing-stop  = "sudo systemctl stop syncthing.service && echo 'Syncthing stopped'";
      # battery conservation
      batenable = "sudo legion_cli --donotexpecthwmon batteryconservation-enable";
      batdisable = "sudo legion_cli --donotexpecthwmon batteryconservation-disable";
      batstatus = "sudo legion_cli --donotexpecthwmon batteryconservation-status";

      # Matugen theme switch shortcut
      themeswitch = "$HOME/nixos-dotfiles/scripts/theme-switch.sh";
      yazi = "$HOME/nixos-dotfiles/scripts/yazi-matugen.sh";

      # Colorized shell output
      ls = "ls --color=auto";
      ll = "ls -lh --color=auto";
      la = "ls -la --color=auto";
      l = "ls -CF --color=auto";
      grep = "grep --color=auto";
      diff = "diff --color=auto";
      # tool for calling the version of firefox that can be remotely controlled by ai agents
      firefox-mcp = "firefox --marionette --remote-debugging-port";
      # tool for launching a dedicated Chrome profile that agy / browse (--auto-connect) can attach to
      chrome-debug = "google-chrome --remote-debugging-port=9222 --remote-allow-origins=chrome-extension://eehocofokmabjeilfekfljabopnoakch --user-data-dir=\"$HOME/.config/google-chrome-debug\"";
    };

    initContent = ''
      # Apply matugen Material You colors to every newly spawned terminal/shell
      [ -f "$HOME/.cache/matugen/sequences" ] && cat "$HOME/.cache/matugen/sequences"
      [ -f "$HOME/.cache/matugen/fzf-colors.sh" ] && . "$HOME/.cache/matugen/fzf-colors.sh"
      export BAT_THEME="Matugen"

      # Distinct file and directory colors using terminal ANSI palette
      export LS_COLORS='rs=0:di=01;34:ln=01;36:mh=00:pi=40;33:so=01;35:do=01;35:bd=40;33;01:cd=40;33;01:or=40;31;01:mi=00:su=37;41:sg=30;43:ca=00:tw=30;42:ow=34;42:st=37;44:ex=01;32:*.tar=01;31:*.tgz=01;31:*.zip=01;31:*.zst=01;31:*.7z=01;31:*.rar=01;31:*.gz=01;31:*.bz2=01;31:*.xz=01;31:*.png=01;35:*.jpg=01;35:*.jpeg=01;35:*.webp=01;35:*.gif=01;35:*.svg=01;35:*.bmp=01;35:*.ico=01;35:*.mp4=01;33:*.mkv=01;33:*.webm=01;33:*.avi=01;33:*.mov=01;33:*.mp3=00;36:*.flac=00;36:*.wav=00;36:*.ogg=00;36:*.m4a=00;36:*.opus=00;36:*.nix=01;36:*.lua=01;34:*.sh=01;32:*.bash=01;32:*.zsh=01;32:*.py=01;32:*.rs=01;31:*.go=01;36:*.c=01;33:*.h=01;33:*.cpp=01;33:*.js=01;33:*.ts=01;34:*.json=00;33:*.toml=00;33:*.yaml=00;33:*.yml=00;33:*.conf=00;36:*.rasi=00;36:*.pdf=01;31:*.md=01;37:*.txt=00;37:*~=00;90:*.bak=00;90:*.tmp=00;90:*.swp=00;90:*.lock=00;90:'
      zstyle ':completion:*' list-colors "''${(s.:.)LS_COLORS}"

      PROMPT='%(!.%K{red}.%K{green})%F{black} %n %K{blue}%(!.%F{red}.%F{green})%F{black} %~ %k%F{blue}%f '

      setopt PROMPT_SUBST
      autoload -Uz vcs_info add-zsh-hook
      zmodload zsh/parameter 2>/dev/null || true
      zstyle ':vcs_info:*' enable git
      zstyle ':vcs_info:git:*' formats '%b'
      zstyle ':vcs_info:git:*' actionformats '%b|%a'

      # Powerline-styled RPROMPT: [✘ Exit] [Jobs] [Time ≥3s] [Nix] [ Git (green=clean, yellow=dirty)]
      _rprompt_seg() {
        local bg="$1" fg="$2" text="$3"
        if [[ -n "$_rp_prev_bg" ]]; then
          _rp+="%K{''${_rp_prev_bg}}%F{''${bg}}"
        else
          _rp+="%k%F{''${bg}}"
        fi
        _rp+="%K{''${bg}}%F{''${fg}} ''${text} "
        _rp_prev_bg="$bg"
      }

      _prompt_preexec() { timer=''${timer:-$SECONDS} }
      _prompt_precmd() {
        local last_status=$?
        local cmd_secs=0
        if [[ -n "''${timer:-}" ]]; then
          cmd_secs=$(( SECONDS - timer ))
          unset timer
        fi

        vcs_info
        local _rp="" _rp_prev_bg=""

        (( last_status != 0 )) && _rprompt_seg red black "✘ ''${last_status}"
        (( ''${#jobstates} > 0 )) && _rprompt_seg magenta black "''${#jobstates}j"
        (( cmd_secs >= 3 )) && _rprompt_seg cyan black "''${cmd_secs}s"
        [[ -n "''${IN_NIX_SHELL:-}" ]] && _rprompt_seg blue black "nix"

        if [[ -n "''${vcs_info_msg_0_:-}" ]]; then
          local git_bg="green" git_marks="" git_porcelain=""
          git_porcelain="$(git status --porcelain 2>/dev/null)"
          if [[ -n "$git_porcelain" ]]; then
            git_bg="yellow"
            [[ "$git_porcelain" == *$'\n'[MADRC]* || "$git_porcelain" == [MADRC]* ]] && git_marks+="+"
            [[ "$git_porcelain" == *$'\n'?[MD]* || "$git_porcelain" == ?[MD]* || "$git_porcelain" == *$'\n'\?\?* || "$git_porcelain" == \?\?* ]] && git_marks+="*"
          fi
          _rprompt_seg "$git_bg" black " ''${vcs_info_msg_0_}''${git_marks:+ ''${git_marks}}"
        fi

        RPROMPT="''${_rp:+''${_rp}%k%f}"
      }
      add-zsh-hook preexec _prompt_preexec
      add-zsh-hook precmd _prompt_precmd
    '';
  };

  home.packages = with pkgs; [
    bat
    rofi-power-menu
    localsend
    rofi
    haskellPackages.greenclip
    imagemagick
    google-chrome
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
    # Pin Obsidian 1.15.1 to Electron 43 (upstream ships 43.8.9); nixpkgs's default
    # Electron 45 breaks Obsidian's app:// onBeforeRequest handler for Web Workers.
    (obsidian.override { electron = electron_43; })
    anki
    lutris
    wineWow64Packages.stagingFull
    _7zz
    # antigravity-cli
    inputs.antigravity-nix.packages.${pkgs.stdenv.hostPlatform.system}.google-antigravity-cli
    matugen
    xdotool
    xsettingsd
    glib
    gsettings-desktop-schemas
    firefox-devtools-mcp
    playerctl
  ];

  home.sessionVariables = {
    QT_QPA_PLATFORMTHEME = "qt5ct";
    EDITOR = "nvim";
    VISUAL = "nvim";
  };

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

  # Track active MPRIS media player (Firefox, mpv, etc.) for playerctl
  services.playerctld.enable = true;

  # WebNowPlaying CLI daemon (bridges Firefox WebNowPlaying extension for Loop/Shuffle)
  programs.wnpcli = {
    enable = true;
    service.enable = true;
  };

  # Broadcast GTK & icon theme to running X11 apps via xsettings
  services.xsettingsd = {
    enable = true;
    settings = { };
  };

  # X11 clipboard history daemon for Rofi clipboard applet
  systemd.user.services.greenclip = {
    Unit = {
      Description = "Greenclip X11 clipboard manager daemon";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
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

  systemd.user.services.xsettingsd.Service.ExecStart = lib.mkForce "${pkgs.xsettingsd}/bin/xsettingsd -c %h/.config/xsettingsd/xsettingsd.conf";

  # Declarative Antigravity remote-control daemon (on-demand via remote-start / remote-stop; stopped by battery-mode if left running)
  systemd.user.services.antigravity-cli-daemon = {
    Unit = {
      Description = "antigravity remote-control daemon";
      After = [ "network.target" ];
      StartLimitIntervalSec = 0;
    };
    Service = {
      Type = "simple";
      ExecStart = "${inputs.antigravity-nix.packages.${pkgs.stdenv.hostPlatform.system}.google-antigravity-cli}/bin/agy remote-control serve";
      Restart = "on-failure";
      RestartSec = "10s";
      RestartPreventExitStatus = 3;
      TimeoutStopSec = "30s";
      StandardOutput = "journal";
      StandardError = "journal";
    };
  };

  # Declarative Antigravity ACP WebSocket bridge for Agmente iOS over Tailscale
  # (on-demand via acp-start / remote-start / Rofi; stopped by battery-mode if left running;
  # port 8765 is reachable over trusted tailscale0 and blocked on public Wi-Fi).
  systemd.user.services.agy-acp = {
    Unit = {
      Description = "Antigravity ACP WebSocket bridge (stdio-to-ws on :8765)";
      After = [ "network.target" ];
      StartLimitIntervalSec = 0;
    };
    Service = {
      Type = "simple";
      WorkingDirectory = "%h";
      Environment = [
        "PATH=%h/.gemini/antigravity-cli/bin:/run/wrappers/bin:/etc/profiles/per-user/smalldog/bin:/run/current-system/sw/bin"
      ];
      ExecStart = "${pkgs.nodejs}/bin/npx --yes @rebornix/stdio-to-ws@0.2.0 --persist --grace-period 604800 --port 8765 \"${inputs.antigravity-nix.packages.${pkgs.stdenv.hostPlatform.system}.google-antigravity-cli}/bin/agy acp\"";
      Restart = "on-failure";
      RestartSec = "5s";
      TimeoutStopSec = "15s";
      StandardOutput = "journal";
      StandardError = "journal";
    };
  };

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
  home.file.".themes/matugen-a".source = create_symlink "${config.home.homeDirectory}/.local/share/themes/matugen-a";
  home.file.".themes/matugen-b".source = create_symlink "${config.home.homeDirectory}/.local/share/themes/matugen-b";
  home.file.".icons/Papirus-Dark".source = "${pkgs.papirus-icon-theme}/share/icons/Papirus-Dark";
  home.file.".icons/Papirus".source = "${pkgs.papirus-icon-theme}/share/icons/Papirus";
  xdg.dataFile."icons/Papirus-Dark".source = "${pkgs.papirus-icon-theme}/share/icons/Papirus-Dark";
  xdg.dataFile."icons/Papirus".source = "${pkgs.papirus-icon-theme}/share/icons/Papirus";

  # Anki matugen theme addon integration
  home.file.".local/share/Anki2/addons21/matugen".source = create_symlink "${dotfiles}/anki/addons21/matugen";

  # Steam Millennium Material-Theme (static assets symlinked; matugen.css left writable for live updates)
  xdg.dataFile."Steam/millennium/themes/Material-Theme" = {
    source = material-theme-steam;
    recursive = true;
  };

  # Declarative Matugen Chrome MV3 extension (load unpacked from ~/.local/share/matugen-chrome)
  xdg.dataFile."matugen-chrome".source = create_symlink "${dotfiles}/chrome/matugen-extension";

  # symlink ~/.config to ~/nixos-dotfiles/config/, plus dynamic Yazi, Bat & Firefox M3 themes
  xdg.configFile = (builtins.mapAttrs (name: subpath: {
    source = create_symlink "${dotfiles}/${subpath}";
  }) configs) // {
    "yazi/theme.toml".source = create_symlink "${config.home.homeDirectory}/.cache/matugen/yazi-theme.toml";
    "bat/themes/Matugen.tmTheme".source = create_symlink "${config.home.homeDirectory}/.cache/matugen/bat.tmTheme";
    "mozilla/firefox/wkv3fy19.default/chrome/userChrome.css".source = create_symlink "${dotfiles}/firefox/userChrome.css";
    "mozilla/firefox/wkv3fy19.default/chrome/userContent.css".source = create_symlink "${dotfiles}/firefox/userContent.css";
    "mozilla/firefox/wkv3fy19.default/chrome/matugen-colors.css".source = create_symlink "${config.home.homeDirectory}/.config/matugen/generated/firefox_websites.css";
    "google-chrome/NativeMessagingHosts/matugen_chrome.json".text = builtins.toJSON {
      name = "matugen_chrome";
      description = "Matugen Chrome native messaging host for live Material You website theming";
      path = "${matugen-chrome-native}/bin/matugen-chrome-host";
      type = "stdio";
      allowed_origins = [ "chrome-extension://cdpnbdmddbapmakcheeonlehdmgjnpop/" ];
    };
  };

 programs.firefox = {
  enable = true;
  nativeMessagingHosts = [ matugenfox-native ];

  policies = {
    Preferences = {
      "toolkit.legacyUserProfileCustomizations.stylesheets" = {
        Value = true;
        Status = "default";
      };
      "svg.context-properties.content.enabled" = {
        Value = true;
        Status = "default";
      };
      "media.hardwaremediakeys.enabled" = {
        Value = true;
        Status = "default";
      };
    };
    ExtensionSettings = {
      # keep your existing extensions
      "uBlock0@raymondhill.net" = {
        install_url = "https://addons.mozilla.org/firefox/downloads/latest/ublock-origin/latest.xpi";
        installation_mode = "force_installed";
      };
      "addon@darkreader.org" = {
        install_url = "https://addons.mozilla.org/firefox/downloads/latest/addon@darkreader.org/latest.xpi";
        installation_mode = "force_installed";
      };
      "matugenfox@ubaid.com" = {
        install_url = "https://addons.mozilla.org/firefox/downloads/latest/matugenfox/latest.xpi";
        installation_mode = "force_installed";
      };
      "{64b2c525-24ed-4c05-aed1-95ff9e6cef70}" = {
        install_url = "https://addons.mozilla.org/firefox/downloads/latest/webnowplaying/latest.xpi";
        installation_mode = "force_installed";
      };
      "{aecec67f-0d10-4fa7-b7c7-609a2db280cf}" = {
        install_url = "https://addons.mozilla.org/firefox/downloads/latest/violentmonkey/latest.xpi";
        installation_mode = "force_installed";
      };
      "pywalfox@frewacom.org" = {
        installation_mode = "blocked";
      };
    };
  };
  };   
  
  programs.autorandr = {
    enable = true;
    hooks = {
      postswitch = {
        "wallpaper" = "test -f ~/.fehbg && ~/.fehbg || ${pkgs.feh}/bin/feh --bg-scale ~/nixos-dotfiles/walls/2560x1600p/tokyo-text.png";
      };
    };
profiles = {
    mobile = {
      fingerprint = {
        "eDP-1" = "00ffffffffffff00148f15340000000019230104b521147803d045ae513cbc230b505400000001010101010101010101010101010101000000100000000000000000000000000000000000fd0c30a52e2f52010a202020202020000000fe0045444f2053480a202020202020000000fc004546323551424136332e450a2002f9702079020020001738ec1115340000000019190b4546323551424136332e4521001dd50c0508000a400600ee2a51bee3bb35020b024554ee5f4c6492092378260009040000000000400000220028b27d0c85ff099f0007001f003f06df00c3800700b27d0c05ff099f0007001f003f06570d3b8d07000000000000000000439070207900002b000c27003ca400002700303b00002e00060044ee5f5364810015741a0000030330a500a08f016b02a5000000008d00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000004d90";  # from `autorandr --fingerprint`
      };
      config = {
        "eDP-1" = {
          enable = true;
          primary = true;
          mode = "2560x1600";
          position = "0x0";
          rate = "165";  # or whatever your panel reports
        };
      };
    };
    docked = {
      fingerprint = {
        "eDP-1" = "00ffffffffffff00148f15340000000019230104b521147803d045ae513cbc230b505400000001010101010101010101010101010101000000100000000000000000000000000000000000fd0c30a52e2f52010a202020202020000000fe0045444f2053480a202020202020000000fc004546323551424136332e450a2002f9702079020020001738ec1115340000000019190b4546323551424136332e4521001dd50c0508000a400600ee2a51bee3bb35020b024554ee5f4c6492092378260009040000000000400000220028b27d0c85ff099f0007001f003f06df00c3800700b27d0c05ff099f0007001f003f06570d3b8d07000000000000000000439070207900002b000c27003ca400002700303b00002e00060044ee5f5364810015741a0000030330a500a08f016b02a5000000008d00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000004d90";
        "HDMI-1-0" = "00ffffffffffff001e6d555b01010101011a010380301b78ea3135a5554ea1260c5054a54b00714f81809500b300a9c0810081c09040023a801871382d40582c4500e00e1100001e000000fd00384b1e5512000a202020202020000000fc004c472046554c4c2048440a2020000000ff000a202020202020202020202020016102031bf14890040301121f1013230907078301000065030c001000023a801871382d40582c4500e00e1100001e2a4480a07038274030203500e00e1100001e011d007251d01e206e285500e00e1100001e8c0ad08a20e02d10103e9600e00e11000018000000000000000000000000000000000000000000000000000000004b";
      };
      config = {
        "eDP-1" = {
          enable = true;
          primary = true;
          mode = "2560x1600";
          position = "0x0";
        };
        "HDMI-1-0" = {
          enable = true;
          mode = "1920x1080";
          position = "2560x0";  # right of laptop
        };
      };
    };
  };
};

  # automatic git signing
  services.ssh-agent.enable = true;

  # Persistent terminal multiplexer for remote SSH/Mosh agy sessions
  programs.tmux = {
    enable = true;
    mouse = true;
    escapeTime = 0;
    baseIndex = 1;
    historyLimit = 50000;
    focusEvents = true;
    terminal = "tmux-256color";
    extraConfig = ''
      set -ag terminal-overrides ",st-256color:RGB,xterm-256color:RGB,tmux-256color:RGB"
      set -g renumber-windows on
      set -g set-clipboard on
      set -g allow-passthrough on
      if-shell '[ -f "$HOME/.cache/matugen/tmux-colors.conf" ]' 'source-file "$HOME/.cache/matugen/tmux-colors.conf"'
    '';
  };

  programs.ssh = {
    enable = true;
    # Fixes the 'enableDefaultConfig' warning
    enableDefaultConfig = false;

    # Fixes the 'matchBlocks' -> 'settings' deprecation warning
    settings = {
      "github.com" = {
        hostname = "github.com";
        user = "git";
        identityFile = "~/.ssh/id_ed25519"; 
      };
    };
  };

  programs.git = {
    enable = true;
    # Fixes 'userName', 'userEmail', and 'extraConfig' deprecation warnings
    settings = {
      user = {
        name = "liljacuuzi";
        email = "gurjotb81@gmail.com";
        signingkey = "~/.ssh/id_ed25519.pub";
      };
      gpg.format = "ssh";
      commit.gpgsign = true;
    };
  };
}
