# System Core, Dendritic NixOS, Hardware & Power

> **Master Router & Filing Rules:** [../model-setup.md](../model-setup.md)
> **Owns:** `modules/flake/*`, `modules/options.nix`, `modules/profiles/*`, `modules/hosts/*`, `modules/features/{core,secrets,boot,graphics,power,hardware}.nix`
> **Scope:** Host identity, `my.*` options & hardware profiles (`cpu-intel`, `gpu-nvidia-prime`, `laptop`, `lenovo-legion-15iax11`, `oled`), passwordless `nrs` (`#$(hostname)`), CachyOS Attic cache, dendritic `flake-parts` + `import-tree` + `checks.nix`, Lenovo Legion OpenRGB, `btop` dual-GPU monitoring, and system-wide `EDITOR`/`VISUAL`.

---

## Quick Reference & Gotchas

- **Keyboard RGB Hardware & CLI:** `048d:c615` (`ITE Device(8258)`, 1-zone Lenovo Spectrum via `openrgbPatched` / `openrgb.service` in `modules/profiles/lenovo-legion-15iax11.nix`). Control manually with `openrgb` or `oxwm-rgb-sync {sync|off|brightness [0-100]}`.
- **Passwordless `legion_gui` (No Polkit):** `lenovoLegionPatched` in `modules/profiles/lenovo-legion-15iax11.nix` patches `legion_linux/legion.py` to invoke `/run/wrappers/bin/sudo -n /run/current-system/sw/bin/legion_cli set-feature ...` instead of `pkexec` (backed by the existing `NOPASSWD` sudo rule for `legion_cli`) and defaults `legion_gui.py` to `use_legion_cli_to_write` whenever `os.geteuid() != 0`, so changing fan curves and hardware settings works from both the desktop entry and terminal without Polkit prompts.
- **`btop` Dual-GPU Setup:** Installed in `modules/profiles/gpu-nvidia-prime.nix` as `pkgs.btop-cuda` + `security.wrappers.btop` (`cap_perfmon+ep`, `root:wheel`). Keep the per-file `xdg.configFile."btop/btop.conf"` out-of-store symlink in `modules/features/hardware.nix` HM (with `save_config_on_exit = False`, `shown_gpus = "nvidia amd intel"`) so Noctalia's `~/.config/btop/themes/noctalia.theme` stays outside Git.
- **Obsidian (`modules/features/core.nix` HM):** Uses plain `pkgs.obsidian` (upstream Electron fix landed; old `electron_43` pin removed).
- **Inverted Battery Service Stops:** Feature modules register battery-stopped services via `my.power.batteryStopSystemServices` / `my.power.batteryStopUserServices` (`modules/options.nix`), consumed by `battery-mode.service` in `modules/profiles/laptop.nix`.
- **OLED HDR10 EDID Override (`EDO EF25QBA63.E`) & Umbriel Display Power:** `edp1-hdr-edid` lives in `modules/profiles/lenovo-legion-15iax11.nix`; `umbriel-display-power <ac|battery|sync>` lives in `modules/profiles/laptop.nix` and skips battery downgrade on desktop PCs with no ACPI `Mains` power supply.
- **Declarative Secrets (`sops-nix`) & Reinstall Bootstrap:** NixOS-only `sops-nix` in `modules/features/secrets.nix` decrypts offline via `/var/lib/sops-nix/key.txt` (`sops.age.sshKeyPaths = [ ]`, `generateKey = false`) using a single personal classic X25519 `age` key (`age-keygen -pq=false`, backed up in Bitwarden Secure Note `nixos-sops-age-key`). On fresh installs, run `bash ~/nixos-dotfiles/scripts/secrets-init.sh --bw` (or interactive paste without `--bw`) before `nrs`. Keep all Wi-Fi SSIDs + credentials inside encrypted `wifi/env` (`wifi-psk-1..4`, `wifi-eap-1`), keep secondary SSH keys + `.pub` encrypted under generic names (`ssh/secondary_ed25519{,_pub}`), and always guard `syncthing-init.service` with `wantedBy = lib.mkForce [ ]` + `syncthing.wants = [ "syncthing-init.service" ]` in `profile-laptop` so `settings.gui.user` + `guiPasswordFile` never auto-start Syncthing at boot.

---

## User Prompts & Approved Requirements

0. **Pre-Matugen Foundation & Hardware/App Tweaks (`67031b1`–`e1923b0`):**
   - **Dynamic theming workflow, `st` dev shell & `themeswitch` alias** ([`f72fd15e`](conversation://f72fd15e-6936-4f46-a42b-7d30839ed686), 2026-11-10):
     - _"Look at the files inside `config`, `config/oxwm/tokyonight.lua`, `home.nix`, and `configuration.nix` to see how would I implement a script using pywal16 to dynamically change the color palette for my window manager oxwm, st, rofi, btop, dunst, nvim using templates"_ → _"put pywal16 in home.nix"_ (declarative, never `nix-env`) → _"in flake.nix, I already have a nix-shell for this labelled something like `nix develop .#suckless`"_ → _"when a new window is spawned for something like st itself, btop or yazi, it resorts back to my default theme, how can this be fixed, and how would I also have this theme automatically apply for firefox as well?"_ → _"create a shortcut in bash in home.nix so that `~/nixos-dotfiles/scripts/theme-switch.sh` gets shortened to `themeswitch` and then I can just pipe whatever image I want, and make sure wallpapers persist across reboots."_
   - **Wallpapers moved into repo & power-rule refresh-rate repaint** ([`3938e174`](conversation://3938e174-d6a8-4d95-a027-f06bfd9b85a2), 2026-11-10):
     - _"could you move my walls in `~/Walls` to my config `~/nixos-dotfiles`, and make sure my lockscreen still works"_ → _"could you do the powerrule switches so that it adheres to the themeswitch script we made previous conversation."_
   - **OXWM bar accent colors, distinct shell colors & Neovim transparency** ([`83a39ebd`](conversation://83a39ebd-5052-4f4e-9303-c23ae15e8891), 2026-11-10):
     - _"make sure that no matter what wallpaper I choose that the colors of the blocks are all the same (but keep the color of block text and icons different from the divider color separating the blocks in oxwm) and make sure that inside my shell, the colors are distinct for the files but still in line with any wallpaper I select"_ → _"the block color seems to always stay white, change just that"_ → _"fix nvim's transparency, as it is currently not transparent but it used to be as transparent as st (`alpha = 0.90`)."_
   - **OXWM centered time-block check** ([`14d826cd`](conversation://14d826cd-e6e2-482a-9ddb-a09c085d5e9e), 2026-11-10):
     - _"would it be possible for oxwm to have the time block be centered in the middle of the task bar, or is that currently not natively possible with oxwm bar?"_ _(Confirmed not natively possible.)_
   - **Bluetooth off on battery / restored on AC** ([`285ec380`](conversation://285ec380-19e1-4f9b-a1d7-df1aff58d9fd), 2026-11-10):
     - _"does bluetooth run while in power-saving mode (not plugged into wall) because I don't need access to bluetooth while I'm not connected to wall"_ → _"do Option A, and include the optional step in it to restore bluetooth on ac mode."_
   - **`Papirus-Dark` icons, live GTK/Qt/Anki/PCManFM-Qt theming & `~/Walls` cleanup** ([`9505f080`](conversation://9505f080-0823-46e8-bbda-9719d3a6928b), 2026-11-10):
     - _"add papirus-dark icons to my config so that my entire system uses these icons — do this declaratively in the nixos fashion"_ → _"include gtk-3.0 and gtk-4.0 in `home.nix` and integrate GTK theming"_ → _"do the same thing for qt apps like anki"_ → _"the only thing that requires an app restart are gtk related things (like lutris or the right click menu in firefox); make this a live change declaratively"_ → _"the header color around decks/add/browse/sync in anki seems delayed to the previous themeswitch — fix it"_ → _"pcmanfm-qt doesn't use theming"_ → _"does `~/Walls` still need to be kept or is it fine to delete?"_ _(Confirmed safe to delete.)_
   - **Yazi USB mount shortcut** ([`8590e3a6`](conversation://8590e3a6-09b2-4389-b783-a0545b81d867), 2026-11-10):
     - _"make it so that yazi has a shortcut that automatically goes to the usb drive point in my system `/run/media/smalldog/`. Do this declaratively within `config/yazi/`."_
   - **Declarative `SilentSDDM`** ([`d50f9e47`](conversation://d50f9e47-469f-40d3-a244-e586daa7cea2), 2026-11-11):
     - _"Is it possible to do all the configuration for a login manager like sddm or ly inside `configuration.nix`?"_ → _"use `silentSDDM` in `configuration.nix`, configured with dynamic themeing and the same background image as `themeswitch`"_ → _"fix duplicate `environment.systemPackages` error and verify why reboot still showed default config."_
   - **Idle lockscreen timing (`xidlehook` + 60s OLED `xscreensaver`)** ([`21a190c5`](conversation://21a190c5-3705-4c55-93a2-8854aa444892), 2026-11-11):
     - _"/plan optimize the lockscreen config with minimal resources and a screensaver"_ → _"keep at 5 min total, warning at 4m30s, and 60s before transitioning to xscreensaver"_ → _"fix the 30s pre-lock warning notification so it functions as before, and fix the counter switching to screensaver in much less than 60s."_
   - **`st` Sixel support without finalizing `st-flexipatch`** ([`d17178aa`](conversation://d17178aa-f593-400e-a594-2ab2c098bb4a), 2026-11-12):
     - _"make it so that st supports sixel, beware that my version of st uses st-flexipatch, and I want to keep st-flexipatch if I want to change anything else in the future so don't use `flexipatch-finalizer` at all."_

6. **Lenovo Legion 15IAX11 Native OpenRGB, Matugen Sync & Screen-Brightness Tracking ([`4421572a`](conversation://4421572a-3a1e-4a6a-93a9-9a29ea612f68), 2026-11-21):**
   - _Prompts:_
     - _"/plan see if my Legion 15IAX11 could possibly have RGB customization on my setup, ideally via the OpenRGB already running on my system."_
     - _"use native OpenRGB, match Matugen, turn off RGB keyboard when not plugged in to conserve power, and verify whether I can still switch profiles with `Fn + Space`."_
     - _"whenever I try a `themeswitch`, the keyboard always seems to turn white no matter what — fix that, and match keyboard RGB brightness to screen brightness (`xrandr`)."_
     - _"write all final working changes, philosophy, and prompts to `model_knowledge/model-setup.md`."_

8. **NixOS `nrs` Evaluation Warning Cleanup ([`e94872b6`](conversation://e94872b6-271f-41e6-b06e-f9b6851894f3), 2026-11-21):**
   - _Prompt:_ _"fix the naming errors in my config that cause the evaluation warnings when I do `nrs`."_

9. **`btop` Dual-GPU Monitoring (NVIDIA RTX 5060 + Intel iGPU) ([`f069584a`](conversation://f069584a-9b3b-4644-966a-a8eab6bdd742), 2026-11-21):**
   - _Prompts:_
     - _"/plan can you figure out why btop doesnt display my gpu(s), discrete or integrated. Use screenshots if you need to fix this issue. Reference `model_knowledge/model-setup.md` if needed."_
     - _"will changing to btop-cuda mess up my themeing scripts for btop, just by looking at `model_knowledge/model-setup.md`?"_
     - _"do i have to change btop in this `configs = { ... btop = \"btop\"; ... }`?"_
     - _"alright do ahead with the changes"_ → _"add this to `model_knowledge/model-setup.md` by showing the philosophy behind final solution, decisions made and the user prompts that got you there, and add polished instructions at the top for updating it so future LLM sessions cost fewer tokens."_
   - _User decisions:_ Use `pkgs.btop-cuda` + least-privilege `security.wrappers.btop` (`cap_perfmon+ep`, `root:wheel`), show both dedicated GPU boxes by default (`shown_boxes = "cpu mem net proc gpu0 gpu1"`), clear `custom_gpu_name0`, and leave `btop = "btop"` in `home.nix`'s `configs` symlink map untouched.

19. **Modularized `configuration.nix` into `units-nix/` & Passwordless `nrs` Documentation ([`02217b39`](conversation://02217b39-55b7-4852-816a-db8b93aa4bd0), 2026-11-29):**
    - _Prompts:_
      - _"/plan could you make a plan on how to 'modularize' my configuration.nix file as it is currently around 1400 lines long. If you could, make a folder called units-nix which contains all of these modules, then just import it into configuration.nix. I want the modules to be split based off of categorization on what the code does, so there should be stuff like gaming.nix, session.nix (handling all lockscreen, silentddm, stuff), networking.nix, etc. Anything that can't be neatly put into a categorized .nix file can just be left in configuration.nix. Use `model_knowledge/model-setup.md` if needed. Finally, make sure to unit test that the system rebuilds properly, using nrs as it doesnt need sudo password. If model-setup.md doesnt acknowledge this, make sure to include it at the end after testing to see how you can use it"_ → _"for 1 i prove, for 2 yes, for 3 go ahead. I approve"_
    - _User decisions:_ Split `configuration.nix` into 9 domain modules under `units-nix/` imported via `units-nix/default.nix`, keep `services.flatpak` (currently `org.vinegarhq.Sober`) in `units-nix/gaming.nix`, stage `units-nix/` in Git without committing so the flake can evaluate it, verify equivalence + rebuild via `nrs`, and document passwordless `nrs` usage in `model-setup.md`.

27. **Obsidian `1.15.1` Electron 43 Pin (Stuck Indexing & Internal PDF Viewer Fix) ([`36008650`](conversation://36008650-506f-4e24-899c-074bfdbae022), 2026-12-01):**
    - _Prompts:_
      - _"can you figure out why obsidian keeps indexing and wont open my pdfs inside obsidnan. use `model_knowledge/model-setup.md` if needed"_
      - _"is electron 43 the defualt electron version for obsidian, and is electrion 45 i manually overided to do?"_ → _"alright go ahead"_ → _"add this to `model_knowledge/model-setup.md` following its strict rules"_
    - _User decisions:_ Pin Nixpkgs `obsidian` (`1.15.1`) to `pkgs.electron_43` (`43.8.12`) in `home.nix` via `obsidian.override` to match upstream Obsidian's bundled Electron `43.8.9`, instead of running on Nixpkgs's default `electron_45`.

28. **System-Wide `nvim` Default Editor (`EDITOR` & `VISUAL` for `agy` & CLI Tools) ([`e371cc1f`](conversation://e371cc1f-5bba-44a7-a624-23729cdba109), 2026-12-02):**
    - _Prompts:_
      - _"/plan looking at `@[model_knowledge/model-setup.md]`, is my default editor set to nvim, if yes tell me if not tell me because agy opens up files in nano for some reason"_
      - _"add it to systempackges, test to see if default really does become nvim, then document everything in the .md file, making sure to follow its strict documentation rules"_
    - _User decisions:_ Disable NixOS's default `nano` claim (`programs.nano.defaultEditor = false;`, keeping `nano` installed as a fallback), export `EDITOR = "nvim"` and `VISUAL = "nvim"` in both `configuration.nix` and `home.nix`, and include `neovim` in `configuration.nix`'s `environment.systemPackages` without enabling NixOS's `programs.neovim` wrapper.

35. **Dendritic `flake-parts` Migration: `configuration.nix`/`home.nix`/`units-nix/` → Auto-Importing `modules/` Tree ([`8c19a445`](conversation://8c19a445), 2026-12-07):**
    - _Prompts:_
      - Migrate the NixOS configuration to a **dendritic structure** → chose **Approach A (full feature-unified dendritic)**: every domain becomes one `modules/features/<feature>.nix` flake-parts module exporting both its `flake.modules.nixos.<feature>` and `flake.modules.homeManager.<feature>` sides where relevant.
      - Verify equivalence before review/merge → chose **Option 1**: a `nix eval --json` semantic manifest diff (`/tmp/dendritic-verify.sh diff`) against a pre-migration baseline plus purity checks, with `nixos-rebuild test`-grade verification performed incrementally per extraction task.
      - Execution style: sequential Qwen4 runs via `qwen-executor` on branch `refactor/dendritic` (10 tasks: scaffold → feature extractions → legacy cleanup).
    - _User decisions:_ `flake.nix` becomes the thin sole root entry point (`flake-parts` + `vic/import-tree` auto-importing `./modules/`, ignoring `_`-prefixed files); legacy `configuration.nix`, `home.nix`, and `units-nix/` are deleted after their contents are absorbed into `modules/features/*.nix`; `specialArgs`/`extraSpecialArgs` are removed (inputs captured lexically); host wiring lives in `modules/hosts/nixos-laptop.nix` (`config.flake.modules.nixos.*` + `home-manager.users.smalldog.imports`); repo paths use Nix path literals (`../../config/...`), never `self + "/..."`.

36. **Declarative Secrets (`sops-nix`) + Bitwarden `age` Bootstrap ([`59cdfe19`](conversation://59cdfe19-e31f-4b89-827f-30eee87dd500), 2026-12-24):**
    - _Prompts:_
      - _"for secrets.nix, what annoys me is that if i reinstall nixos from my github that doing the ssh key again sucks to do. Can you address this issue if possible if the solution is secure"_ → _"go with option A, im arleady using bitwardens password manager. do i need the cli tool for bitwarden to make this work better?"_
      - _"also pull in wifi / syncthing / other secrets besdies tailscale right away. Summarize the design doc in chat"_ → _"go with recommened for all, but for 3 encrypt under a generic name"_ → _"lgtm"_ → _"go native"_.
    - _User decisions:_ Single personal `age` master key backed up in Bitwarden Secure Note (`nixos-sops-age-key`) with offline `sops-nix` decryption; optional `--bw` mode in `secrets-init` for bare-TTY reinstalls; encrypt both Wi-Fi SSIDs and credentials under generic profile names (`wifi-psk-1..4`, `wifi-eap-1`); preserve Syncthing identity (`key`/`cert`) + declarative GUI login (`settings.gui.user` + `guiPasswordFile`) while keeping `syncthing-init` on-demand; encrypt secondary SSH private + `.pub` under generic names (`ssh/secondary_ed25519{,_pub}`); exclude Tailscale (90-day pre-auth key expiry) and OpenCode `auth.json` (keep `opencode auth login` writable), wiring `WEBUI_SECRET_KEY` for Open WebUI.

---

## Architecture, Design Philosophy & Files Changed

### Part 0: Core System Foundation, Power Management, `st-flexipatch` & OXWM Constraints (`67031b1`–`e1923b0`)

#### Design Philosophy

- **Consolidated Wallpapers & Power-Rule Sync:** All wallpapers live in `~/nixos-dotfiles/walls/` (`~/Walls` is unused and not referenced anywhere). Power-rule display refresh-rate switches repaint the active wallpaper from `~/.cache/matugen/wallpaper` rather than reverting to a static image.
- **Battery Power Conservation (`battery-mode` / `ac-mode`):** `hardware.bluetooth = { enable = true; powerOnBoot = false; }` still leaves `bluetoothd` running if enabled later. `systemd.services.battery-mode` runs `rfkill block bluetooth` and stops `bluetooth.service` on battery, while `ac-mode` runs `rfkill unblock bluetooth` and restarts `bluetooth.service` on AC.
- **Keep `st-flexipatch` Editable (Never Finalize):** `config/st/` uses `st-flexipatch` (`ALPHA_PATCH=1` with `alpha = 0.90`, `XRESOURCES_RELOAD_PATCH=1` for `SIGUSR1`, `SIXEL_PATCH=1` with `imlib2`). Never run `flexipatch-finalizer`, so future patches remain easy to toggle. Manual builds use `nix develop .#suckless` (which includes `imlib2` and `libXrender`); NixOS builds `st` via `modules/suckless.nix`.
- **Declarative `Papirus-Dark` Icons Everywhere:** `home.nix` links `pkgs.papirus-icon-theme` into both `~/.icons/{Papirus-Dark,Papirus}` and `~/.local/share/icons/{Papirus-Dark,Papirus}` so GTK, Qt (`qt5ct`/`qt6ct`), Rofi, Dunst, and Flatpak apps all resolve the same icon theme.
- **Dynamic OXWM Bar Accent & Transparency:** `config/oxwm/config.lua` uses `block_color = colors.block_fg or colors.blue or colors.light_blue` and `divider_color = colors.sep or colors.grey` so status blocks never stay static white; Neovim's `make_transparent()` keeps `Normal` transparent so `st`'s `alpha = 0.90` shows through.
- **Idle Lock & OLED Timing Chain:** `config/oxwm/modules/screen-lock.lua` runs `xidlehook` directly (do **not** wrap it in `sh -c "pkill ..."` — that broke `oxwm.autostart`): **4m30s** triggers `oxwm-lock-warn` (30s warning notification) → **5m00s** triggers `oxwm-lock` → **60s** of inactivity triggers `xscreensaver` via `oxwm-wait-input` (`libX11` `XQueryPointer` + `XQueryKeymap`, replacing `xsecurelock`'s `until_nonidle` which had a hardcoded 7s default timeout).
- **SilentSDDM Full-Schema Requirement:** SilentSDDM's Qt6 QML parser requires all component layout properties in `config/matugen/templates/silent.conf` (omitting them causes `QVariant(Invalid)` errors) and requires `GreeterEnvironment = "QML2_IMPORT_PATH=${silentSDDMTheme}/share/sddm/themes/silent/components/,QT_IM_MODULE=qtvirtualkeyboard"` in `configuration.nix`.
- **Known Upstream OXWM Bar Limitations (Do Not Re-Investigate):**
  1. **No centered bar blocks:** `src/bar/bar.zig` only implements a left zone (tags/layout) and a right-aligned block/systray zone; centering a block (e.g., time) is not natively supported.
  2. **1-second minimum polling, no signal refresh:** `src/bar/blocks/blocks.zig` compares `.toSeconds()` timestamps, disables updates when `interval == 0`, and has no `SIGRTMIN+N`/IPC push refresh — `interval = 1` is the fastest update rate OXWM supports.

#### Files Changed (Still Active)

- **`configuration.nix`:** `battery-mode` / `ac-mode` Bluetooth `rfkill` + `bluetooth.service` control, `oxwm-lock-warn`, `oxwm-wait-input`, `SilentSDDM` `GreeterEnvironment`.
- **`config/st/patches.h`, `config/st/config.mk`, `modules/suckless.nix`, `flake.nix`:** `SIXEL_PATCH 1` + `imlib2` / `libXrender` wired into both `modules/suckless.nix` and `devShells.x86_64-linux.suckless`.
- **`config/oxwm/modules/screen-lock.lua`:** Direct `xidlehook` invocation (4m30s warning → 5m lock).
- **`config/yazi/keymap.toml`:** `g u` → `cd /run/media/smalldog` (USB drive mount point).
- **`home.nix`:** `themeswitch` shell alias (supports args + stdin piping) and `Papirus-Dark` symlinks.

---

### Part 6: Lenovo Legion 15IAX11 Native OpenRGB, Matugen Sync & Screen-Brightness Tracking

#### Design Philosophy

- **Native Lenovo Spectrum (`0xFF89` / Report ID `0x07`) Over HID LampArray (`0x59`):** The Legion 15IAX11's `048d:c615` (`ITE Device(8258)`) exposes both USB HID LampArray (`Usage Page 0x59`, `LampCount=1`, 24-bit RGB) and Lenovo Spectrum (`Usage Page 0xFF89`, `Usage 0x07`, 960-byte Feature Report, Gen 10+ payload length format, 1 LED at ID `0x0001`). Using Lenovo Spectrum via OpenRGB's `LenovoUSBController_Gen7_8` writes directly into the keyboard's onboard hardware profiles (`Profile 1–6`), so **`Fn + Space`** profile cycling and **`Fn + Up/Down`** brightness keys continue to work natively (whereas HID LampArray overrides firmware control while active).
- **Minimal OpenRGB Patch (`openrgbPatched`):** Rather than replacing OpenRGB with a separate daemon, patching `pkgs.openrgb` (`1.0rc3.1`) via `overrideAttrs` registers `LEGION_5GEN11_1ZONE` (`0xC615`) in `LenovoUSBController_Gen7_8` with a clean `Keyboard (1-zone)` zone (`ZONE_TYPE_SINGLE`, LED `0x0001`) and excludes per-key-only effects (`Rain`, `Type Lighting`).
- **Vivid LED Color Transform (Fixing Washed-Out White Pastels):** Material You dark-mode `primary` tokens are Tone 80 pastels (high lightness, low saturation — e.g. `#ccc6b7`), which wash out to white on linear physical RGB LEDs. `oxwm-rgb-sync` converts `primary` from RGB → HSV in `gawk`, preserves the exact wallpaper hue, boosts saturation (`max(S * 1.8, 0.80)`, keeping pure monochrome `S <= 0.02` as `#FFFFFF`) at `V = 1.0`, and applies LED gamma (`1.8`) so keyboard colors match the wallpaper hue vividly.
- **Screen-Brightness Tracking & Battery Power Conservation:** The controller supports 10 hardware brightness levels (`0–9`). `oxwm-rgb-sync` reads the active `eDP*` `xrandr --verbose --current` brightness (`0–100%`, clamping non-zero values `< 12%` to `12%` so level `1` stays visible while the screen is on) and applies it via `openrgb -d 0 -b <pct>` (preserving the active mode). `brightness-notify` invokes `oxwm-rgb-sync brightness "$bright"` asynchronously so brightness keys stay instantaneous. On battery, `battery-mode` runs `oxwm-rgb-sync off` (`-b 0`) before stopping `openrgb.service`, and `oxwm-rgb-sync` no-ops on battery so `themeswitch` and brightness keys never waste power; `ac-mode` restarts `openrgb.service` and runs `oxwm-rgb-sync sync --restore`.

#### Files Changed

- **`config/openrgb/legion-15iax11-c615.patch`:** Clean `diff -ruN` patch against OpenRGB `1.0rc3.1` adding `LEGION_5GEN11_1ZONE` (`0xC615`) to `LenovoDevices.h`, `LenovoUSBControllerDetect.cpp`, `LenovoUSBController_Gen7_8.cpp`, and `RGBController_Lenovo_Gen7_8.cpp`.
- **`configuration.nix`:**
  - Added `openrgbPatched` (`pkgs.openrgb.overrideAttrs`) and wired it into `services.hardware.openrgb.package` and `environment.systemPackages`.
  - Added `oxwm-rgb-sync` (`writeShellApplication`) supporting `sync`, `off`, and `brightness [0-100]`.
  - Updated `systemd.services.battery-mode` to turn RGB off before stopping `openrgb.service`, and `systemd.services.ac-mode` to restart `openrgb.service` and restore Matugen color + screen brightness.
- **`scripts/theme-switch.sh`:** Invokes `oxwm-rgb-sync sync` to sync the keyboard backlight on theme switches (no-ops on battery).
- **`scripts/notify.nix`:** Updated `brightness-notify` to call `/run/current-system/sw/bin/oxwm-rgb-sync brightness "$bright" &` whenever screen brightness changes.

---

### Part 8: NixOS `nrs` Evaluation Warning Cleanup

#### Design Philosophy

- Keep `nixos-rebuild switch` (`nrs`) evaluation completely free of Nixpkgs deprecation warnings by using current attribute paths.

#### Files Changed

- **`home.nix`:** Replaced `pkgs.system` with `pkgs.stdenv.hostPlatform.system` for `inputs.antigravity-nix`.
- **`configuration.nix`:** Replaced `pkgs.xorg.libX11` with `pkgs.libx11` in `oxwm-lock-helpers`.

---

### Part 9: `btop` Dual-GPU Monitoring (NVIDIA RTX 5060 + Intel iGPU)

#### Design Philosophy & Decisions

- **`pkgs.btop-cuda` for NVIDIA NVML (`RUNPATH`, Zero CUDA Toolkit Overhead):** Nixpkgs's default `pkgs.btop` builds with `cudaSupport = false`, omitting `autoAddDriverRunpath` so `/run/opengl-driver/lib` is absent from ELF `DT_RUNPATH` and `dlopen("libnvidia-ml.so.1")` fails silently (logged only at `INFO`, below `btop.conf`'s `log_level = "WARNING"`). Switching to `pkgs.btop-cuda` does **not** pull in the CUDA toolkit—it only runs `autoAddDriverRunpath` to bake `/run/opengl-driver/lib` into `DT_RUNPATH`.
- **Least-Privilege `security.wrappers.btop` (`cap_perfmon+ep`) for Intel `i915` PMU:** `btop`'s Intel GPU backend (`PCI:0:2:0`, `8086:7D67`, `i915` + `/sys/bus/event_source/devices/power/events/energy-gpu`) uses system-wide `perf_event_open(..., pid=-1, ...)`, which fails with `EACCES` (`WARNING: Intel GPU: Failed to initialize PMU`) under `kernel.perf_event_paranoid = 2`. Wrapping `${pkgs.btop-cuda}/bin/btop` via `security.wrappers.btop` (`owner = "root"`, `group = "wheel"`, `permissions = "u+rx,g+x"`, `capabilities = "cap_perfmon+ep"`) grants ambient `CAP_PERFMON` for Intel GPU utilization, clocks, and GPU RAPL watts without weakening system-wide `perf_event_paranoid` or granting `cap_dac_read_search` / `setuid`.
- **Compatibility with `security.wrappers`, `rofi`, and Matugen Live Reload:**
  - `${pkgs.btop-cuda}/bin/btop` is a pure ELF binary with `/run/opengl-driver/lib` in `DT_RUNPATH` (not `LD_LIBRARY_PATH`), so it passes NixOS's `ensure-wrapper-integrity` ELF check and still loads `libnvidia-ml.so.1` after NixOS's `wrapper.c` strips insecure env vars.
  - `/run/wrappers/bin` precedes user/system bin dirs in `PATH` and `btop.desktop` uses `Exec=btop`, so both shells and `rofi` launch `/run/wrappers/bin/btop`.
  - Using `capabilities` instead of `setuid` keeps the running `btop` process owned by `smalldog` with `/proc/<pid>/comm` = `btop`, preserving `scripts/theme-switch.sh`'s unprivileged `pkill -USR2 -x btop` live theme reload.
  - `btop = "btop"` in `home.nix`'s `configs` symlink map stays unchanged because `btop-cuda` still reads `~/.config/btop/btop.conf`.
- **NVIDIA PRIME Offload / D3cold Behavior:** Because `"nvidia"` is in `shown_gpus`, `btop` calls `nvmlInit()` and wakes the RTX 5060 (`0000:01:00.0`) from `suspended` (D3cold) while open (~6.4 W idle), and the kernel driver automatically returns it to `suspended` shortly after `btop` exits.

#### Files Changed

- **`home.nix`:** Removed `btop` from `home.packages` (kept `btop = "btop"` in `configs`).
- **`configuration.nix`:** Added `btop-cuda` to `environment.systemPackages` and added `security.wrappers.btop` (`root:wheel`, `u+rx,g+x`, `cap_perfmon+ep`, `source = "${pkgs.btop-cuda}/bin/btop"`).
- **`config/btop/btop.conf`:** Updated `shown_boxes = "cpu mem net proc gpu0 gpu1"` and cleared `custom_gpu_name0 = ""` so actual detected GPU names display cleanly.

---

### Part 19: Modularized NixOS Configuration (`units-nix/`) & Passwordless `nrs`

#### Design Philosophy & Decisions

- **Directory-Hub Import (`./units-nix`):** `configuration.nix` (reduced from 1,452 lines to 75 lines) keeps only host identity (`hostName`, `timeZone`, `defaultLocale`, `stateVersion`), Nix/nixpkgs settings, `security.polkit`, `programs.zsh`, `users.users.smalldog` (with `linger = true` consolidated), `security.sudo.extraRules`, and base CLI packages (`vim`, `wget`, `git`, `psmisc`, `jq`), and imports `./units-nix` (`units-nix/default.nix`). `flake.nix` stays untouched.
- **Self-Contained Domain Modules & Clean Decoupling:** Each custom derivation/script (`silentSDDMTheme`, `qylockMatugen`, `oxwm-lock*`, `dunstPatched`, `oxwm-focus-firefox`, `openrgbPatched`, `oxwm-rgb-sync`, `oxwm-battery-rate`) lives alongside the NixOS options that consume it, updating relative patch/QML paths from `./config/...` to `../config/...`. `units-nix/power.nix`'s `battery-mode`/`ac-mode` invokes `/run/current-system/sw/bin/oxwm-rgb-sync` (matching `oxwm-lock` and `scripts/notify.nix`) so `power.nix` stays decoupled from `hardware.nix`. NixOS natively merges list/string options (`environment.systemPackages`, `boot.kernelModules`, `services.udev.extraRules`, `services.xserver`) across modules.
- **Passwordless `nrs` in Agent Shells:** Because `security.sudo.extraRules` grants `NOPASSWD` to `/run/current-system/sw/bin/nixos-rebuild` and `nrs` is a Zsh alias in `home.nix`, non-interactive Bash tool sessions can invoke `zsh -ic nrs` directly (or `sudo /run/current-system/sw/bin/nixos-rebuild switch --flake "$HOME/nixos-dotfiles#nixos-laptop"`) without a sudo password prompt.

#### Files Changed

- **`configuration.nix`:** Slimmed to 75-line core entrypoint importing `./hardware-configuration.nix` and `./units-nix`.
- **`units-nix/default.nix`:** Hub importing all 9 domain modules.
- **`units-nix/ai.nix`:** `services.ollama` (`ollama-cuda`) and `services.open-webui` (port `8080`), both disabled at boot.
- **`units-nix/boot.nix`:** `systemd-boot`, CachyOS `bore-lto` kernel, `boot.consoleLogLevel`, `boot.kernelParams`, `boot.extraModprobeConfig`.
- **`units-nix/desktop.nix`:** `oxwm-focus-firefox`, `dunstPatched`, `services.xserver` (`oxwm`/`awesome`, DPI, `sessionCommands`), `picom` v13 GLX frosted glass, `gvfs`/`udisks2`, `xdg.portal`, `dconf`, `programs.yazi`, `environment.sessionVariables`, `programs.firefox.preferences`, `fonts.packages`, and desktop packages.
- **`units-nix/gaming.nix`:** `programs.gamemode`, `programs.steam`, `programs.gamescope`, and `services.flatpak` (Flathub + `org.vinegarhq.Sober`).
- **`units-nix/graphics.nix`:** `services.xserver.videoDrivers`, `hardware.graphics` (Intel VA-API/Mesa), `hardware.nvidia` (PRIME offload), and `specialisation.docked` (PRIME sync).
- **`units-nix/hardware.nix`:** `openrgbPatched`, `oxwm-rgb-sync`, firmware, PipeWire/rtkit audio, Bluetooth, `libinput`, on-demand CUPS printing, OpenRGB + I2C + `legion-laptop` kernel modules + `048d` udev rules, `btop-cuda` + `security.wrappers.btop`.
- **`units-nix/networking.nix`:** NetworkManager, firewall ports & `tailscale0`, Tailscale (+ AC-only guards), Syncthing, and RustDesk (`rustdesk-flutter` + `systemd.services.rustdesk`).
- **`units-nix/power.nix`:** `oxwm-battery-rate`, `power-profiles-daemon`, `powertop` (+ USB HID/audio `postStart`), `battery-mode` / `ac-mode` services, and USB autosuspend + Mains AC/Battery udev rules.
- **`units-nix/session.nix`:** `silentSDDMTheme`, `qylockMatugen`, `oxwm-lock-helpers` (`oxwm-oled-saver-win`, `oxwm-wait-input`), `oxwm-lock`/`warn`/`dismiss`, `services.displayManager.sddm`, `/var/cache/matugen-sddm` tmpfiles & activation, `security.pam.services.qylock`, and `programs.xss-lock`.

---

### Part 27: Obsidian `1.15.1` Electron 43 Pin (Stuck Indexing & Internal PDF Viewer Fix)

#### Design Philosophy & Decisions

- **Why Pin `obsidian` to `electron_43` (Instead of Flatpak/AppImage or Patching `.asar`):**
  - Nixpkgs's `obsidian` (`1.15.1`) strips upstream's bundled Electron (`43.8.9`) and wraps `app.asar` with Nixpkgs's generic default `pkgs.electron` (currently **`45.4.1`**).
  - On Electron 45, `session.defaultSession.webRequest.onBeforeRequest` passes `details.frame === undefined` for requests originating from **Web Workers**. Obsidian `1.15.1`'s `app://*/*` filter (`main.js:76:1098`) unconditionally reads `details.frame.origin`, throwing `Uncaught Exception TypeError: Cannot read properties of undefined (reading 'origin')` before invoking its `callback({ cancel })`.
  - That single uncaught exception leaves every `app://` worker request hanging forever—breaking both vault indexing (indexing worker) and Obsidian's built-in PDF.js viewer (PDF worker).
  - Overriding `(obsidian.override { electron = electron_43; })` in `home.nix` keeps Obsidian 100% declarative in Nixpkgs on Electron `43.8.12` (matching upstream `43.8.9`), preserving all existing Matugen snippet theming, `oxwm` window rules, and `~/.config/obsidian/` state without introducing Flatpak or manual `.asar` patches.

#### Files Changed

- **`home.nix`:** Replaced plain `obsidian` with `(obsidian.override { electron = electron_43; })` in `home.packages`.

---

### Part 28: System-Wide `nvim` Default Editor (`EDITOR` & `VISUAL`)

#### Design Philosophy & Decisions

- **Why NixOS Defaulted to `nano` (Even With `nvim` Aliases & Yazi/MIME Overrides):**
  - NixOS enables `programs.nano.enable` (`default = true`) and `programs.nano.defaultEditor` (`default = cfg.enable`), which exports `EDITOR="nano"` into `/etc/set-environment`, while `$VISUAL` was unset.
  - Because `home.nix` only aliased `vi`/`vim` in Zsh, `config/yazi/yazi.toml` only overrode Yazi's `[opener].edit`, and `xdg-mime` only covered GUI `text/plain` (`nvim.desktop`), CLI tools that consult `$VISUAL`/`$EDITOR` (including `agy`, `git`, and `sudoedit`) still launched `nano`.
- **Why Avoid NixOS `programs.neovim = { enable = true; defaultEditor = true; }`:**
  - NixOS's `programs.neovim` module wraps `neovim` with `-u /nix/store/...-vimrc` and stops loading `~/.config/nvim/init.{vim,lua}` by default, which would break the Home Manager-symlinked Lua/Lazy config in `config/nvim/`.
  - Instead, setting `programs.nano.defaultEditor = false;` + `environment.variables = { EDITOR = "nvim"; VISUAL = "nvim"; };` + adding `neovim` to `environment.systemPackages` in `configuration.nix` (and mirroring `EDITOR`/`VISUAL` in `home.nix`'s `home.sessionVariables`) updates both `/etc/set-environment` and `hm-session-vars.sh`, keeps `nano` installed as a fallback, and exposes the exact same `pkgs.neovim` derivation system-wide (`root`/`sudoedit`/TTYs) while preserving `~/.config/nvim/init.lua`.

#### Files Changed

- **`configuration.nix`:** Set `programs.nano.defaultEditor = false;`, `environment.variables = { EDITOR = "nvim"; VISUAL = "nvim"; };`, and added `neovim` to `environment.systemPackages`.
- **`home.nix`:** Added `EDITOR = "nvim";` and `VISUAL = "nvim";` to `home.sessionVariables`.

---

### Part 34: Dendritic `flake-parts` Migration — `modules/` Tree with `import-tree` Auto-Discovery (`8c19a445`)

#### Design Philosophy & Decisions

- **Thin Root, Auto-Discovered Tree:** `flake.nix` is the sole root `.nix` file: it declares inputs and delegates everything to `inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules)`. `vic/import-tree` walks `modules/` and imports every file, skipping `_`-prefixed ones, so adding a module is a `git add` + one registration line in the host module — no `default.nix` hub to maintain and no risk of a module being loaded but unregistered (or vice versa).
- **Approach A — Feature-Unified Modules:** each domain is one `modules/features/<feature>.nix` exporting both its NixOS side (`flake.modules.nixos.<feature>`) and its Home Manager side (`flake.modules.homeManager.<feature>`) where relevant (e.g., `browsers.nix` owns Firefox/Chrome on both sides; `session.nix` is NixOS-only; `suckless.nix` is HM-only + `perSystem.devShells.suckless`). System-level and user-level config for one feature stay together, so grepping a feature finds everything.
- **No `specialArgs`/`extraSpecialArgs`:** flake `inputs` are captured lexically by each feature module's outer `{ inputs, ... }:` function (e.g., `session.nix` uses the `silentSDDM` input, `browsers.nix` fetches MatugenFox via `inputs`-derived nixpkgs tooling), so the host module passes plain `config.flake.modules.*` entries into `nixosSystem`/`home-manager.users.smalldog.imports` with zero extra plumbing.
- **Path Literals over `self + ...`:** modules reference repo files with Nix path literals (`../../config/...`, `../../scripts/...`), which copy only the referenced subtree into the store. `self + "/..."` would pin the whole ~120 MB repo (walls included) into every derivation's context, making unrelated wallpaper edits dirty `openrgb`/`dunst`/`st` rebuilds.
- **Verification-First Migration (Option 1):** a `nix eval --json` semantic manifest (system/home packages, xdg files, zsh aliases, sudo tuples, service `wantedBy`s, specialisations, session variables, Firefox policies/prefs, drv paths) is diffed against a pre-migration baseline (`/tmp/dendritic-verify.sh diff`), and a purity pass (`purity`) enforces: zero `self +` in `modules/`, zero `specialArgs`/`extraSpecialArgs`, `flake.nix` as sole root `.nix`, zero legacy `units-nix/`/`configuration.nix`/`home.nix`/`modules/_legacy/` paths, and unchanged `flake.lock` pins vs `master`. `nixos-rebuild test`-grade verification ran incrementally per extraction task on `refactor/dendritic`.
- **Sequential Qwen4 Execution:** the 10-task migration ran sequentially via `qwen-executor` on branch `refactor/dendritic` (scaffold → core/boot/graphics → hardware/power → session → browsers → desktop (+`scripts/notify.nix` absorption) → theming/gaming → networking/shell → ai → legacy cleanup), each task keeping the semantic manifest at 100% match.

#### Files Changed

- **`flake.nix`:** thin `flake-parts` entry — inputs + `mkFlake { inherit inputs; } (inputs.import-tree ./modules)`; sole root `.nix` file.
- **`modules/flake/flake-parts.nix` _(new)_:** imports `flakeModules.modules` (enables the `flake.modules.*` namespace) and pins `systems = [ "x86_64-linux" ]`.
- **`modules/flake/overlays.nix` _(new)_:** `flake.modules.nixos.overlays` — CachyOS pinned kernel + XLibre `stripDamagePatch` xorg workaround.
- **`modules/hosts/nixos-laptop.nix` _(new)_ & `modules/hosts/_hardware-configuration.nix`:** host wiring (`nixosSystem`, 14 nixos feature modules, home-manager block with 12 HM imports) and hardware-scan output.
- **`modules/features/{core,boot,graphics,session,browsers,desktop,theming,gaming,networking,power,hardware,shell,ai,suckless}.nix` _(new)_:** the 14 feature-unified modules absorbing everything previously in `configuration.nix`, `home.nix`, and `units-nix/*.nix` (per-file ownership in the placement table above).
- **Deleted:** `configuration.nix`, `home.nix`, `units-nix/` (hub + 9 domain modules), `modules/_legacy/`, and standalone `scripts/notify.nix` (absorbed into `modules/features/desktop.nix`).

---

### Part 35: Umbriel Native XWayland Resolution, OLED HDR10 EDID Override & AC/Battery Display Sync (`c0424528`)

#### Design Philosophy & Decisions

- **Why `1706x1066` Appeared & How It Was Fixed:** Physical output on `eDP-1` was already `2560x1600 @ 165Hz`; `1706x1066` was the logical space at `scale = 1.5`, exposed to XWayland apps (including Firefox due to global `MOZ_ENABLE_WAYLAND = "0"` in `browsers.nix`). Keeping `scale = 1.5` while enabling `general.xwayland_native_resolution = true` and scoping `MOZ_ENABLE_WAYLAND = "1"` to `systemd.user.services.umbriel.environment` gives crisp native `2560x1600` rendering in XWayland and native Wayland Firefox without breaking `oxwm`.
- **Why HDR Failed & EDID Firmware Override:** `EDO EF25QBA63.E` advertises `BT.2020/SMPTE ST 2084` only in DisplayID 2.0 blocks, leaving both `i915` (`Panel is missing HDR static metadata`) and `libdisplay-info 0.4.0` (`supported transfer functions: none`) blind to HDR. Generating a deterministic 512-byte patched EDID in `modules/features/boot.nix` (`edp1-hdr-edid` → `hardware.firmware` + `drm.edid_firmware=eDP-1:edid/edp1-hdr.bin`) preserves all factory DisplayID timings while adding a standards-compliant CTA-861 Rev 3 `BT2020RGB` + HDR Static Metadata Type 1 block, paired with `bit_depth = 10` in `noctalia.nix`.
- **Unified AC/Battery Umbriel Power Switching:** `umbriel-display-power <ac|battery|sync>` in `modules/features/power.nix` mirrors `oxwm-battery-rate` for Wayland: `battery-mode.service` sets `hdr = "off"` + `2560x1600@60`, `ac-mode.service` restores `2560x1600@165` + `hdr = "auto"`, and Umbriel's `general.autostart` runs `umbriel-display-power sync` so booting unplugged applies battery settings immediately.

#### Files Changed

- **`modules/features/boot.nix`:** Added `edp1-hdr-edid` derivation, `hardware.firmware = [ edp1-hdr-edid ]`, and `drm.edid_firmware=eDP-1:edid/edp1-hdr.bin` in `boot.kernelParams`.
- **`modules/features/noctalia.nix`:** Scoped `MOZ_ENABLE_WAYLAND = "1"` to `systemd.user.services.umbriel.environment`; added `general.xwayland_native_resolution = true`, `umbriel-display-power sync` to `general.autostart`, and `output."eDP-1".bit_depth = 10`.
- **`modules/features/power.nix`:** Added `umbriel-display-power` script and wired it into `battery-mode.service` and `ac-mode.service`.
- **`docs/superpowers/plans/2026-12-09-umbriel-display-hdr-power.md` _(new)_:** Implementation plan and diagnosis record.

---

### Part 36: Declarative Secrets (`sops-nix`) & Reinstall Bootstrap (`59cdfe19`)

#### Design Philosophy & Decisions

- **Single Master `age` Key & NixOS-Only `sops-nix`:** Using NixOS-level `sops-nix` as the sole decryption engine (`sops.age.keyFile = "/var/lib/sops-nix/key.txt"`, `sops.age.sshKeyPaths = [ ]`, `generateKey = false`) avoids Home Manager systemd user-service ordering races, works in a bare TTY during fresh NixOS installs, and avoids re-keying `.sops.yaml` after a disk wipe (when `/etc/ssh/ssh_host_ed25519_key` regenerates). `age-keygen -pq=false` (classic X25519) ensures compatibility with `sops-install-secrets` and keeps `.sops.yaml` concise.
- **Inverted Secret Ownership & Privacy Hygiene:** Each feature owns its own `sops.secrets.*` declarations (`shell.nix` for SSH, `networking.nix` for Wi-Fi + Syncthing, `ai.nix` for Open WebUI). Wi-Fi profiles use generic IDs (`wifi-psk-1..4`, `wifi-eap-1`) with both `$WIFI_*_SSID` and passwords inside encrypted `secrets/common.yaml` (`wifi/env`) so home/campus SSIDs never leak to Git/WiGLE. Secondary SSH private + `.pub` keys are both encrypted under generic names (`ssh/secondary_ed25519{,_pub}` → `~/.ssh/id_ed25519_secondary{,.pub}`).
- **On-Demand Syncthing Init Fix:** Setting `services.syncthing.settings.gui.user` + `guiPasswordFile` creates `syncthing-init.service` with `wantedBy = ["multi-user.target"]` and `requires = ["syncthing.service"]`, which would silently bypass `profile-laptop`'s `syncthing.wantedBy = lib.mkForce []`. Overriding `systemd.services.syncthing-init.wantedBy = lib.mkForce []` + `systemd.services.syncthing.wants = [ "syncthing-init.service" ]` keeps Syncthing strictly on-demand at boot while still applying GUI auth on `syncthing-start`, and `overrideDevices = false; overrideFolders = false;` protects web-UI-paired devices/folders.
- **Zero-Trust Bootstrap & Automated Checks:** `scripts/secrets-init.sh` validates `AGE-SECRET-KEY-1...` (stripping `#` comments), enforces no-clobber without `--force`, supports `--bw` with an `EXIT` trap guaranteeing `bw lock`/`bw logout` even on error, verifies `sops -d` with automatic rollback on mismatch, and supports idempotent `--fix-git-remote`. `modules/flake/checks.nix` runs `secrets-init-test` and `sops-encrypted-check` on every `nix flake check`.

#### Files Changed

- **`flake.nix` / `flake.lock`:** Added `sops-nix` input (`github:Mic92/sops-nix`, follows `nixpkgs`).
- **`.sops.yaml`, `secrets/common.yaml`, `secrets/nixos-laptop.yaml` _(new)_:** SOPS creation rules and `age`-encrypted portable/host secret bundles.
- **`modules/features/secrets.nix` _(new)_ & `modules/hosts/nixos-laptop/default.nix`:** NixOS + HM `sops-nix` feature module and host wiring.
- **`scripts/secrets-init.sh`, `scripts/test-secrets-init.sh` _(new)_ & `modules/flake/checks.nix`:** Bootstrap CLI, 34-assertion stub test suite (`secrets-init-test`), and `sops-encrypted-check`.
- **`modules/features/shell.nix`:** `~/.ssh` tmpfiles rule, primary + encrypted secondary SSH `sops.secrets.*`, plaintext primary `id_ed25519.pub`.
- **`modules/features/networking.nix` & `modules/profiles/laptop.nix`:** Encrypted `ensureProfiles` Wi-Fi (`wifi/env`), Syncthing `key`/`cert`/`guiPasswordFile`/`settings.gui.user` (plaintext `apiKey` removed), and on-demand `syncthing-init` override.
- **`modules/features/ai.nix`:** Wired `ai/open-webui-env` (`WEBUI_SECRET_KEY`) to `services.open-webui.environmentFile`.
