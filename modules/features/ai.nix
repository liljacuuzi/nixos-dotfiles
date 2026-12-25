{ inputs, ... }:

{
  flake.modules.nixos.ai = { lib, config, pkgs, ... }:

  let
    basaltModelPath = "/home/${config.my.user.name}/.local/share/basalt/models/qwen4-35b-a3b-unbound/Qwen4-35B-A3B-Unbound-NVFP4-PLE-Q8_0.basalt";

    basaltPython = pkgs.python312.withPackages (ps: with ps; [
      jinja2
      markupsafe
      numpy
      pillow
      psutil
      pypdf
      pyyaml
      regex
      tqdm
    ]);

    basalt = pkgs.stdenv.mkDerivation {
      pname = "basalt";
      version = "0.11.0";

      src = pkgs.fetchurl {
        url = "https://github.com/jesdga95/basalt/releases/download/v0.11.0/basalt-v0.11.0-linux-x64.tar.gz";
        hash = "sha256-OTJQ0MIOd+ZIZ/se3BG5cD1dMdTqEpNDtQAHBRWFT9w=";
      };

      nativeBuildInputs = [
        pkgs.autoPatchelfHook
        pkgs.addDriverRunpath
        pkgs.makeWrapper
      ];

      buildInputs = [
        pkgs.stdenv.cc.cc.lib
        pkgs.cudaPackages.libcublas
      ];

      # libcuda.so.1 is supplied at runtime by the NVIDIA driver via /run/opengl-driver/lib
      autoPatchelfIgnoreMissingDeps = [ "libcuda.so.1" ];

      dontConfigure = true;
      dontBuild = true;

      installPhase = ''
        runHook preInstall
        mkdir -p "$out/share/basalt" "$out/bin"
        cp -a bin data docs serve tools pyproject.toml uv.lock LICENSE THIRD_PARTY_LICENSES "$out/share/basalt/"
        chmod +x \
          "$out/share/basalt/bin/basalt" \
          "$out/share/basalt/bin/basalt-bench" \
          "$out/share/basalt/bin/basalt-device" \
          "$out/share/basalt/bin/basalt-vision"
        runHook postInstall
      '';

      postFixup = ''
        for f in basalt basalt-bench basalt-device basalt-vision; do
          addDriverRunpath "$out/share/basalt/bin/$f"
          makeWrapper "$out/share/basalt/bin/$f" "$out/bin/$f" \
            --prefix LD_LIBRARY_PATH : "${lib.getLib pkgs.cudaPackages.libcublas}/lib:/run/opengl-driver/lib"
        done
      '';
    };

    # Optimized for RTX 5060 Laptop (8 GB VRAM, Blackwell sm_120) + 30.8 GiB RAM (<= 26 GiB total cap)
    # running nokeepai/Qwen4-35B-A3B-Unbound-Basalt v2.0 (NVFP4-PLE-Q8_0, 41.56 GiB):
    # - NVFP4 routed experts (16.88 GiB) split across VRAM (~3.7 GiB hot experts) & RAM (~13.2 GiB complement)
    # - Q8_0 PLE n-gram table streamed from NVMe via ple-io=direct (0 GiB RAM/VRAM)
    # - Elastic KV pool (kv-pool=true) up to 204800 (200K) context with kv=int8 (near-FP16 fidelity)
    # - Native DFlash 2 block drafter (default on single card) + 2026-12-07 MTP bundled inside pack
    # - resident-budget-gib=14 + ram-reserve-mib=3072 + checkpoint-pool-mib=512 fits 100% of spilled experts
    #   in RAM (0 on SSD) without over-pinning duplicate prompt-path copies, keeping total RAM <= 26 GiB
    # - CPU vision (vision=cpu via basalt-vision) keeps idle/text VRAM overhead at zero
    basaltConfig = pkgs.writeText "basalt-qwen4.json" (builtins.toJSON {
      version = 2;
      server = {
        host = "127.0.0.1";
        port = 8081;
      };
      models = [
        {
          model = basaltModelPath;
          alias = "qwen4-35b-a3b-unbound";
          gpu = 0;
          kv = "int8";
          "kv-pool" = true;
          "max-context" = 204800;
          "ple-io" = "direct";
          vision = "cpu";
          "vision-exe" = "${basalt}/share/basalt/bin/basalt-vision";
          "resident-budget-gib" = 14;
          "ram-reserve-mib" = 3072;
          "checkpoint-pool-mib" = 512;
        }
      ];
    });

    ai-control = pkgs.writeShellApplication {
      name = "ai-control";
      runtimeInputs = [
        pkgs.jq
        pkgs.curl
        pkgs.coreutils
        pkgs.gnugrep
        pkgs.gnused
        pkgs.gawk
        pkgs.systemd
        pkgs.xdg-utils
        pkgs.tailscale
        inputs.antigravity-nix.packages.${pkgs.stdenv.hostPlatform.system}.google-antigravity-cli
      ];
      text = builtins.readFile ../../scripts/ai-control.sh;
    };
  in
  {
    services.ollama = {
      enable = true;
      package = pkgs.ollama-cuda;
    };

    sops.secrets."ai/open-webui-env" = {
      sopsFile = ../../secrets/common.yaml;
      owner = "root";
      mode = "0400";
    };

    services.open-webui = {
      enable = true;
      port = 8080;
      environmentFile = config.sops.secrets."ai/open-webui-env".path;
      environment = {
        # Wire Basalt's local OpenAI-compatible server directly into Open WebUI.
        # ENABLE_PERSISTENT_CONFIG=False ensures NixOS env vars apply even when an
        # existing /var/lib/open-webui database is present.
        ENABLE_PERSISTENT_CONFIG = "False";
        ENABLE_OPENAI_API = "True";
        OPENAI_API_BASE_URL = "http://127.0.0.1:8081/v1";
        OPENAI_API_KEY = "basalt-local";
      };
    };

    # On-demand Basalt MoE inference server (Qwen4-35B-A3B Unbound v2.0 NVFP4 + Q8_0 PLE).
    # Shared by Open WebUI (:8080), OpenCode/T3 Code, qwen-task, and Koharu (:8081/v1).
    # Start manually alongside Open WebUI when needed:
    #   sudo systemctl start basalt open-webui
    systemd.services.basalt = {
      description = "Basalt local LLM server (Qwen4-35B-A3B Unbound v2.0)";
      after = [ "network.target" ];
      serviceConfig = {
        Type = "simple";
        User = config.my.user.name;
        Group = "users";
        StateDirectory = "basalt";
        WorkingDirectory = "/var/lib/basalt";
        Environment = [
          "LD_LIBRARY_PATH=${lib.getLib pkgs.cudaPackages.libcublas}/lib:/run/opengl-driver/lib"
        ];
        ExecStartPre = pkgs.writeShellScript "basalt-check-qwen4" ''
          set -euo pipefail
          if [ ! -f "${basaltModelPath}" ]; then
            echo "basalt: required Qwen4 pack not found at ${basaltModelPath}" >&2
            exit 1
          fi
          install -m 0644 "${basaltConfig}" /var/lib/basalt/basalt-qwen4.json
        '';
        ExecStart = "${basalt}/bin/basalt serve --config /var/lib/basalt/basalt-qwen4.json --python ${basaltPython}/bin/python3";
        Restart = "on-failure";
        RestartSec = "5s";
      };
    };

    environment.systemPackages = [
      basalt
      ai-control
    ];

    # Don't start these at boot: CUDA init pins the dGPU's PCIe link in D0 even
    # with no model loaded (upstream: ollama#8591). The wantedBy overrides live
    # in flake.modules.nixos.profile-laptop; start them manually when needed:
    #   sudo systemctl start basalt open-webui
    # (or `sudo systemctl start ollama open-webui` for Ollama models)

    # battery-mode stops these when unplugged (system services + the on-demand
    # user-level daemons defined further down in this module)
    my.power.batteryStopSystemServices = [
      "ollama.service"
      "basalt.service"
      "open-webui.service"
    ];
    my.power.batteryStopUserServices = [
      "antigravity-cli-daemon.service"
      "agy-acp.service"
      "t3code.service"
    ];

    # Allow qwen-task and ai-control (Noctalia AI Mission Control widget) to
    # start/stop/restart the on-demand system AI services without a sudo password.
    security.sudo.extraRules = [
      {
        users = [ config.my.user.name ];
        commands = [
          { command = "/run/current-system/sw/bin/systemctl start basalt.service"; options = [ "NOPASSWD" ]; }
          { command = "/run/current-system/sw/bin/systemctl stop basalt.service"; options = [ "NOPASSWD" ]; }
          { command = "/run/current-system/sw/bin/systemctl restart basalt.service"; options = [ "NOPASSWD" ]; }
          { command = "/run/current-system/sw/bin/systemctl start open-webui.service"; options = [ "NOPASSWD" ]; }
          { command = "/run/current-system/sw/bin/systemctl stop open-webui.service"; options = [ "NOPASSWD" ]; }
          { command = "/run/current-system/sw/bin/systemctl restart open-webui.service"; options = [ "NOPASSWD" ]; }
          { command = "/run/current-system/sw/bin/systemctl start ollama.service"; options = [ "NOPASSWD" ]; }
          { command = "/run/current-system/sw/bin/systemctl stop ollama.service"; options = [ "NOPASSWD" ]; }
          { command = "/run/current-system/sw/bin/systemctl restart ollama.service"; options = [ "NOPASSWD" ]; }
        ];
      }
    ];
  };

  flake.modules.homeManager.ai = { config, pkgs, lib, ... }:

  let
    # --- Koharu (ML-powered local-first manga translation suite) ---
    pname = "koharu";
    version = "0.99.0";

    src = pkgs.fetchurl {
      url = "https://github.com/koharu-rs/koharu/releases/download/${version}/koharu_${version}_amd64.AppImage";
      hash = "sha256-taf3c+4otAfEgHgpWX9dq9WSaxvqOMfQ8XWvJDxyuhk=";
    };

    appimageContents = pkgs.appimageTools.extract {
      inherit pname version src;
    };

    koharu = pkgs.appimageTools.wrapType2 {
      inherit pname version src;

      extraPkgs = pkgs: with pkgs; [
        gtk4
        graphene
        gdk-pixbuf
        cairo
        pango
        glib
        fontconfig
        nss
        nspr
        atk
        at-spi2-atk
        at-spi2-core
        dbus
        cups
        alsa-lib
        libxkbcommon
        libdrm
        mesa
        vulkan-loader
        systemdLibs
      ];

      extraInstallCommands = ''
        install -m 444 -D "${appimageContents}/usr/share/applications/koharu.desktop" \
          "$out/share/applications/koharu.desktop"
        cp -r "${appimageContents}/usr/share/icons" "$out/share/"
      '';

      meta = with lib; {
        description = "ML-powered local-first manga translation suite";
        homepage = "https://github.com/koharu-rs/koharu";
        changelog = "https://github.com/koharu-rs/koharu/releases/tag/${version}";
        license = licenses.asl20;
        mainProgram = pname;
        platforms = [ "x86_64-linux" ];
      };
    };

    # --- T3 Code CLI + qwen-task delegation skill ---
    t3code-cli = pkgs.stdenv.mkDerivation {
      pname = "t3code-cli";
      version = "0.1.14";

      src = pkgs.fetchurl {
        url = "https://github.com/pingdotgg/t3code/releases/download/v0.1.14/t3-0.1.14-linux-x64.tar.gz";
        hash = "sha256-+n2sgfxD/iOg/Kmv8d+7067hw03oCBpcMFUkYVPO0NI=";
      };

      nativeBuildInputs = [
        pkgs.autoPatchelfHook
      ];

      buildInputs = [
        pkgs.stdenv.cc.cc.lib
        pkgs.zlib
        pkgs.vulkan-loader
      ];

      # Ignore unused musl prebuilds bundled alongside glibc .node addons
      autoPatchelfIgnoreMissingDeps = [ "libc.musl-x86_64.so.1" ];

      dontConfigure = true;
      dontBuild = true;
      # Preserve appended JS bundle / single-file executable payload
      dontStrip = true;

      installPhase = ''
        runHook preInstall
        mkdir -p "$out/lib/t3code" "$out/bin"
        cp -a ./* "$out/lib/t3code/"
        chmod +x "$out/lib/t3code/t3"
        ln -s "$out/lib/t3code/t3" "$out/bin/t3"
        runHook postInstall
      '';
    };
    qwen-task = pkgs.writeShellApplication {
      name = "qwen-task";
      runtimeInputs = [
        pkgs.curl
        pkgs.jq
        pkgs.coreutils
        t3code-cli
        pkgs.opencode
      ];
      text = builtins.readFile ../../scripts/qwen-task.sh;
    };
  in
  {
    home.packages = [
      koharu
      t3code-cli
      pkgs.opencode
      qwen-task
      inputs.antigravity-nix.packages.${pkgs.stdenv.hostPlatform.system}.google-antigravity-cli
    ];

    # Global Antigravity skill teaching Neon High to delegate plan tasks sequentially
    # to fresh local Qwen4 threads via `qwen-task` (SKILL.md + on-demand recovery.md / browser-tasks.md).
    home.file.".gemini/config/skills/qwen-executor" = {
      source = ../../config/antigravity/skills/qwen-executor;
      recursive = true;
    };

    # Declarative OpenCode configuration wiring local Basalt (Qwen4-35B-A3B Unbound v2.0, 200K context).
    # OpenRouter is configured imperatively via `opencode auth login` (saved in ~/.local/share/opencode/auth.json)
    # so API keys never enter Git or /nix/store.
    xdg.configFile."opencode/opencode.json".text = builtins.toJSON {
      "$schema" = "https://opencode.ai/config.json";
      skills = [
        "${config.home.homeDirectory}/.gemini/config/plugins/browse/skills"
      ];
      provider = {
        basalt = {
          npm = "@ai-sdk/openai-compatible";
          name = "Basalt (Local Qwen4)";
          options = {
            baseURL = "http://127.0.0.1:8081/v1";
            apiKey = "basalt-local";
          };
          models = {
            "qwen4-35b-a3b-unbound" = {
              name = "Qwen4-35B-A3B Unbound v2.0 (Local)";
              limit = {
                context = 204800;
                output = 65536;
              };
              modalities = {
                input = [ "text" "image" ];
                output = [ "text" ];
              };
            };
          };
        };
      };
    };

    # On-demand T3 Code server for iPhone (T3 Code Mobile) & browser over Tailscale HTTPS.
    # Not auto-started at boot or AC plug-in; stopped automatically by battery-mode.service.
    # Binds locally on 127.0.0.1:3773 and exposes https://${config.my.host.name}.tail900a7d.ts.net
    # exclusively to your tailnet via Tailscale Serve (zero public Wi-Fi exposure).
    systemd.user.services.t3code = {
      Unit = {
        Description = "T3 Code server (Tailscale HTTPS on :3773)";
        After = [ "network.target" ];
        StartLimitIntervalSec = 0;
      };
      Service = {
        Type = "simple";
        WorkingDirectory = "%h";
        Environment = [
          "PATH=%h/.gemini/antigravity-cli/bin:/run/wrappers/bin:/etc/profiles/per-user/${config.my.user.name}/bin:/nix/var/nix/profiles/default/bin:/run/current-system/sw/bin"
          "T3CODE_PORT=3773"
        ];
        ExecStart = "${t3code-cli}/bin/t3 serve --tailscale-serve --port 3773";
        SuccessExitStatus = "130 143 SIGTERM";
        Restart = "on-failure";
        RestartSec = "5s";
        TimeoutStopSec = "15s";
        StandardOutput = "journal";
        StandardError = "journal";
      };
    };

    # AI assistant shell aliases (remote/tailscale/syncthing aliases live in the
    # networking feature module; base shell aliases live in the shell feature module)
    programs.zsh.shellAliases = {
      t3-start        = "systemctl --user start t3code.service && echo 'T3 Code server active (https://${config.my.host.name}.tail900a7d.ts.net — run t3-pair for iPhone QR)'";
      t3-stop         = "systemctl --user stop t3code.service && echo 'T3 Code server stopped'";
      t3-pair         = "t3 pair --tailscale";
      t3-status       = "systemctl --user status t3code.service --no-pager";
      acp-start        = "systemctl --user start agy-acp.service && echo 'AGY ACP WebSocket bridge active (ws://<tailscale-ip>:8765)'";
      acp-stop         = "systemctl --user stop agy-acp.service && echo 'AGY ACP WebSocket bridge stopped'";
    };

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
          "PATH=%h/.gemini/antigravity-cli/bin:/run/wrappers/bin:/etc/profiles/per-user/${config.my.user.name}/bin:/run/current-system/sw/bin"
        ];
        ExecStart = "${pkgs.nodejs}/bin/npx --yes @rebornix/stdio-to-ws@0.2.0 --persist --grace-period 604800 --port 8765 \"${inputs.antigravity-nix.packages.${pkgs.stdenv.hostPlatform.system}.google-antigravity-cli}/bin/agy acp\"";
        Restart = "on-failure";
        RestartSec = "5s";
        TimeoutStopSec = "15s";
        StandardOutput = "journal";
        StandardError = "journal";
      };
    };
  };
}