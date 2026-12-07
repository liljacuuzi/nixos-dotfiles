{ pkgs, ... }:

let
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
    t3code-cli
    pkgs.opencode
    qwen-task
  ];

  # Global Antigravity skill teaching Neon High to delegate plan tasks sequentially
  # to fresh local Qwen4 threads in T3 Code via `qwen-task`.
  home.file.".gemini/config/skills/qwen-executor/SKILL.md".source =
    ../../config/antigravity/skills/qwen-executor/SKILL.md;

  # Declarative OpenCode configuration wiring local Strata (Qwen4-35B-A3B Heretic v2, 200K context).
  # OpenRouter is configured imperatively via `opencode auth login` (saved in ~/.local/share/opencode/auth.json)
  # so API keys never enter Git or /nix/store.
  xdg.configFile."opencode/opencode.json".text = builtins.toJSON {
    "$schema" = "https://opencode.ai/config.json";
    skills = [
      "/home/smalldog/.gemini/config/plugins/browse/skills"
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
          "qwen4-35b-a3b-heretic-v2" = {
            name = "Qwen4-35B-A3B Heretic v2 (Local)";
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
  # Binds locally on 127.0.0.1:3773 and exposes https://nixos-laptop.tail900a7d.ts.net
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
        "PATH=%h/.gemini/antigravity-cli/bin:/run/wrappers/bin:/etc/profiles/per-user/smalldog/bin:/nix/var/nix/profiles/default/bin:/run/current-system/sw/bin"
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
}
