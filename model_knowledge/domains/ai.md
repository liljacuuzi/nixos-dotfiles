# AI Stack & Local LLMs (`Basalt`, `Qwen4`, `Koharu`, `agy` Daemons & ACP)

> **Master Router & Filing Rules:** [../model-setup.md](../model-setup.md)
> **Owns:** `modules/features/ai.nix`
> **Scope:** Declarative `Basalt v0.11.0` serving `nokeepai/Qwen4-35B-A3B-Unbound-Basalt` v2.0 (`NVFP4-PLE-Q8_0`, 200K elastic `kv=int8`, `ple-io=direct`, DFlash 2 + 2026-12-07 MTP, CPU vision) for Open WebUI, OpenCode/T3 Code, `qwen-task`, & Koharu, Koharu AppImage packaging, `antigravity-cli-daemon` AC/battery power switching, and on-demand `agy-acp` WebSocket bridge for Agmente iOS.

---

## Quick Reference & Gotchas

- **Koharu (`modules/features/ai.nix` HM):** Pinned AppImage (`koharu-rs/koharu`, tags have no `v` prefix) wrapped via `pkgs.appimageTools.wrapType2` (CEF + GTK4 `extraPkgs`). Requires NVIDIA R610+ (`hardware.nvidia.package = config.boot.kernelPackages.nvidiaPackages.latest;` in `modules/features/graphics.nix`) for CUDA `13.3` (`13030`) acceleration (known upstream note: `615.78.08` open module on Linux `7.3.5` currently reports `Runtime D3 status: Not supported`, keeping `0000:01:00.0` `active` until a driver/kernel update fixes it—left as-is intentionally); run `nvidia-offload koharu` to also offload UI rendering to the RTX 5060; upgrade by bumping `version` + `hash` in `modules/features/ai.nix`; remove cleanly by deleting its Koharu block and running `nrs`.
- **Antigravity Remote-Control Daemon (`antigravity-cli-daemon.service`):** Managed declaratively in `modules/features/ai.nix` HM (on-demand via `remote-start`/`remote-stop` and auto-stopped on battery via `my.power.batteryStopUserServices` in `modules/profiles/laptop.nix`). Do **not** run imperative `agy remote-control start` (writes a hardcoded `/nix/store` unit that conflicts with Home Manager and breaks on GC) or `agy remote-control stop` (unregisters the machine's Remote Control instance name); use `agy remote-control status` or `systemctl --user` to inspect/control it.
- **Basalt Local LLM (`basalt.service` in `modules/features/ai.nix`):** On-demand service (`sudo systemctl start basalt open-webui`, stop with `sudo systemctl stop basalt open-webui`; auto-stopped on battery in `modules/profiles/laptop.nix` via `my.power.batteryStopSystemServices`) serving `nokeepai/Qwen4-35B-A3B-Unbound-Basalt` v2.0 (`Qwen4-35B-A3B-Unbound-NVFP4-PLE-Q8_0.basalt`, `41.56 GiB` under `~/.local/share/basalt/models/qwen4-35b-a3b-unbound/`, SHA-256 `b0b31dd7...bc79`) at **200K elastic context** (`kv=int8`, `kv-pool=true`, `ple-io=direct`, `vision=cpu`, `resident-budget-gib=14`, `ram-reserve-mib=3072`, `checkpoint-pool-mib=512`; **~210.7 tok/s** warm coding decode, **~168.7 tok/s** thinking-on, **4,705 / 3,970 tok/s** prefill at 6.5K/26.5K, `378 ms` CPU vision encode, **7.1 GiB VRAM**, **~23 GiB total RAM / `7.7 GiB` available**, `18.8 GiB` Basalt RSS with `0 B` Basalt swap and `0.0 GiB` experts on SSD) for Open WebUI (`:8080`), OpenCode/T3 Code (`basalt/qwen4-35b-a3b-unbound`), `qwen-task`/`qwen-executor`, and Koharu (`openai-compatible/qwen4-35b-a3b-unbound` at `http://127.0.0.1:8081/v1`). Six NixOS/Basalt `v0.11.0` gotchas to preserve: (1) `basalt-v0.11.0-linux-x64.tar.gz` omits CUDA libraries—link runtime cuBLAS 13 from the multi-output **`${lib.getLib pkgs.cudaPackages.libcublas}/lib`** (NOT the empty default output) alongside `/run/opengl-driver/lib` in both `makeWrapper` and `systemd.services.basalt`; (2) copy `pyproject.toml` and `uv.lock` into `$out/share/basalt/`—`serve/doctor.py` reads `uv.lock` and accepts Nixpkgs's `python312` package versions automatically via PEP 668's `EXTERNALLY-MANAGED` marker when passed `--python`; (3) install the generated `basalt-qwen4.json` into writable `/var/lib/basalt/basalt-qwen4.json` in `ExecStartPre` so Basalt can write `basalt-qwen4.totals.json` without `Read-only file system` warnings against `/nix/store`; (4) pair `resident-budget-gib = 14` with `ram-reserve-mib = 3072` (holds all `13.18 GiB` non-VRAM experts + swap places in RAM with `0.0 GiB` on SSD while preventing Basalt from over-pinning `~3.9 GiB` of duplicate prompt-path slots and swapping); (5) keep `ENABLE_PERSISTENT_CONFIG = "False"` in `services.open-webui.environment` so NixOS `OPENAI_API_BASE_URL` overrides SQLite state; (6) stop `basalt` before running Koharu's built-in local LLM or heavy GPU diffusion/inpainting (~7.1 GiB VRAM in use while loaded).
- **On-Demand `agy acp` WebSocket Bridge (`agy-acp.service` for Agmente iOS):** Managed declaratively in `modules/features/ai.nix` HM (`systemd.user.services.agy-acp`, no `Install.WantedBy`) running `@rebornix/stdio-to-ws@0.2.0 --persist --grace-period 604800 --port 8765 "<agy> acp"`. Port `8765` is intentionally left closed in `allowedTCPPorts` so it is reachable only over trusted `tailscale0` (`ws://<tailscale-ip>:8765`, e.g. `100.70.92.34:8765`) and blocked on public Wi-Fi. Stopped automatically on AC unplug by `battery-mode.service` (`modules/features/power.nix`), and toggled without `sudo` via `acp-start`/`acp-stop`, `remote-start`/`remote-stop`, `rofi-power.sh`, and `rofi-wifi.sh`.
- **T3 Code Mobile Pairing (`t3code.service` + `t3-pair`):** Always pair iOS (`T3Code`) using `t3-pair` (`t3 pair --tailscale`) rather than the startup QR code printed by `t3 serve` (`journalctl --user -u t3code`). In `t3` `v0.1.14`, the startup QR code mints an `"administrative-bootstrap"` token whose `dpop-access-token` session is **non-renewable and expires after 1 hour** (causing `POST /oauth/token` `401 invalid_credential` on iOS refresh), whereas `t3 pair --tailscale` mints a `"one-time-token"` link with a **30-day `renewalWindow`**. Also ensure `tailscaled.service` is running before starting `t3code.service` (`t3-start`).
- **Noctalia AI Mission Control (`local/ai-control` + `/run/current-system/sw/bin/ai-control`):** `scripts/ai-control.sh` checks NVIDIA PCI `power/runtime_status` dynamically (`vendor=0x10de`, `class=0x03*`) before invoking `nvidia-smi` so a suspended RTX 5060 in `D3cold` is never woken; enforces `basalt.service` ↔ `ollama.service` mutual exclusion on 8 GB VRAM; auto-starts `tailscaled.service` before `t3code`/`agy-acp` starts (while `preset stop-all` leaves `tailscaled` untouched); caches `agy usage --json` (5m TTL, async `refresh-usage` only—never blocking `status`) and parses live active conversation context tokens offline from `~/.gemini/antigravity-cli/brain/<id>/.system_generated/logs/transcript.jsonl`.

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

36. **`Qwen4-35B-A3B` Heretic v2 → Heretic v3 (`UD-IQ4_XS`) + `Strata v0.2.35` Upgrade & Connector Sync ([`dae9d770`](conversation://dae9d770-a31b-4175-b369-b7e0bd94042a), 2026-12-19):**
    - _Prompts:_
      - _"looking at `@[nixos-dotfiles/model_knowledge/model-setup.md]` can you delete my current qwen 4 35b a3b model and download the model through strata so that I can use the q4_xs heretic v3 qwen 4 35b a3b model from os-software. Use the best settings you possibly can for the new model so that it has a 200k context window and has similar or better perforamnce to my current qwen 4 setup, but utlimately value intelligence. Try to fix and issues where connectors that use qwen 4 (like koharu, qwen-execute skill in agy or t3code etc) can use it and if you cant fix it warm me about so i can manually change it. Once your done test tokens per second and report back to me."_
    - _User decisions:_ Delete Heretic v2, migrate to `OS-Software/Qwen4-35B-A3B-Uncensored-Heretic-v3-GGUF` (`UD-IQ4_XS` + byte-identical `00002-of-00002.gguf` PLE shard and `mmproj-Qwen4-35B-A3B-BF16.gguf`, plus extracted 2026-12-07 `blk.40` MTP runtime), upgrade Strata to `v0.2.35` (`strata-control 0.1.85` + `strata-q4-lite 0.1.84`), prioritize intelligence with `--kv int8 --kv-grow --ram-keep-gib 5` + calibrated `qwen4_strp_ranks.bin` + lossless `--mtp mtp-rt-blk40 --spec 3 --spec-min-p 0.5`, and update all connectors (`opencode.json`, `qwen-task.sh`, `test-qwen-task.sh`, `qwen-executor/SKILL.md`, `~/.t3/userdata/settings.json`, `~/.koharu/config.toml`).

37. **`Strata v0.2.35` → `Basalt v0.11.0` + `Qwen4-35B-A3B-Unbound` v2.0 (`NVFP4-PLE-Q8_0`) Migration ([`9c05b08f`](conversation://9c05b08f-6b1d-47e0-99bc-97a5128b418f), 2026-12-24):**
    - _Prompts:_
      - _"can you tell me if a basalt running qwen4-35b-a3b would produce more tokens per second on my system compared to strata, and if basalt offers an uncensored model that preserves intelligence just as much as my current qwen config or better."_
      - _"go with with unbound-basalt. I like the dynamic allocation that has a maximum of 200k context window so that as well. Keep vision on cpu for basalt. Before implementing, can you suggest if full NVFP4 is better than and amount of quantization on some parts"_ → _"go with the recommended option for quantization combo, and go for the recommended option for the migration strategy"_ → _"lgtm, go ahead"_ → _"go native"_
    - _User decisions:_ Cleanly replace `Strata` with declarative `Basalt v0.11.0` serving `nokeepai/Qwen4-35B-A3B-Unbound-Basalt` v2.0 (`Qwen4-35B-A3B-Unbound-NVFP4-PLE-Q8_0.basalt`, `41.56 GiB` mixed-precision: NVFP4 routed experts, `int8` dense/head, `FP8` hyper-connections, NVMe-streamed `Q8_0` PLE, DFlash 2 + 2026-12-07 MTP, BF16 vision), configured with dynamic `kv-pool=true` up to `204800` context (`kv=int8`), `vision=cpu`, and `resident-budget-gib=14` + `ram-reserve-mib=3072` + `checkpoint-pool-mib=512`; update all connectors (`Open WebUI`, `opencode.json`, `qwen-task`, `qwen-executor`, T3 Code, Koharu); delete the old 32 GiB Strata Heretic v3 cache after live verification.

38. **Noctalia AI Mission Control Widget (`local/ai-control`) & `ai-control` CLI ([`59cdfe19`](conversation://59cdfe19-e31f-4b89-827f-30eee87dd500), 2026-12-24):**
    - _Prompts:_
      - _"now can you make the ai mission control wdiget"_ → _"yep, that matches, however is there a way to also include antigravity in this, like having antigravity usage, context brought up. Plus what would be the logo"_ → _"go with recommende for both"_ → _"yup go ahead"_ → _"native"_.
    - _User decisions:_ Use Approach 1 (single tested `scripts/ai-control.sh` CLI wrapped at `/run/current-system/sw/bin/ai-control` + thin 4-file Noctalia `plugin_api = 43` Luau plugin `local/ai-control`), `sparkles` bar capsule logo (`idle`/`web`/`remote`/`gpu` states), attached glass M3 popover showing GPU VRAM/D3cold status, 5-minute cached Antigravity Gemini & 3P 5h/weekly quotas (`agy usage --json`), offline active Antigravity session title/model/context tokens (`transcript.jsonl`), presets (`Chat`, `Remote`, `Stop All`), 6 per-service toggles (`Basalt` with Restart + `basalt`↔`ollama` mutual exclusion + `tailscaled` prerequisite on `t3code`/`agy_acp`), and footer quick actions (`WebUI`, `Copy T3`, `Copy ACP`).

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

### Part 25: Declarative `Basalt v0.11.0` Local LLM Stack Running `Qwen4-35B-A3B-Unbound` v2.0 `NVFP4-PLE-Q8_0` (`200K` Elastic `int8` KV + DFlash 2 + CPU Vision)

#### Design Philosophy & Decisions

- **Why `Basalt v0.11.0` + `nokeepai/Qwen4-35B-A3B-Unbound-Basalt` v2.0 (`NVFP4-PLE-Q8_0`) Over Strata `UD-IQ4_XS`:**
  - The host's **RTX 5060 Laptop GPU** is NVIDIA Blackwell (`sm_120`, compute capability `12.0`). Basalt targets `sm_120` directly with native NVFP4 routed-expert tensor cores, FP4 prompt GEMMs (≥1,024 tokens), adaptive hot-expert VRAM swapping, and RadixArk's **DFlash 2** 7-token block drafter (while bundling Qwen's 2026-12-07 MTP and BF16 vision tower inside one self-contained `.basalt` file).
  - `Qwen4-35B-A3B-Unbound-NVFP4-PLE-Q8_0.basalt` (`41.56 GiB`, SHA-256 `b0b31dd71c3e1093ed65cec45dd62c5b35ff1b32e76e24a9fd275309fb08bc79`) is already mixed-precision (NVFP4 routed experts, `int8` dense projections and output head, `FP8` hyper-connections, `Q8_0` PLE streamed from NVMe at `0 GiB` RAM/VRAM) and delivers strong uncensored tool-calling/coding retention (`95%` BFCL, `93.3%` HumanEval, `0` CJK leaks, `94.0%` `unboundBench v3` willingness).
- **200K Elastic Context, Zero SSD Expert Spill & Verified ≤26 GiB RAM Envelope (RTX 5060 8 GiB / 30.8 GiB RAM):**
  - **`kv=int8`, `kv-pool=true`, `max-context=204800`, `ple-io=direct`, `resident-budget-gib=14`, `ram-reserve-mib=3072`, `checkpoint-pool-mib=512`:** Elastic KV starts at `0.1 GiB` and scales to the full `204,800`-token ceiling (`2.4 GiB` max in VRAM). Capping pinned RAM experts at `14 GiB` with a `3072 MiB` reserve keeps all `13.18 GiB` non-VRAM experts + swap places in RAM (`0.0 GiB` on SSD, `cuda0=6.0 GiB`, `ram=14.1 GiB`, Basalt RSS `18.8 GiB` with `0 B` swap) while avoiding over-pinning duplicate prompt-path slots and keeping total system RAM at **`23 GiB` used (`7.7 GiB` available)**.
  - **Live Verified Speeds on RTX 5060 Laptop:** **210.7 tok/s** warm short coding decode (`165.9 tok/s` cold, `77%` DFlash 2 accept, `5.1` tok/window — vs `99.1 tok/s` on Strata), **168.7 tok/s** thinking-on (`74%` accept — vs `110.8 tok/s` on Strata), **4,705 tok/s prefill / 140.3 tok/s decode** at 6.5K, **3,970 tok/s prefill / 162.6 tok/s decode** at 26.5K (vs `1,894 / 77.4–86.7 tok/s` at 16K on Strata), and **`378 ms` CPU vision encode** (`vision=cpu`, zero idle VRAM) with accurate OCR & color recognition.
- **Declarative NixOS Packaging & Writable Runtime Config:**
  - `basalt` (`v0.11.0`) unpacks `basalt-v0.11.0-linux-x64.tar.gz` into `$out/share/basalt/` (including `pyproject.toml` and `uv.lock` required by `serve/doctor.py`), patches `bin/{basalt,basalt-bench,basalt-device,basalt-vision}` with `autoPatchelfHook` + `addDriverRunpath`, and wraps them into `$out/bin/` with `LD_LIBRARY_PATH` pointing at `${lib.getLib pkgs.cudaPackages.libcublas}/lib:/run/opengl-driver/lib`.
  - `basaltPython` (`python312.withPackages`: `jinja2`, `markupsafe`, `numpy`, `pillow`, `psutil`, `pypdf`, `pyyaml`, `regex`, `tqdm`) is passed via `--python`, relying on Nixpkgs's PEP 668 `EXTERNALLY-MANAGED` marker so `basalt doctor` passes cleanly without `uv`/`.venv`.
  - `systemd.services.basalt` copies `basaltConfig` into writable `/var/lib/basalt/basalt-qwen4.json` in `ExecStartPre` (allowing `basalt-qwen4.totals.json` writes without `/nix/store` `EROFS` warnings), stays on-demand (`wantedBy = lib.mkForce [ ]` in `modules/profiles/laptop.nix`), and auto-stops via `my.power.batteryStopSystemServices`.
- **All-Connector Integration:**
  - Wired across Open WebUI (`:8080`, `ENABLE_PERSISTENT_CONFIG = "False"`, `http://127.0.0.1:8081/v1`), OpenCode (`opencode.json` → `basalt/qwen4-35b-a3b-unbound`), `qwen-task` (`scripts/qwen-task.sh` + `scripts/test-qwen-task.sh`, `restart-basalt` passwordless sudo rule, `70/70` assertions passing), Antigravity's `qwen-executor` skill (`SKILL.md`, `recovery.md`), T3 Code (`~/.t3/userdata/settings.json`), and Koharu (`~/.koharu/config.toml` → `openai-compatible/qwen4-35b-a3b-unbound`).

#### Files Changed

- **`modules/features/ai.nix`:** Replaced Strata packaging/`strata.service` with `basalt` `v0.11.0` + `basaltPython` + `basaltConfig` + `systemd.services.basalt` on `:8081` (`qwen4-35b-a3b-unbound`, `kv=int8`, `kv-pool=true`, `max-context=204800`, `ple-io=direct`, `vision=cpu`, `resident-budget-gib=14`, `ram-reserve-mib=3072`, `checkpoint-pool-mib=512`); updated `batteryStopSystemServices`, passwordless `sudo` restart rule, Open WebUI key, and `opencode.json`.
- **`modules/profiles/laptop.nix`:** Updated on-demand override from `systemd.services.strata.wantedBy` to `systemd.services.basalt.wantedBy = lib.mkForce [ ];`.
- **`scripts/qwen-task.sh`, `scripts/test-qwen-task.sh`, & `config/antigravity/skills/qwen-executor/{SKILL.md,recovery.md}`:** Migrated to `basalt/qwen4-35b-a3b-unbound`, `BASALT_URL`, `restart-basalt`, and `basalt_cooldown`/`basalt_context_400` signals (`70/70` unit assertions passing).
- **`~/.t3/userdata/settings.json` & `~/.koharu/config.toml` (imperative app state):** Updated T3 Code favorite to `basalt/qwen4-35b-a3b-unbound` and Koharu `[pipeline.translator]`/`[agent]` to `openai-compatible/qwen4-35b-a3b-unbound`.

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

### Part 38: Noctalia AI Mission Control Widget (`local/ai-control`) & `ai-control` CLI (`59cdfe19`)

#### Design Philosophy & Decisions

- **Tested Backend CLI + Thin Luau Plugin:** Putting all state collection, D3cold-safe NVIDIA PCI discovery, `basalt`↔`ollama` mutual exclusion, `tailscaled` prerequisite handling, Antigravity quota caching, and `transcript.jsonl` context parsing into `scripts/ai-control.sh` (installed at `/run/current-system/sw/bin/ai-control`) keeps the 4 Noctalia Luau files focused on UI/state plumbing and enables a 98-assertion sandboxed test suite (`ai-control-test`) inside `nix flake check`.
- **Non-Blocking Antigravity Telemetry:** `ai-control status` never invokes `agy usage --json` directly; instead it reads `$XDG_RUNTIME_DIR/ai-control/usage-cache.json` (5-minute TTL) and flags `usage_stale = true` so `service.luau` dispatches `ai-control refresh-usage` asynchronously (with a 60s retry cooldown when offline and atomic `mktemp`+`mv` writes preserving previous caches on failure). Active session context (`input_tokens + cache_read_tokens`) is read offline from the active conversation's `transcript.jsonl` tail.
- **Native M3 Capsule & Scoped Privileges:** Uses `widget.ai_control.capsule = true` (`sparkles` glyph, 4 states: `idle`, `web`, `remote`, `gpu`) with strictly M3 semantic color roles and exact allowlisted `NOPASSWD` `systemctl start|stop|restart` rules for `basalt.service`, `open-webui.service`, and `ollama.service`. Note: if Noctalia's writable `~/.local/state/noctalia/settings.toml` already pins a `plugins.enabled` array, enable `local/ai-control` in Settings or `settings.toml` once after rollout so it isn't masked by the state override.

#### Files Changed

- **`scripts/ai-control.sh`, `scripts/test-ai-control.sh` _(new)_ & `modules/flake/checks.nix`:** Backend CLI, 98-assertion stub test suite, and `ai-control-test` flake check.
- **`modules/features/ai.nix`:** Packaged `ai-control` in `environment.systemPackages` and expanded `security.sudo.extraRules` to exact `start|stop|restart` rules for `basalt`/`open-webui`/`ollama`.
- **`config/noctalia/plugins/ai-control/{plugin.toml,service.luau,widget.luau,panel.luau}` _(new)_ & `modules/features/noctalia.nix`:** Added `local/ai-control` plugin (`plugin_api = 43`, `sparkles` icon), `widget.ai_control`, and `bar.end` placement next to `uxplay`.
