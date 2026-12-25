{
  flake.modules.nixos.core = { config, pkgs, ... }:
    {
      networking.hostName = config.my.host.name;
      time.timeZone = "America/Vancouver";
      i18n.defaultLocale = "en_CA.UTF-8";

      # Allow unfree packages, necessary for steam and NVIDIA drivers
      nixpkgs.config.allowUnfree = true;

      nix.settings = {
        substituters = [
          "https://cache.nixos.org"
          # CachyOS binary cache (migrated per xddxdd/nix-cachyos-kernel#110)
          "https://cache.lantian.pub/lantian"
        ];
        trusted-public-keys = [
          "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
          "lantian:WVGO7vsRMSEN+h7Lp7kv6SAmrkEXgUGbbXm7jMDjBuQ="
        ];
        experimental-features = [ "nix-command" "flakes" ];
        auto-optimise-store = true;
      };

      # Polkit authentication agent / privilege escalation support
      security.polkit.enable = true;

      # Define a user account. Don't forget to set a password with 'passwd'.
      users.users.${config.my.user.name} = {
        isNormalUser = true;
        linger = true;
        shell = pkgs.zsh;
        initialPassword = "changeme";
        extraGroups = [ "wheel" "video" "audio" "networkmanager" "i2c" ];
        packages = with pkgs; [
          tree
        ];
      };

      security.sudo.extraRules = [
        {
          users = [ config.my.user.name ];
          commands = [
            { command = "/run/current-system/sw/bin/nixos-rebuild"; options = [ "NOPASSWD" ]; }
          ];
        }
      ];

      # Set Neovim as the system-wide default editor (without NixOS programs.neovim wrapper,
      # which overrides ~/.config/nvim/init.lua)
      programs.nano.defaultEditor = false;
      environment.variables = {
        EDITOR = "nvim";
        VISUAL = "nvim";
      };

      # Base CLI utilities that don't belong to a single feature module
      # (Neovim is provided declaratively with plugins via modules/features/shell.nix)
      environment.systemPackages = with pkgs; [
        vim
        wget
        git
        psmisc
        jq
        dua
        yt-dlp
        rclone
        (python3.withPackages (ps: with ps; [
          numpy
          onnxruntime
          pillow
        ]))
      ];

      # Cap systemd crash coredumps so /var/lib/systemd/coredump never piles up
      systemd.coredump.settings.Coredump = {
        MaxUse = "256M";
      };

      # Run unpatched dynamically linked binaries (e.g. Antigravity plugin CLIs like gdocs/gsheets)
      programs.nix-ld.enable = true;

      programs.nh = {
        enable = true;
        flake = config.my.user.dotfilesDir;
        clean = {
          enable = true;
          extraArgs = "--keep-since 7d --keep 3";
        };
      };

      # This option defines the first version of NixOS you have installed on this particular machine,
      # and is used to maintain compatibility with application data (e.g. databases) created on older NixOS versions.
      # Do NOT change this value unless you have manually inspected all the changes it would make to your configuration.
      system.stateVersion = "26.05";
    };

  flake.modules.homeManager.core = { config, pkgs, ... }:
    {
      home.username = config.my.user.name;
      home.homeDirectory = "/home/${config.my.user.name}";
      home.stateVersion = "26.05";
      # Both nixpkgs (nixos-unstable) and home-manager (master) track unstable,
      # but nixos-unstable bumps its release number a few days before home-manager's release.json.
      home.enableNixpkgsReleaseCheck = false;

      programs.zsh.shellAliases = {
        btw = "echo i use nixos btw";
        nrs = "sudo nixos-rebuild switch --flake \"${config.my.user.dotfilesDir}#$(hostname)\"";
        nrsu = "sudo nixos-rebuild switch --flake \"${config.my.user.dotfilesDir}#$(hostname)\" --upgrade";
        sncgd = "sudo nix-collect-garbage -d";
        ncg = "nix-collect-garbage";
      };

      home.packages = with pkgs; [
        obsidian
        _7zz
      ];

      home.sessionVariables = {
        EDITOR = "nvim";
        VISUAL = "nvim";
      };
    };
}