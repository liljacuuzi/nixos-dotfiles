{ inputs, ... }:

{
  flake.modules.nixos.ai = { lib, config, pkgs, ... }:

  let
    strataModelDir = "/home/${config.my.user.name}/.local/share/strata/models/qwen4-35b-a3b-heretic-v3";
    strataTrunkPath = "${strataModelDir}/qwen4-heretic-v3-ud-iq4_xs-trunk40.gguf";
    strataPackDir = "${strataModelDir}/pack";
    strataProfilePath = "${strataModelDir}/expert-profile-40x256.bin";
    strataPlePath = "${strataModelDir}/Qwen4-35B-A3B-Uncensored-Heretic-v3-UD-IQ4_XS-00002-of-00002.gguf";
    strataMmprojPath = "${strataModelDir}/mmproj-Qwen4-35B-A3B-BF16.gguf";
    strataMtpDir = "${strataModelDir}/mtp-rt-blk40";

    strata-q4-lite = pkgs.stdenv.mkDerivation {
      pname = "strata-q4-lite";
      version = "0.1.84";

      src = pkgs.fetchurl {
        url = "https://github.com/Niko1221/Strata/releases/download/v0.2.34/strata-q4-lite-0.1.84-linux-x86_64-cuda-cuda13.tar.gz";
        hash = "sha256-OvFE721Y8ailen9KSm9gBxaFgVhxVwCmHjLn3b8pMWM=";
      };

      sourceRoot = ".";

      nativeBuildInputs = [
        pkgs.autoPatchelfHook
        pkgs.addDriverRunpath
      ];

      buildInputs = [
        pkgs.stdenv.cc.cc.lib
      ];

      # libcuda.so.1 is supplied at runtime by the NVIDIA driver via /run/opengl-driver/lib
      autoPatchelfIgnoreMissingDeps = [ "libcuda.so.1" ];

      installPhase = ''
        runHook preInstall
        mkdir -p "$out/lib/strata-q4-lite" "$out/bin"
        cp -a BUILD.json engine-component.json SYSTEM-LIBS.txt \
          libcublas.so.13 libcublasLt.so.13 libcudart.so.13 \
          strata strata-vision \
          "$out/lib/strata-q4-lite/"
        chmod +x "$out/lib/strata-q4-lite/strata" \
          "$out/lib/strata-q4-lite/strata-vision"
        ln -s "$out/lib/strata-q4-lite/strata" "$out/bin/strata-engine"
        runHook postInstall
      '';

      postFixup = ''
        for f in strata strata-vision \
                 libcublas.so.13 libcublasLt.so.13 libcudart.so.13; do
          addDriverRunpath "$out/lib/strata-q4-lite/$f"
        done
      '';
    };

    strataPython = pkgs.python312.withPackages (ps: with ps; [
      jinja2
      numpy
      pillow
      psutil
      pyyaml
      regex
      requests
      tqdm
      zstandard
    ]);

    strata-control = pkgs.stdenv.mkDerivation {
      pname = "strata-control";
      version = "0.1.85";

      src = pkgs.fetchurl {
        url = "https://github.com/Niko1221/Strata/releases/download/v0.2.35/strata-control-0.1.85-linux-x86_64.tar.gz";
        hash = "sha256-vUh1eZ81u6DJoymSrWqj8UJIRTqDlinN/tUasXwjtRs=";
      };

      sourceRoot = ".";
      dontConfigure = true;
      dontBuild = true;

      installPhase = ''
        runHook preInstall
        mkdir -p "$out/share/strata-control" "$out/bin"
        cp -a serve strata_control strata_cli tools data third_party VERSION COMMIT BUNDLE.json \
          "$out/share/strata-control/"
        printf '%s\n' \
          '#!${pkgs.bash}/bin/bash' \
          "export PYTHONPATH=\"$out/share/strata-control:$out/share/strata-control/tools:$out/share/strata-control/third_party/strata-gguf-py\''${PYTHONPATH:+:\$PYTHONPATH}\"" \
          "exec ${strataPython}/bin/python3 \"$out/share/strata-control/serve/server.py\" \"\$@\"" \
          > "$out/bin/strata-server"
        printf '%s\n' \
          '#!${pkgs.bash}/bin/bash' \
          "export PYTHONPATH=\"$out/share/strata-control:$out/share/strata-control/tools:$out/share/strata-control/third_party/strata-gguf-py\''${PYTHONPATH:+:\$PYTHONPATH}\"" \
          "exec ${strataPython}/bin/python3 \"$out/share/strata-control/tools/strata_tokenizer.py\" \"\$@\"" \
          > "$out/bin/strata-extract-tokenizer"
        chmod +x "$out/bin/strata-server" "$out/bin/strata-extract-tokenizer"
        runHook postInstall
      '';
    };

    # Optimized for RTX 5060 Laptop (8 GB VRAM) + 30.8 GiB RAM (<= 26 GB total cap)
    # running OS-Software/Qwen4-35B-A3B-Uncensored-Heretic-v3-GGUF (UD-IQ4_XS split, 2026-12-07 MTP):
    # - trunk40.gguf (19 GiB) + pack/ (native_experts.txt for AVX2 CPUs) + calibrated 40x256 STRP profile
    # - 00002-of-00002.gguf (10.7 GiB PLE n-gram table) streamed from NVMe via --ple-gguf
    # - --max-context 204800 (200K context) + --kv int8 (KL 0.0070 vs fp16, superior intelligence to q4_0)
    #   + --kv-grow (allocates KV VRAM only for active cells, leaving maximum VRAM for hot experts
    #   and saving ~2.1 GiB system RAM vs --kv-resident while keeping 16K decode faster)
    # - --mtp mtp-rt-blk40 --spec 3 --spec-min-p 0.5 (lossless 2026-12-07 MTP speculative decoding, ~100 tok/s)
    # - --ram-keep-gib 5 guarantees >= 5 GiB free RAM (<= 25.8 GiB used out of 30.8 GiB)
    # - --vision + CPU elastic strata-vision for Koharu manga translation & Open WebUI image input
    # - model_name must not be bare "qwen4-35b-a3b" (which Strata maps to the .strata Compact tier)
    strataConfig = pkgs.writeText "strata-qwen4.json" (builtins.toJSON {
      arch = "qwen4exp_q4_lite";
      backend = "cuda";
      model_name = "qwen4-35b-a3b-heretic-v3";
      mtp = true;
      exe = "${strata-q4-lite}/lib/strata-q4-lite/strata";
      tokenizer = "${strataPackDir}/tokenizer";
      vision = {
        exe = "${strata-q4-lite}/lib/strata-q4-lite/strata-vision";
        mmproj = strataMmprojPath;
        model = strataTrunkPath;
        gpu = false;
        elastic = true;
        max_tokens = 512;
      };
      args = [
        "--pack"
        strataPackDir
        "--native"
        strataTrunkPath
        "--native-dense-gguf"
        strataTrunkPath
        "--ple-gguf"
        strataPlePath
        "--expert-profile"
        strataProfilePath
        "--expert-cache"
        "auto"
        "--vram-reserve-mib"
        "512"
        "--max-context"
        "204800"
        "--kv"
        "int8"
        "--kv-grow"
        "--ram-keep-gib"
        "5"
        "--mtp"
        strataMtpDir
        "--spec"
        "3"
        "--spec-min-p"
        "0.5"
        "--prefill"
        "4096"
        "--vision"
      ];
    });
  in
  {
    services.ollama = {
      enable = true;
      package = pkgs.ollama-cuda;
    };

    services.open-webui = {
      enable = true;
      port = 8080;
      environment = {
        # Wire Strata's local OpenAI-compatible server directly into Open WebUI.
        # ENABLE_PERSISTENT_CONFIG=False ensures NixOS env vars apply even when an
        # existing /var/lib/open-webui database is present.
        ENABLE_PERSISTENT_CONFIG = "False";
        ENABLE_OPENAI_API = "True";
        OPENAI_API_BASE_URL = "http://127.0.0.1:8081/v1";
        OPENAI_API_KEY = "strata-local";
      };
    };

    # On-demand Strata MoE inference server (Qwen4-35B-A3B Heretic v3 UD-IQ4_XS).
    # Shared by Open WebUI (:8080) and Koharu's OpenAI-compatible custom endpoint (:8081/v1).
    # Start manually alongside Open WebUI when needed:
    #   sudo systemctl start strata open-webui
    systemd.services.strata = {
      description = "Strata local LLM server (Qwen4-35B-A3B Heretic v3)";
      after = [ "network.target" ];
      serviceConfig = {
        Type = "simple";
        User = config.my.user.name;
        Group = "users";
        StateDirectory = "strata";
        WorkingDirectory = "/var/lib/strata";
        Environment = [ "LD_LIBRARY_PATH=/run/opengl-driver/lib" ];
        ExecStartPre = pkgs.writeShellScript "strata-check-qwen4" ''
          set -euo pipefail
          for f in "${strataTrunkPath}" "${strataPlePath}" "${strataMmprojPath}" "${strataProfilePath}" "${strataPackDir}/native_experts.txt" "${strataPackDir}/tokenizer/vocab.json" "${strataMtpDir}/experts.bin" "${strataMtpDir}/dense.bin"; do
            if [ ! -f "$f" ]; then
              echo "strata: required Qwen4 file not found at $f" >&2
              exit 1
            fi
          done
        '';
        ExecStart = "${strata-control}/bin/strata-server --engine strata --config ${strataConfig} --host 127.0.0.1 --port 8081 --no-api-key";
        Restart = "on-failure";
        RestartSec = "5s";
      };
    };

    environment.systemPackages = [
      strata-q4-lite
      strata-control
      pkgs.llama-cpp-vulkan
    ];

    # Don't start these at boot: CUDA init pins the dGPU's PCIe link in D0 even
    # with no model loaded (upstream: ollama#8591). The wantedBy overrides live
    # in flake.modules.nixos.profile-laptop; start them manually when needed:
    #   sudo systemctl start strata open-webui
    # (or `sudo systemctl start ollama open-webui` for Ollama models)

    # battery-mode stops these when unplugged (system services + the on-demand
    # user-level daemons defined further down in this module)
    my.power.batteryStopSystemServices = [
      "ollama.service"
      "strata.service"
      "open-webui.service"
    ];
    my.power.batteryStopUserServices = [
      "antigravity-cli-daemon.service"
      "agy-acp.service"
      "humanizer.service"
      "t3code.service"
    ];

    # Allow qwen-task restart-strata to recover from Strata's 10-minute crash-loop /
    # fatal-GPU circuit breaker (HTTP 503) without prompting for a sudo password.
    security.sudo.extraRules = [
      {
        users = [ config.my.user.name ];
        commands = [
          {
            command = "/run/current-system/sw/bin/systemctl restart strata.service";
            options = [ "NOPASSWD" ];
          }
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

    # --- Humanizer CLI (`hz`) for splitting & rewriting long .txt/.md/.docx documents ---
    humanizer-cli = pkgs.python3Packages.buildPythonApplication {
      pname = "humanize-model";
      version = "0.1.0";
      pyproject = true;

      src = pkgs.fetchFromGitHub {
        owner = "sgaofen";
        repo = "humanizer-local-model";
        rev = "7dd4be90cb3acb2e5d18aeea5837f888d2bb2d52";
        hash = "sha256-mHllTLGrXUCKqKyJrS5iuwPqODMdeJhMCybZyBJewe0=";
      };

      build-system = [ pkgs.python3Packages.setuptools ];
      dependencies = [ pkgs.python3Packages.python-docx ];
      doCheck = false;

      postPatch = ''
        substituteInPlace humanizer/hz.py \
          --replace-fail 'SERVER_URL = "http://127.0.0.1:8080"' 'SERVER_URL = "http://127.0.0.1:8082"'
      '';
    };
  in
  {
    home.packages = [
      koharu
      t3code-cli
      pkgs.opencode
      qwen-task
      humanizer-cli
      inputs.antigravity-nix.packages.${pkgs.stdenv.hostPlatform.system}.google-antigravity-cli
    ];

    # Global Antigravity skill teaching Neon High to delegate plan tasks sequentially
    # to fresh local Qwen4 threads via `qwen-task` (SKILL.md + on-demand recovery.md / browser-tasks.md).
    home.file.".gemini/config/skills/qwen-executor" = {
      source = ../../config/antigravity/skills/qwen-executor;
      recursive = true;
    };

    # Declarative OpenCode configuration wiring local Strata (Qwen4-35B-A3B Heretic v3, 200K context).
    # OpenRouter is configured imperatively via `opencode auth login` (saved in ~/.local/share/opencode/auth.json)
    # so API keys never enter Git or /nix/store.
    xdg.configFile."opencode/opencode.json".text = builtins.toJSON {
      "$schema" = "https://opencode.ai/config.json";
      skills = [
        "${config.home.homeDirectory}/.gemini/config/plugins/browse/skills"
      ];
      provider = {
        strata = {
          npm = "@ai-sdk/openai-compatible";
          name = "Strata (Local Qwen4)";
          options = {
            baseURL = "http://127.0.0.1:8081/v1";
            apiKey = "strata-local";
          };
          models = {
            "qwen4-35b-a3b-heretic-v3" = {
              name = "Qwen4-35B-A3B Heretic v3 (Local)";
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
        humanizer = {
          npm = "@ai-sdk/openai-compatible";
          name = "Humanizer (Local Gemma4 12B)";
          options = {
            baseURL = "http://127.0.0.1:8082/v1";
            apiKey = "humanizer-local";
          };
          models = {
            "humanizer-12b" = {
              name = "Humanizer 12B Q8_0 (Local)";
              # Advertise 65536 context to OpenCode so its coding-agent system prompt +
              # tool schemas don't trip immediate auto-compaction on turn 1; llama-server's
              # built-in humanizer Jinja template strips system/tool messages and runs the
              # actual draft within -c 8192.
              limit = {
                context = 65536;
                output = 4096;
              };
              modalities = {
                input = [ "text" ];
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
      humanizer-start  = "systemctl --user start humanizer.service && echo 'Humanizer server active (http://127.0.0.1:8082/v1 — model: humanizer/humanizer-12b)'";
      humanizer-stop   = "systemctl --user stop humanizer.service && echo 'Humanizer server stopped'";
      humanizer-status = "systemctl --user status humanizer.service --no-pager";
    };

    # On-demand llama.cpp Vulkan server for jialinyyzz/humanizer (Gemma 4 12B Q8_0).
    # Exposes an OpenAI-compatible endpoint on :8082/v1 for OpenCode / T3 Code
    # (`humanizer/humanizer-12b`). Uses the GGUF's built-in chat template (--jinja)
    # and sampling defaults (temp 1.0, top_p 0.95, top_k 0, min_p 0, repeat_penalty 1.0).
    # Note: stop strata.service first if you want full RTX 5060 GPU offload (~6-7 GiB VRAM).
    systemd.user.services.humanizer = {
      Unit = {
        Description = "Humanizer local LLM server (jialinyyzz/humanizer 12B Q8_0 via llama-server)";
        After = [ "network.target" ];
        StartLimitIntervalSec = 0;
      };
      Service = {
        Type = "simple";
        Environment = [
          "LD_LIBRARY_PATH=/run/opengl-driver/lib"
          "VK_DRIVER_FILES=/run/opengl-driver/share/vulkan/icd.d/nvidia_icd.json"
        ];
        ExecStartPre = "${pkgs.writeShellScript "humanizer-check-gguf" ''
          set -euo pipefail
          if [ ! -f "$HOME/.local/share/humanizer/humanizer-12b-Q8_0.gguf" ]; then
            echo "humanizer: required GGUF not found at $HOME/.local/share/humanizer/humanizer-12b-Q8_0.gguf" >&2
            exit 1
          fi
        ''}";
        ExecStart = "${pkgs.llama-cpp-vulkan}/bin/llama-server -m %h/.local/share/humanizer/humanizer-12b-Q8_0.gguf --alias humanizer-12b -c 8192 -np 1 -t 8 -tb 12 --fit on --jinja --host 127.0.0.1 --port 8082";
        Restart = "on-failure";
        RestartSec = "5s";
        TimeoutStopSec = "15s";
        StandardOutput = "journal";
        StandardError = "journal";
      };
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