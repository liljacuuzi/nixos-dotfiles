{ config, pkgs, lib, inputs, ... }: 
let
  dotfiles = "${config.home.homeDirectory}/nixos-dotfiles/config";
  create_symlink = path: config.lib.file.mkOutOfStoreSymlink path;
  configs = {
    awesome = "awesome";
    rofi = "rofi";
    pcmanfm-qt = "pcmanfm-qt";
    nvim = "nvim";
    picom = "picom";
    oxwm = "oxwm";
    dunst = "dunst";
    "bat/config" = "bat/config";
    "yazi/keymap.toml" = "yazi/keymap.toml";
    "yazi/yazi.toml" = "yazi/yazi.toml";
    matugen = "matugen";
    dusky_sites = "dusky_sites";
    "gtk-3.0" = "gtk-3.0";
    "gtk-4.0" = "gtk-4.0";
    "greenclip.toml" = "greenclip.toml";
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
      ./scripts/notify.nix
      ./modules/_legacy/neovim.nix
      ./modules/_legacy/koharu.nix
      ./modules/_legacy/t3code.nix
    ];
  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;

    shellAliases = {
      # restore nvim shellAliases
      vi = "nvim";
      vim = "nvim";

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
    lutris
    wineWow64Packages.stagingFull
    # antigravity-cli
    inputs.antigravity-nix.packages.${pkgs.stdenv.hostPlatform.system}.google-antigravity-cli
    matugen
    xdotool
    xsettingsd
    glib
    gsettings-desktop-schemas
  ];

  home.sessionVariables = {
    QT_QPA_PLATFORMTHEME = "qt5ct";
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

  # symlink ~/.config to ~/nixos-dotfiles/config/, plus dynamic Yazi, Bat & Firefox M3 themes
  xdg.configFile = (builtins.mapAttrs (name: subpath: {
    source = create_symlink "${dotfiles}/${subpath}";
  }) configs) // {
    "yazi/theme.toml".source = create_symlink "${config.home.homeDirectory}/.cache/matugen/yazi-theme.toml";
    "bat/themes/Matugen.tmTheme".source = create_symlink "${config.home.homeDirectory}/.cache/matugen/bat.tmTheme";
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
