# AI Stack & Local LLMs (`Strata`, `Qwen4`, `Koharu`, `agy` Daemons & ACP)

> **Master Router & Filing Rules:** [../model-setup.md](../model-setup.md)
> **Owns:** `modules/features/ai.nix`
> **Scope:** Declarative `Strata v0.2.35` (`strata` `0.1.84` + `strata-control` `0.1.85`) serving `Qwen4-35B-A3B` Heretic v3 (`UD-IQ4_XS`, 200K context, `--kv int8 --kv-grow`, built-in 2026-12-07 MTP, CPU vision) for Open WebUI, OpenCode/T3 Code, `qwen-task`, & Koharu, Koharu AppImage packaging, `antigravity-cli-daemon` AC/battery power switching, and on-demand `agy-acp` WebSocket bridge for Agmente iOS.

---

## Quick Reference & Gotchas

- **Koharu (`modules/features/ai.nix` HM):** Pinned AppImage (`koharu-rs/koharu`, tags have no `v` prefix) wrapped via `pkgs.appimageTools.wrapType2` (CEF + GTK4 `extraPkgs`). Requires NVIDIA R610+ (`hardware.nvidia.package = config.boot.kernelPackages.nvidiaPackages.latest;` in `modules/features/graphics.nix`) for CUDA `13.3` (`13030`) acceleration (known upstream note: `615.78.08` open module on Linux `7.3.5` currently reports `Runtime D3 status: Not supported`, keeping `0000:01:00.0` `active` until a driver/kernel update fixes it—left as-is intentionally); run `nvidia-offload koharu` to also offload UI rendering to the RTX 5060; upgrade by bumping `version` + `hash` in `modules/features/ai.nix`; remove cleanly by deleting its Koharu block and running `nrs`.
- **Antigravity Remote-Control Daemon (`antigravity-cli-daemon.service`):** Managed declaratively in `modules/features/ai.nix` HM (`systemd.user.services.antigravity-cli-daemon` with `ConditionACPower = true`) and toggled by `battery-mode` / `ac-mode` in `modules/features/power.nix` via `systemctl --machine=smalldog@.host --user --no-block stop|start`. Do **not** run imperative `agy remote-control start` (writes a hardcoded `/nix/store` unit that conflicts with Home Manager and breaks on GC) or `agy remote-control stop` (unregisters the machine's Remote Control instance name); use `agy remote-control status` or `systemctl --user` to inspect/control it.
- **Strata Local LLM (`strata.service` in `modules/features/ai.nix`):** On-demand service (`sudo systemctl start strata open-webui`, stop with `sudo systemctl stop strata open-webui`; auto-stopped on battery in `modules/features/power.nix`) serving `OS-Software/Qwen4-35B-A3B-Uncensored-Heretic-v3-GGUF` (`UD-IQ4_XS` + `mmproj-BF16` + built-in 2026-12-07 MTP `blk.40`, 32 GiB total under `~/.local/share/strata/models/qwen4-35b-a3b-heretic-v3/`) at 200K context (~25.3 GiB total system RAM under text + vision, ~7.06 GiB VRAM, **~99–111 tok/s** decode) for Open WebUI (`:8080`), OpenCode/T3 Code (`strata/qwen4-35b-a3b-heretic-v3`), `qwen-task`/`qwen-executor`, and Koharu (`openai-compatible/qwen4-35b-a3b-heretic-v3` at `http://127.0.0.1:8081/v1`). Six NixOS/Strata v0.2.35 gotchas to preserve: (1) run `addDriverRunpath` on `libcudart.so.13`/`libcublas*.so.13` as well as `strata`/`strata-vision` (`strata-q4-lite` `0.1.84` no longer ships a separate `strata-q4-lite` binary) plus `LD_LIBRARY_PATH=/run/opengl-driver/lib`; (2) never set `model_name = "qwen4-35b-a3b"` verbatim—`strata_control/qwen4_family.py` maps the bare family name to the `.strata` `Compact` tier, stripping `--kv-grow`, `--prefill`, and `--vision` (use `qwen4-35b-a3b-heretic-v3`); (3) Unsloth UD GGUFs run on the `strata` binary and require `qwen4_split_gguf.py` (`trunk40.gguf`), `iq_pack.py --compat-bf16` (`pack/native_experts.txt` for AVX2 CPUs + `pack/tokenizer/`), `qwen4_mtp_rt.py --experts native` + `data/draft_vocab.bin` (`mtp-rt-blk40/`), calibrated `data/qwen4_strp_ranks.bin` (`expert-profile-40x256.bin`), `--mtp mtp-rt-blk40 --spec 3 --spec-min-p 0.5`, `--native-dense-gguf`, and `--ple-gguf` pointing at `00002-of-00002.gguf`; (4) use `--kv int8 --kv-grow --ram-keep-gib 5` (KL `0.0070` vs FP16 instead of `q4_0`'s `0.0113`, and ~2.1 GiB leaner RAM + faster 16K decode than `--kv-resident 16384`) to stay under the 26 GB RAM cap; (5) keep `ENABLE_PERSISTENT_CONFIG = "False"` in `services.open-webui.environment` so NixOS `OPENAI_API_BASE_URL` overrides SQLite state; (6) stop `strata` before running Koharu's built-in local LLM, `humanizer.service`, or heavy GPU diffusion/inpainting (~7.1 GiB VRAM in use while loaded).
- **On-Demand `agy acp` WebSocket Bridge (`agy-acp.service` for Agmente iOS):** Managed declaratively in `modules/features/ai.nix` HM (`systemd.user.services.agy-acp`, no `Install.WantedBy`) running `@rebornix/stdio-to-ws@0.2.0 --persist --grace-period 604800 --port 8765 "<agy> acp"`. Port `8765` is intentionally left closed in `allowedTCPPorts` so it is reachable only over trusted `tailscale0` (`ws://<tailscale-ip>:8765`, e.g. `100.70.92.34:8765`) and blocked on public Wi-Fi. Stopped automatically on AC unplug by `battery-mode.service` (`modules/features/power.nix`), and toggled without `sudo` via `acp-start`/`acp-stop`, `remote-start`/`remote-stop`, `rofi-power.sh`, and `rofi-wifi.sh`.
- **T3 Code Mobile Pairing (`t3code.service` + `t3-pair`):** Always pair iOS (`T3Code`) using `t3-pair` (`t3 pair --tailscale`) rather than the startup QR code printed by `t3 serve` (`journalctl --user -u t3code`). In `t3` `v0.1.14`, the startup QR code mints an `"administrative-bootstrap"` token whose `dpop-access-token` session is **non-renewable and expires after 1 hour** (causing `POST /oauth/token` `401 invalid_credential` on iOS refresh), whereas `t3 pair --tailscale` mints a `"one-time-token"` link with a **30-day `renewalWindow`**. Also ensure `tailscaled.service` is running before starting `t3code.service` (`t3-start`).
- **Humanizer Local LLM (`humanizer.service` in `modules/features/ai.nix` HM):** On-demand `systemd.user` service (`humanizer-start`/`humanizer-stop`/`humanizer-status`, auto-stopped on battery in `modules/features/power.nix`) running `pkgs.llama-cpp-vulkan` (`llama-server` `1.1.0` on `127.0.0.1:8082`, `--alias humanizer-12b -c 8192 -np 1 -t 8 -tb 12 --fit on --jinja`) for `jialinyyzz/humanizer` (`humanizer-12b-Q8_0.gguf`, 12.7 GB under `~/.local/share/humanizer/`). Four gotchas to preserve: (1) pin `VK_DRIVER_FILES=/run/opengl-driver/share/vulkan/icd.d/nvidia_icd.json` so Vulkan targets the RTX 5060 rather than the Intel iGPU; (2) pass `-t 8 -tb 12` explicitly because `llama.cpp`'s hybrid-core heuristic otherwise defaults to `n_threads = 3` on the 18-core Core Ultra 7 251HX; (3) advertise `limit.context = 65536` in `opencode.json` (while `llama-server` enforces `-c 8192`) so OpenCode's coding-agent system prompt + tool schemas don't trip immediate auto-compaction on turn 1 (`humanizer-12b`'s built-in GGUF Jinja template strips system/tool messages and applies exact upstream sampling defaults `temp=1.0, top_p=0.95, top_k=0, min_p=0, repeat_penalty=1.0`); (4) stop `strata.service` before starting `humanizer.service` for full RTX 5060 GPU offload (~6–7 GiB VRAM + ~7 GiB RAM).

---

## User Prompts & Approved Requirements

11. **Declarative Koharu (`koharu-rs/koharu`) Installation ([`2a4b70c7`](conversation://2a4b70c7-f0a1-4f53-a45c-d4ad1affb2c3), 2026-11-25):**
    - _Prompts:_
      - _"/plan can you figure out how to install koharu on nixos in a way that isn't hacky, ie use a well-known stable way of installing that can later be easilt removed if necessary. Look through `model_knowledge/model-setup.md` if necessary"_
      - _"for question 1 go with option 1, for question 2 ill just invoke nvidia-offload koharu manually, for question 3 yes please"_
    - _User decisions:_ Package Koharu declaratively in a self-contained Home Manager module (`modules/koharu.nix`) using Nixpkgs's standard `pkgs.appimageTools.wrapType2`, keep the `koharu` binary unwrapped so NVIDIA PRIME offload is invoked manually via `nvidia-offload koharu`, and document the final setup in `model-setup.md`.

12. **Declarative Antigravity Remote-Control Daemon (`agy remote-control`) with AC/Battery Power Switching ([`9a642354`](conversation://9a642354-7368-415b-b35a-6f53e5b9e307), 2026-11-29):**
    - _Prompts:_
      - _"can you enable `agy remote-control start` declaritvely in my nixos configuration. I want it so that when my laptop is not plugged into power, it follows the standard script already on my system and shuts off the remote-control start, but when i plug power back in it automaitcally launches agy remote-control again. Use `model_knowledge/model-setup.md` if necessary. Make sure that the power saving feature works before finishing, and add to the .md file once it is confirmed to be working by me."_
      - _"Alright, go ahead with the changes you made, keeping in mind what the document states it eg preferred way of writing about the document and how to think about writing the documentation"_
    - _User decisions:_ Replace the imperative `agy remote-control start` unit with a declarative Home Manager `systemd.user.services.antigravity-cli-daemon` (`ConditionACPower = true`) and integrate stop/start into `configuration.nix`'s existing `battery-mode` and `ac-mode` services.

25. **Declarative `Strata` Local LLM Server Sharing Koharu's `Qwen3.6-35B-A3B` GGUF + 200K Context + CPU Vision + Open WebUI ([`c3fc4198`](conversation://c3fc4198-84f6-4142-a663-dcdc937d839c), 2026-12-01):**
    - _Prompts:_
      - _"can you research what would be the best model for writing code and general thinking / doing tasks that require intelligence on my hardware. I want the smartest possible with a context window of around 200k. Im using this reddit post as a reference `https://www.reddit.com/r/LocalLLaMA/s/N9bXtiJ3wP`"_
      - _"step down to qwen3.4-35b a3b, but i have a question before doing this. Can i use this model for koharu, as currently i have qwen 3.6 35b a3b installed to do manga translation, and i dont want to double my storage usage for basically the same model, propose a few solutions to this if there is a way possible to use the strata model for koharu"_
      - _"can you do option 1 and wire it into open webui, make sure to use the reddit posts recommendation if thats the best optimization, or try to find other optimizations that keep my use case in mind."_
      - _"does it have vision capability?"_ → _"yes please"_ _(enable CPU vision and remove extra dropdown aliases)_ → _"can you document the final solution in `model_knowledge/model-setup.md` for the local llm setup that points to koharus ai"_
    - _User decisions:_ Reuse Koharu's existing `Qwen3.6-35B-A3B-Uncensored-HauhauCS-Aggressive-Q4_K_P.gguf` (21.8 GiB) and matching `mmproj` in place (**0 GB duplicated**), run `Niko1221/Strata` declaratively as an on-demand systemd service (`strata.service` on `127.0.0.1:8081`) wired into Open WebUI (`http://localhost:8080`) with a single `qwen3.6-35b-a3b` entry, use **200K context (`204800`) + `--kv fp4`** for the 8 GB RTX 5060 / 32 GB RAM envelope, enable elastic **CPU vision** (`strata-vision`, `gpu = false`), and stop `strata.service` automatically in `battery-mode`.

29. **On-Demand `agy acp` WebSocket Bridge for Agmente iOS (`agy-acp.service`) ([`7ebb1b87`](conversation://7ebb1b87-5677-4978-8133-268aea0a02be), 2026-12-02):**
    - _Prompts:_
      - _"/plan looking at `@[model_knowledge/model-setup.md]`, can you see how I would do it so that i can enable acp for agy in a similar format to how it is currently for tailscale or rustdesk. Ask me questions about implementation"_
      - _"im running agmente on ios, can you tell me how I would connect to this laptop, including if its ws or wss, what to put for host and working directory"_ → _"go ahead with the switch and do both 1 and 2"_
    - _User decisions:_ Run `@rebornix/stdio-to-ws@0.2.0` (`--persist --grace-period 604800 --port 8765`) wrapping `agy acp` as an on-demand `systemd.user` service (`agy-acp.service`) reachable over Tailscale (`ws://<tailscale-ip>:8765`), auto-stopped by `battery-mode` (never auto-started on AC), and toggled without `sudo` via Zsh aliases (`acp-start`/`acp-stop`, included in `remote-start`/`remote-stop`) and both Rofi Power (`rofi-power.sh`) and Network (`rofi-wifi.sh`) applets.

34. **`Qwen3.6-35B-A3B` → `Qwen4-35B-A3B` Heretic v2 (`UD-IQ4_XS`) Migration on `Strata v0.2.28` ([`e67e8323`](conversation://e67e8323-1ca1-49dd-ae70-1e783bc4b4cb), 2026-12-06):**
    - _Prompts:_
      - _"can you plan, then wrtie implementation plan and then execute implementation plan regarding the local ai on my system. Looking at `nixos-dotfiles/model_knowledge/model-setup.md`, can you find which version of qwen 4 35b a3b is best suited for my pruposes. Ask me questions on what I need in the model, if possilbe id like it to be uncensored so i can do manga translation using koharu, but if the base qwen 4 works fine for that, please tell me. Currently i have an abliterated version of qwen 3.6 a3b installed on my system. Use strata to install qwen4. I want to do a migration from qwen 3.6 35b a3b to qwen 4 35b a3b."_
      - _"i would mainly be using qwen 4 as an execution agent that neon high as a planner would assign tasks to and check up on if it consistently failed. I would also use it to do browser tasks (doing tasks thorugh browser neon wants to do)... I would like to have vision input in koharu when doing manga translation, and image input wouldnt hurt. On the basis of ram, i have 30.8 gb of ram, so Id like to use max 26 gb of it"_
      - _"go with iq4_xs... The post-verification for qwen 3.6 sounds good"_ → _"yes, approved the plan, execute it. Dont implement the on demand 1m context window helper."_
    - _User decisions:_ Migrate from Qwen 3.6 to **`OS-Software/Qwen4-35B-A3B-Uncensored-Heretic-v2-GGUF` (`UD-IQ4_XS` + `mmproj-BF16`)** (specifically abliterated on Japanese + English prompts with low KL `0.0565`/`0.0704` and strong coding retention), serve it via prebuilt **`Strata v0.2.28`** (`strata-q4-lite` `0.1.75.1` + `strata-control` `0.1.75.2`) at **200K context** (`--kv q4_0 --kv-grow`) with `--ram-keep-gib 5` (enforcing ≤26 GB total RAM) and elastic CPU vision (`strata-vision`), skip any 1M on-demand helper, share `http://127.0.0.1:8081/v1` with both Open WebUI (`:8080`) and Koharu's OpenAI-compatible custom endpoint, and delete the old 23 GB Qwen 3.6 cache post-verification while keeping Koharu's 5.8 GB `Qwen3-VL-8B-Instruct-GGUF` fallback.

35. **Declarative `jialinyyzz/humanizer` (`12B Q8_0`) via `llama-cpp-vulkan` for T3 Code ([`6bb50acf`](conversation://6bb50acf-54f8-4819-b342-4ad4b7508e5c), 2026-12-09):**
    - _Prompts:_
      - _"looking at @nixos-dotfiles/model_knowledge/model-setup.md , can you install jialinyyzz/humanizer as a model for my system"_
      - _"its fine if you install a service like llama.cpp or something else, i just want this to work inside t3code"_ + selected `Q8_0` (12.7 GB).
    - _User decisions:_ Download `jialinyyzz/humanizer` (`humanizer-12b-Q8_0.gguf`, SHA-256 verified) under `~/.local/share/humanizer/`, serve it on-demand via prebuilt `pkgs.llama-cpp-vulkan` (`systemd.user.services.humanizer` on `127.0.0.1:8082`), wire `humanizer/humanizer-12b` into `opencode.json` so T3 Code's OpenCode provider exposes it directly, add `humanizer-start`/`humanizer-stop`/`humanizer-status` Zsh aliases, and auto-stop it in `battery-mode.service`.

36. **`Qwen4-35B-A3B` Heretic v2 → Heretic v3 (`UD-IQ4_XS`) + `Strata v0.2.35` Upgrade & Connector Sync ([`dae9d770`](conversation://dae9d770-a31b-4175-b369-b7e0bd94042a), 2026-12-19):**
    - _Prompts:_
      - _"looking at `@[nixos-dotfiles/model_knowledge/model-setup.md]` can you delete my current qwen 4 35b a3b model and download the model through strata so that I can use the q4_xs heretic v3 qwen 4 35b a3b model from os-software. Use the best settings you possibly can for the new model so that it has a 200k context window and has similar or better perforamnce to my current qwen 4 setup, but utlimately value intelligence. Try to fix and issues where connectors that use qwen 4 (like koharu, qwen-execute skill in agy or t3code etc) can use it and if you cant fix it warm me about so i can manually change it. Once your done test tokens per second and report back to me."_
    - _User decisions:_ Delete Heretic v2, migrate to `OS-Software/Qwen4-35B-A3B-Uncensored-Heretic-v3-GGUF` (`UD-IQ4_XS` + byte-identical `00002-of-00002.gguf` PLE shard and `mmproj-Qwen4-35B-A3B-BF16.gguf`, plus extracted 2026-12-07 `blk.40` MTP runtime), upgrade Strata to `v0.2.35` (`strata-control 0.1.85` + `strata-q4-lite 0.1.84`), prioritize intelligence with `--kv int8 --kv-grow --ram-keep-gib 5` + calibrated `qwen4_strp_ranks.bin` + lossless `--mtp mtp-rt-blk40 --spec 3 --spec-min-p 0.5`, and update all connectors (`opencode.json`, `qwen-task.sh`, `test-qwen-task.sh`, `qwen-executor/SKILL.md`, `~/.t3/userdata/settings.json`, `~/.koharu/config.toml`).

---

## Architecture, Design Philosophy & Files Changed

### Part 11: Declarative Koharu (`koharu-rs/koharu`) Installation

#### Design Philosophy & Decisions

- **First-Party `pkgs.appimageTools.wrapType2` Over Source Builds or Imperative AppImages:** `koharu-rs/koharu` is not in `nixpkgs` or Flathub and has no upstream `flake.nix`, while its official GitHub releases ship a self-contained CEF + GTK4 + Rust ML `.AppImage` with bundled CUDA/cuDNN runtimes. Wrapping the pinned `koharu_${version}_amd64.AppImage` (`0.99.0`, no `v` prefix in release tags) with Nixpkgs's standard `appimageTools.wrapType2` provides a reproducible FHS `bubblewrap` sandbox without `nix-ld`, global `LD_LIBRARY_PATH` hacks, or fragile local Rust+CUDA+CEF builds.
- **Exact ELF Dependencies & Desktop Integration:** `extraPkgs` supplies the verified `DT_NEEDED` libraries for `usr/bin/koharu` and `usr/bin/libcef.so` (`gtk4`, `graphene`, `gdk-pixbuf`, `cairo`, `pango`, `glib`, `fontconfig`, `nss`, `nspr`, `atk`, `at-spi2-atk`, `at-spi2-core`, `dbus`, `cups`, `alsa-lib`, `libxkbcommon`, `libdrm`, `mesa`, `vulkan-loader`, `systemdLibs`). `extraInstallCommands` extracts `usr/share/applications/koharu.desktop` (already `Exec=koharu`) and `usr/share/icons` so `rofi` discovers it cleanly.
- **Opt-In NVIDIA PRIME Offload, CUDA 13.3 Driver & Trivial Removal:** Leaving `koharu` unwrapped preserves D3cold power savings by default; invoking `nvidia-offload koharu` uses the RTX 5060 via `/run/opengl-driver/lib` (bind-mounted into the FHS sandbox via `/run`). Koharu `0.99.0` requires CUDA `13.3` (`13030`, NVIDIA R610+); NixOS's default `nvidiaPackages.stable` (`595.112.07`, CUDA `13.2` / `13020`) causes Koharu to reject CUDA and fall back to CPU/Intel Vulkan, so `configuration.nix` sets `hardware.nvidia.package = config.boot.kernelPackages.nvidiaPackages.latest;` (`615.78.08`). Removing Koharu cleanly requires only deleting `modules/koharu.nix`, removing its 1-line import in `home.nix`, and running `nrs` (plus optionally deleting runtime model caches in `~/.local/share/koharu` / `~/.cache/koharu`).

#### Files Changed

- **`modules/koharu.nix`:** Self-contained Home Manager module fetching and wrapping `koharu` `0.99.0` via `pkgs.appimageTools.wrapType2` with verified CEF/GTK4 `extraPkgs`, `.desktop` file, and icons.
- **`home.nix`:** Added `./modules/koharu.nix` to `imports`.
- **`configuration.nix`:** Set `hardware.nvidia.package = config.boot.kernelPackages.nvidiaPackages.latest;` (`615.78.08`) to satisfy Koharu's CUDA `13.3` (`13030`) driver requirement.

---

### Part 12: Declarative Antigravity Remote-Control Daemon (`antigravity-cli-daemon`) & AC/Battery Power Switching

#### Design Philosophy & Decisions

- **Declarative User Unit Over Imperative `agy remote-control start`:** Running `agy remote-control start` imperatively writes `~/.config/systemd/user/antigravity-cli-daemon.service` with a hardcoded `/nix/store/<hash>-google-antigravity-cli-.../bin/agy` path, which breaks after `nrsu` + `sncgd` garbage collection. Defining `systemd.user.services.antigravity-cli-daemon` in `home.nix` keeps `ExecStart` pinned to `${inputs.antigravity-nix.packages.${pkgs.stdenv.hostPlatform.system}.google-antigravity-cli}/bin/agy remote-control serve` so upgrades automatically update and restart the unit, while preserving the exact upstream unit name (`antigravity-cli-daemon.service`) so `agy remote-control status` continues to work natively.
- **AC-Only Startup Guard (`ConditionACPower = true`):** Adding `ConditionACPower = true` to `[Unit]` prevents `default.target` (with `users.users.smalldog.linger = true`) or Home Manager activation (`nrs`) from starting the daemon when booting or rebuilding on battery; on AC (`ACAD/online = 1`, with USB-C ports at `0`), it starts automatically.
- **Clean Root-to-User Power Switching (`battery-mode` / `ac-mode`):** `configuration.nix`'s existing udev-triggered `battery-mode.service` and `ac-mode.service` run as `root` and control `smalldog`'s user manager directly via `systemctl --machine=smalldog@.host --user --no-block stop|start antigravity-cli-daemon.service || true` (supported natively by systemd 262 without `systemd-machined` or `su`/PAM session overhead). Stopping the systemd unit halts the daemon on battery without invoking `agy remote-control stop` (which would unregister the machine's Remote Control instance name), and `ac-mode` brings it right back when AC returns.

#### Files Changed

- **`home.nix`:** Added `systemd.user.services.antigravity-cli-daemon` (`ConditionACPower = true`, `ExecStart = ".../bin/agy remote-control serve"`, `WantedBy = [ "default.target" ]`).
- **`configuration.nix`:** Extended `systemd.services.battery-mode` and `systemd.services.ac-mode` to stop/start `antigravity-cli-daemon.service` via `systemctl --machine=smalldog@.host --user --no-block`.

---

### Part 25: Declarative `Strata v0.2.35` Local LLM Stack Running `Qwen4-35B-A3B` Heretic v3 `UD-IQ4_XS` (`200K` Context + `int8` KV + Built-in 2026-12-07 MTP + CPU Vision)

#### Design Philosophy & Decisions

- **Why `OS-Software/Qwen4-35B-A3B-Uncensored-Heretic-v3-GGUF` (`UD-IQ4_XS`) on `Strata v0.2.35`:**
  - Heretic v3 uses a native BF16 OT-Ridge edit touching only 44 2D projection tensors (**0 of 40 routed experts modified**, and all 30 official **2026-12-07 MTP `blk.40.*`** tensors left bit-identical to upstream), cutting refusals to `2/208` non-think and `0/47` thinking-on while restoring MMLU to `81.51%` (`-0.07 pt` vs base, `+0.96 pt` vs v2) and lowering JA/EN KL divergence (`0.0462`/`0.0581`). Its 11.52 GB `00002-of-00002.gguf` PLE n-gram table and 861 MiB `mmproj-Qwen4-35B-A3B-BF16.gguf` are SHA-256 byte-identical to v2.
  - Prebuilt **`Strata v0.2.35`** (`strata-q4-lite 0.1.84` CUDA 13 + `strata-control 0.1.85`) runs Unsloth UD GGUFs on its unified `strata` engine with native `--vision` (`strata-vision`), NVMe-streamed PLE (`--ple-gguf`), calibrated 40×256 STRP expert routing (`data/qwen4_strp_ranks.bin`), and native 2026-12-07 MTP speculative decoding (`mtp-rt-blk40`). Total disk usage is **32 GiB** under `~/.local/share/strata/models/qwen4-35b-a3b-heretic-v3/` after removing the redundant unsplit `00001-of-00002.gguf` shard.
- **200K Context, Maximum Intelligence & Verified ≤26 GB RAM Envelope (RTX 5060 8 GB VRAM / 30.8 GiB RAM):**
  - **`--kv int8 --kv-grow --ram-keep-gib 5`:** Because `Qwen4-35B-A3B` has 30 linear Gated DeltaNet layers and only 10 sparse attention layers, `int8` KV cache achieves near-FP16 fidelity (KL `0.0070` vs `q4_0`'s `0.0113`) while `--kv-grow` allocates VRAM cells on demand—empirically ~2.1 GiB leaner in RAM than `--kv-resident 16384` (`24.3–25.3 GiB` vs `26.4 GiB` total system RAM) and faster at 16K context.
  - **Lossless 2026-12-07 MTP (`--mtp mtp-rt-blk40 --spec 3 --spec-min-p 0.5 --prefill 4096`):** Verified live on RTX 5060 Laptop: **99.1 tok/s** median short coding decode (69.8–82.2% MTP accept, vs `65.7–66.8 tok/s` without MTP and `70–77 tok/s` on old v2), **110.8 tok/s** thinking-on (92.9% accept), **1,810 tok/s prefill / 100.4 tok/s decode** at 4K, **1,894 tok/s prefill / 77.4–86.7 tok/s decode** at 16K, **7,060 / 8,151 MiB VRAM**, and **25.3 GiB total system RAM** (`5.5 GiB` available) under full text + vision load.
- **Prepared Trunk, AVX2 Native Pack, MTP Runtime & Calibrated Profile:**
  - `tools/qwen4_split_gguf.py` produces the 40-layer trunk (`qwen4-heretic-v3-ud-iq4_xs-trunk40.gguf`, 19 GiB); `tools/iq_pack.py --compat-bf16` builds `pack/` (`native_experts.txt` for AVX2 CPUs + `pack/tokenizer/` with `pre = qwen4`); `tools/qwen4_mtp_rt.py --experts native` + `data/draft_vocab.bin` builds `mtp-rt-blk40/` (593 MiB); `qwen4_family.load_calibrated_profile` installs `data/qwen4_strp_ranks.bin` as `expert-profile-40x256.bin` (81 KiB).
- **Zero-VRAM Elastic CPU Vision & All-Connector Integration:**
  - `strataConfig` enables `--vision` + elastic CPU `strata-vision` (`gpu = false`, `elastic = true`, `max_tokens = 512`) so text-only agent sessions pay zero vision overhead while image requests work in ~2s.
  - Wired across Open WebUI (`:8080`, `ENABLE_PERSISTENT_CONFIG = "False"`), OpenCode (`opencode.json` → `strata/qwen4-35b-a3b-heretic-v3`), `qwen-task` (`scripts/qwen-task.sh` + `scripts/test-qwen-task.sh`), Antigravity's `qwen-executor` skill (`config/antigravity/skills/qwen-executor/SKILL.md`), T3 Code (`~/.t3/userdata/settings.json` favorite), and Koharu (`~/.koharu/config.toml` → `openai-compatible/qwen4-35b-a3b-heretic-v3`).
- **Declarative NixOS Packaging & Zero Boot-Time dGPU Pinning:**
  - `strata-q4-lite` (`0.1.84`) is packaged with `autoPatchelfHook` + `addDriverRunpath` on `strata`, `strata-vision`, and bundled CUDA 13 libraries (`libcudart.so.13`, `libcublas.so.13`, `libcublasLt.so.13`), paired with `LD_LIBRARY_PATH=/run/opengl-driver/lib`.
  - `strata-control` (`0.1.85`) runs via Nixpkgs `python312.withPackages` (`jinja2`, `numpy`, `pillow`, `psutil`, `pyyaml`, `regex`, `requests`, `tqdm`, `zstandard`).
  - `systemd.services.strata` runs on-demand (`wantedBy = []`) as `smalldog:users` and is stopped automatically by `battery-mode` in `modules/features/power.nix`.

#### Files Changed

- **`modules/features/ai.nix`:** Upgraded `strata-q4-lite` to `0.1.84` (unified `strata` + `strata-vision`, CUDA 13) and `strata-control` to `0.1.85`; updated `systemd.services.strata` and `strataConfig` to `qwen4-35b-a3b-heretic-v3` with `--kv int8 --kv-grow --ram-keep-gib 5 --mtp mtp-rt-blk40 --spec 3 --spec-min-p 0.5 --prefill 4096 --vision`; updated `xdg.configFile."opencode/opencode.json"` to `strata/qwen4-35b-a3b-heretic-v3`.
- **`scripts/qwen-task.sh`, `scripts/test-qwen-task.sh`, & `config/antigravity/skills/qwen-executor/SKILL.md`:** Updated default model ID to `strata/qwen4-35b-a3b-heretic-v3` (`27/27` tests passing).
- **`~/.t3/userdata/settings.json` & `~/.koharu/config.toml` (imperative app state):** Updated T3 Code favorite to `strata/qwen4-35b-a3b-heretic-v3` and Koharu `[pipeline.translator]`/`[agent]` to `openai-compatible/qwen4-35b-a3b-heretic-v3`.
- **`modules/features/power.nix`:** Keeps `strata.service` and `open-webui.service` in `battery-mode`'s `systemctl --no-block stop` list.

---

### Part 29: On-Demand `agy acp` WebSocket Bridge for Agmente iOS (`agy-acp.service`)

#### Design Philosophy & Decisions

- **Why `@rebornix/stdio-to-ws` as a `systemd.user` Service (`home.nix`):**
  - `agy acp` is a `stdio`-only JSON-RPC 2.0 server, whereas **Agmente on iOS** connects over WebSockets (`ws://` or `wss://`) using `@rebornix/stdio-to-ws`.
  - Running `agy-acp.service` as an on-demand `systemd.user` service in `home.nix` (no `Install.WantedBy`, matching `antigravity-cli-daemon.service`) gives `agy acp` native access to `smalldog`'s `~/.gemini/antigravity-cli/` auth state and full user `$PATH`, requires **zero `sudo` rules** to toggle, and isolates bridged `agy acp` child processes inside the service's cgroup so stopping the service reaps remote sessions cleanly without touching local desktop `agy acp` sessions.
  - Passing `--persist --grace-period 604800` (7 days) keeps active ACP sessions alive across iOS sleep/network drops.
- **Tailscale-Only Exposure (`ws://`) Without Opening Public Firewall Ports:**
  - `stdio-to-ws` listens on port `8765`, which is **not** added to `networking.firewall.allowedTCPPorts`. Because `tailscale0` is in `networking.firewall.trustedInterfaces` (`units-nix/networking.nix`), Agmente reaches `ws://<tailscale-ip>:8765` directly over Tailscale's WireGuard-encrypted tunnel while port `8765` stays completely blocked on public Wi-Fi (e.g., UBCO Secure).
- **Unified Battery Shutdown & Toggle Surfaces:**
  - `battery-mode.service` (`units-nix/power.nix`) stops `agy-acp.service` alongside `antigravity-cli-daemon.service` via `systemctl --machine=smalldog@.host --user --no-block stop`; `ac-mode.service` leaves it off until manually started.
  - Toggled via `acp-start`/`acp-stop` and `remote-start`/`remote-stop` (`home.nix`), `rofi-power.sh`, and `rofi-wifi.sh`.

#### Files Changed

- **`home.nix`:** Added on-demand `systemd.user.services.agy-acp` (`npx --yes @rebornix/stdio-to-ws@0.2.0 --persist --grace-period 604800 --port 8765 "<agy> acp"`), plus `acp-start`/`acp-stop` aliases and `agy-acp.service` in `remote-start`/`remote-stop`.
- **`units-nix/power.nix`:** Added `agy-acp.service` to `battery-mode.service`'s user-unit stop list alongside `antigravity-cli-daemon.service`.
- **`scripts/rofi-applets/rofi-power.sh` & `scripts/rofi-applets/rofi-wifi.sh`:** Added live `AGY ACP` `[ON]`/`[OFF]` badges (including `ACP:` in the Network header pill) and single-click `systemctl --user start|stop agy-acp.service` toggles.

---

### Part 35: Declarative `jialinyyzz/humanizer` (`12B Q8_0`) via `llama-cpp-vulkan` for T3 Code

#### Design Philosophy & Decisions

- **Prebuilt `pkgs.llama-cpp-vulkan` Over Source-Built CUDA or Ollama:** `jialinyyzz/humanizer` is a fine-tuned `google/gemma-4-12B` text-completion GGUF (not Qwen4 MoE, so Strata cannot run it). Upstream recommends `llama.cpp` (`llama-server --jinja`) because the GGUF header embeds both the exact byte-for-byte humanizer prompt template (which extracts the last user message and ignores system/tool turns) and the evaluated sampling defaults (`temperature = 1.0`, `top_p = 0.95`, `top_k = 0`, `min_p = 0`, `repeat_penalty = 1.0`). Using Nixpkgs's cached `pkgs.llama-cpp-vulkan` (`1.1.0`, 14 MiB binary fetch) avoids compiling CUDA from scratch while accelerating inference on the RTX 5060 via `VK_DRIVER_FILES=/run/opengl-driver/share/vulkan/icd.d/nvidia_icd.json`.
- **On-Demand `systemd.user` Service (`:8082`) + Hybrid CPU Thread Tuning:** Running `humanizer.service` as a `systemd.user` unit (matching `t3code.service` and `agy-acp.service`) eliminates `sudo` prompts for `humanizer-start`/`humanizer-stop` while keeping zero boot-time dGPU pinning and automatic shutdown in `battery-mode.service`. `--fit on` automatically splits the 12.7 GB `Q8_0` weights across available RTX 5060 VRAM and system RAM without OOM-crashing even if `strata.service` is active; explicit `-t 8 -tb 12` overrides `llama.cpp`'s 3-thread hybrid-core default on the 18-core Core Ultra 7 251HX (verified 20x faster CPU decode: `0.33 → ~7 tok/s`).
- **T3 Code / OpenCode Compaction Workaround (`limit.context = 65536`):** OpenCode's coding-agent system prompt + tool definitions exceed `8192 - 4096 = 4096` tokens, which caused OpenCode to trigger immediate auto-compaction on turn 1 when `limit.context` was `8192`. Advertising `65536` in `opencode.json` prevents client-side compaction while `llama-server`'s built-in GGUF Jinja template strips system/tool messages and runs the actual draft safely within `-c 8192`.

#### Files Changed

- **`modules/features/ai.nix`:** Added `pkgs.llama-cpp-vulkan` to `environment.systemPackages`, added on-demand `systemd.user.services.humanizer` (`127.0.0.1:8082`, `--alias humanizer-12b -c 8192 -np 1 -t 8 -tb 12 --fit on --jinja`), wired `provider.humanizer` (`humanizer/humanizer-12b`) into `xdg.configFile."opencode/opencode.json"`, packaged `hz` (`sgaofen/humanizer-local-model` with `python-docx` and default `SERVER_URL` patched to `http://127.0.0.1:8082`), and added `humanizer-start`/`humanizer-stop`/`humanizer-status` Zsh aliases.
- **`modules/features/power.nix`:** Added `humanizer.service` to `battery-mode.service`'s user-unit stop list alongside `t3code.service`.
