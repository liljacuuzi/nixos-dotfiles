{ lib, pkgs, ... }:

let
  strataModelDir = "/home/smalldog/.cache/koharu/store/huggingface/models/HauhauCS--Qwen3.6-35B-A3B-Uncensored-HauhauCS-Aggressive/snapshots/f12a584fecbeb5f20001130d8ecd66c9327ae685";
  strataModelPath = "${strataModelDir}/Qwen3.6-35B-A3B-Uncensored-HauhauCS-Aggressive-Q4_K_P.gguf";
  strataMmprojPath = "${strataModelDir}/mmproj-Qwen3.6-35B-A3B-Uncensored-HauhauCS-Aggressive-f16.gguf";

  strata-engine = pkgs.stdenv.mkDerivation {
    pname = "strata-engine";
    version = "0.1.69";

    src = pkgs.fetchurl {
      url = "https://github.com/Niko1221/Strata/releases/download/v0.2.22/strata-engine-0.1.69-linux-x86_64-cuda-cuda13.tar.gz";
      hash = "sha256-heLLHxYkJp7rQsIbJpNADuiYYlvMtb6ZT/EB00dPCD8=";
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
      mkdir -p "$out/lib/strata-engine" "$out/bin"
      cp -a BUILD.json engine-component.json SYSTEM-LIBS.txt \
        libcublas.so.13 libcublasLt.so.13 libcudart.so.13 \
        strata strata-split-2-sm120 strata-split-2-sm86 strata-vision \
        "$out/lib/strata-engine/"
      chmod +x "$out/lib/strata-engine/strata" \
        "$out/lib/strata-engine/strata-split-2-sm120" \
        "$out/lib/strata-engine/strata-split-2-sm86" \
        "$out/lib/strata-engine/strata-vision"
      ln -s "$out/lib/strata-engine/strata" "$out/bin/strata-engine"
      runHook postInstall
    '';

    postFixup = ''
      for f in strata strata-split-2-sm120 strata-split-2-sm86 strata-vision \
               libcublas.so.13 libcublasLt.so.13 libcudart.so.13; do
        addDriverRunpath "$out/lib/strata-engine/$f"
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
  ]);

  strata-control = pkgs.stdenv.mkDerivation {
    pname = "strata-control";
    version = "0.1.70";

    src = pkgs.fetchurl {
      url = "https://github.com/Niko1221/Strata/releases/download/v0.2.23/strata-control-0.1.70-linux-x86_64.tar.gz";
      hash = "sha256-842FvVvRk5OAjivQx4Z+NMT+2WgGU3HXfzfBHEUe62o=";
    };

    sourceRoot = ".";
    dontConfigure = true;
    dontBuild = true;

    installPhase = ''
      runHook preInstall
      mkdir -p "$out/share/strata-control" "$out/bin"
      cp -a serve strata_control tools data third_party VERSION COMMIT BUNDLE.json \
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

  # Optimized for RTX 5060 Laptop (8 GB VRAM) + 32 GB RAM + Qwen3.6-35B-A3B Q4_K_P:
  # - Points directly at Koharu's existing GGUF (zero duplicated disk space)
  # - --max-context 204800 (200K context)
  # - --kv fp4 (rotated 4-bit q4_0 KV cache: ~1.12 GiB at 200K across 10 attention layers
  #   instead of ~9.0 GiB at fp32, leaving maximum VRAM for dense weights + hot experts)
  # - --prefill auto (auto-sizes prompt chunks for 8 GB VRAM)
  # - --mtp 0 (this GGUF has no MTP block)
  strataConfig = pkgs.writeText "strata-qwen36.json" (builtins.toJSON {
    arch = "qwen35moe";
    backend = "cuda";
    model_name = "qwen3.6-35b-a3b";
    exe = "${strata-engine}/lib/strata-engine/strata";
    tokenizer = "/var/lib/strata/tokenizer";
    vision = {
      exe = "${strata-engine}/lib/strata-engine/strata-vision";
      mmproj = strataMmprojPath;
      model = strataModelPath;
      gpu = false;
      elastic = true;
      max_tokens = 512;
    };
    args = [
      "--native"
      strataModelPath
      "--max-context"
      "204800"
      "--kv"
      "fp4"
      "--prefill"
      "auto"
      "--mtp"
      "0"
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

  # On-demand Strata MoE inference server (Qwen3.6-35B-A3B sharing Koharu's GGUF).
  # Start manually alongside Open WebUI when needed:
  #   sudo systemctl start strata open-webui
  systemd.services.strata = {
    description = "Strata local LLM server (Qwen3.6-35B-A3B)";
    after = [ "network.target" ];
    wantedBy = lib.mkForce [ ];
    serviceConfig = {
      Type = "simple";
      User = "smalldog";
      Group = "users";
      StateDirectory = "strata";
      WorkingDirectory = "/var/lib/strata";
      Environment = [ "LD_LIBRARY_PATH=/run/opengl-driver/lib" ];
      ExecStartPre = pkgs.writeShellScript "strata-prepare-tokenizer" ''
        set -euo pipefail
        if [ ! -f "${strataModelPath}" ]; then
          echo "strata: GGUF not found at ${strataModelPath}" >&2
          exit 1
        fi
        if [ ! -f /var/lib/strata/tokenizer/vocab.json ]; then
          ${strata-control}/bin/strata-extract-tokenizer \
            --gguf "${strataModelPath}" \
            --out /var/lib/strata
        fi
      '';
      ExecStart = "${strata-control}/bin/strata-server --engine strata --config ${strataConfig} --host 127.0.0.1 --port 8081 --no-api-key";
      Restart = "on-failure";
      RestartSec = "5s";
    };
  };

  environment.systemPackages = [
    strata-engine
    strata-control
  ];

  # Don't start these at boot: CUDA init pins the dGPU's PCIe link in D0 even
  # with no model loaded (upstream: ollama#8591). Start them manually when needed:
  #   sudo systemctl start strata open-webui
  # (or `sudo systemctl start ollama open-webui` for Ollama models)
  systemd.services.ollama.wantedBy = lib.mkForce [ ];
  systemd.services.open-webui.wantedBy = lib.mkForce [ ];
}
