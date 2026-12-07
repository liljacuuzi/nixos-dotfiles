{ lib, pkgs, ... }:

let
  strataModelDir = "/home/smalldog/.local/share/strata/models/qwen4-35b-a3b-heretic-v2";
  strataTrunkPath = "${strataModelDir}/qwen4-heretic-v2-ud-iq4_xs-trunk40.gguf";
  strataPackDir = "${strataModelDir}/pack";
  strataProfilePath = "${strataModelDir}/expert-profile-40x256.bin";
  strataPlePath = "${strataModelDir}/Qwen4-35B-A3B-Uncensored-Heretic-v2-UD-IQ4_XS-00002-of-00002.gguf";
  strataMmprojPath = "${strataModelDir}/mmproj-Qwen4-35B-A3B-BF16.gguf";

  strata-q4-lite = pkgs.stdenv.mkDerivation {
    pname = "strata-q4-lite";
    version = "0.1.75.1";

    src = pkgs.fetchurl {
      url = "https://github.com/Niko1221/Strata/releases/download/v0.2.28/strata-q4-lite-0.1.75.1-linux-x86_64-cuda-cuda13.tar.gz";
      hash = "sha256-Yf1/FZbzZmX2FM5zxRqfEyGs9Z4s2Wjl4ewD6cI6dxk=";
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
        strata strata-q4-lite strata-vision \
        "$out/lib/strata-q4-lite/"
      chmod +x "$out/lib/strata-q4-lite/strata" \
        "$out/lib/strata-q4-lite/strata-q4-lite" \
        "$out/lib/strata-q4-lite/strata-vision"
      ln -s "$out/lib/strata-q4-lite/strata" "$out/bin/strata-engine"
      ln -s "$out/lib/strata-q4-lite/strata-q4-lite" "$out/bin/strata-q4-lite"
      runHook postInstall
    '';

    postFixup = ''
      for f in strata strata-q4-lite strata-vision \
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
    version = "0.1.75.2";

    src = pkgs.fetchurl {
      url = "https://github.com/Niko1221/Strata/releases/download/v0.2.28/strata-control-0.1.75.2-linux-x86_64.tar.gz";
      hash = "sha256-9kLAlmTW/E+4z+pZfZM1N8XPwGJqxBCIGzbxOZrkmYs=";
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
  # running OS-Software/Qwen4-35B-A3B-Uncensored-Heretic-v2-GGUF (UD-IQ4_XS split):
  # - trunk40.gguf (19 GiB) + pack/ (773 MiB, native_experts.txt for AVX2 CPUs)
  # - 00002-of-00002.gguf (10.7 GiB PLE n-gram table) streamed from NVMe via --ple-gguf
  # - --max-context 204800 (200K context) + --kv q4_0 --kv-grow (allocates KV VRAM only
  #   for active cells, leaving maximum VRAM for hot experts during short agent runs)
  # - --ram-keep-gib 5 guarantees >= 5 GiB free RAM (<= 25.8 GiB used out of 30.8 GiB)
  # - --vision + CPU elastic strata-vision for Koharu manga translation & Open WebUI image input
  # - model_name must not be bare "qwen4-35b-a3b" (which Strata maps to the .strata Compact tier)
  strataConfig = pkgs.writeText "strata-qwen4.json" (builtins.toJSON {
    arch = "qwen4exp_q4_lite";
    backend = "cuda";
    model_name = "qwen4-35b-a3b-heretic-v2";
    mtp = false;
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
      "q4_0"
      "--kv-grow"
      "--ram-keep-gib"
      "4"
      "--spec"
      "2"
      "--prefill"
      "auto"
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

  # On-demand Strata MoE inference server (Qwen4-35B-A3B Heretic v2 UD-IQ4_XS).
  # Shared by Open WebUI (:8080) and Koharu's OpenAI-compatible custom endpoint (:8081/v1).
  # Start manually alongside Open WebUI when needed:
  #   sudo systemctl start strata open-webui
  systemd.services.strata = {
    description = "Strata local LLM server (Qwen4-35B-A3B Heretic v2)";
    after = [ "network.target" ];
    wantedBy = lib.mkForce [ ];
    serviceConfig = {
      Type = "simple";
      User = "smalldog";
      Group = "users";
      StateDirectory = "strata";
      WorkingDirectory = "/var/lib/strata";
      Environment = [ "LD_LIBRARY_PATH=/run/opengl-driver/lib" ];
      ExecStartPre = pkgs.writeShellScript "strata-check-qwen4" ''
        set -euo pipefail
        for f in "${strataTrunkPath}" "${strataPlePath}" "${strataMmprojPath}" "${strataProfilePath}" "${strataPackDir}/native_experts.txt" "${strataPackDir}/tokenizer/vocab.json"; do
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
  ];

  # Don't start these at boot: CUDA init pins the dGPU's PCIe link in D0 even
  # with no model loaded (upstream: ollama#8591). Start them manually when needed:
  #   sudo systemctl start strata open-webui
  # (or `sudo systemctl start ollama open-webui` for Ollama models)
  systemd.services.ollama.wantedBy = lib.mkForce [ ];
  systemd.services.open-webui.wantedBy = lib.mkForce [ ];
}
