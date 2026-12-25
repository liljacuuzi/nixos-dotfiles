{
  flake.modules.nixos.shell = { config, ... }:

  {
    # Enable Zsh system-wide (registers in /etc/shells and sets up /etc/zshrc & /etc/zprofile)
    programs.zsh.enable = true;

    # Create ~/.ssh with strict user ownership BEFORE sops-install-secrets runs
    # (setupSecrets runs in activationScripts ahead of systemd-tmpfiles).
    system.activationScripts.ensureUserSshDir = {
      deps = [ "users" "groups" ];
      text = ''
        install -d -m 0700 -o "${config.my.user.name}" -g users "/home/${config.my.user.name}/.ssh"
      '';
    };
    system.activationScripts.setupSecrets.deps = [ "ensureUserSshDir" ];
    systemd.tmpfiles.rules = [
      "d /home/${config.my.user.name}/.ssh 0700 ${config.my.user.name} users -"
    ];

    # Declarative SSH private/secondary keys decrypted offline from secrets/common.yaml
    sops.secrets."ssh/id_ed25519" = {
      sopsFile = ../../secrets/common.yaml;
      owner = config.my.user.name;
      group = "users";
      mode = "0600";
      path = "/home/${config.my.user.name}/.ssh/id_ed25519";
    };
    sops.secrets."ssh/secondary_ed25519" = {
      sopsFile = ../../secrets/common.yaml;
      owner = config.my.user.name;
      group = "users";
      mode = "0600";
      path = "/home/${config.my.user.name}/.ssh/id_ed25519_secondary";
    };
    sops.secrets."ssh/secondary_ed25519_pub" = {
      sopsFile = ../../secrets/common.yaml;
      owner = config.my.user.name;
      group = "users";
      mode = "0644";
      path = "/home/${config.my.user.name}/.ssh/id_ed25519_secondary.pub";
    };
  };

  flake.modules.homeManager.shell = { config, pkgs, ... }:

  let
    matugen-nvim = pkgs.vimUtils.buildVimPlugin {
      pname = "matugen-nvim";
      version = "2026-11-02";
      src = pkgs.fetchFromGitHub {
        owner = "Senal-D-A-Gunaratna";
        repo = "matugen.nvim";
        rev = "8e42f63f9da5013f824a3bef106d4863b844377f";
        hash = "sha256-GcxtY4IFgr5W1/ICquM6gnNQVB6yOQOmicsknwms3/c=";
      };
    };

    better-indent-support-for-php-with-html = pkgs.vimUtils.buildVimPlugin {
      pname = "better-indent-support-for-php-with-html";
      version = "2013-05-18";
      src = pkgs.fetchFromGitHub {
        owner = "captbaritone";
        repo = "better-indent-support-for-php-with-html";
        rev = "e907f07b53dd6d6b7b2f6956cd18202ef3f26c24";
        hash = "sha256-aBSIDnypjP9g/l67N5QNrAy62hRJPkJCA5B46qAB3yc=";
      };
    };

    # Wrap Neovim with declarative Nix-managed plugins while leaving ~/.config/nvim
    # untouched (symlinked via mkOutOfStoreSymlink below for instant Lua edits).
    neovimWrapped = pkgs.wrapNeovim pkgs.neovim-unwrapped {
      configure = {
        packages.myPlugins.start = with pkgs.vimPlugins; [
          plenary-nvim
          nvim-web-devicons
          nvim-cmp
          cmp-nvim-lsp
          cmp-path
          cmp-buffer
          telescope-nvim
          harpoon2
          matugen-nvim
          tokyonight-nvim
          lualine-nvim
          nvim-highlight-colors
          vim-fugitive
          undotree
          vim-oscyank
          better-indent-support-for-php-with-html

          # HTML / web editing & formatting (non-overlapping)
          nvim-ts-autotag
          nvim-autopairs
          conform-nvim
          nvim-treesitter-parsers.html
          nvim-treesitter-parsers.css
          nvim-treesitter-parsers.markdown
        ];
      };
    };

    dotfiles = "${config.home.homeDirectory}/nixos-dotfiles/config";
    create_symlink = path: config.lib.file.mkOutOfStoreSymlink path;
    configs = {
      # Per-file/per-subdir symlinks: Noctalia (and nvim itself) write into
      # ~/.config/nvim at runtime (e.g. lua/matugen.lua), so the dir must be
      # real; only tracked entries are symlinked into the repo.
      "nvim/init.lua" = "nvim/init.lua";
      "nvim/after" = "nvim/after";
      "nvim/lua/config" = "nvim/lua/config";
      "nvim/parser" = "nvim/parser";
      "nvim/plugin" = "nvim/plugin";
      "nvim/queries" = "nvim/queries";
      "bat/config" = "bat/config";
    };
  in
  {
    programs.zsh = {
      enable = true;
      enableCompletion = true;
      autosuggestion.enable = true;
      syntaxHighlighting.enable = true;

      shellAliases = {
        # restore nvim shellAliases
        vi = "nvim";
        vim = "nvim";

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

      neovimWrapped

      # Tools required for Telescope
      ripgrep
      fd
      fzf

      # Language Servers & Formatters
      lua-language-server
      nil # nix language server
      nixpkgs-fmt # nix formatter
      vscode-langservers-extracted # html, css, json LSPs
      emmet-language-server
      prettierd # daemonized Prettier for HTML/CSS/JS/Markdown/YAML

      # Runtimes (JS/TS tooling & Jekyll --livereload preview)
      nodejs
      ruby
    ];

    # symlink ~/.config entries owned by the shell feature (nvim & bat) to the repo trees,
    # plus the dynamic Matugen bat theme
    xdg.configFile = (builtins.mapAttrs (name: subpath: {
      source = create_symlink "${dotfiles}/${subpath}";
    }) configs) // {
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

    home.file.".ssh/id_ed25519.pub".text = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJ/B5pIvwRBgo1R+LnmwbJIevpm+zxfqQGIaMhSHUNio gurjotb81@gmail.com\n";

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
  };
}
