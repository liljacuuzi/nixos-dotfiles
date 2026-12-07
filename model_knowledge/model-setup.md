# Model Setup & Architecture Guide (`nixos-dotfiles`)

This document is a reference for future AI sessions working on this NixOS configuration (`nixos-laptop`, Lenovo Legion 15IAX11 with OLED panel, `oxwm` on X11/XLibre, `st-flexipatch`, `SilentSDDM`, and `matugen 4.2.0`). It consolidates every user prompt, final working change, design philosophy, and hard-won gotcha across **all** AGY conversations for this repo (`f72fd15e`, `3938e174`, `83a39ebd`, `14d826cd`, `285ec380`, `9505f080`, `8590e3a6`, `d50f9e47`, `21a190c5`, `d17178aa`, `4d2794d6`/`dad00d6`, `7df1fd68`/`1f5fce4`+`c945fe9`+`a117aeb`, `afb9a93c`, `e94872b6`, `2e01c21b`, `4421572a`, `f069584a`, `f6254609`, `2a4b70c7`, `9a642354`, `5584d63f`, `09adf773`, `7a0b4db8`, `19c2f778`, `f0351224`, `d147f0e3`, `02217b39`, `af89ef90`, `988ac8c4`, `11ecd72d`, `b2397e91`, `49f66c19`, `c3fc4198`, `6d4567bd`, `36008650`, `e371cc1f`, `7ebb1b87`, `a0116d40`, `fd769c95`, `1ad6938a`, `7efee0de`, `e67e8323`, `8c19a445`). Superseded intermediate setups (such as `pywal16`, the initial Base16 shell templates, `xsecurelock`, and `programs.bash`) are intentionally omitted in favor of the final working configuration.

---

## How to Update This Document (For Future AI Sessions)

This file exists to **minimize token usage in future LLM sessions** by providing a dense, accurate architectural reference so future sessions do not need to re-read history or re-investigate solved problems. When documenting new work here, follow these rules:

1. **Final Working Solution Only:** Record only the final, verified architecture. Omit failed experiments, intermediate debugging, and superseded setups (replace outdated entries if a newer solution supersedes them).
2. **Capture Prompts & User Decisions:** Add the conversation ID to the intro list and append a concise numbered entry under **Summary of User Prompts & Approved Requirements** containing the key user prompts that led to the solution and any explicit user choices/tradeoffs.
3. **Explain the Philosophy & Decisions:** Add a new **Part N** section with:
   - **Design Philosophy & Decisions:** *Why* this approach was chosen, key technical/security/power tradeoffs, and why obvious alternatives don't work on this system.
   - **Files Changed:** Exact file paths and a compact summary of what each file owns.
4. **Update Quick Reference Gotchas:** Add any non-obvious, reusable constraints (NixOS wrapper quirks, hardware limits, path rules) to **Quick Reference & Token-Saving Gotchas for Future Sessions** so future agents avoid known traps on the first try.
5. **Stay Concise:** Prefer tight, high-signal bullets over prose or full code dumps—link or reference exact file paths instead of duplicating configs.

---

## System & Workflow Conventions

- **Host / Rebuild (Passwordless `nrs`):** `nixos-laptop` via `nrs` (Zsh alias in `modules/features/core.nix` HM for `sudo nixos-rebuild switch --flake "$HOME/nixos-dotfiles#nixos-laptop"`). `/run/current-system/sw/bin/nixos-rebuild` has a `NOPASSWD` rule in `modules/features/core.nix`'s `security.sudo.extraRules`, so **rebuilds do not require a sudo password**. From non-interactive Bash/AI tool shells, invoke `zsh -ic nrs` (verified working end-to-end) or run `sudo /run/current-system/sw/bin/nixos-rebuild switch --flake "$HOME/nixos-dotfiles#nixos-laptop"` directly.
- **NixOS Module Structure (dendritic `modules/` tree):** `flake.nix` (sole root `.nix` file) runs `inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules)`, which auto-imports every file under `modules/` while ignoring `_`-prefixed files (`modules/hosts/_hardware-configuration.nix`, `modules/features/_browse-package-lock.json`). Layout: `modules/flake/*` (flake-parts wiring + overlays), `modules/hosts/nixos-laptop.nix` (host wiring: `nixosSystem` + home-manager block), and `modules/features/*.nix` (14 feature-unified modules, each exporting `flake.modules.nixos.<feature>` and/or `flake.modules.homeManager.<feature>` and/or `perSystem`). There is no `default.nix` hub and no `specialArgs`/`extraSpecialArgs` — inputs are captured lexically. Remember to stage any newly added files with `git add` before running `nrs` so the Git-backed flake sees them, and wire new feature modules into `modules/hosts/nixos-laptop.nix`.
- **Window Manager & Display:** `oxwm` (X11 / XLibre). The user frequently uses **workspace 1** on `DISPLAY=:0` (e.g., watching YouTube); **always run visual tests and screenshots inside an isolated `Xvfb :99` display** so `:0` is never disturbed.
- **Dynamic Theming Engine:** `matugen 4.2.0` invoked by `scripts/theme-switch.sh` (`themeswitch`) using `MATUGEN_SCHEME="scheme-fidelity"` and `--mode dark --source-color-index 0`. Generated files live in `~/.cache/matugen/`.
- **Hardware Constraint (OLED):** The laptop panel is OLED, so idle burn-in protection (`xscreensaver` playing after 60s of lockscreen inactivity) must be preserved.

### Nix Module Placement Guide (Where to Put New Changes)

| File | Put Here |
| :--- | :--- |
| `modules/flake/flake-parts.nix` | flake-parts wiring: imports `inputs.flake-parts.flakeModules.modules` (enables the `flake.modules.*` namespace) and pins `systems = [ "x86_64-linux" ]`. |
| `modules/flake/overlays.nix` | `flake.modules.nixos.overlays`: CachyOS pinned-kernel overlay + XLibre `stripDamagePatch` xorg-server workaround. |
| `modules/hosts/nixos-laptop.nix` | Host wiring: `flake.nixosConfigurations.nixos-laptop` (`nixosSystem`, `system`, the feature-module list, and the `home-manager` block with `useGlobalPkgs`/`useUserPackages` + `users.smalldog.imports`). Register new feature modules here. |
| `modules/hosts/_hardware-configuration.nix` | `nixos-generate-config` output (filesystems, boot, GPU BusIDs). `_`-prefixed → skipped by `import-tree`, imported explicitly by the host module. |
| `modules/features/core.nix` | Host identity (`hostName`, `timeZone`, locale), `nix.settings`/substituters, `users.users.smalldog`, `security.polkit`, `security.sudo.extraRules` (NOPASSWD `nrs`), `EDITOR`/`VISUAL`, base CLI tools (`vim`, `wget`, `git`, `psmisc`, `jq`, `dua`); HM: username/stateVersion, `nrs`/`nrsu`/`ncg` aliases, Obsidian Electron-43 pin, `_7zz`. |
| `modules/features/boot.nix` | `systemd-boot`, CachyOS `bore-lto` kernel (`boot.kernelPackages`), `boot.consoleLogLevel`, `boot.kernelParams`, `boot.extraModprobeConfig`, PCIe ASPM. |
| `modules/features/graphics.nix` | `services.xserver.videoDrivers`, XLibre `AutoAddGPU off` + explicit BusIDs, `hardware.graphics` (Mesa/VA-API), `hardware.nvidia` (PRIME offload/power), `specialisation.docked`. |
| `modules/features/session.nix` | SilentSDDM (`/var/cache/matugen-sddm` tmpfiles/activation), `qylockMatugen`, `oxwm-lock*` helpers, PAM lock services, `programs.xss-lock`, OLED `xscreensaver` idle chain. |
| `modules/features/browsers.nix` | Firefox (`oxwm-focus-firefox`, MatugenFox + native host, `userChrome.css`, policies/prefs); Chrome (`/var/cache/matugen-chrome` managed policy, MV3 extension, `matugen-chrome-native`); HM: `browse` CLI (`pkgs.buildNpmPackage` + sibling `_browse-package-lock.json`). |
| `modules/features/desktop.nix` | X11/XLibre (`xlibre-overlay` modules, `services.xserver`, `oxwm`, `awesome`, `sessionCommands`), `picom` v13, `dunstPatched`, `dunst-terminal-chime`, `xdg.portal`, `dconf`, `gvfs`/`udisks2`, `programs.yazi`, `fonts.packages`, desktop GUI packages; HM: `volume`/`brightness`/`opacity`/`media`/`music-notify` scripts & service, `rofi`, `greenclip` service, desktop `xdg.configFile` symlinks (`oxwm`, `rofi`, `dunst`, `picom`, `yazi`, `greenclip.toml`), `yazi` alias. |
| `modules/features/theming.nix` | `QT_QPA_PLATFORMTHEME`, `papirus-icon-theme`; HM: `matugen`, `themeswitch` alias, `xsettingsd` GTK live reload, `gtk`/`dconf`/`qt` (`qt5ct`/`qt6ct`), `matugen-a`/`matugen-b`, wrapped `pcmanfm-qt`, `anki` + addon symlink, `udiskie`, `xdg.mimeApps`, `redshift`, theming `xdg.configFile` symlinks (`matugen`, `gtk-3.0`, `gtk-4.0`, `pcmanfm-qt`, `dusky_sites`). |
| `modules/features/networking.nix` | NetworkManager, firewall ports/trusted interfaces, OpenSSH/Mosh, Tailscale, Syncthing, RustDesk (`rustdesk.service` + `sudo` rules); HM: `localsend`, `remote-*`/`tailscale-*`/`syncthing-*` aliases. |
| `modules/features/power.nix` | `power-profiles-daemon`, `powertop`, `oxwm-battery-rate` (60/165 Hz panel), `battery-mode`/`ac-mode` power-switching units, USB autosuspend + Mains AC-battery `udev` rules; HM: `display*`/`gamma`/`bat*` aliases. |
| `modules/features/hardware.nix` | PipeWire/rtkit audio, Bluetooth, touchpad (`libinput`), CUPS printing, firmware, Lenovo Legion (`legion-laptop`, I2C, `openrgbPatched`, `oxwm-rgb-sync`, `048d` udev rules), `btop-cuda` + `security.wrappers.btop`, hardware `sudo` rules; HM: `btop` out-of-store symlink + `cups-*` aliases. |
| `modules/features/gaming.nix` | `nix-flatpak` module, Steam (`pkgs.steamWithMillennium`), GameMode, Gamescope, `services.flatpak`; HM: `material-theme-steam` derivation + Matugen CSS live reload, `lutris`, `wineWow64Packages.stagingFull`. |
| `modules/features/shell.nix` | System-wide `programs.zsh.enable`; HM: Zsh (`autosuggestion`, `syntaxHighlighting`, Powerline `PROMPT`/`RPROMPT` `initContent`, base shell aliases), `wrapNeovim` + declarative plugins/LSPs/runtimes, `bat`, `nvim`/`bat` symlinks, `tmux`, `ssh-agent`, `ssh`, `git`. |
| `modules/features/ai.nix` | Strata v0.2.28 (`strata.service`, `strata-q4-lite`, `strata-vision`), Ollama, Open WebUI; HM: Koharu AppImage wrapper, `t3code` (`t3 serve --tailscale-serve --port 3773`), `opencode`, `qwen-task`, `qwen-executor/SKILL.md`, `google-antigravity-cli`, `antigravity-cli-daemon`, `agy-acp` services + `t3-*`/`acp-*` aliases. |
| `modules/features/suckless.nix` | HM: `st` `overrideAttrs` from `../../config/st`, `~/.config/{st,alacritty}` symlinks; `perSystem.devShells.suckless` for manual builds. |

- **Placement & Boundary Rules:**
  - **Dendritic auto-discovery:** every non-`_`-prefixed file under `modules/` is auto-imported by `vic/import-tree` via `flake.nix`'s `mkFlake` — there is no hub file. To add a feature: create `modules/features/<feature>.nix` exporting `flake.modules.nixos.<feature>` and/or `flake.modules.homeManager.<feature>` (and/or `perSystem`), `git add` it, then list `config.flake.modules.nixos.<feature>` in the host `modules = [...]` and/or `config.flake.modules.homeManager.<feature>` in `home-manager.users.smalldog.imports` inside `modules/hosts/nixos-laptop.nix`.
  - **Inputs without specialArgs:** feature modules capture flake `inputs` lexically from the outer `{ inputs, ... }:` function — no `specialArgs`/`extraSpecialArgs` anywhere. Reference repo files with Nix path literals (`../../config/...`, `../../scripts/...` from `modules/features/`) — never `self + "/..."` (pins the ~120 MB repo/walls into store context and triggers rebuilds of `openrgb`/`dunst`/`st`).
  - **AC/battery-toggled services:** define the service + `ConditionACPower = true` in its feature module (e.g., `modules/features/networking.nix` or the HM side of `modules/features/ai.nix`), and add the stop/start commands to `battery-mode` / `ac-mode` in `modules/features/power.nix`.
  - **Merged NixOS options (`udev`, kernel modules, packages):** keep hardware device udev rules & kernel modules in `modules/features/hardware.nix`, power/autosuspend udev rules in `modules/features/power.nix`, and kernel boot params/modprobe in `modules/features/boot.nix` — NixOS merges them automatically.
  - **Custom `let` derivations & cross-module calls:** keep each custom package/script inside the feature module that owns it, and invoke cross-module binaries via `/run/current-system/sw/bin/<bin>` to keep modules decoupled.

---

## Summary of User Prompts & Approved Requirements (Sourced by Conversation)

0. **Pre-Matugen Foundation & Hardware/App Tweaks (`67031b1`–`e1923b0`):**
   - **Dynamic theming workflow, `st` dev shell & `themeswitch` alias** ([`f72fd15e`](conversation://f72fd15e-6936-4f46-a42b-7d30839ed686), 2026-11-10):
     - *"Look at the files inside `config`, `config/oxwm/tokyonight.lua`, `home.nix`, and `configuration.nix` to see how would I implement a script using pywal16 to dynamically change the color palette for my window manager oxwm, st, rofi, btop, dunst, nvim using templates"* → *"put pywal16 in home.nix"* (declarative, never `nix-env`) → *"in flake.nix, I already have a nix-shell for this labelled something like `nix develop .#suckless`"* → *"when a new window is spawned for something like st itself, btop or yazi, it resorts back to my default theme, how can this be fixed, and how would I also have this theme automatically apply for firefox as well?"* → *"create a shortcut in bash in home.nix so that `~/nixos-dotfiles/scripts/theme-switch.sh` gets shortened to `themeswitch` and then I can just pipe whatever image I want, and make sure wallpapers persist across reboots."*
   - **Wallpapers moved into repo & power-rule refresh-rate repaint** ([`3938e174`](conversation://3938e174-d6a8-4d95-a027-f06bfd9b85a2), 2026-11-10):
     - *"could you move my walls in `~/Walls` to my config `~/nixos-dotfiles`, and make sure my lockscreen still works"* → *"could you do the powerrule switches so that it adheres to the themeswitch script we made previous conversation."*
   - **OXWM bar accent colors, distinct shell colors & Neovim transparency** ([`83a39ebd`](conversation://83a39ebd-5052-4f4e-9303-c23ae15e8891), 2026-11-10):
     - *"make sure that no matter what wallpaper I choose that the colors of the blocks are all the same (but keep the color of block text and icons different from the divider color separating the blocks in oxwm) and make sure that inside my shell, the colors are distinct for the files but still in line with any wallpaper I select"* → *"the block color seems to always stay white, change just that"* → *"fix nvim's transparency, as it is currently not transparent but it used to be as transparent as st (`alpha = 0.90`)."*
   - **OXWM centered time-block check** ([`14d826cd`](conversation://14d826cd-e6e2-482a-9ddb-a09c085d5e9e), 2026-11-10):
     - *"would it be possible for oxwm to have the time block be centered in the middle of the task bar, or is that currently not natively possible with oxwm bar?"* *(Confirmed not natively possible.)*
   - **Bluetooth off on battery / restored on AC** ([`285ec380`](conversation://285ec380-19e1-4f9b-a1d7-df1aff58d9fd), 2026-11-10):
     - *"does bluetooth run while in power-saving mode (not plugged into wall) because I don't need access to bluetooth while I'm not connected to wall"* → *"do Option A, and include the optional step in it to restore bluetooth on ac mode."*
   - **`Papirus-Dark` icons, live GTK/Qt/Anki/PCManFM-Qt theming & `~/Walls` cleanup** ([`9505f080`](conversation://9505f080-0823-46e8-bbda-9719d3a6928b), 2026-11-10):
     - *"add papirus-dark icons to my config so that my entire system uses these icons — do this declaratively in the nixos fashion"* → *"include gtk-3.0 and gtk-4.0 in `home.nix` and integrate GTK theming"* → *"do the same thing for qt apps like anki"* → *"the only thing that requires an app restart are gtk related things (like lutris or the right click menu in firefox); make this a live change declaratively"* → *"the header color around decks/add/browse/sync in anki seems delayed to the previous themeswitch — fix it"* → *"pcmanfm-qt doesn't use theming"* → *"does `~/Walls` still need to be kept or is it fine to delete?"* *(Confirmed safe to delete.)*
   - **Yazi USB mount shortcut** ([`8590e3a6`](conversation://8590e3a6-09b2-4389-b783-a0545b81d867), 2026-11-10):
     - *"make it so that yazi has a shortcut that automatically goes to the usb drive point in my system `/run/media/smalldog/`. Do this declaratively within `config/yazi/`."*
   - **Declarative `SilentSDDM`** ([`d50f9e47`](conversation://d50f9e47-469f-40d3-a244-e586daa7cea2), 2026-11-11):
     - *"Is it possible to do all the configuration for a login manager like sddm or ly inside `configuration.nix`?"* → *"use `silentSDDM` in `configuration.nix`, configured with dynamic themeing and the same background image as `themeswitch`"* → *"fix duplicate `environment.systemPackages` error and verify why reboot still showed default config."*
   - **Idle lockscreen timing (`xidlehook` + 60s OLED `xscreensaver`)** ([`21a190c5`](conversation://21a190c5-3705-4c55-93a2-8854aa444892), 2026-11-11):
     - *"/plan optimize the lockscreen config with minimal resources and a screensaver"* → *"keep at 5 min total, warning at 4m30s, and 60s before transitioning to xscreensaver"* → *"fix the 30s pre-lock warning notification so it functions as before, and fix the counter switching to screensaver in much less than 60s."*
   - **`st` Sixel support without finalizing `st-flexipatch`** ([`d17178aa`](conversation://d17178aa-f593-400e-a594-2ab2c098bb4a), 2026-11-12):
     - *"make it so that st supports sixel, beware that my version of st uses st-flexipatch, and I want to keep st-flexipatch if I want to change anything else in the future so don't use `flexipatch-finalizer` at all."*

1. **Pywal16 → Matugen v4.2.0 Migration, Desktop/App Material You Theming & Runtime Fixes (`dad00d6`, [`4d2794d6`](conversation://4d2794d6-7ab7-4935-945b-8f9c7735547b), 2026-11-12):**
   - *Prompts:*
     - *"/plan port my current configuration from pywal16 to matugen's Material You theming across all apps (`SilentSDDM`, `Xresources`, `st`, `dunst`, `oxwm`, `Neovim`, `Firefox` via `MatugenFox`, `Anki`, `PCManFM-Qt`, `GTK`, plus `Qt` and `Obsidian` via `Simorg2002/obsidian-matugen-template`), including proper validation testing for each port."*
     - *"only write Obsidian to `matugen-colors.css` in `snippets/`, use `scheme-fidelity` and tell me where to change it later, and delete legacy pywal files once ported."*
     - *"use MatugenFox to add Material You theming to YouTube, YouTube Music, and GitHub; also fix `pcmanfm-qt` staying stuck on one color palette whether closed or running during `themeswitch`."*
     - *"fix Yazi startup error `Failed to read keymap "/home/smalldog/.config/yazi/keymap.toml": Too many levels of symbolic links (os error 40)` and ensure `nvim` becomes the default editor for Yazi through the simplest means possible."*
     - *"fix `dunst` not being dynamically updated as it's stuck on default colors."*
     - *"Yazi doesn't do a full switch on `themeswitch`"* *(later finalized via `scripts/yazi-matugen.sh` in Part 7).*
   - *User decisions (still active in final config):*
     - Use **`scheme-fidelity`** (`MATUGEN_SCHEME` in `scripts/theme-switch.sh`) and delete all legacy `pywal` files.
     - Theme Firefox via **`MatugenFox`** + custom Material You CSS for **YouTube**, **YouTube Music**, and **GitHub**.
     - Write Obsidian theming **exclusively** to `<vault>/.obsidian/snippets/matugen-colors.css`.
     - Set `nvim` as Yazi's default editor via `config/yazi/yazi.toml` `[opener].edit`.
     - *(Note: the initial Base16 shell/terminal split and `xsecurelock` lockscreen from `dad00d6` were later replaced by Parts 2 & 3 below.)*

2. **Shell & Terminal Regular Matugen Migration (`1f5fce4`, [`7df1fd68`](conversation://7df1fd68-1f62-443b-81dd-acd93547e3f2), 2026-11-19):**
   - *Prompts:*
     - *"/plan make a git branch named `shell-matugen` switching all shell and shell-based programs (`st`, `btop`, `neovim`, `yazi`, etc.) from `matugen base16` to regular `matugen` using `InioX/matugen-themes` or public git repos. Keep in mind I use workspace 1 to watch YouTube while you work."*
     - *"use `Senal-D-A-Gunaratna/matugen.nvim`; use Material `surface`/`on_surface` tokens for backgrounds, foregrounds, and grayscale slots (`color0`, `color7`, `color8`, `color15`) paired with `blend = true` custom colors (`red`, `green`, `yellow`, `blue`, `magenta`, `cyan`) and `auto_lightness`; include `fzf`, `bat`, and `alacritty`."*

3. **`qylock` (`material-you-dark`) Screenlock + Matugen + OLED Protection (`c945fe9`, [`7df1fd68`](conversation://7df1fd68-1f62-443b-81dd-acd93547e3f2), 2026-11-19):**
   - *Prompts:*
     - *"/plan replace my current screenlock solution with `Darkkal44/qylock` (`material-you-dark`) integrated with Matugen so my wallpaper becomes the lockscreen and qylock colors adapt via Matugen."*
     - *"don't get rid of `xscreensaver`. Since my screen is OLED, I need `xscreensaver` to play so I don't get burn-in."* → *"merge the branches into main."*
   - *User decisions:* Display the **raw active wallpaper** (crisp + dark scrim), replace **only the desktop screenlock** (`oxwm-lock`, keeping `SilentSDDM`), and **keep `xscreensaver`** playing while locked.

4. **Password-Protected Power & Reboot on Lockscreen (`a117aeb`, [`7df1fd68`](conversation://7df1fd68-1f62-443b-81dd-acd93547e3f2), 2026-11-19):**
   - *Prompts:*
     - *"/plan is there a way to add protection so that when I'm in my lockscreen no random person can come and just shut down / reboot my laptop. Don't implement anything yet, just plan."*
     - *"execute the plan after verifying it's true for the Legion 15IAX11 that the motherboard shuts down after holding the power button 5–10 seconds regardless of OS choices."*
     - *"create `model-setup.md` in `model_knowledge/` describing every change and the philosophy behind only the final working solution, including what I prompted."*
   - *User decisions:* Gate **POWER** and **REBOOT** behind PAM password confirmation (`Escape` cancels); keep **SLEEP** passwordless.

5. **Firefox Tab Notifications — Click-to-Focus & Markdown Formatting ([`2e01c21b`](conversation://2e01c21b-e994-42dd-9ea6-77db22e37414), 2026-11-21):**
   - *Prompts:*
     - *"fix the notification for Firefox so when tabs send a notification to desktop, I immediately go to Firefox and to that specific tab, and make sure formatting doesn't just display raw characters like `*` (e.g., Gemini chat notifications)."*
     - *"is this implementation performant compared to standard, should I expect any noticeable lag?"*
   - *User decisions:* Trigger jump on **left-click** (not automatically on arrival).

6. **Lenovo Legion 15IAX11 Native OpenRGB, Matugen Sync & Screen-Brightness Tracking ([`4421572a`](conversation://4421572a-3a1e-4a6a-93a9-9a29ea612f68), 2026-11-21):**
   - *Prompts:*
     - *"/plan see if my Legion 15IAX11 could possibly have RGB customization on my setup, ideally via the OpenRGB already running on my system."*
     - *"use native OpenRGB, match Matugen, turn off RGB keyboard when not plugged in to conserve power, and verify whether I can still switch profiles with `Fn + Space`."*
     - *"whenever I try a `themeswitch`, the keyboard always seems to turn white no matter what — fix that, and match keyboard RGB brightness to screen brightness (`xrandr`)."*
     - *"write all final working changes, philosophy, and prompts to `model_knowledge/model-setup.md`."*

7. **OXWM Volume Block, Muted Notification & Live Yazi Theme Reload ([`afb9a93c`](conversation://afb9a93c-89cc-4866-b24a-552e7e54de62), 2026-11-21):**
   - *Prompts:*
     - *"replace the command that runs for the volume block in `config/oxwm` with a script in `scripts/` that has minimal on-change delay and switches to a muted icon from JetBrainsMono Nerd Font while keeping the current unmuted icon."*
     - *"are you sure the 1s interval can't be bypassed by not setting an interval or something?"* *(Confirmed via OXWM source that `interval = 0` disables updates and `1` is the minimum.)*
     - *"have my volume notification show `(muted)` in brackets next to the bold **Volume** header, preferably not bold, cleanly using `config/dunst`."*
     - *"make sure Yazi properly switches themes, as it has sometimes failed to switch or fallen back to default Tokyo Night — use screenshots and test extensively."*

8. **NixOS `nrs` Evaluation Warning Cleanup ([`e94872b6`](conversation://e94872b6-271f-41e6-b06e-f9b6851894f3), 2026-11-21):**
   - *Prompt:* *"fix the naming errors in my config that cause the evaluation warnings when I do `nrs`."*

9. **`btop` Dual-GPU Monitoring (NVIDIA RTX 5060 + Intel iGPU) ([`f069584a`](conversation://f069584a-9b3b-4644-966a-a8eab6bdd742), 2026-11-21):**
   - *Prompts:*
     - *"/plan can you figure out why btop doesnt display my gpu(s), discrete or integrated. Use screenshots if you need to fix this issue. Reference `model_knowledge/model-setup.md` if needed."*
     - *"will changing to btop-cuda mess up my themeing scripts for btop, just by looking at `model_knowledge/model-setup.md`?"*
     - *"do i have to change btop in this `configs = { ... btop = \"btop\"; ... }`?"*
     - *"alright do ahead with the changes"* → *"add this to `model_knowledge/model-setup.md` by showing the philosophy behind final solution, decisions made and the user prompts that got you there, and add polished instructions at the top for updating it so future LLM sessions cost fewer tokens."*
   - *User decisions:* Use `pkgs.btop-cuda` + least-privilege `security.wrappers.btop` (`cap_perfmon+ep`, `root:wheel`), show both dedicated GPU boxes by default (`shown_boxes = "cpu mem net proc gpu0 gpu1"`), clear `custom_gpu_name0`, and leave `btop = "btop"` in `home.nix`'s `configs` symlink map untouched.

10. **Bash → Zsh Migration (`autosuggestion`, `syntaxHighlighting`, Custom `RPROMPT`) ([`f6254609`](conversation://f6254609-62ae-4f39-8a6e-0aad54c6700e), 2026-11-21):**
    - *Prompts:*
      - *"make sure the scripts and the modules that rely on these `.sh` scripts in `scripts/` won't be affected when you switch me from bash to zsh, alongside my bash shortcuts/aliases in `home.nix`."*
      - *"remove `programs.bash` and switch `home.nix` over to `autosuggestion` + `syntaxHighlighting` without `oh-my-zsh`; use a custom `RPROMPT` showing exit code, background jobs, ≥3s execution timer, Nix shell indicator, and git branch/dirty/staged state."*
      - *"style `PROMPT` and `RPROMPT` in an Agnoster/Powerline segmented arrow style (user/dir pills on the left `PROMPT`, and green clean / yellow dirty git pill, red `✘` error pill, ≥3s timer, jobs, and Nix shell on the right `RPROMPT`)."*
    - *User decisions:* Drop `programs.bash` from `home.nix` completely, omit `oh-my-zsh`, keep Matugen shell coloring on `st`'s live-updating ANSI palette (no separate Zsh Matugen template), and render both `PROMPT` (right-pointing `` user/dir pills) and `RPROMPT` (left-pointing `` status/timer/git pills) in Powerline style.

11. **Declarative Koharu (`koharu-rs/koharu`) Installation ([`2a4b70c7`](conversation://2a4b70c7-f0a1-4f53-a45c-d4ad1affb2c3), 2026-11-25):**
    - *Prompts:*
      - *"/plan can you figure out how to install koharu on nixos in a way that isn't hacky, ie use a well-known stable way of installing that can later be easilt removed if necessary. Look through `model_knowledge/model-setup.md` if necessary"*
      - *"for question 1 go with option 1, for question 2 ill just invoke nvidia-offload koharu manually, for question 3 yes please"*
    - *User decisions:* Package Koharu declaratively in a self-contained Home Manager module (`modules/koharu.nix`) using Nixpkgs's standard `pkgs.appimageTools.wrapType2`, keep the `koharu` binary unwrapped so NVIDIA PRIME offload is invoked manually via `nvidia-offload koharu`, and document the final setup in `model-setup.md`.

12. **Declarative Antigravity Remote-Control Daemon (`agy remote-control`) with AC/Battery Power Switching ([`9a642354`](conversation://9a642354-7368-415b-b35a-6f53e5b9e307), 2026-11-29):**
    - *Prompts:*
      - *"can you enable `agy remote-control start` declaritvely in my nixos configuration. I want it so that when my laptop is not plugged into power, it follows the standard script already on my system and shuts off the remote-control start, but when i plug power back in it automaitcally launches agy remote-control again. Use `model_knowledge/model-setup.md` if necessary. Make sure that the power saving feature works before finishing, and add to the .md file once it is confirmed to be working by me."*
      - *"Alright, go ahead with the changes you made, keeping in mind what the document states it eg preferred way of writing about the document and how to think about writing the documentation"*
    - *User decisions:* Replace the imperative `agy remote-control start` unit with a declarative Home Manager `systemd.user.services.antigravity-cli-daemon` (`ConditionACPower = true`) and integrate stop/start into `configuration.nix`'s existing `battery-mode` and `ac-mode` services.

13. **Material You (M3) Structural Redesign for Rofi & Dunst ([`5584d63f`](conversation://5584d63f-1646-42c3-b406-b35853958d5f), 2026-11-29):**
    - *Prompts:*
      - *"can you look over my current dunt and rofi theming (the actual style of the two and not just the colors, i still want matugen coloring) and see if they fit my current material you theming. If not, can you find popular github projects online and either directly use them or be inspired by them to make them match my theming, while making sure that its still matugen themeing. An example of a github would be dctxmei/rofi-themes. You can use `model_knowledge/model-setup.md` if needed. Use screenshots if needed to see how the two programs look and for before and afters."*
      - *"go ahead and log it in the .md file following the exact specifications it has listed at the top. Think exactly as how it requests you to"*
    - *User decisions:* Replace legacy pywal-era boxy geometry in both Rofi and Dunst with Material 3 (M3) tonal-elevation cards, pill controls, and `JetBrainsMono Nerd Font Propo` typography (inspired by `adi1090x/rofi`, `lr-tech/rofi-themes-collection`, `Soulsagate/hypr-material-you`, and `InioX/matugen-themes`), keeping 100% Matugen dynamic theming and all existing Dunst/Rofi keybinds and rules intact.

14. **OXWM Bar Weather Block (`ipinfo.io` + Open-Meteo `gem_seamless` + AccuWeather Click) ([`09adf773`](conversation://09adf773-ea26-46aa-b2b0-05e526d32f40), 2026-11-29):**
    - *Prompts:*
      - *"can you make a weather block for my oxwm bar `config/oxwm`. I want it to simply just display the Temperature, Current UV, Sunrise and Sunset times. I dont need text distingiushing which is which, just make sure the information is showing in the way I just described, just make sure to include the degree symbol. Once clicked upon, it should bring me to accuweather of my approximate city. All of this logic should be run on a command llike `curl ipinfo.io/loc` to get info to curl weather for oxwm bar and for the link that goes to accuweather. This could be done through a script placed in `scripts`."*
      - *"im just making sure, but does open-meteo allow generous api usage to where i most liekyl wont be banned if i just do regular laptop usage, and maybe sometimes a bit of rebooting as i do tend to configure my system and test things out."* → *"are there any alternatives to open-meteo and what are there rate limits. Preferbally one that uses the best quality Canadian data"* → *"stay on open-meteo and pin gem_seamless. Finally, add this into `model_knowledge/model-setup.md` following its strict requirements written (which are located at the top)"* → *"update it so that it shows the real temperature and then the feels like in round brackets right next to it with no spaces then the degree symbol"*
    - *User decisions:* Display minimal label-free `<temp>(<feels_like>)° <uv> <sunrise> <sunset>` on the OXWM bar, stay on keyless Open-Meteo pinned to Environment Canada's `gem_seamless` model for Canadian accuracy (supplemented by Open-Meteo's default model for current UV), and open AccuWeather for the approximate `ipinfo.io` city on click.

15. **Material You Frosted Glass (`st`, Rofi, Dunst) & Intel-Pinned `picom` v13 GLX ([`7a0b4db8`](conversation://7a0b4db8-d2c3-4244-bf95-3fa0a4f89688), 2026-11-29):**
    - *Prompts:*
      - *"/plan Im wondering if having a 95% transparency plus frost glass look for my terminal st, alongside dunst and rofi would look good as I currently have a material you theme. Use screenshots if necessary to see what my system currently looks like. Use `model_knowledge/model-setup.md` if necessary"*
      - *"for question 1 do the recommended split of 95% st and 88% rofi/dunst, for question 2 do a heavier frost, for question 3, im okay with switching to glx but make sure it runs with intel igpu in offload mode as i wont to optimize my setup for battery life when im not plugged into ac. dont change how rounded rofi and dunst currently are. Write this into `model_knowledge/model-setup.md` once ive confirmed the setup is working as intended"*
      - *"everything else seems good, but for some reason the rtx 5060 doesnt stay suspeneded on battery, instead saying active, coudl you diagnose the reason behind this"* → *"go ahead and confirm the document, and leave it as-is for now for the rtx 5060 d3cold regression"*
    - *User decisions:* Use split background-only ARGB opacity (**95%** on `st`, **88%** `#...e0` on Rofi and Dunst) with heavier `dual_kawase` blur (`blur-strength = 7`), preserve existing M3 corner rounding (`28px` Rofi, `20px` Dunst), pin `picom --backend glx` to Intel Mesa GLX in PRIME offload mode, and leave `hardware.nvidia.package` (`615.78.08`) as-is despite the upstream Linux `7.3.5` RTD3 regression.

16. **Declarative RustDesk Unattended Access (`rustdesk-flutter`) & AC/Battery Power Switching ([`19c2f778`](conversation://19c2f778-e8d8-4217-b3ab-c02403176102), 2026-11-29):**
    - *Prompts:*
      - *"how do i enable unattended acess for rustdesk"* → *"yes please go ahead, use `model_knowledge/model-setup.md` if necessary"*
      - *"can you do the optional thing you stated, where it stops on battery and restarts on ac like the other programs. Also try using nrs, i enabled sudoless execution for it im pretty sure"* → *"yes please go ahead"*
    - *User decisions:* Install `pkgs.rustdesk-flutter` system-wide with a declarative `systemd.services.rustdesk` (`rustdesk --service`), gate startup on AC power (`ConditionACPower = true`), and wire stop/start into `battery-mode` / `ac-mode` alongside `tailscaled`, `syncthing`, and `antigravity-cli-daemon`.

17. **Declarative Tailscale Networking & AC-Only Battery Optimization ([`f0351224`](conversation://f0351224-9744-49ba-a0b0-2c89cbb093bb), 2026-11-29):**
    - *Prompts:*
      - *"can you make it so that tailscale works on my system, but make sure it still follows my overall battery saving optimization of my system where it turns on when my laptop is plugged in and turns off when it is disconnected from ac power. Use `model_knowledge/model-setup.md` if necessary."*
      - *"can you make sure it works, just know that now nrs runs without needing password so run that instead of doing your previous command"* → *"go ahead and document it"*
    - *User decisions:* Keep Tailscale fully declarative in `configuration.nix` with firewall/routing/operator support and `ConditionACPower = true` guards paired with existing `battery-mode` / `ac-mode` unit control.

18. **RustDesk iPhone Remote-Control Fix (Tailscale Direct IP, SDDM X11 Auth & Auto-Lock Inhibition) ([`d147f0e3`](conversation://d147f0e3-cbce-4be8-b778-747f61132e1a), 2026-11-29–30):**
    - *Prompts:*
      - *"can you figure out why when trying to connect to rustdesk and remotely control my laptop from iphone that it just says connection refused. Use `model_knowledge/model-setup.md` if necessary. It may help that all of this is being done on a university network, specfically ubco secure"* → *"yes go ahead"* → *"go ahead"*
      - *"can you change it so that the screenlock doesnt automatically apply if i have rustdesk running at all, doesnt matter if connection is happening or not. manually pressing the screenlock shortcut should still work though"* → *"update model-setup"*
    - *User decisions:* Enable Direct IP Access (`direct-server = 'Y'`, TCP `21118`) in RustDesk so the iPhone connects over Tailscale (`tailscale0`, bypassing UBCO Secure client isolation and RustDesk public relays), add `xhost +SI:localuser:smalldog` declaratively so `rustdesk --server` can access X11 `:0` under SDDM's randomized `/tmp/xauth_*` cookie, and inhibit automatic locking (`xidlehook` + `xss-lock` via `--auto`) whenever RustDesk is running while keeping `Super+Shift+L` manual locking unconditional.

19. **Modularized `configuration.nix` into `units-nix/` & Passwordless `nrs` Documentation ([`02217b39`](conversation://02217b39-55b7-4852-816a-db8b93aa4bd0), 2026-11-29):**
    - *Prompts:*
      - *"/plan could you make a plan on how to 'modularize' my configuration.nix file as it is currently around 1400 lines long. If you could, make a folder called units-nix which contains all of these modules, then just import it into configuration.nix. I want the modules to be split based off of categorization on what the code does, so there should be stuff like gaming.nix, session.nix (handling all lockscreen, silentddm, stuff), networking.nix, etc. Anything that can't be neatly put into a categorized .nix file can just be left in configuration.nix. Use `model_knowledge/model-setup.md` if needed. Finally, make sure to unit test that the system rebuilds properly, using nrs as it doesnt need sudo password. If model-setup.md doesnt acknowledge this, make sure to include it at the end after testing to see how you can use it"* → *"for 1 i prove, for 2 yes, for 3 go ahead. I approve"*
    - *User decisions:* Split `configuration.nix` into 9 domain modules under `units-nix/` imported via `units-nix/default.nix`, keep `services.flatpak` (currently `org.vinegarhq.Sober`) in `units-nix/gaming.nix`, stage `units-nix/` in Git without committing so the flake can evaluate it, verify equivalence + rebuild via `nrs`, and document passwordless `nrs` usage in `model-setup.md`.

20. **Material You Rofi Applets & Control Center Hub ([`af89ef90`](conversation://af89ef90-5961-453b-bb05-b447759012c2), 2026-11-29):**
    - *Prompts:*
      - *"/plan alright then considering how barebone oxwm bar is, what are some potential ways that I could do a rofi applet type thing for my system that extends the functionality of my system while adhering to the material you themeing. Use online github repositories like adi1090x/rofi and any other popular noes you find as inspiration. Use `nixos-dotfiles/model_knowledge/model-setup.md` if nessary"*
      - *"yes, options 1 and 2 look good. Make sure that this is all done in the rofi-applets branch and implement everything"*
      - *"can you just make sure all of the options inside the applets only take one click to activate instead of taking two clicks"*
      - *"i noticed that when trying to join a different wifi network, that the applet didnt work well and i cant enter anything, it just cloeses the applet"*
      - *"alright then can you merge and follow the script requirements written at the top of `nixos-dotfiles/model_knowledge` and add to the document, documenting everything according to what it says"*
    - *User decisions:* Hybrid architecture (clickable `oxwm` bar popovers + unified Control Center hub keybind `Super+C`), top-right anchored cards under the bar + centered 4×2 visual wallpaper grid, all 7 applets (Audio/PipeWire, Wi-Fi+Tailscale/RustDesk, Bluetooth+`rfkill`, Power/Services, Wallpaper+Matugen scheme picker, Screenshot tile menu, `greenclip` Clipboard), single-click activation across all applets, narrowly-scoped `NOPASSWD` sudo rules for Bluetooth/RustDesk GUI toggles, and `Super+C` / `Super+V` / `Super+W` / `Super+Shift+P` keybinds.

21. **Material You (M3) Firefox Chrome, Right-Click Menus, New Tab & GTK Popovers ([`988ac8c4`](conversation://988ac8c4-4a7c-4e16-8f02-65a18158e787), 2026-11-30):**
    - *Prompts:*
      - *"is there any way to modify firefox and its right click menu so that it uses material you themeing and uses matguen coloring. use `model_knowledge/model-setup.md` if necessary."*
      - *"go with option 1. Follow material you theming. Ask me if its something that is up to personal preference."* → *(Selected: floating M3 pill tabs, filled primary accent pill hover on right-click menu items, and also style `about:newtab` + round GTK menus/popovers.)*
      - *"go ahead and log it inot model-setup.md"*
    - *User decisions:* Custom declarative `userChrome.css` bound to MatugenFox's live `browser.theme` variables (zero-restart `themeswitch`) with floating M3 pill tabs, pill URL bar, rounded `16px` floating right-click context menus with filled primary accent pill hover states, matching M3 `userContent.css` for `about:newtab`/`about:home`, and rounded `16px` GTK3/GTK4 menus/popovers in `colors-gtk.css`.

22. **Declarative Steam Ricing with Millennium & Matugen (`Material-Theme`) ([`11ecd72d`](conversation://11ecd72d-0ec2-48da-b36d-c3f1cdcbf0ff), 2026-11-30):**
    - *Prompts:*
      - *"/plan is there any consistent or popular way to rice steam? i just want a couple of options"* → *"go ahead with milennium + matugen"* → *"make sure to use `model_knowledge/model-setup.md` while doing this, otherwise continue"* → *"[Approved] implementation_plan.md"* → *"go ahead and document it"*
    - *User decisions:* Use Nixpkgs's built-in `pkgs.steamWithMillennium` (Millennium `v3.6.3`, no extra flake inputs), declaratively package `kuska1/Material-Theme` (`v1.5.22`) via Home Manager with `matugen.css` left writable for Matugen's live 1.5s hot-reload, and leave `~/.config/millennium/config.json` unmanaged so theme toggles (`Dark`/`OLED`, fonts, toolbar, plugins) remain editable directly inside Steam's UI.

23. **Unified 75% Frosted Glass Opacity (`st`, Rofi, Dunst) ([`b2397e91`](conversation://b2397e91-c7b7-4e7e-8cc1-407b48e34525), 2026-11-30):**
    - *Prompts:*
      - *"while `model_knowledge/model-setup.md` does say that both rofi and dunst have the dual_kawase frosted glass look applied to them, i visually cant tell. Can you visually verify if this is the case. If it it is, could you tell me where i could modify the values to make it look more apparent"*
      - *"would it look good for the st terminal background to also be 75% / bf, if so can you change it so it is like that. Would this pair together with rofi and dunst, and can you visually check to see if this combo looks good, and check what dunst looks like on top of a st termianl once the change is applied"*
      - *"can you add all of this to `model_knowledge/model-setup.md` , following its strict rules"*
    - *User decisions:* Lower frosted-glass background opacity uniformly across `st` (`alpha = 0.75`), Rofi (`#RRGGBBbf`), and Dunst (`#RRGGBBbf`) while keeping `picom`'s `dual_kawase` (`blur-strength = 7`) and existing M3 corner radii unchanged.

24. **YouTube Music Desktop Integration (`wnpcli`, `WebNowPlaying`, Rofi Media Applet, Dunst & OXWM Bar) ([`49f66c19`](conversation://49f66c19-ceaf-41bb-9f05-b5a14eb1ff40), 2026-12-01):**
    - *Prompts:*
      - *"looking at `model_knowledge/model-setup.md`, can you suggest which music players would best match how my system functions, the way I design my system and the aesthetics"* → *"/plan for the youtube music option inside firefox, how would I enable playerctl so I could control it via keyboard even if I'm on a different tab, and how would I hook it up to my rofi/oxwm setup so it sends notifications."*
      - *"add the compact block, notify on every track change + play/pause, add a media tile to the control center."*
      - *"have it so that playerctl notifications only pop up when I'm on youtube music and not regular youtube. Also, add controls for loop and shuffle in both the rofi media applet menu and with shortcuts, make all the new media shortcuts similar so they're easy to remember."*
      - *"is that extension available on firefox extensions or is this artisanal?"* → *"do option 1"* *(signed AMO `WebNowPlaying` + `wnpcli` + `Violentmonkey` shim).*
      - *"the shuffle shortcuts work but in the media applet it doesn't properly update to say if it's shuffled or not... the loop shortcut displays the notification but doesn't actually toggle the option in youtube music. Finally, when I have youtube music open and then have a youtube tab open, the new youtube tab takes priority and accepts playerctl shortcuts — I want youtube.com to not access playerctl at all so my media controls only control youtube music."*
      - *"add all the logic behind every action leading to the polished final product to `model_knowledge/model-setup.md`, following every single one of its strict documentation rules."*
    - *User decisions:* Keep YouTube Music inside Firefox (already themed via MatugenFox) with signed AMO extensions only (no unsigned extension hacks), add a compact clickable OXWM bar now-playing block (`interval = 2`), fire Material You Dunst cards on track change and play/pause exclusively for `music.youtube.com`, expose live Loop (`Off`/`All`/`One`) and Shuffle (`On`/`Off`) in both `rofi-music.sh` (plus a Control Center `Media` tile) and cohesive `Super+Alt+*` shortcuts, and isolate `youtube.com` so media controls/bar/applet always target YouTube Music and ignore regular YouTube tabs.

25. **Declarative `Strata` Local LLM Server Sharing Koharu's `Qwen3.6-35B-A3B` GGUF + 200K Context + CPU Vision + Open WebUI ([`c3fc4198`](conversation://c3fc4198-84f6-4142-a663-dcdc937d839c), 2026-12-01):**
    - *Prompts:*
      - *"can you research what would be the best model for writing code and general thinking / doing tasks that require intelligence on my hardware. I want the smartest possible with a context window of around 200k. Im using this reddit post as a reference `https://www.reddit.com/r/LocalLLaMA/s/N9bXtiJ3wP`"*
      - *"step down to qwen3.4-35b a3b, but i have a question before doing this. Can i use this model for koharu, as currently i have qwen 3.6 35b a3b installed to do manga translation, and i dont want to double my storage usage for basically the same model, propose a few solutions to this if there is a way possible to use the strata model for koharu"*
      - *"can you do option 1 and wire it into open webui, make sure to use the reddit posts recommendation if thats the best optimization, or try to find other optimizations that keep my use case in mind."*
      - *"does it have vision capability?"* → *"yes please"* *(enable CPU vision and remove extra dropdown aliases)* → *"can you document the final solution in `model_knowledge/model-setup.md` for the local llm setup that points to koharus ai"*
    - *User decisions:* Reuse Koharu's existing `Qwen3.6-35B-A3B-Uncensored-HauhauCS-Aggressive-Q4_K_P.gguf` (21.8 GiB) and matching `mmproj` in place (**0 GB duplicated**), run `Niko1221/Strata` declaratively as an on-demand systemd service (`strata.service` on `127.0.0.1:8081`) wired into Open WebUI (`http://localhost:8080`) with a single `qwen3.6-35b-a3b` entry, use **200K context (`204800`) + `--kv fp4`** for the 8 GB RTX 5060 / 32 GB RAM envelope, enable elastic **CPU vision** (`strata-vision`, `gpu = false`), and stop `strata.service` automatically in `battery-mode`.

26. **Antigravity CLI (`agy`) & `st` Terminal Desktop Notifications + Audible Chime ([`6d4567bd`](conversation://6d4567bd-9d67-4384-a7df-4d96f314758a), 2026-12-01):**
    - *Prompts:*
      - *"can you make sure that agy cli displays notifications when it is done with its generation or is asking me for permission. use `model_knowledge/model-setup.md` if needed"*
      - *"does it also send a sound notification that its occured."* → *"it should play for all st/AGY notifications with a subtle chime like you described"* → *"can you increase the sound of the notifcation, im not currently able to hear it if something else is playing ni the background"* → *"make it even louder and do a crispier chime like complete.oga"* → *"please go log it into model-setup.md following its strict rules"*
    - *User decisions:* Display Material You Dunst notifications for `agy` CLI turn completion and permission/input prompts via native terminal OSC sequences in `st` (keeping `st-flexipatch` intact), and play a crisp, audible chime (`complete.oga` boosted to 160% over background audio) on every `st`/AGY notification.

27. **Obsidian `1.15.1` Electron 43 Pin (Stuck Indexing & Internal PDF Viewer Fix) ([`36008650`](conversation://36008650-506f-4e24-899c-074bfdbae022), 2026-12-01):**
    - *Prompts:*
      - *"can you figure out why obsidian keeps indexing and wont open my pdfs inside obsidnan. use `model_knowledge/model-setup.md` if needed"*
      - *"is electron 43 the defualt electron version for obsidian, and is electrion 45 i manually overided to do?"* → *"alright go ahead"* → *"add this to `model_knowledge/model-setup.md` following its strict rules"*
    - *User decisions:* Pin Nixpkgs `obsidian` (`1.15.1`) to `pkgs.electron_43` (`43.8.12`) in `home.nix` via `obsidian.override` to match upstream Obsidian's bundled Electron `43.8.9`, instead of running on Nixpkgs's default `electron_45`.

28. **System-Wide `nvim` Default Editor (`EDITOR` & `VISUAL` for `agy` & CLI Tools) ([`e371cc1f`](conversation://e371cc1f-5bba-44a7-a624-23729cdba109), 2026-12-02):**
    - *Prompts:*
      - *"/plan looking at `@[model_knowledge/model-setup.md]`, is my default editor set to nvim, if yes tell me if not tell me because agy opens up files in nano for some reason"*
      - *"add it to systempackges, test to see if default really does become nvim, then document everything in the .md file, making sure to follow its strict documentation rules"*
    - *User decisions:* Disable NixOS's default `nano` claim (`programs.nano.defaultEditor = false;`, keeping `nano` installed as a fallback), export `EDITOR = "nvim"` and `VISUAL = "nvim"` in both `configuration.nix` and `home.nix`, and include `neovim` in `configuration.nix`'s `environment.systemPackages` without enabling NixOS's `programs.neovim` wrapper.

29. **On-Demand `agy acp` WebSocket Bridge for Agmente iOS (`agy-acp.service`) ([`7ebb1b87`](conversation://7ebb1b87-5677-4978-8133-268aea0a02be), 2026-12-02):**
    - *Prompts:*
      - *"/plan looking at `@[model_knowledge/model-setup.md]`, can you see how I would do it so that i can enable acp for agy in a similar format to how it is currently for tailscale or rustdesk. Ask me questions about implementation"*
      - *"im running agmente on ios, can you tell me how I would connect to this laptop, including if its ws or wss, what to put for host and working directory"* → *"go ahead with the switch and do both 1 and 2"*
    - *User decisions:* Run `@rebornix/stdio-to-ws@0.2.0` (`--persist --grace-period 604800 --port 8765`) wrapping `agy acp` as an on-demand `systemd.user` service (`agy-acp.service`) reachable over Tailscale (`ws://<tailscale-ip>:8765`), auto-stopped by `battery-mode` (never auto-started on AC), and toggled without `sudo` via Zsh aliases (`acp-start`/`acp-stop`, included in `remote-start`/`remote-stop`) and both Rofi Power (`rofi-power.sh`) and Network (`rofi-wifi.sh`) applets.

30. **Declarative Neovim Plugins (`pkgs.wrapNeovim`), Non-Overlapping HTML/Web Tooling & Jekyll Live-Reload Commands ([`a0116d40`](conversation://a0116d40-5b11-4151-b481-d339ee9753ba), 2026-12-03):**
    - *Prompts:*
      - *"/plan can you figure out my nvim situation and how I would add plugins to nvim and what my package manger for plugins is. Use `@model_knowledge/model-setup.md` if necessary"* → *"/plan what are the advantages to my setup and the disadvantages, and how do they compare to established package mangers. Waht would be the best solution my system based on my system is configured to be declaritive/reproducible."* → *"for nvim_plugin_manager_comparsion.md, go with option 1 and implement that"*
      - *"/plan can you find the best live-preview plugin that autoreloads when i write a change. I want to use this plugin to update my website which im running in `~/liljacuuzi.github.io/`. Suggest me any other good plugins if i want to be updating html code but dont add any yet"*
      - *"for option 1 i want just neovim commands for jekyll, for option 2 i want all of tier 1 + autopairs + code formatting. Dont do one if they are overlapping in functionality, pick the better option of the two that are almost completely overlapping if there are any. Then tell me how to use the new plugins, update my plugins for nvim and then add it into the `@[model_knowledge/model-setup.md]` file using its strict documentation rules"*
    - *User decisions:* Replace the imperative `config/nvim/lua/manage.lua` Git-cloner (`~/.local/share/nvim/plugins/`) with declarative Nix-managed plugins via `pkgs.wrapNeovim pkgs.neovim-unwrapped` in `modules/neovim.nix` while keeping `config/nvim/` live-editable via `mkOutOfStoreSymlink`; use native Neovim commands (`:JekyllPreview` / `:JekyllStop` / `:JekyllStatus` / `:JekyllLogs`) backed by `bundle exec jekyll serve --livereload` (`pkgs.ruby`) instead of a static-file preview plugin for the Jekyll + Minimal Mistakes site in `~/liljacuuzi.github.io/`; and add non-overlapping HTML/web tooling (`vscode-langservers-extracted`, `emmet-language-server`, `nvim-ts-autotag` + `html`/`css`/`markdown` Tree-sitter parsers, `nvim-autopairs`, and `conform.nvim` + `prettierd`).

31. **Rofi Clipboard Applet History Clear & Post-Clear Copy Capture Fix ([`fd769c95`](conversation://fd769c95-17f9-4a7d-8eab-dc0de94977dc), 2026-12-03):**
    - *Prompts:*
      - *"/plan looking at `@[model_knowledge/model-setup.md]` , can you figure out why clearing clipboard history in the rofi applet menu for clipboard doesnt truly wipe out everything, images included, and why after cleaing that ive copied something to my clipboard and yet it wont show in the clipboard. Implement immediately after plan has been approved"* → *"[Approved] implementation_plan.md"* → *"log this into the .md file following its strict rules"*
    - *User decisions:* Replace bare `greenclip clear` in `scripts/rofi-applets/rofi-clipboard.sh` with a full daemon-aware `clear_history()` sequence (stop `greenclip.service`, wipe history + `/tmp/greenclip/*` images, clear X11 `CLIPBOARD`/`PRIMARY` selections, restart `greenclip.service`), manage `~/.config/greenclip.toml` declaratively with `static_history = []`, and fix `rofi-clipboard.sh` image parsing for non-empty `appName` and JPEG/BMP formats.

32. **Declarative Browserbase `browse` CLI & `chrome-debug` Profile for Antigravity CLI `browse` Plugin (`--local` / `--auto-connect`) ([`1ad6938a`](conversation://1ad6938a-059b-45d8-80ea-0182e47f52fe), 2026-12-03):**
    - *Prompts:*
      - *"can you plan before implementing. does my system currently fully support the browse plugin i installed for agy cli in its built in plugin manager. If not, can you add it"* → *"make sure to follow `@[model_knowledge/model-setup.md]` if you need info"*
      - *"i plan to use browse strictly in --local mode with my installed chrome."* → *"go with option 1"* → *"yup, looks good, go ahead and write the implementation plan and built it."* → *"add it to .gitignore and document everything following its strict documentation rules in the model-setup.md file."*
      - *"is my current chrome profile set up correctly so that i could have browse agy attach to it? if not write up an implementation plan addressing this issue"* → *"do option 1 then"* → *"alright, add it to model-setup.md following its strict documentation rules."* → *"what if i want to customize my main google chrome profile using agy, wouldnt this temporary profile stop me from doing that?"* → *"alright, add it do option 2"*
    - *User decisions:* Scope strictly to `--local` / `--auto-connect` mode using `pkgs.google-chrome` (no `BROWSERBASE_API_KEY` or `--remote` wiring), package `browse@0.12.0` declaratively in a self-contained Home Manager module (`modules/browse.nix` via `pkgs.buildNpmPackage`, matching `modules/koharu.nix`), patch `local-cdp-discovery.js` in `modules/browse.nix` with a TCP liveness fallback so `browse --auto-connect` also discovers Chrome's main profile when `chrome://inspect/#remote-debugging` is toggled on, add an on-demand `chrome-debug` Zsh alias in `home.nix` (`--remote-debugging-port=9222`, `--remote-allow-origins=chrome-extension://eehocofokmabjeilfekfljabopnoakch`, dedicated `--user-data-dir="$HOME/.config/google-chrome-debug"`) for isolated persistent agent sessions, and ignore `docs/superpowers/` in `.gitignore`.

33. **Google Chrome Matugen Theming, Right-Click Menu Blur Fix & Headed Desktop/Browser Automation Workflow ([`7efee0de`](conversation://7efee0de-8d5b-4465-9a22-c9ed9048444f), 2026-12-03):**
    - *Prompts:*
      - *"can you add matugen theming to google chrome like I currently have in firefox. I want the websites that are mtugen themed in firefox to also be matugen themed in google chrome. Verify with screenshots. Ask me about any option where its up to user preference. Additionally, i noticed that theres a weird blur around right click menus in google chrome. Run this in my current browser session in headed mode."*
      - *"go with the native chrome maerial you option."* → *"go with option 1"* → *"lgtm"* → *"use native model and execute the plan"*
      - *"alright go ahead, but one complaint i have is that the matugen theme in chrome is really ugly compared to firefox, is there a theme or browser theming that could fix how ugly it looks (still kept it material you) and still have it be dynamically loaded. Also dynamic loading in chrome seems to be very slow compared to firefox, is that an issue that can be easily resolved. If it requires a hacky solution, ignore the problem"*
      - *"can you put in `@[nixos-dotfiles/model_knowledge/model-setup.md]` how you manipulated my desktop to do what you wanted to do as it seemed to enhance the capability of browse and what you were able to do with the browser. Put in your workflow for browse and manipulating the desktop to get to where you want to go"*
    - *User decisions:* Use Chrome's native Material You (`BrowserThemeColor` policy, tuned to `surface_container_high` so the toolbar stays a sleek dark Material You surface instead of loud saturated `source_color`), build a declarative MV3 Chrome extension + Python native messaging host (`matugen-chrome`) sharing `config/dusky_sites/` and `firefox_websites.css` as the single source of truth with a 1s poll + 20s keepalive heartbeat (leaving Chromium's hardcoded policy-loader debounce un-hacked), fix the Chrome right-click menu blur halo in `picom`, and document the combined `browse` + X11/`oxwm` headed desktop manipulation workflow in `model-setup.md`.

34. **`Qwen3.6-35B-A3B` → `Qwen4-35B-A3B` Heretic v2 (`UD-IQ4_XS`) Migration on `Strata v0.2.28` ([`e67e8323`](conversation://e67e8323-1ca1-49dd-ae70-1e783bc4b4cb), 2026-12-06):**
    - *Prompts:*
      - *"can you plan, then wrtie implementation plan and then execute implementation plan regarding the local ai on my system. Looking at `nixos-dotfiles/model_knowledge/model-setup.md`, can you find which version of qwen 4 35b a3b is best suited for my pruposes. Ask me questions on what I need in the model, if possilbe id like it to be uncensored so i can do manga translation using koharu, but if the base qwen 4 works fine for that, please tell me. Currently i have an abliterated version of qwen 3.6 a3b installed on my system. Use strata to install qwen4. I want to do a migration from qwen 3.6 35b a3b to qwen 4 35b a3b."*
      - *"i would mainly be using qwen 4 as an execution agent that neon high as a planner would assign tasks to and check up on if it consistently failed. I would also use it to do browser tasks (doing tasks thorugh browser neon wants to do)... I would like to have vision input in koharu when doing manga translation, and image input wouldnt hurt. On the basis of ram, i have 30.8 gb of ram, so Id like to use max 26 gb of it"*
      - *"go with iq4_xs... The post-verification for qwen 3.6 sounds good"* → *"yes, approved the plan, execute it. Dont implement the on demand 1m context window helper."*
    - *User decisions:* Migrate from Qwen 3.6 to **`OS-Software/Qwen4-35B-A3B-Uncensored-Heretic-v2-GGUF` (`UD-IQ4_XS` + `mmproj-BF16`)** (specifically abliterated on Japanese + English prompts with low KL `0.0565`/`0.0704` and strong coding retention), serve it via prebuilt **`Strata v0.2.28`** (`strata-q4-lite` `0.1.75.1` + `strata-control` `0.1.75.2`) at **200K context** (`--kv q4_0 --kv-grow`) with `--ram-keep-gib 5` (enforcing ≤26 GB total RAM) and elastic CPU vision (`strata-vision`), skip any 1M on-demand helper, share `http://127.0.0.1:8081/v1` with both Open WebUI (`:8080`) and Koharu's OpenAI-compatible custom endpoint, and delete the old 23 GB Qwen 3.6 cache post-verification while keeping Koharu's 5.8 GB `Qwen3-VL-8B-Instruct-GGUF` fallback.

35. **Dendritic `flake-parts` Migration: `configuration.nix`/`home.nix`/`units-nix/` → Auto-Importing `modules/` Tree ([`8c19a445`](conversation://8c19a445), 2026-12-07):**
    - *Prompts:*
      - Migrate the NixOS configuration to a **dendritic structure** → chose **Approach A (full feature-unified dendritic)**: every domain becomes one `modules/features/<feature>.nix` flake-parts module exporting both its `flake.modules.nixos.<feature>` and `flake.modules.homeManager.<feature>` sides where relevant.
      - Verify equivalence before review/merge → chose **Option 1**: a `nix eval --json` semantic manifest diff (`/tmp/dendritic-verify.sh diff`) against a pre-migration baseline plus purity checks, with `nixos-rebuild test`-grade verification performed incrementally per extraction task.
      - Execution style: sequential Qwen4 runs via `qwen-executor` on branch `refactor/dendritic` (10 tasks: scaffold → feature extractions → legacy cleanup).
    - *User decisions:* `flake.nix` becomes the thin sole root entry point (`flake-parts` + `vic/import-tree` auto-importing `./modules/`, ignoring `_`-prefixed files); legacy `configuration.nix`, `home.nix`, and `units-nix/` are deleted after their contents are absorbed into `modules/features/*.nix`; `specialArgs`/`extraSpecialArgs` are removed (inputs captured lexically); host wiring lives in `modules/hosts/nixos-laptop.nix` (`config.flake.modules.nixos.*` + `home-manager.users.smalldog.imports`); repo paths use Nix path literals (`../../config/...`), never `self + "/..."`.

---

## Part 0: Core System Foundation, Power Management, `st-flexipatch` & OXWM Constraints (`67031b1`–`e1923b0`)

### Design Philosophy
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

### Files Changed (Still Active)
- **`configuration.nix`:** `battery-mode` / `ac-mode` Bluetooth `rfkill` + `bluetooth.service` control, `oxwm-lock-warn`, `oxwm-wait-input`, `SilentSDDM` `GreeterEnvironment`.
- **`config/st/patches.h`, `config/st/config.mk`, `modules/suckless.nix`, `flake.nix`:** `SIXEL_PATCH 1` + `imlib2` / `libXrender` wired into both `modules/suckless.nix` and `devShells.x86_64-linux.suckless`.
- **`config/oxwm/modules/screen-lock.lua`:** Direct `xidlehook` invocation (4m30s warning → 5m lock).
- **`config/yazi/keymap.toml`:** `g u` → `cd /run/media/smalldog` (USB drive mount point).
- **`home.nix`:** `themeswitch` shell alias (supports args + stdin piping) and `Papirus-Dark` symlinks.

---

## Part 1: Pywal16 → Matugen v4.2.0 Migration, Desktop/App Material You Theming & Runtime Fixes (`dad00d6`)

*(Documents only the components from `dad00d6` that remain active in the current working config; the shell/terminal Base16 templates and `xsecurelock` lockscreen were replaced in Parts 2 & 3.)*

### Design Philosophy
- **Single-Variable Scheme Control (`theme-switch.sh`):** `matugen 4.2.0` has no global `scheme` key in `config.toml`, so `MATUGEN_SCHEME="scheme-fidelity"` is centralized at the top of `scripts/theme-switch.sh` (`-t`/`--type` overrides it ad hoc, `--color` generates from a hex color, `--restore` reapplies the cached wallpaper, and stdin piping is supported). All generated cache files live in `~/.cache/matugen/`.
- **Passwordless Dynamic `SilentSDDM`:** Because `/nix/store` is immutable and SDDM runs as `sddm`, `silentSDDMTheme` symlinks `configs/matugen.conf` → `/var/cache/matugen-sddm/silent.conf` and `backgrounds/matugen.png` → `/var/cache/matugen-sddm/wallpaper.png`. `systemd.tmpfiles.rules` creates `/var/cache/matugen-sddm` owned by `smalldog:users` (`0755`, files `644`) and `system.activationScripts` seeds fallbacks, allowing `themeswitch` to update SDDM without `sudo`.
- **NixOS Wrapper Process Detection (`pgrep`/`pkill`):** NixOS wraps several binaries (`dunst` → `.dunst-wrapped`, `pcmanfm-qt` → `.pcmanfm-qt-wra` truncated at Linux's 15-char `comm` limit, plus `.btop-wrapped`/`.nvim-wrapped`). Checking only the unwrapped name caused `dunst` to never reload (spawning a duplicate daemon that exited immediately) and `pcmanfm-qt` to never restart; `scripts/theme-switch.sh` explicitly checks both unwrapped and wrapped `comm` names.
- **Declarative `MatugenFox` + Custom Material You Site CSS:** Rather than manual imperative installation, `home.nix` builds `matugenfox-native` from `Ubaidullah-Web-Dev/MatugenFox` (`rev = "1eb7365ff03c859a5be18f422e2b630e4a248ab9"`), patches `matugenfox_host.py` to also discover XDG Firefox profiles (`~/.config/mozilla/firefox`) alongside `~/.mozilla/firefox`, exposes the native messaging manifest (`matugenfox.json`), force-installs `matugenfox@ubaid.com`, and blocks `pywalfox@frewacom.org`. Custom site CSS overrides (`youtube.css`, `music.youtube.com.css`, `github.css`) live in `config/dusky_sites/` (symlinked to `~/.config/dusky_sites`) and consume the CSS variables generated into `~/.config/matugen/generated/firefox_websites.css` (polled every 2s by `matugenfox_host.py`).
- **Obsidian Snippet Isolation & Matugen v4.2.0 HSL Scale:** `config/matugen/templates/obsidian-minimal-matugen-colors.css` (adapted from `Simorg2002/obsidian-matugen-template`) outputs directly to the vault's `.obsidian/snippets/matugen-colors.css` without modifying other vault files, using Matugen v4.2.0's `0..360` hue and `0..100` saturation/lightness values (`--accent-h/s/l`).
- **Qt5 / Qt6 + `PCManFM-Qt` Dynamic Theming:** `qt5ct` (`21` palette roles/group) and `qt6ct` (`22` roles/group) use `Fusion` with `custom_palette = true` reading `~/.config/qt{5,6}ct/colors/matugen.conf` (`QT_QPA_PLATFORMTHEME="qt5ct"`). Because `pcmanfm-qt` ignores live `qt5ct` palette changes until restarted and requires explicit QSS styling for complete Material You coverage, `home.nix` wraps `pcmanfm-qt` via `symlinkJoin` to export `QT_QPA_PLATFORMTHEME="qt5ct"` and pass `-stylesheet ~/.cache/matugen/pcmanfm-qt.qss`, while `theme-switch.sh` cleanly quits and restarts running instances (preserving `--desktop` / `-d` flags).
- **Live GTK 3/4 Reload via Alternating Themes:** GTK only reloads CSS when the theme name actually changes. `home.nix` defines identical `matugen-a` and `matugen-b` themes (importing `~/.cache/matugen/colors-gtk.css`, plus `Adwaita/gtk-contained-dark.css` for GTK3) in both `~/.local/share/themes` and `~/.themes`. `theme-switch.sh` alternates `Net/ThemeName` between `matugen-a` and `matugen-b` in `~/.config/xsettingsd/xsettingsd.conf`, sends `SIGHUP` to `xsettingsd`, and syncs `gsettings` + `gtk-{3.0,4.0}/settings.ini`.
- **Anki Live Hot-Reload:** The custom `matugen` add-on (`config/anki/addons21/matugen/`) hooks Anki's Qt style init and webview content injection, and uses `QFileSystemWatcher` on `~/.cache/matugen/anki-reload` (touched by `theme-switch.sh`) to repaint open Anki windows live.
- **Yazi Default Editor & Individual-File Symlinks:** `config/yazi/yazi.toml` keeps `[opener].edit` set to `nvim %s` (`block = true`, `for = "unix"`) alongside system-wide `EDITOR="nvim"` / `VISUAL="nvim"` (Part 28). `~/.config/yazi/` **must remain a real directory** with individual file symlinks (`keymap.toml`, `yazi.toml`, `theme.toml`) — never a directory symlink to `config/yazi/`, which causes Home Manager to write symlinks into the repo and trigger `os error 40` circular symlink loops.

### Files Changed (Still Active)
- **`config/matugen/config.toml`:** Core `[config]` block (`version_check = false`, `fallback_color = "#7aa2f7"`, `source_color_index = 0`, `caching = false`) and Material You desktop/app templates (`sddm`, `dunst`, `rofi`, `oxwm`, `firefox`, `Obsidian`, `anki_qt`, `anki_webview`, `qt5ct`, `qt6ct`, `pcmanfm_qt`, `gtk`).
- **Desktop & App Templates (`config/matugen/templates/`):** `silent.conf`, `dunstrc`, `rofi-colors.rasi`, `colors.lua`, `firefox_websites.css`, `obsidian-minimal-matugen-colors.css`, `anki-qt.qss`, `anki-webview.css`, `qt5ct-colors.conf`, `qt6ct-colors.conf`, `pcmanfm-qt.qss`, `colors-gtk.css`.
- **App Configs & Add-ons:**
  - `config/dunst/dunstrc.d/10-matugen.conf` → `~/.cache/matugen/dunstrc` (replaced `10-pywal.conf`).
  - `config/rofi/matugen.rasi` & `config/rofi/config.rasi` (`@theme "matugen.rasi"`, replaced `pywal.rasi`).
  - `config/oxwm/config.lua` (prepends `~/.cache/matugen/?.lua` to `package.path` with `tokyonight` fallback).
  - `config/dusky_sites/{youtube.css,music.youtube.com.css,github.css}` (custom MatugenFox site stylesheets).
  - `config/anki/addons21/matugen/{__init__.py,manifest.json}` (replaced `addons21/pywal/`).
  - `config/pcmanfm-qt/default/settings.conf` & `config/gtk-{3.0,4.0}/settings.ini`.
  - `config/yazi/yazi.toml` (`[opener].edit` → `nvim %s`) & `config/yazi/keymap.toml` (`g w` → `~/nixos-dotfiles/walls`, `g m` → `theme-switch.sh %s --orphan`).
  - Deleted legacy `pywal` files (`config/wal/`, `config/anki/addons21/pywal/`, `config/dunst/dunstrc.d/10-pywal.conf`, `config/rofi/pywal.rasi`).
- **`configuration.nix`:** `silentSDDMTheme` symlinks to `/var/cache/matugen-sddm/`, `systemd.tmpfiles.rules` + activation seeding for `/var/cache/matugen-sddm`, and `QT_QPA_PLATFORMTHEME="qt5ct"`.
- **`home.nix`:** `pkgs.matugen`, `matugenfox-src`/`matugenfox-native` + Firefox `policies.json` (`matugenfox@ubaid.com` force-installed, `pywalfox@frewacom.org` blocked), `qt` (`qtct` + Fusion + `matugen.conf`), `pcmanfm-qt` `symlinkJoin` wrapper, `services.xsettingsd` + `matugen-a`/`matugen-b` GTK themes, Anki add-on symlink, `dusky_sites` + `matugen` + individual `yazi/{keymap,yazi,theme}.toml` symlinks.
- **`scripts/theme-switch.sh`:** Core Matugen v4.2.0 CLI orchestration (`MATUGEN_SCHEME="scheme-fidelity"`), SilentSDDM cache copy, Xresources/st reload, `.dunst-wrapped`-aware `dunstctl reload`, `oxwm` `super+shift+r` hot-reload, Anki reload touch, `.pcmanfm-qt-wra`-aware PCManFM-Qt restart, and `matugen-a`/`matugen-b` `xsettingsd`/`gsettings` GTK toggle.

---

## Part 2: Shell & Terminal Programs — Regular Material You Matugen (`1f5fce4`)

### Design Philosophy
- **True Material You Surfaces + Semantically Accurate ANSI Hues:** Pure `base16` palettes often produce muddy or unreadable terminal colors (e.g., green diffs looking beige). Mapping `surface`/`on_surface`/`on_surface_variant`/`outline` to background, foreground, and grayscale slots makes `st` blend seamlessly with the desktop, while `[config.custom_colors]` with `blend = true` harmonizes OneDark-inspired chromatic hues (`#e06c75`, `#98c379`, `#e5c07b`, `#61afef`, `#c678dd`, `#56b6c2`) with the active wallpaper without sacrificing semantic legibility.
- **`matugen 4.2.0` `auto_lightness` Convention:** In dark mode, positive `auto_lightness` deepens/darkens colors (`auto_lightness: 15` for normal ANSI `1–6`, `auto_lightness: 5` for bright ANSI `9–14`).
- **Terminal Transparency & `st` OSC Compatibility:** `st` has `ALPHA_PATCH=1` (`alpha=0.90`) and `XRESOURCES_RELOAD_PATCH=1` (`SIGUSR1`), and its OSC handler only accepts codes `0, 1, 2, 4, 8, 10, 11, 12, 52, 104, 110, 111, 112`. Keeping `sequences` single-line and omitting unsupported OSC codes (`13, 17, 19, 708`) eliminates `erresc` stderr noise. `btop` keeps `theme[main_bg]=""` and Neovim keeps `make_transparent()` so `st` transparency shines through.
- **Neovim `lualine` Load Order:** `after/plugin/colors.lua` runs before `after/plugin/one-liners.lua`. Calling `lualine.setup({ options = { theme = "auto" } })` overwrote `matugen.nvim`'s `lualine_*` highlights; re-applying `vim.cmd.colorscheme("matugen")` silently after `lualine.setup(...)` restores `matugen.nvim` highlights without triggering a startup reload notification.

### Files Changed
- **`config/matugen/config.toml`:** Removed the `base16` section; added `[config.custom_colors]` (`red`, `green`, `yellow`, `blue`, `magenta`, `cyan`, all `blend = true`); registered regular Material You templates for `xresources`, `sequences`, `neovim`, `neovim_term`, `btop`, `yazi`, `fzf`, `bat`, `alacritty`, and `qylock` (replacing `lock`).
- **`config/matugen/templates/sequences` & `config/matugen/templates/colors.Xresources`:** Adapted from `InioX/matugen-themes` `terminal-sequences` using Material You grayscale tokens + blended `custom_colors` (`auto_lightness: 15` / `5`), single-line ESC sequences compatible with `st`.
- **`config/matugen/templates/btop.theme`:** Adapted from `InioX/matugen-themes` using regular Material You tokens with `theme[main_bg]=""`.
- **`config/matugen/templates/yazi-theme.toml`:** Adapted from `InioX/matugen-themes` to Yazi `26.8.15` schema (`**/` MIME globs, `[app]`, `[indicator]`, `[confirm]`, `[spot]`, `[icon]`) with all hardcoded Catppuccin hexes replaced by Matugen tokens.
- **`config/matugen/templates/fzf-colors.sh`:** Exports `FZF_DEFAULT_OPTS` using Material You tokens.
- **`config/matugen/templates/matugen-bat.tmTheme` & `config/bat/config`:** Material You + blended `custom_colors` TextMate theme for `bat` (`--theme="Matugen"`).
- **`config/matugen/templates/alacritty-colors.toml` & `config/alacritty/alacritty.toml`:** Imports `~/.cache/matugen/alacritty-colors.toml` instead of static TokyoNight colors.
- **Neovim (`config/nvim/lua/plugin-list.lua`, `config/nvim/after/plugin/colors.lua`, `config/nvim/after/plugin/one-liners.lua`, `config/matugen/templates/nvim-colors.json`, `config/matugen/templates/colors-nvim-term.lua`):** Replaced custom Base16 colorscheme (deleted `config/nvim/colors/matugen.lua` and `config/matugen/templates/colors-nvim.lua`) with `Senal-D-A-Gunaratna/matugen.nvim`, preserving `make_transparent()`, adding `apply_terminal_colors()` for `:Flterm`, and keeping `lualine` highlights intact.
- **`home.nix`:** Updated shell init (`programs.zsh.initContent` in Part 10: dynamic ANSI prompt colors, sources `~/.cache/matugen/sequences` + `fzf-colors.sh`, exports `BAT_THEME="Matugen"`), and symlinked `bat/config` and `bat/themes/Matugen.tmTheme` → `~/.cache/matugen/bat.tmTheme`.
- **`scripts/theme-switch.sh`:** Added live `SIGUSR2` reload for `btop`/`.btop-wrapped`, `bat cache --build`, and `SIGUSR1` reload for `nvim`/`.nvim-wrapped`.

---

## Part 3: Matugen-Themed `qylock` Screenlock + OLED `xscreensaver` (`c945fe9`)

### Design Philosophy
- **Lean Nix Derivation Over Full Upstream Module:** Upstream `Darkkal44/qylock`'s NixOS module copies 40+ themes (including large video assets) into `/nix/store` and hardcodes colors + `bg.png` in `themes/material-you-dark/Main.qml`. Building a custom `qylockMatugen` derivation from `inputs.qylock` copies only `quickshell-lockscreen/` and `themes/material-you-dark/` (preserving the upstream Google Sans variable font, layout, SVGs, and animations) while cleanly patching `SddmShim.qml` and `lock_shell.qml` for NixOS + X11.
- **Zero-Rebuild Dynamic Wallpaper & Colors:** `config/qylock/Main.qml` synchronously reads `file://$HOME/.cache/matugen/qylock-colors.json` via `XMLHttpRequest` (`QML_XHR_ALLOW_FILE_READ=1`) before the first frame renders (avoiding any default-color flash), renders the raw active wallpaper (`PreserveAspectCrop`) behind a `0.28` opacity `scrim` for legibility on bright wallpapers, and maps all 14 Material You Dark tokens with upstream dark hexes as fallbacks.
- **Preserved Entrypoints & `SilentSDDM`:** Keeping `/run/current-system/sw/bin/oxwm-lock` as the single entrypoint preserves `Super+Shift+L` (`config/oxwm/keybinds/keys.lua`), `xidlehook` + `oxwm-lock-warn` (`config/oxwm/modules/screen-lock.lua`), and `programs.xss-lock` (`configuration.nix`) with zero changes. `SilentSDDM` remains untouched for SDDM.
- **OLED Burn-In Protection with Instant Teardown:** While `qylock-lock` runs, `oxwm-lock` spawns a background watcher using two tiny C X11 helpers (`oxwm-wait-input` and `oxwm-oled-saver-win`). After 60s of continuous inactivity, `oxwm-oled-saver-win` opens a fullscreen black override-redirect X11 window over `qylock` and runs `${pkgs.xsecurelock}/libexec/xsecurelock/saver_xscreensaver` (honoring `~/.xscreensaver`, e.g. `mode: one`, `selected: 245`). Any mouse move or keypress immediately kills the saver process group to reveal `qylock`. Both `qylock-lock` and `oxwm-wait-input` are run with `& wait` so `SIGTERM` / unlock teardown completes in ~14 ms with zero lingering processes.
- **X11 Hardening & Tradeoff:** `lock_shell.qml`'s `x11Loader` is patched with `Qt.X11BypassWindowManagerHint` (override-redirect so `oxwm` cannot tile, cover with its bar, or close it with `Super+Q`), explicit per-monitor geometry, and `requestActivate()`. Because Quickshell does not hold an active X11 `XGrabKeyboard` grab, root-window WM keybinds remain an inherent X11 Quickshell limitation.
- **Faster `themeswitch`:** Because `qylock` uses the raw active wallpaper directly, the old ImageMagick dual-Kawase `generate_frosted_lock_wallpaper` pass was removed from `scripts/theme-switch.sh`.

### Files Changed
- **`flake.nix` & `flake.lock`:** Added `qylock` (`github:Darkkal44/qylock`, `inputs.nixpkgs.follows = "nixpkgs"`).
- **`config/matugen/templates/qylock-colors.json`:** Generates `~/.cache/matugen/qylock-colors.json` with `wallpaper` (`{{ image }}`) and 14 Material You Dark tokens (`surface`, `surface_container_*`, `primary`, `primary_container`, `secondary_container`, `on_surface`, `on_surface_variant`, `outline`, `error`, `scrim`). Deleted legacy `config/matugen/templates/colors-lock.sh`.
- **`config/qylock/Main.qml`:** Matugen-enabled adaptation of upstream `themes/material-you-dark/Main.qml`.
- **`configuration.nix`:**
  - Added `qylockMatugen` derivation (patching `SddmShim.qml` for `suspend()`, NixOS `/run/current-system/sw/share/xsessions` so Session displays `OXWM`, and `config: "qylock"` on `PamContext`; patching `lock_shell.qml` for X11 override-redirect + per-monitor geometry + focus; wrapping `qylock-lock` with Qt6 QML paths, `QT_QPA_PLATFORM=xcb`, and `QML_XHR_ALLOW_FILE_READ=1`).
  - Added `oxwm-lock-helpers` (`oxwm-oled-saver-win` + `oxwm-wait-input`) and replaced `oxwm-lock` with the `qylock-lock` + 60s OLED `xscreensaver` watcher (plus single-instance guard).
  - Removed obsolete `xsecurelock` locker definitions (`lockImage`, `xsecurelockSettings`, `exportXsecurelockEnv`, `oxwm-set-win-bg`, `oxwm-saver-hybrid`), replaced `security.pam.services.xsecurelock` with `security.pam.services.qylock = {};`, and updated `picom` `fade-exclude` to `quickshell` / `Quickshell`.
- **`scripts/theme-switch.sh`:** Removed `FROST_*`, `generate_frosted_lock_wallpaper()`, `--frost-only`, and `FROST_PID`.

---

## Part 4: PAM Password-Gated `POWER` & `REBOOT` Protection (`a117aeb`)

### Design Philosophy
- **Keep Tiles Useful Without Allowing Drive-By Reboots:** Rather than removing the `POWER` and `REBOOT` tiles, clicking either sets a `pendingAction` state (`"powerOff"` or `"reboot"`), visually highlights the tile (`primary` border, `primary_container` icon circle, `CONFIRM PWD` subtitle), updates the password placeholder (`PASSWORD TO SHUT DOWN` / `PASSWORD TO REBOOT`) and action button (`SHUT DOWN →` / `REBOOT →`), and focuses the password input. Pressing `Escape` (or clicking the tile again) cancels back to normal `UNLOCK` mode.
- **No Desktop Exposure During Shutdown/Reboot:** `SddmShim.qml` executes `powerOff()` / `reboot()` inside `PamContext.onCompleted` only on `PamResult.Success` and intentionally does **not** emit `loginSucceeded()`, keeping the lockscreen covering the desktop while the machine shuts down or reboots. Failed PAM attempts shake the card with `ACCESS DENIED` and refuse the action.
- **Sleep Remains Fast:** `SLEEP (SUSPEND)` stays immediate without a password because waking from suspend returns directly to the lockscreen.
- **Hardware Reality:** On the Lenovo Legion 15IAX11, holding the physical power button for ~10 seconds triggers a motherboard Embedded Controller (EC) hard power-off regardless of OS configuration.

### Files Changed
- **`config/qylock/Main.qml`:** Added `pendingAction`, visual tile selection states, dynamic prompt/button labels, `Escape` cancellation, and `sddm.loginWithAction(...)` submission.
- **`configuration.nix`:** Extended the `SddmShim.qml` patch inside `qylockMatugen` with `loginWithAction(user, password, sessionIndex, action)` and `pam.pendingAction` handling in `PamContext.onCompleted`.

---

## Part 5: Firefox Tab Notifications — Click-to-Focus & Markdown Formatting

### Design Philosophy
- **Two-Part Focus Chain (`oxwm` + Firefox):** Previously, Dunst mapped `mouse_left_click = close_current`, so clicking a notification dismissed it without invoking Firefox's `"default"` D-Bus action. Furthermore, `oxwm` hides windows on inactive tags off-screen (`X < 0`) and ignores cross-tag `_NET_ACTIVE_WINDOW` client messages. Switching `mouse_left_click` to `do_action, close_current` emits `ActionInvoked(id, "default")` (so Firefox switches to the exact originating tab), while a small C hook in `dunstPatched` spawns `oxwm-focus-firefox` asynchronously to switch `oxwm` to tag 1 (`Super+1`) whenever Firefox is off-screen (`X < 0`) and ensure Firefox receives focus.
- **Native Markdown-to-Pango in Dunst (No D-Bus Proxy):** Rather than running a fragile D-Bus proxy or replacing notifications via `dunstify -r` (which would destroy Firefox's `default` action), `dunstPatched` converts Markdown (`**bold**`, `*italic*`, `***bold italic***`, word-boundary `__bold__`/`_italic_`, `` `code` ``, fenced code blocks, `~~strike~~`, `# Headings`, `* `/` - ` bullets → `• `, `[label](url)` → `<u>label</u>`, backslash escapes) directly in `src/markup.c` while preserving existing Pango/XML tags, snake_case identifiers, and math expressions (`2 * 3 * 4`). Every converted string is validated with `pango_parse_markup()`, falling back to the original text if Pango ever rejects it.
- **Consistent Matugen Dunst Startup:** Updated `oxwm.autostart` to launch `dunst -config ~/.cache/matugen/dunstrc` when available (instead of starting with the static fallback until `themeswitch` runs), and synced both `config/matugen/templates/dunstrc` and `config/dunst/dunstrc`.

### Files Changed
- **`config/dunst/dunst-firefox-markdown.patch`:** Unified diff against Dunst `1.13.2` adding `markup_markdown_to_pango()` in `src/markup.c`/`src/markup.h`, applying it to `MARKUP_FULL` bodies and summaries, and invoking `oxwm-focus-firefox` from `notification_do_action()` in `src/notification.c` for Firefox notifications.
- **`configuration.nix`:** Added `oxwm-focus-firefox` (`writeShellApplication`) and `dunstPatched` (`pkgs.dunst.overrideAttrs`), replacing `pkgs.dunst` in `environment.systemPackages`.
- **`config/matugen/templates/dunstrc` & `config/dunst/dunstrc`:** Set `mouse_left_click = do_action, close_current`, `mouse_middle_click = close_current`, fixed `/usr/bin/` paths in the fallback `dunstrc`, and added a `[firefox]` rule (`appname = Firefox`, `timeout = 6`).
- **`config/oxwm/config.lua`:** Updated `oxwm.autostart` to launch `dunst` with `~/.cache/matugen/dunstrc` if present.

---

## Part 6: Lenovo Legion 15IAX11 Native OpenRGB, Matugen Sync & Screen-Brightness Tracking

### Design Philosophy
- **Native Lenovo Spectrum (`0xFF89` / Report ID `0x07`) Over HID LampArray (`0x59`):** The Legion 15IAX11's `048d:c615` (`ITE Device(8258)`) exposes both USB HID LampArray (`Usage Page 0x59`, `LampCount=1`, 24-bit RGB) and Lenovo Spectrum (`Usage Page 0xFF89`, `Usage 0x07`, 960-byte Feature Report, Gen 10+ payload length format, 1 LED at ID `0x0001`). Using Lenovo Spectrum via OpenRGB's `LenovoUSBController_Gen7_8` writes directly into the keyboard's onboard hardware profiles (`Profile 1–6`), so **`Fn + Space`** profile cycling and **`Fn + Up/Down`** brightness keys continue to work natively (whereas HID LampArray overrides firmware control while active).
- **Minimal OpenRGB Patch (`openrgbPatched`):** Rather than replacing OpenRGB with a separate daemon, patching `pkgs.openrgb` (`1.0rc3.1`) via `overrideAttrs` registers `LEGION_5GEN11_1ZONE` (`0xC615`) in `LenovoUSBController_Gen7_8` with a clean `Keyboard (1-zone)` zone (`ZONE_TYPE_SINGLE`, LED `0x0001`) and excludes per-key-only effects (`Rain`, `Type Lighting`).
- **Vivid LED Color Transform (Fixing Washed-Out White Pastels):** Material You dark-mode `primary` tokens are Tone 80 pastels (high lightness, low saturation — e.g. `#ccc6b7`), which wash out to white on linear physical RGB LEDs. `oxwm-rgb-sync` converts `primary` from RGB → HSV in `gawk`, preserves the exact wallpaper hue, boosts saturation (`max(S * 1.8, 0.80)`, keeping pure monochrome `S <= 0.02` as `#FFFFFF`) at `V = 1.0`, and applies LED gamma (`1.8`) so keyboard colors match the wallpaper hue vividly.
- **Screen-Brightness Tracking & Battery Power Conservation:** The controller supports 10 hardware brightness levels (`0–9`). `oxwm-rgb-sync` reads the active `eDP*` `xrandr --verbose --current` brightness (`0–100%`, clamping non-zero values `< 12%` to `12%` so level `1` stays visible while the screen is on) and applies it via `openrgb -d 0 -b <pct>` (preserving the active mode). `brightness-notify` invokes `oxwm-rgb-sync brightness "$bright"` asynchronously so brightness keys stay instantaneous. On battery, `battery-mode` runs `oxwm-rgb-sync off` (`-b 0`) before stopping `openrgb.service`, and `oxwm-rgb-sync` no-ops on battery so `themeswitch` and brightness keys never waste power; `ac-mode` restarts `openrgb.service` and runs `oxwm-rgb-sync sync --restore`.

### Files Changed
- **`config/openrgb/legion-15iax11-c615.patch`:** Clean `diff -ruN` patch against OpenRGB `1.0rc3.1` adding `LEGION_5GEN11_1ZONE` (`0xC615`) to `LenovoDevices.h`, `LenovoUSBControllerDetect.cpp`, `LenovoUSBController_Gen7_8.cpp`, and `RGBController_Lenovo_Gen7_8.cpp`.
- **`configuration.nix`:**
  - Added `openrgbPatched` (`pkgs.openrgb.overrideAttrs`) and wired it into `services.hardware.openrgb.package` and `environment.systemPackages`.
  - Added `oxwm-rgb-sync` (`writeShellApplication`) supporting `sync`, `off`, and `brightness [0-100]`.
  - Updated `systemd.services.battery-mode` to turn RGB off before stopping `openrgb.service`, and `systemd.services.ac-mode` to restart `openrgb.service` and restore Matugen color + screen brightness.
- **`scripts/theme-switch.sh`:** Invokes `oxwm-rgb-sync sync` to sync the keyboard backlight on theme switches (no-ops on battery).
- **`scripts/notify.nix`:** Updated `brightness-notify` to call `/run/current-system/sw/bin/oxwm-rgb-sync brightness "$bright" &` whenever screen brightness changes.

---

## Part 7: OXWM Volume Block, Muted Notification & Live Yazi Theme Reload

### Design Philosophy
- **Minimal-Overhead Volume Polling (`volume-status.sh`):** `scripts/volume-status.sh` makes a single `wpctl get-volume @DEFAULT_AUDIO_SINK@` call and outputs ` <vol>` (`U+EFCF`) when unmuted or ` <vol>` (`U+EEE8`) when `[MUTED]`. It runs at `interval = 1` in `config/oxwm/config.lua` because OXWM's bar scheduler only supports integer-second polling (`interval = 0` disables updates) and has no signal-based refresh.
- **Dunst Category Rule for Non-Bold `(muted)`:** Because Dunst escapes Pango markup inside `%s`, putting `<span>` tags in the summary string fails. Instead, `volume-notify` passes `-c volume-muted` when `[MUTED]` (and `-c volume` otherwise), and Dunst matches `category = volume-muted` with `format = "<b>%s</b> (muted)\n%b"`, keeping **Volume** bold and `(muted)` regular weight while stacking via `stack_tag = volume`.
- **Three-Part Yazi Live Theme Reload & Reboot Fix:**
  1. **Always `xrdb -merge` on OXWM Startup:** `oxwm.autostart` previously skipped `xrdb -merge ~/.cache/matugen/colors.Xresources` whenever `colors.lua` already existed, causing `Super+E` (`st -e ...`, which bypasses `~/.bashrc` and `sequences`) to fall back to `st`'s compiled-in Tokyo Night colors after reboot. Now `oxwm.autostart` unconditionally merges `colors.Xresources`.
  2. **Graceful `SIGUSR1` Restart Wrapper (`yazi-matugen.sh`):** Because Yazi `26.8.15` only reads `theme.toml` at startup, `scripts/yazi-matugen.sh` registers each instance PID in `$XDG_RUNTIME_DIR/yazi-matugen/`, passes `--client-id` and `--cwd-file`, traps `SIGUSR1` (sent by `theme-switch.sh`) to emit `ya emit-to <id> quit`, and immediately reopens Yazi in the saved directory with the new Material You theme (passing through non-interactive / `--chooser-file` / `--version` invocations untouched).
  3. **Themed Code Previews:** `config/matugen/templates/yazi-theme.toml` sets `syntect_theme = "~/.cache/matugen/bat.tmTheme"` under `[mgr]` so Yazi's file preview pane matches the active Material You palette.

### Files Changed
- **`scripts/volume-status.sh` & `config/oxwm/config.lua`:** Added `volume-status.sh` and wired it into `oxwm.bar.block.shell` (`interval = 1`, `format = "{}"`).
- **`scripts/notify.nix`, `config/dunst/dunstrc`, `config/matugen/templates/dunstrc`:** Unified `volume-notify` onto `dunstify -c volume|volume-muted` and added the `[volume_muted]` Dunst rule (`format = "<b>%s</b> (muted)\n%b"`).
- **`scripts/yazi-matugen.sh`, `scripts/theme-switch.sh`, `config/oxwm/keybinds/keys.lua`, `config/oxwm/config.lua`, `home.nix`, `config/matugen/templates/yazi-theme.toml`:** Added `yazi-matugen.sh` live reload wrapper, `SIGUSR1` broadcast in `theme-switch.sh`, `Super+E` binding (`keys.lua`), `yazi` shell alias (`home.nix`), unconditional `xrdb -merge` on startup (`config.lua`), and `syntect_theme = "~/.cache/matugen/bat.tmTheme"` (`yazi-theme.toml`).

---

## Part 8: NixOS `nrs` Evaluation Warning Cleanup

### Design Philosophy
- Keep `nixos-rebuild switch` (`nrs`) evaluation completely free of Nixpkgs deprecation warnings by using current attribute paths.

### Files Changed
- **`home.nix`:** Replaced `pkgs.system` with `pkgs.stdenv.hostPlatform.system` for `inputs.antigravity-nix`.
- **`configuration.nix`:** Replaced `pkgs.xorg.libX11` with `pkgs.libx11` in `oxwm-lock-helpers`.

---

## Part 9: `btop` Dual-GPU Monitoring (NVIDIA RTX 5060 + Intel iGPU)

### Design Philosophy & Decisions
- **`pkgs.btop-cuda` for NVIDIA NVML (`RUNPATH`, Zero CUDA Toolkit Overhead):** Nixpkgs's default `pkgs.btop` builds with `cudaSupport = false`, omitting `autoAddDriverRunpath` so `/run/opengl-driver/lib` is absent from ELF `DT_RUNPATH` and `dlopen("libnvidia-ml.so.1")` fails silently (logged only at `INFO`, below `btop.conf`'s `log_level = "WARNING"`). Switching to `pkgs.btop-cuda` does **not** pull in the CUDA toolkit—it only runs `autoAddDriverRunpath` to bake `/run/opengl-driver/lib` into `DT_RUNPATH`.
- **Least-Privilege `security.wrappers.btop` (`cap_perfmon+ep`) for Intel `i915` PMU:** `btop`'s Intel GPU backend (`PCI:0:2:0`, `8086:7D67`, `i915` + `/sys/bus/event_source/devices/power/events/energy-gpu`) uses system-wide `perf_event_open(..., pid=-1, ...)`, which fails with `EACCES` (`WARNING: Intel GPU: Failed to initialize PMU`) under `kernel.perf_event_paranoid = 2`. Wrapping `${pkgs.btop-cuda}/bin/btop` via `security.wrappers.btop` (`owner = "root"`, `group = "wheel"`, `permissions = "u+rx,g+x"`, `capabilities = "cap_perfmon+ep"`) grants ambient `CAP_PERFMON` for Intel GPU utilization, clocks, and GPU RAPL watts without weakening system-wide `perf_event_paranoid` or granting `cap_dac_read_search` / `setuid`.
- **Compatibility with `security.wrappers`, `rofi`, and Matugen Live Reload:**
  - `${pkgs.btop-cuda}/bin/btop` is a pure ELF binary with `/run/opengl-driver/lib` in `DT_RUNPATH` (not `LD_LIBRARY_PATH`), so it passes NixOS's `ensure-wrapper-integrity` ELF check and still loads `libnvidia-ml.so.1` after NixOS's `wrapper.c` strips insecure env vars.
  - `/run/wrappers/bin` precedes user/system bin dirs in `PATH` and `btop.desktop` uses `Exec=btop`, so both shells and `rofi` launch `/run/wrappers/bin/btop`.
  - Using `capabilities` instead of `setuid` keeps the running `btop` process owned by `smalldog` with `/proc/<pid>/comm` = `btop`, preserving `scripts/theme-switch.sh`'s unprivileged `pkill -USR2 -x btop` live theme reload.
  - `btop = "btop"` in `home.nix`'s `configs` symlink map stays unchanged because `btop-cuda` still reads `~/.config/btop/btop.conf`.
- **NVIDIA PRIME Offload / D3cold Behavior:** Because `"nvidia"` is in `shown_gpus`, `btop` calls `nvmlInit()` and wakes the RTX 5060 (`0000:01:00.0`) from `suspended` (D3cold) while open (~6.4 W idle), and the kernel driver automatically returns it to `suspended` shortly after `btop` exits.

### Files Changed
- **`home.nix`:** Removed `btop` from `home.packages` (kept `btop = "btop"` in `configs`).
- **`configuration.nix`:** Added `btop-cuda` to `environment.systemPackages` and added `security.wrappers.btop` (`root:wheel`, `u+rx,g+x`, `cap_perfmon+ep`, `source = "${pkgs.btop-cuda}/bin/btop"`).
- **`config/btop/btop.conf`:** Updated `shown_boxes = "cpu mem net proc gpu0 gpu1"` and cleared `custom_gpu_name0 = ""` so actual detected GPU names display cleanly.

---

## Part 10: Bash → Zsh Migration (`autosuggestion`, `syntaxHighlighting`, Custom `RPROMPT`)

### Design Philosophy & Decisions
- **System-Wide Zsh + Script Isolation:** `configuration.nix` sets `programs.zsh.enable = true;` and `users.users.smalldog.shell = pkgs.zsh;`, while NixOS keeps `bash` (`/bin/sh`, `/run/current-system/sw/bin/bash`) for scripts. All `scripts/*.sh` (`#!/usr/bin/env bash`), `scripts/notify.nix`, and `configuration.nix` `writeShellApplication`/`writeShellScriptBin` helpers run non-interactive Bash and never read `~/.bashrc`, so removing `programs.bash` from `home.nix` has zero side effects. `st` (`config/st/config.h`) automatically launches Zsh via `$SHELL` / `/etc/passwd`.
- **Matugen ANSI Palette Integration (No Extra Template):** `PROMPT`, `RPROMPT`, `LS_COLORS`, `zstyle ':completion:*' list-colors`, `zsh-autosuggestions` (`fg=8` → `outline`), and `zsh-syntax-highlighting` all use standard terminal ANSI color slots (`0–15`). Because `st` swaps its ANSI palette live via `sequences` + `SIGUSR1`, running `themeswitch` updates even already-open Zsh prompts and highlights immediately.
- **Clean Home Manager Zsh (`initContent`, Powerline `PROMPT` + `RPROMPT`, No Oh My Zsh):** Uses `programs.zsh.initContent` (not deprecated `initExtra`), quotes `"$HOME/nixos-dotfiles#nixos-laptop"` in `nrs`/`nrsu` so `#` cannot trigger Zsh globbing under `EXTENDED_GLOB`, and registers `_prompt_preexec`/`_prompt_precmd` via `add-zsh-hook` (avoiding collisions with plugin/`/etc/zshrc` hooks). `PROMPT` renders Powerline right-pointing arrow pills (`` / `U+E0B0`, green user → blue `%~` dir, red user when root), while `_prompt_precmd` captures `$?` on line 1, checks `${#jobstates}` (`zsh/parameter`), resets `cmd_secs` on empty Enters, and builds seamless left-pointing Powerline `RPROMPT` segments (`` / `U+E0B2`, dark `%F{black}` text on ANSI pill backgrounds) for exit code (`red`, `✘ <n>`), background jobs (`magenta`), ≥3s timer (`cyan`), `IN_NIX_SHELL` (`blue`), and git (`green` when clean, `yellow` with `+`/`*` when staged/dirty/untracked, `` / `U+E0A0`).

### Files Changed
- **`configuration.nix`:** Added `programs.zsh.enable = true;` and `users.users.smalldog.shell = pkgs.zsh;`.
- **`home.nix`:** Removed `programs.bash`; configured `programs.zsh` (`enableCompletion`, `autosuggestion`, `syntaxHighlighting`, all `shellAliases`, Matugen `sequences`/`fzf-colors.sh`/`BAT_THEME`/`LS_COLORS`, Powerline `PROMPT`, and Powerline-segmented `RPROMPT`).

---

## Part 11: Declarative Koharu (`koharu-rs/koharu`) Installation

### Design Philosophy & Decisions
- **First-Party `pkgs.appimageTools.wrapType2` Over Source Builds or Imperative AppImages:** `koharu-rs/koharu` is not in `nixpkgs` or Flathub and has no upstream `flake.nix`, while its official GitHub releases ship a self-contained CEF + GTK4 + Rust ML `.AppImage` with bundled CUDA/cuDNN runtimes. Wrapping the pinned `koharu_${version}_amd64.AppImage` (`0.99.0`, no `v` prefix in release tags) with Nixpkgs's standard `appimageTools.wrapType2` provides a reproducible FHS `bubblewrap` sandbox without `nix-ld`, global `LD_LIBRARY_PATH` hacks, or fragile local Rust+CUDA+CEF builds.
- **Exact ELF Dependencies & Desktop Integration:** `extraPkgs` supplies the verified `DT_NEEDED` libraries for `usr/bin/koharu` and `usr/bin/libcef.so` (`gtk4`, `graphene`, `gdk-pixbuf`, `cairo`, `pango`, `glib`, `fontconfig`, `nss`, `nspr`, `atk`, `at-spi2-atk`, `at-spi2-core`, `dbus`, `cups`, `alsa-lib`, `libxkbcommon`, `libdrm`, `mesa`, `vulkan-loader`, `systemdLibs`). `extraInstallCommands` extracts `usr/share/applications/koharu.desktop` (already `Exec=koharu`) and `usr/share/icons` so `rofi` discovers it cleanly.
- **Opt-In NVIDIA PRIME Offload, CUDA 13.3 Driver & Trivial Removal:** Leaving `koharu` unwrapped preserves D3cold power savings by default; invoking `nvidia-offload koharu` uses the RTX 5060 via `/run/opengl-driver/lib` (bind-mounted into the FHS sandbox via `/run`). Koharu `0.99.0` requires CUDA `13.3` (`13030`, NVIDIA R610+); NixOS's default `nvidiaPackages.stable` (`595.112.07`, CUDA `13.2` / `13020`) causes Koharu to reject CUDA and fall back to CPU/Intel Vulkan, so `configuration.nix` sets `hardware.nvidia.package = config.boot.kernelPackages.nvidiaPackages.latest;` (`615.78.08`). Removing Koharu cleanly requires only deleting `modules/koharu.nix`, removing its 1-line import in `home.nix`, and running `nrs` (plus optionally deleting runtime model caches in `~/.local/share/koharu` / `~/.cache/koharu`).

### Files Changed
- **`modules/koharu.nix`:** Self-contained Home Manager module fetching and wrapping `koharu` `0.99.0` via `pkgs.appimageTools.wrapType2` with verified CEF/GTK4 `extraPkgs`, `.desktop` file, and icons.
- **`home.nix`:** Added `./modules/koharu.nix` to `imports`.
- **`configuration.nix`:** Set `hardware.nvidia.package = config.boot.kernelPackages.nvidiaPackages.latest;` (`615.78.08`) to satisfy Koharu's CUDA `13.3` (`13030`) driver requirement.

---

## Part 12: Declarative Antigravity Remote-Control Daemon (`antigravity-cli-daemon`) & AC/Battery Power Switching

### Design Philosophy & Decisions
- **Declarative User Unit Over Imperative `agy remote-control start`:** Running `agy remote-control start` imperatively writes `~/.config/systemd/user/antigravity-cli-daemon.service` with a hardcoded `/nix/store/<hash>-google-antigravity-cli-.../bin/agy` path, which breaks after `nrsu` + `sncgd` garbage collection. Defining `systemd.user.services.antigravity-cli-daemon` in `home.nix` keeps `ExecStart` pinned to `${inputs.antigravity-nix.packages.${pkgs.stdenv.hostPlatform.system}.google-antigravity-cli}/bin/agy remote-control serve` so upgrades automatically update and restart the unit, while preserving the exact upstream unit name (`antigravity-cli-daemon.service`) so `agy remote-control status` continues to work natively.
- **AC-Only Startup Guard (`ConditionACPower = true`):** Adding `ConditionACPower = true` to `[Unit]` prevents `default.target` (with `users.users.smalldog.linger = true`) or Home Manager activation (`nrs`) from starting the daemon when booting or rebuilding on battery; on AC (`ACAD/online = 1`, with USB-C ports at `0`), it starts automatically.
- **Clean Root-to-User Power Switching (`battery-mode` / `ac-mode`):** `configuration.nix`'s existing udev-triggered `battery-mode.service` and `ac-mode.service` run as `root` and control `smalldog`'s user manager directly via `systemctl --machine=smalldog@.host --user --no-block stop|start antigravity-cli-daemon.service || true` (supported natively by systemd 262 without `systemd-machined` or `su`/PAM session overhead). Stopping the systemd unit halts the daemon on battery without invoking `agy remote-control stop` (which would unregister the machine's Remote Control instance name), and `ac-mode` brings it right back when AC returns.

### Files Changed
- **`home.nix`:** Added `systemd.user.services.antigravity-cli-daemon` (`ConditionACPower = true`, `ExecStart = ".../bin/agy remote-control serve"`, `WantedBy = [ "default.target" ]`).
- **`configuration.nix`:** Extended `systemd.services.battery-mode` and `systemd.services.ac-mode` to stop/start `antigravity-cli-daemon.service` via `systemctl --machine=smalldog@.host --user --no-block`.

---

## Part 13: Material You (M3) Structural Redesign for Rofi & Dunst

### Design Philosophy & Decisions
- **True M3 Geometry & Tonal Elevation (Not Just Color Swaps):** After the pywal → Matugen migration, both Rofi and Dunst kept legacy boxy tiling-WM geometry (`6px` window radius, `0px` square selection, `3px` outlines, `Monospace 11` in Rofi; `10px` radius and heavy `2px` bright `primary` borders in Dunst). Aligning them with `qylock` (`material-you-dark`) and M3 guidelines uses **tonal surface hierarchy** (`surface_container*` + subtle `1px` `outline_variant` hairlines) instead of thick accent borders, paired with large rounded containers and pill interactive elements.
- **Rofi (`adi1090x/rofi` `type-7` + `Soulsagate/hypr-material-you` + `InioX/matugen-themes`):**
  - Expanded `config/matugen/templates/rofi-colors.rasi` from 6 pywal variables to the full Material 3 dark token set (`surface_container*`, `primary_container`, `secondary_container`, `on_surface_variant`, `outline_variant`, `error_container`).
  - Uses an `840px` `surface_container` dialog (`border-radius: 28px`, `1px` `outline_variant`), elevated `surface_container_highest` capsule search bar (`999px` pill with `"Search..."` placeholder), `16px`-rounded `primary`/`on_primary` active item highlight, `JetBrainsMono Nerd Font Propo 11`, and a bottom M3 pill `mode-switcher` (`secondary_container` active tab) exposing all 4 configured modes (`drun`, `window`, `run`, `power-menu`).
  - Uses `transparency: "screenshot"` instead of `"real"` so `28px` rounded corners render cleanly without black ARGB corner artifacts on X11 with `picom`'s `xrender` backend (no GLX blur/glassmorphism dependency).
- **Dunst (Material 3 Floating Cards):**
  - Uses `20px` rounded `surface_container_high` (normal/OSD) and `surface_container_low` (low) cards (`error_container`/`error` for critical), `1px` `outline_variant` borders, `10px` card gaps, `16px`/`18px` padding, `icon_corner_radius = 10`, and `transparency = 0` (matching `configuration.nix`'s `100:class_g = 'Dunst'` picom rule).
  - Applies M3 typographic hierarchy (`<span weight='bold' size='105%'>%s</span>\n<span alpha='80%'>%b</span>`, `line_height = 3`) and `8px` pill progress bars (`progress_bar_corner_radius = 4`, `1px` `outline_variant` track), while keeping `min_icon_size = 32` (required for `Papirus-Dark` icon directory resolution), `[volume_muted]`'s non-bold `(muted)` format, and `[firefox]`'s click-to-focus (`mouse_left_click = do_action, close_current`).

### Files Changed
- **`config/matugen/templates/rofi-colors.rasi`:** Full Material 3 dark token export for Rofi (`~/.cache/matugen/rofi-colors.rasi`).
- **`config/rofi/matugen.rasi` & `config/rofi/config.rasi`:** M3 `28px` rounded dialog, capsule search bar, `16px` rounded selections, `JetBrainsMono Nerd Font Propo 11`, and pill `mode-switcher` (`Apps`, `Windows`, `Run`, `Power menu`).
- **`config/matugen/templates/dunstrc` & `config/dunst/dunstrc`:** Synced M3 floating notification cards (`corner_radius = 20`, `icon_corner_radius = 10`, tonal surfaces, `1px` `outline_variant` borders, M3 typography hierarchy, and pill progress bars).

---

## Part 14: OXWM Bar Weather Block (`ipinfo.io` + Open-Meteo `gem_seamless` + AccuWeather Click)

### Design Philosophy & Decisions
- **Keyless Canadian-Grade Weather (`gem_seamless` + Open-Meteo UV):** Open-Meteo provides keyless non-commercial access (`10,000` calls/day, `5,000`/hr) and ingests Environment and Climate Change Canada's (ECCC) high-resolution **GEM** suite (`HRDPS` 2.5 km / `HRDPS West` 1 km / `RDPS` / `GDPS`). Because ECCC GEM does not publish a `uv_index` field (`models=gem_seamless` returns `uv_index: null` and Open-Meteo's `current=` endpoint only evaluates the first model listed), `scripts/weather-status.sh` makes two lightweight requests per refresh: `models=gem_seamless` for `temperature_2m`, `apparent_temperature`, and `daily=sunrise,sunset`, and default `best_match` for `current=uv_index` (~192 calls/day max, <2% of the free quota), formatting them strictly as `<temp>(<feels_like>)° <uv> <sunrise> <sunset>` with no extra labels.
- **Persistent Disk Cache & Fast Recovery (`~/.cache/oxwm-weather/`):** Rather than polling network APIs directly on OXWM's block timer (which would waste quota on reboots/`Super+Shift+R` reloads or show `--` for 15 minutes if Wi-Fi isn't up at boot), `oxwm.bar.block.shell` runs at `interval = 60` while `weather-status.sh` caches `location.json` and `status.txt` on disk with a 15-minute (`900s`) TTL. Fresh reads take ~8ms with zero network calls, reboots/reloads make zero extra API calls, and offline/429 blips (e.g. `ipinfo.io`'s 1,000/day unauthenticated shared-IP cap) fall back to the last cached location/status.
- **Single-Script Click-to-AccuWeather (`--open` + `oxwm-focus-firefox`):** Location comes from `https://ipinfo.io/json` (falling back to `https://ipinfo.io/loc`), giving both `lat,lon` for Open-Meteo and `city, region, country` for `https://www.accuweather.com/en/search-locations?query=<uri>`. Passing `--open` reuses the fresh location cache for instant opens, launches Firefox via `firefox --new-tab` (fallback `xdg-open`), and invokes `oxwm-focus-firefox` so clicking from another tag jumps straight to Firefox on tag 1. `config/oxwm/config.lua` builds the `command` and `click` paths with `os.getenv("HOME")` rather than `~` to guarantee path expansion regardless of how OXWM invokes `click`.

### Files Changed
- **`scripts/weather-status.sh`:** Executable Bash script handling `ipinfo.io` geolocation, Open-Meteo `gem_seamless` + UV fetching, 15-minute disk caching in `~/.cache/oxwm-weather/`, label-free `<temp>(<feels_like>)° <uv> <sunrise> <sunset>` output, and `--open` AccuWeather launch + `oxwm-focus-firefox`.
- **`config/oxwm/config.lua`:** Added `oxwm.bar.block.shell` for `weather-status.sh` (`interval = 60`, `click = "... --open"`, Matugen `block_color`, `underline = true`) and divider right before the `datetime` block.

---

## Part 15: Material You Frosted Glass (`st`, Rofi, Dunst) & Intel-Pinned `picom` v13 GLX

### Design Philosophy & Decisions
- **Background-Only ARGB Opacity + Heavy Frost:** All three frosted surfaces (`st`, `Rofi`, and `Dunst`) use background-only ARGB opacity (**75%**, unified in Part 23: `alpha = 0.75` in `config/st/config.h` and `bf` hex alpha suffix on Matugen `surface_container` / `surface_container_high` / `surface_container_low` / `error_container`, superseding the initial 95%/88% `e0` split) with `dual_kawase` blur (`blur-strength = 7`) so frosted glass reads clearly without dimming text, icons, `1px` `outline_variant` borders, or M3 pills.
- **Native `picom` v13 `rules` via `pkgs.writeText`:** `picom` v13 requires libconfig lists `( { ... }, { ... } )` for `rules`, whereas NixOS's `services.picom.settings` serializes Nix lists as `[ ... ]` arrays (syntax error in v13) and injects legacy `wintypes`/`active-opacity` keys. Keeping `services.picom = { enable = true; backend = "glx"; };` for systemd unit scaffolding while overriding `systemd.user.services.picom.serviceConfig.ExecStart` to load `pkgs.writeText "picom.conf"` gives clean, warning-free per-window `blur-background` and exact `corner-radius` clipping (`28` for `Rofi`, `20` for `Dunst`, `0` for `St`/`st-256color` and all other windows) so blur never bleeds past rounded M3 corners and never runs on Firefox, `mpv`, or `quickshell` (`qylock`).
- **Intel iGPU Offload Pin & Docked Sync Compatibility:** Setting `Environment = lib.mkIf config.hardware.nvidia.prime.offload.enable [ "__GLX_VENDOR_LIBRARY_NAME=mesa" "__NV_PRIME_RENDER_OFFLOAD=0" ];` on `systemd.user.services.picom.serviceConfig` guarantees `picom --backend glx` opens only Intel Mesa (`/dev/dri/renderD128`, `libGLX_mesa.so`) in default PRIME offload mode while automatically omitting the Mesa pin in `specialisation.docked` (preserving `allow_rgb10_configs=false` in both modes).
- **Rofi & Dunst ARGB Surface Transitions:** Rofi switches from XRender-era `transparency: "screenshot"` to `transparency: "real"` with `@surface-container-glass` (`{{ colors.surface_container.default.hex }}bf`); Dunst keeps `transparency = 0` and uses `#RRGGBBbf` on card `background` fields so typography, `Papirus-Dark` icons, and pill progress bars stay 100% opaque.

### Files Changed
- **`configuration.nix`:** Switched `services.picom` to `backend = "glx"`, added native `picom` v13 `pkgs.writeText "picom.conf"` (`dual_kawase`, `blur-strength = 7`, scoped `rules` for `St`/`st-256color`, `Rofi` `28px`, `Dunst` `20px`, `quickshell`), and added `lib.mkIf config.hardware.nvidia.prime.offload.enable` Intel Mesa GLX env pins.
- **`config/matugen/templates/rofi-colors.rasi` & `config/rofi/matugen.rasi`:** Added `surface-container-glass` (`#RRGGBBbf`) and switched `window` to `transparency: "real"` + `background-color: @surface-container-glass` (preserving `border-radius: 28px`).
- **`config/matugen/templates/dunstrc` & `config/dunst/dunstrc`:** Appended `bf` alpha to card `background` colors while keeping `transparency = 0` and `corner_radius = 20`.

---

## Part 16: Declarative RustDesk Unattended Access (`rustdesk-flutter`) & AC/Battery Power Switching

### Design Philosophy & Decisions
- **Custom Systemd Client Unit (No Upstream NixOS Client Module):** Nixpkgs provides `services.rustdesk-server` (`hbbs`/`hbbr`) for self-hosting relays, but no `services.rustdesk` module for the client. Installing `pkgs.rustdesk-flutter` in `environment.systemPackages` and defining `systemd.services.rustdesk` (`User = "root"`, `ExecStart = "${pkgs.rustdesk-flutter}/bin/rustdesk --service"`, `KillMode = "mixed"`, `LimitNOFILE = 100000`, `Restart = "on-failure"`) mirrors RustDesk's upstream Linux daemon so it survives reboots and lock/login screens (SDDM + `oxwm` X11) and spawns `rustdesk --server` for `smalldog`.
- **NixOS Runtime `path` & Existing X11/Firewall Fit:** Because `rustdesk --service` shells out to `sudo`/`loginctl`/`ps`/`awk`/`grep` when managing user sessions, `systemd.services.rustdesk.path` explicitly includes `rustdesk-flutter`, core utilities, `systemd`, `util-linux`, `"/run/wrappers"`, and `"/run/current-system/sw"`. Existing X11 (`oxwm` + `SilentSDDM`, avoiding Wayland screen-capture portal prompts), `security.polkit.enable = true`, `xhost +SI:localuser:root` + `xhost +SI:localuser:smalldog`, and `tailscale0` in `networking.firewall.trustedInterfaces` satisfy display, auth, and direct-IP needs without extra plumbing.
- **AC-Only Power Management (`ConditionACPower = true` + `battery-mode`/`ac-mode`):** Consistent with `tailscaled`, `syncthing`, and `antigravity-cli-daemon`, `systemd.services.rustdesk` sets `unitConfig.ConditionACPower = true` so boots/rebuilds on battery never launch it, while `battery-mode` stops `rustdesk.service` on unplug and `ac-mode` restarts it when AC returns.

### Files Changed
- **`configuration.nix`:** Added `pkgs.rustdesk-flutter` to `environment.systemPackages`, added `systemd.services.rustdesk` (`ConditionACPower = true`, `rustdesk --service`), and added `rustdesk.service` to `systemd.services.battery-mode` (stop) and `systemd.services.ac-mode` (start).

---

## Part 17: Declarative Tailscale Networking & AC-Only Battery Optimization

### Design Philosophy & Decisions
- **Complete NixOS Firewall & Routing Integration:** Enabling only `services.tailscale.enable = true` leaves UDP `41641` firewalled (forcing DERP relays), `tailscale0` untrusted (dropping incoming peer traffic), and strict `rp_filter = 1` (breaking exit nodes / subnet routes). Configuring `openFirewall = true`, `useRoutingFeatures = "client"` (`rp_filter = 2` loose mode), `networking.firewall.trustedInterfaces = [ "tailscale0" ]`, and `extraSetFlags = [ "--operator=smalldog" ]` enables direct WireGuard peering, tailnet reachability, MagicDNS (`openresolv`), and passwordless `tailscale` CLI control for `smalldog`.
- **AC-Only Boot/Rebuild Guard + Automatic Reconnect:** Adding `ConditionACPower = true` to both `systemd.services.tailscaled` and `systemd.services.tailscaled-set` ensures booting or running `nrs` on battery never starts `tailscaled` (and prevents `tailscaled-set` from failing when `tailscaled` is skipped). On AC disconnect, `battery-mode.service` stops `tailscaled.service` (running `ExecStopPost=tailscaled --cleanup` to tear down `tailscale0` and restore DNS without setting `WantRunning=false`); on AC reconnect, `ac-mode.service` starts `tailscaled.service`, which automatically rejoins the tailnet from persisted `/var/lib/tailscale/tailscaled.state` (`WantRunning = true`).

### Files Changed
- **`configuration.nix`:** Expanded `services.tailscale` (`openFirewall = true`, `useRoutingFeatures = "client"`, `extraSetFlags = [ "--operator=smalldog" ]`), added `ConditionACPower = true` to `systemd.services.tailscaled` and `systemd.services.tailscaled-set`, and added `networking.firewall.trustedInterfaces = [ "tailscale0" ]`.

---

## Part 18: RustDesk Direct IP (Tailscale), SDDM X11 Authorization & Auto-Lock Inhibition

### Design Philosophy & Decisions
- **Direct IP Over Tailscale for Restricted Networks (UBCO Secure):** University Wi-Fi (`ubco secure`) enforces client isolation and intermittently drops STUN/WebRTC hole-punching and RustDesk public relays. Enabling Direct IP Access (`direct-server = 'Y'` under `[options]` in `~/.config/rustdesk/RustDesk2.toml`) makes `rustdesk --server` listen on TCP `21118`, which is automatically reachable over `tailscale0` (already in `networking.firewall.trustedInterfaces`) without opening port `21118` on the public Wi-Fi interface.
- **SDDM Randomized `XAUTHORITY` & Local X11 Access (`xhost +SI:localuser:smalldog`):** SDDM stores the active session's X11 cookie in a randomized `/tmp/xauth_*` path while `~/.Xauthority` remains 0 bytes. Because `rustdesk --service` spawns `rustdesk --server` as `smalldog` with `XAUTHORITY=/home/smalldog/.Xauthority`, having only `xhost +SI:localuser:root` caused Xorg to reject `rustdesk --server` (`Authorization required, but no authorization protocol specified`, breaking screen capture, `cm`, and `xdo` input). Adding `${pkgs.xhost}/bin/xhost +SI:localuser:smalldog || true` to `services.xserver.displayManager.sessionCommands` authorizes `smalldog`'s background X11 clients across every login without relying on `~/.Xauthority`.
- **Auto-Lock Inhibition While RustDesk Is Running (`--auto` Guard):** Both `oxwm-lock-warn` and `oxwm-lock` in `units-nix/session.nix` accept an optional `--auto` flag that exits early via `rustdeskRunning` (`systemctl is-active --quiet rustdesk.service` or `pgrep -x 'rustdesk|\.rustdesk-wrapp'`). Both automated lock triggers—`xidlehook` (`config/oxwm/modules/screen-lock.lua`) and `programs.xss-lock` (`units-nix/session.nix`, which also fires on X11's 10-minute ScreenSaver timeout)—pass `--auto`, preventing automatic idle locking whenever RustDesk is running, while `Super+Shift+L` (`config/oxwm/keybinds/keys.lua`) still invokes plain `oxwm-lock` so manual locking always works.

### Files Changed
- **`units-nix/desktop.nix` (originally `configuration.nix`):** Added `${pkgs.xhost}/bin/xhost +SI:localuser:smalldog || true` to `services.xserver.displayManager.sessionCommands`.
- **`units-nix/session.nix`:** Added `rustdeskRunning` `--auto` guard to `oxwm-lock-warn` and `oxwm-lock`, and set `programs.xss-lock.lockerCommand = "/run/current-system/sw/bin/oxwm-lock --auto"`.
- **`config/oxwm/modules/screen-lock.lua`:** Passed `--auto` to `oxwm-lock-warn` and `oxwm-lock` in `xidlehook` timers.
- **`~/.config/rustdesk/RustDesk2.toml` (runtime user config):** Enabled `direct-server = 'Y'` under `[options]` so `rustdesk --server` listens on TCP `21118` for Tailscale Direct IP connections.

---

## Part 19: Modularized NixOS Configuration (`units-nix/`) & Passwordless `nrs`

### Design Philosophy & Decisions
- **Directory-Hub Import (`./units-nix`):** `configuration.nix` (reduced from 1,452 lines to 75 lines) keeps only host identity (`hostName`, `timeZone`, `defaultLocale`, `stateVersion`), Nix/nixpkgs settings, `security.polkit`, `programs.zsh`, `users.users.smalldog` (with `linger = true` consolidated), `security.sudo.extraRules`, and base CLI packages (`vim`, `wget`, `git`, `psmisc`, `jq`), and imports `./units-nix` (`units-nix/default.nix`). `flake.nix` stays untouched.
- **Self-Contained Domain Modules & Clean Decoupling:** Each custom derivation/script (`silentSDDMTheme`, `qylockMatugen`, `oxwm-lock*`, `dunstPatched`, `oxwm-focus-firefox`, `openrgbPatched`, `oxwm-rgb-sync`, `oxwm-battery-rate`) lives alongside the NixOS options that consume it, updating relative patch/QML paths from `./config/...` to `../config/...`. `units-nix/power.nix`'s `battery-mode`/`ac-mode` invokes `/run/current-system/sw/bin/oxwm-rgb-sync` (matching `oxwm-lock` and `scripts/notify.nix`) so `power.nix` stays decoupled from `hardware.nix`. NixOS natively merges list/string options (`environment.systemPackages`, `boot.kernelModules`, `services.udev.extraRules`, `services.xserver`) across modules.
- **Passwordless `nrs` in Agent Shells:** Because `security.sudo.extraRules` grants `NOPASSWD` to `/run/current-system/sw/bin/nixos-rebuild` and `nrs` is a Zsh alias in `home.nix`, non-interactive Bash tool sessions can invoke `zsh -ic nrs` directly (or `sudo /run/current-system/sw/bin/nixos-rebuild switch --flake "$HOME/nixos-dotfiles#nixos-laptop"`) without a sudo password prompt.

### Files Changed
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

## Part 20: Material You Rofi Applets & Control Center Hub

### Design Philosophy & Decisions
- **Zero Extra Matugen Templates & Frosted Glass Alignment:** All three applet themes (`popover-grid.rasi`, `popover-list.rasi`, `wallpaper-grid.rasi`) `@import "~/.cache/matugen/rofi-colors.rasi"` and preserve `border-radius: 28px` + `background-color: @surface-container-glass`, automatically inheriting live `themeswitch` Material You tokens and `picom` v13's `class_g = 'Rofi'` `dual_kawase` blur (`corner-radius = 28`) without adding any Matugen templates.
- **Hybrid OXWM Bar Popovers + Control Center Hub:** Because `oxwm`'s bar has no native popups/sliders, clicking **Battery** opens `rofi-power.sh`, clicking **Volume** opens `rofi-audio.sh`, and clicking the far-right `󰒓` block (or pressing `Super+C`) opens `rofi-control-center.sh` (an `adi1090x/rofi`-inspired 2×4 M3 tile grid with live Wi-Fi/Volume/Battery/Profile status and `← Back` drill-down navigation).
- **Single-Click Activation (`MousePrimary`) with Safe Password Prompt Override:** All three applet `.rasi` themes set `hover-select: true; me-select-entry: ""; me-accept-entry: "MousePrimary";` so hovering highlights an item and a single left-click activates it. For the Wi-Fi password prompt in `rofi-wifi.sh`, passing `printf '' |`, a `0.15s` X11 grab-release delay, and `-me-accept-entry "" -me-select-entry ""` prevents clicking the prompt from immediately submitting an empty password; unsaved `802.1X` enterprise networks (e.g., `eduroam`) fall back to `st -e nmtui`.
- **Native System Backends & Instant Startup:** `rofi-audio.sh` parses `wpctl status` and switches sinks via `wpctl set-default` (avoiding `pactl`, which is not installed); `rofi-control-center.sh` and `rofi-wifi.sh` read the active SSID via `nmcli connection show --active` (never triggering a slow Wi-Fi rescan on open); `rofi-wallpaper.sh` caches `320x200` thumbnails in `~/.cache/rofi-wall-thumbs/` via `imagemagick` (`magick`) for instant 4×2 grid previews alongside a Matugen scheme switcher; `rofi-clipboard.sh` uses `pkgs.haskellPackages.greenclip` backed by a declarative `systemd.user.services.greenclip` unit in `home.nix` (Home Manager has no built-in `services.greenclip` module).
- **Least-Privilege Passwordless GUI Toggles:** Six narrowly-scoped `NOPASSWD` rules in `configuration.nix` (`rfkill {unblock,block} bluetooth`, `systemctl {start,stop} bluetooth.service`, `systemctl {start,stop} rustdesk.service`) allow `rofi-bluetooth.sh`, `rofi-wifi.sh`, and `rofi-power.sh` to toggle battery-mode Bluetooth and on-demand services without a terminal password prompt.

### Files Changed
- **`config/rofi/applets/themes/{popover-grid,popover-list,wallpaper-grid}.rasi`:** Three M3 frosted-glass Rofi layouts (`510px` top-right tile grid, `470px` top-right list card, `980px` centered 4×2 wallpaper grid) with single-click activation.
- **`scripts/rofi-applets/{rofi-control-center,rofi-audio,rofi-wifi,rofi-bluetooth,rofi-power,rofi-wallpaper,rofi-screenshot,rofi-clipboard}.sh`:** Eight self-contained applet scripts covering Control Center, PipeWire sinks/volume, NetworkManager Wi-Fi + Tailscale/RustDesk, Bluetooth + `rfkill`, Power profiles + Legion battery conservation + refresh rate + on-demand services, Wallpaper + Matugen scheme picker, `maim`/`xclip` Screenshot tiles, and `greenclip` Clipboard history.
- **`config/oxwm/config.lua` & `config/oxwm/keybinds/keys.lua`:** Wired `click` handlers on Battery, Volume, and `󰒓` Control Center blocks; added `Super+C`, `Super+V`, `Super+W`, and `Super+Shift+P`.
- **`home.nix`:** Added `pkgs.haskellPackages.greenclip`, `pkgs.imagemagick`, and `systemd.user.services.greenclip` (`WantedBy = [ "graphical-session.target" ]`).
- **`configuration.nix`:** Added 6 scoped `NOPASSWD` `sudo` rules for `rfkill` Bluetooth and `systemctl` `bluetooth.service`/`rustdesk.service`.

---

## Part 21: Material You (M3) Firefox Chrome, Right-Click Context Menus, New Tab & GTK Popovers

### Design Philosophy & Decisions
- **Zero-Restart Live `themeswitch` via MatugenFox CSS Variables:** Firefox only parses `userChrome.css` once at startup, so `@import`ing a generated Matugen palette directly would require restarting Firefox on every wallpaper change. Instead, `config/firefox/userChrome.css` derives all Material 3 surface, container, outline, and accent tokens via `color-mix(in srgb, ...)` from Firefox's live `browser.theme.update()` variables (`--lwt-accent-color`, `--toolbar-bgcolor`, `--toolbar-field-background-color`, `--toolbar-field-focus-border-color`, `--autocomplete-popup-highlight-color`, etc.) that `MatugenFox` already updates live every 2s.
- **Material 3 Geometry Across Chrome, Context Menus & Panels:** Styled floating pill tabs (`--m3-radius-pill`), pill URL bar with a `2px` primary focus ring and `20px` elevated dropdown card, and `16px` rounded floating `menupopup`/`panel` cards (targeting Firefox's `--panel-*` tokens + `menupopup::part(content)` so rounded corners don't clip behind square outer boxes). Right-click menu items (`menuitem`/`menu`) and the `#context-navigation` Back/Forward/Reload/Bookmark pill row highlight with a filled Matugen primary accent pill (`--m3-primary` / `--m3-on-primary`), matching Rofi and GTK menus.
- **Cohesive New Tab & GTK Menus:** `config/firefox/userContent.css` styles `about:newtab`, `about:home`, and `about:privatebrowsing` (pill search bar, `20px` rounded shortcut tiles/cards) by `@import`ing `matugen-colors.css` (symlinked to `~/.config/matugen/generated/firefox_websites.css`). `config/matugen/templates/colors-gtk.css` was updated with matching `16px` rounded menus/popovers and `12px` pill hover states so GTK dialogs/menus match Firefox.
- **Home Manager Owns the Active `firefox` Binary:** `which firefox` resolves to `/etc/profiles/per-user/smalldog/bin/firefox` (built by `home.nix`'s `programs.firefox`), not NixOS's system-level `programs.firefox`. Enabling `toolkit.legacyUserProfileCustomizations.stylesheets` and `svg.context-properties.content.enabled` via `programs.firefox.policies.Preferences` (`Status = "default"`) in `home.nix` writes them directly into the active Firefox wrapper's `distribution/policies.json`, while out-of-store `xdg.configFile` symlinks place the CSS files into the XDG profile `~/.config/mozilla/firefox/wkv3fy19.default/chrome/`.

### Files Changed
- **`config/firefox/userChrome.css`:** Material You (M3) styling for Firefox's tab strip (floating pill tabs), toolbar, pill URL bar, `menupopup` right-click menus (`#context-navigation` + filled primary hover pills), arrow panels, findbar, and sidebar bound to MatugenFox's live theme variables.
- **`config/firefox/userContent.css`:** Material You (M3) styling for `about:newtab`, `about:home`, and `about:privatebrowsing` consuming `matugen-colors.css`.
- **`config/matugen/templates/colors-gtk.css`:** Added `16px` rounded corners, `6px` padding, `12px` pill `menuitem`/`modelbutton` hover states, and subtle dividers for GTK3/GTK4 menus and popovers.
- **`home.nix`:** Added `toolkit.legacyUserProfileCustomizations.stylesheets` and `svg.context-properties.content.enabled` to `programs.firefox.policies.Preferences`, and out-of-store symlinked `userChrome.css`, `userContent.css`, and `matugen-colors.css` into `~/.config/mozilla/firefox/wkv3fy19.default/chrome/`.

---

## Part 22: Declarative Steam Ricing with Millennium & Matugen (`Material-Theme`)

### Design Philosophy & Decisions
- **First-Party `pkgs.steamWithMillennium` Over External Flakes:** Locked `nixpkgs` already ships `pkgs.millennium` (`v3.6.3`) and `pkgs.steamWithMillennium`, which wraps Steam's FHS sandbox to symlink `libmillennium_bootstrap_x64.so` into `~/.local/share/Steam/steamrt64/libXtst.so.6` and expose `libmillennium_x64.so`. Setting `programs.steam.package = pkgs.steamWithMillennium;` in `units-nix/gaming.nix` avoids adding external flake inputs.
- **Declarative `kuska1/Material-Theme` with Writable `matugen.css`:** `home.nix` builds `material-theme-steam` (`kuska1/Material-Theme` `v1.5.22`, pinned `rev = "0773d675851369f1bae2277749787079f2b9cea8"`), strips the bundled static `css/main/colors/matugen.css`, and installs it via `xdg.dataFile."Steam/millennium/themes/Material-Theme"` with `recursive = true`. This creates real directories under `~/.local/share/Steam/millennium/themes/Material-Theme/` (Millennium `>=3.0.0`'s theme path, replacing legacy `steamui/skins/`) with `/nix/store` symlinks for static assets while leaving `css/main/colors/matugen.css` as a normal writable file owned by `smalldog` (avoiding read-only `/nix/store` conflicts and any loopback-server symlink-escape issues).
- **Zero-Restart Live `themeswitch` Hot-Reload:** `config/matugen/templates/steam-millennium.css` emits all Material 3 `--md-sys-color-*` tokens in `rgb(r, g, b)` format directly to `~/.local/share/Steam/millennium/themes/Material-Theme/css/main/colors/matugen.css`. When **Style → Color → Matugen** is selected in Steam's Millennium settings, `Material-Theme`'s `js/main/colors/matugen.js` polls `https://millennium.host/v1/themes/Material-Theme/css/main/colors/matugen.css` every 1.5s (`cache: 'no-store'`), updating Steam live with zero restart.
- **Unmanaged Runtime Millennium Config:** `~/.config/millennium/config.json` is intentionally left writable by Millennium (not managed by Home Manager) so appearance toggles (`Dark`/`OLED`, fonts, bottom bar, privacy) and optional plugins (e.g. ProtonDB, SteamGridDB) can be changed directly in Steam without rebuilds.

### Files Changed
- **`units-nix/gaming.nix`:** Set `programs.steam.package = pkgs.steamWithMillennium;`.
- **`home.nix`:** Added `material-theme-steam` derivation (`kuska1/Material-Theme` `v1.5.22`, stripping `css/main/colors/matugen.css`) and `xdg.dataFile."Steam/millennium/themes/Material-Theme"` (`recursive = true`).
- **`config/matugen/templates/steam-millennium.css`:** Matugen 4.2.0 template emitting `--md-sys-color-*` `rgb(...)` tokens for `Material-Theme`.
- **`config/matugen/config.toml`:** Added `[templates.steam_millennium]` outputting to `~/.local/share/Steam/millennium/themes/Material-Theme/css/main/colors/matugen.css`.
- **`scripts/theme-switch.sh`:** Added `==> Updating Steam (Millennium)...` status step (no restart needed).

---

## Part 23: Unified 75% Frosted Glass Opacity (`st`, Rofi, Dunst)

### Design Philosophy & Decisions
- **Why 88% (`e0`) Felt Visually Invisible:** With `picom`'s `dual_kawase` at `blur-strength = 7`, an 88% opaque dark surface only lets 12% of an already heavily diffused backdrop through, making Rofi and Dunst appear nearly solid over dark apps or low-contrast wallpaper regions.
- **Unified 75% (`0.75` / `bf`) Across `st`, Rofi & Dunst:** Lowering all three to **75% background opacity** makes the frosted glass immediately legible while keeping monospace terminal text, ANSI colors, and notification typography sharp even over bright wallpaper areas. Layered glass (Dunst over `st`) remains cleanly separated via Material 3 tonal elevation (`surface` on `st` < `surface_container` on Rofi < `surface_container_high` on Dunst + `1px` `outline_variant` border). `st` retains `Ctrl+Shift+O` / `Ctrl+Shift+P` (`changealpha` ±`0.05`) for per-window overrides.
- **`Xvfb :99` Rofi Visual Quirk vs. Real Intel Xorg:** In headless `Xvfb :99`, Rofi's `transparency: "real"` selects a BGRX depth-32 visual (`0x21e`, `RGBA8880` with no alpha mask) that `picom` binds with `rgba 0` (rendering opaque + R/B-swapped in `Xvfb`), whereas real Intel Xorg on `DISPLAY=:0` exposes true `ARGB8888` depth-32 visuals (`0xff0000, 0xff00, 0xff`) so `dual_kawase` blur composites normally.

### Files Changed
- **`config/st/config.h`:** Changed `float alpha = 0.95;` → `float alpha = 0.75;`.
- **`config/matugen/templates/rofi-colors.rasi`:** Changed `surface-container-glass` suffix from `e0` → `bf` (`75%`, inherited by main Rofi and all applets).
- **`config/matugen/templates/dunstrc` & `config/dunst/dunstrc`:** Changed card `background` alpha suffixes from `e0` → `bf` (`[urgency_low]`, `[urgency_normal]`, `[urgency_critical]`, `[volume]`, `[brightness]`, `[opacity]`).

---

## Part 24: YouTube Music Desktop Integration (`wnpcli`, `WebNowPlaying`, Rofi Media Applet, Dunst & OXWM Bar)

### Design Philosophy & Decisions
- **Why `wnpcli` + Signed AMO `WebNowPlaying` + `Violentmonkey` (Instead of Pure `playerctl`):** Firefox's native MPRIS (`org.mpris.MediaPlayer2.firefox.instance_*`) has two hard limitations: (1) it does **not** implement `LoopStatus` or `Shuffle`, and (2) it exposes a single shared MPRIS player per browser process, so opening a `youtube.com` tab steals `playerctl` control from `music.youtube.com`. Release `pkgs.firefox` also rejects unsigned extensions even via `policies.json`. Installing signed AMO **WebNowPlaying** (`{64b2c525-24ed-4c05-aed1-95ff9e6cef70}`, v3.1.0) + **Violentmonkey** (`{aecec67f-0d10-4fa7-b7c7-609a2db280cf}`) declaratively in `home.nix` and pairing them with the lightweight C daemon **`wnpcli`** (`github:keifufu/WebNowPlaying-CLI`, `v3.0.0-alpha.6`, ~2.8 MB RAM on `127.0.0.1:5468`) exposes per-tab web players (`name = "YouTube Music"` vs `name = "YouTube"`) with full playback, repeat, and shuffle control.
- **Userscript Shim (`scripts/ytm-wnp-fix.user.js`, v2.0) for 2026 YouTube Music + `wnpcli` Quirks:** `WebNowPlaying 3.1.0` and `wnpcli v3.0.0-alpha.6` each have specific breakages on 2026 YouTube Music that `ytm-wnp-fix.user.js` resolves cleanly on `https://music.youtube.com/*` without modifying the signed XPI:
  1. **Restored `playerApi`:** 2026 YouTube Music removed `ytmusic-player-bar.playerApi` (the API now lives on `#movie_player`). Defining a `bar.playerApi` getter returning `#movie_player` (and `mp.isReady = () => true`) lets `WebNowPlaying` detect and activate on YouTube Music.
  2. **Working Loop (`events.setRepeat`):** `wnpcli v3.0.0-alpha.6`'s `toggle-repeat` always sends `setRepeat(1)` (`NONE`) over WebSocket (and `set-repeat` is unparsed), causing `WebNowPlaying` to no-op when already `NONE`; additionally, `.repeat` wrappers require clicking the inner `<button>`. Patching `window._wnp.YouTubeMusic.events.setRepeat` directly to click `ytmusic-player-bar .repeat button` once per call cleanly cycles `NONE → ALL → ONE → NONE` in sync with `wnpcli`.
  3. **Live Boolean Shuffle (`info.shuffle` + `events.setShuffle`):** `WebNowPlaying 3.1.0` hardcoded `info.shuffle: () => false`, whereas 2026 YouTube Music exposes a real toggleable `shuffle-on` attribute on `ytmusic-player-bar`. Patching `window._wnp.YouTubeMusic.info.shuffle` to read `bar.hasAttribute('shuffle-on')` and `events.setShuffle` to click `ytmusic-player-bar .shuffle button` only when target differs gives real `Shuffle (On)` / `Shuffle (Off)` state in both notifications and `rofi-music.sh`.
- **Complete `youtube.com` Isolation Across Controls, Notifications, Bar & Applets:**
  - `media-notify`, `rofi-music.sh`, `media-status.sh`, and `rofi-control-center.sh` all resolve the `wnpcli` player matching **`platform == "web"` AND `name == "YouTube Music"`** by numeric index (`0..7`, avoiding whitespace splitting on `"YouTube Music0"`) first — so `play-pause`, `next`, `prev`, `stop`, `loop`, `shuffle`, and `status` always target YouTube Music even when a `youtube.com` tab is actively playing or focused.
  - When YouTube Music is not open, every script checks `playerctl`'s `playerName` and `xesam:url` and **ignores Firefox whenever `xesam:url != https://music.youtube.com/*`**, while still allowing native MPRIS players (e.g., `mpv`) to work as fallback.
  - `music-notify-daemon` (`systemd.user.services.music-notify`) runs event-driven `playerctl --follow` (0% idle CPU), caches album art in `~/.cache/music-notify/cover.img`, skips non-`music.youtube.com` Firefox URLs, and sends stacked `[media]` M3 Dunst cards (`stack_tag = media`, `75%` `surface_container_high` frosted glass) on track change and play/pause.
- **Cohesive `Super+Alt` Media Shortcuts + Hardware Keys:** Grouped all media bindings under `Super+Alt` (`Space` play/pause, `Left`/`Right` prev/next, `L` loop, `S` shuffle, `M` Rofi Media applet — plus `Super+M` and hardware `XF86Audio{Play,Pause,Next,Prev,Stop}`), all invoking `media-notify`.

### Files Changed
- **`flake.nix` & `flake.lock`:** Added `wnpcli` flake input (`github:keifufu/WebNowPlaying-CLI`, `nixpkgs.follows`).
- **`home.nix`:** Imported `inputs.wnpcli.homeManagerModules.wnpcli`; enabled `pkgs.playerctl`, `services.playerctld`, and `programs.wnpcli` (+ `service.enable = true`); enabled Firefox `media.hardwaremediakeys.enabled` and force-installed signed AMO `WebNowPlaying` + `Violentmonkey` via `programs.firefox.policies.ExtensionSettings`.
- **`scripts/notify.nix`:** Added `media-notify` (`play-pause|next|prev|stop|loop|shuffle|status`, YTM-first via `wnpcli` with non-YTM Firefox blocking) and event-driven `music-notify-daemon` + `systemd.user.services.music-notify` (with `pkgs.dunst` in `runtimeInputs`).
- **`scripts/ytm-wnp-fix.user.js`:** Violentmonkey userscript (v2.0) restoring `ytmusic-player-bar.playerApi`, exposing live `shuffle-on` via `window._wnp.YouTubeMusic.info.shuffle`, and fixing `setRepeat`/`setShuffle` inner-button clicks.
- **`scripts/rofi-applets/rofi-music.sh` & `scripts/rofi-applets/rofi-control-center.sh` & `config/rofi/applets/themes/popover-grid.rasi`:** Added single-click M3 Media applet (displaying live `Loop (Off/All/One)` and `Shuffle (On/Off)`, routing controls via `media-notify`), added `Media (Playing/Paused)` tile to Control Center, and bumped `popover-grid.rasi` `listview.lines` from `4` → `5`.
- **`scripts/media-status.sh`, `config/oxwm/config.lua`, `config/oxwm/keybinds/keys.lua`:** Added compact clickable OXWM bar now-playing block (`interval = 2`, 28-char truncation, opens `rofi-music.sh` on click) and cohesive `Super+Alt+*` + `XF86Audio*` media keybinds.
- **`config/matugen/templates/dunstrc` & `config/dunst/dunstrc`:** Added `[media]` rule (`stack_tag = media`, `75%` `surface_container_high` `#...bf`, `timeout = 4`).

---

## Part 25: Declarative `Strata v0.2.28` Local LLM Stack Running `Qwen4-35B-A3B` Heretic v2 `UD-IQ4_XS` (`200K` Context + CPU Vision + Open WebUI & Koharu)

### Design Philosophy & Decisions
- **Why `OS-Software/Qwen4-35B-A3B-Uncensored-Heretic-v2-GGUF` (`UD-IQ4_XS`) on `Strata v0.2.28`:**
  - Stock `Qwen4-35B-A3B` has ~97–99% refusal on mature/sensitive prompts (breaking seinen/action/mature manga translation in Koharu), while other early Qwen 4 abliterations (`synthetic0x` V1) left Japanese and `<think>` refusals intact without a GGUF LoRA (unsupported by Strata). `OS-Software` Heretic v2 is fitted specifically on **Japanese + English** prompts (refusals: `206/208 → 17/208` non-think, `50/50 → 3/47` thinking-on; KL `0.0565` JA / `0.0704` EN; `93.9%` HumanEval) and ships in Unsloth's 2-file UD split (`00001` trunk + `00002` 10.7 GiB PLE n-gram table) plus `mmproj-Qwen4-35B-A3B-BF16.gguf` (861 MiB).
  - Prebuilt **`Strata v0.2.28`** (`strata-q4-lite 0.1.75.1` CUDA 13 + `strata-control 0.1.75.2`) runs Unsloth UD GGUF builds on its `qwen4exp` engine (`strata`) with native vision (`--vision` + `strata-vision`) and NVMe-streamed PLE (`--ple-gguf`), avoiding source builds and keeping total disk usage at **31 GiB** under `~/.local/share/strata/models/qwen4-35b-a3b-heretic-v2/` (the old 23 GiB Qwen 3.6 cache and duplicate unsplit `00001` shard were deleted post-verification; Koharu's 5.8 GiB `Qwen3-VL-8B-Instruct-GGUF` remains as a lightweight local fallback).
- **200K Context & Hard ≤26 GB RAM Envelope (RTX 5060 8 GB VRAM / 30.8 GiB RAM):**
  - `Qwen4-35B-A3B` has 30 linear Gated DeltaNet layers and only 10 sparse attention layers, so `--max-context 204800 --kv q4_0 --kv-grow` keeps KV VRAM minimal while leaving maximum GPU memory for hot MoE experts (~66% cache hit, **70–77 tok/s** decode on RTX 5060 Laptop).
  - `--ram-keep-gib 5` guarantees at least 5 GiB of free RAM (`≤ 25.8 GiB` used out of `30.8 GiB`). Verified live under full text + vision load: **23 GiB total system RAM used** (`strata-host` 20.2 GiB + `strata-vision` 1.0 GiB), **7140 / 8151 MiB VRAM**.
- **Prepared Trunk & AVX2 Native Pack:**
  - Unsloth's `00001-of-00002.gguf` uses llama.cpp's 41-block merged-tensor layout. `tools/qwen4_split_gguf.py` produces the 40-layer trunk (`qwen4-heretic-v2-ud-iq4_xs-trunk40.gguf`, 19 GiB), `tools/iq_pack.py --compat-bf16` builds the 773 MiB `pack/` (`native_experts.txt` for AVX2 CPUs + `pack/tokenizer/` with `pre = qwen4`), and `qwen4_family.write_uniform_profile` creates `expert-profile-40x256.bin` (81 KiB).
- **Zero-VRAM Elastic CPU Vision & Shared OpenAI Endpoint:**
  - `strataConfig` enables `--vision` + elastic CPU `strata-vision` (`gpu = false`, `elastic = true`, `max_tokens = 512`) so text-only agent sessions pay zero vision overhead while image requests (Open WebUI or Koharu pointing its OpenAI-compatible custom endpoint to `http://127.0.0.1:8081/v1`) work seamlessly.
- **Declarative NixOS Packaging & Zero Boot-Time dGPU Pinning:**
  - `strata-q4-lite` is packaged with `autoPatchelfHook` + `addDriverRunpath` on **both** the executables (`strata`, `strata-q4-lite`, `strata-vision`) **and** bundled CUDA 13 libraries (`libcudart.so.13`, `libcublas.so.13`, `libcublasLt.so.13`), paired with `LD_LIBRARY_PATH=/run/opengl-driver/lib`.
  - `strata-control` (`0.1.75.2`) runs via Nixpkgs `python312.withPackages` (`jinja2`, `numpy`, `pillow`, `psutil`, `pyyaml`, `regex`, `requests`, `tqdm`, `zstandard`).
  - `systemd.services.strata` runs on-demand (`wantedBy = []`, matching `ollama`/`open-webui`) as `smalldog:users` and is stopped automatically by `battery-mode` in `units-nix/power.nix`. Open WebUI (`:8080`) sets `ENABLE_PERSISTENT_CONFIG = "False"` and `OPENAI_API_BASE_URL = "http://127.0.0.1:8081/v1"` to expose the single `qwen4-35b-a3b-heretic-v2` model.

### Files Changed
- **`units-nix/ai.nix`:** Packaged `strata-q4-lite` (`0.1.75.1`, CUDA 13) and `strata-control` (`0.1.75.2`, adding `zstandard`); updated on-demand `systemd.services.strata` (`127.0.0.1:8081`, `qwen4exp_q4_lite`, `model_name = "qwen4-35b-a3b-heretic-v2"`, `--pack`/`--native`/`--native-dense-gguf`/`--ple-gguf`/`--expert-profile`/`--expert-cache auto`/`--vram-reserve-mib 512`/`--max-context 204800`/`--kv q4_0`/`--kv-grow`/`--ram-keep-gib 5`/`--spec 2`/`--prefill auto`/`--vision`, elastic CPU `strata-vision`); kept `services.open-webui` wired to `http://127.0.0.1:8081/v1`.
- **`units-nix/power.nix`:** Keeps `strata.service` and `open-webui.service` in `battery-mode`'s `systemctl --no-block stop` list.

---

## Part 26: Antigravity CLI (`agy`) & `st` Terminal Desktop Notifications + Audible Chime

### Design Philosophy & Decisions
- **Why `st` OSC 9 / OSC 777 Support (Instead of `agy` Hooks):** `~/.gemini/antigravity-cli/settings.json` already enables `"notifications": true`, which makes `agy` emit standard **OSC 9** desktop notification sequences (`\a\x1b]9;<message>\a`) specifically when a turn finishes or when the UI awaits user permission/input. (`hooks.json`'s `PreToolUse` cannot distinguish auto-approved tools from permission prompts.) Because `st` (`st-flexipatch`) had no `case 9:` (or `case 777:`) handler in `strhandle()`, those sequences were silently dropped. Adding native OSC 9 and OSC 777 support directly to `config/st/st.c` (without finalizing `st-flexipatch`) fixes `agy` notifications accurately and works universally for any CLI tool emitting OSC 9/777.
- **Safe Non-Blocking Dispatch & ConEmu Progress Filtering:**
  - `tnotify()` in `config/st/st.c` uses `fork()` + `execvp("notify-send", ...)` with `--` before the summary/body (zero shell injection risk, non-blocking, and automatically reaped by `st`'s existing `waitpid(-1, ..., WNOHANG)` in `sigchld()`).
  - `st.c` caches the active OSC 0/2 window title in `curtitle` (defaulting to `"Terminal"`) so OSC 9 cards display the app/window title as the bold header with the `utilities-terminal` icon (`-a st -i utilities-terminal`).
  - `case 9:` explicitly ignores ConEmu OSC 9 subcommands (such as `agy`'s `9;4;...` progress bar updates) while rejoining any semicolons inside real notification text.
- **Crisp Audible Chime Over Background Audio (`dunst-terminal-chime`):**
  - Dunst's `[terminal]` rule (`appname = st`, `timeout = 6`) invokes `/run/current-system/sw/bin/dunst-terminal-chime` (`units-nix/desktop.nix`), which plays `sound-theme-freedesktop`'s `complete.oga` via `mpv --no-config --no-video --really-quiet --volume=160` in the background.
  - Using `mpv` instead of `pw-play` is intentional: `pw-play` clamps `--volume` at `1.0`, making system sounds inaudible when YouTube/music is playing, whereas `mpv --volume=160` applies real >100% software gain while still respecting system mute/volume.

### Files Changed
- **`config/st/st.c`:** Added `curtitle` caching on OSC 0/2, `tnotify()` (`fork()` + `execvp("notify-send", ...)`), `case 9:` (OSC 9 notifications with ConEmu `9;1..9` subcommand filtering), and `case 777:` (`OSC 777;notify;title;body`).
- **`units-nix/desktop.nix`:** Added `dunst-terminal-chime` (`pkgs.writeShellApplication` playing `complete.oga` via `mpv --volume=160`) to `environment.systemPackages`.
- **`config/matugen/templates/dunstrc` & `config/dunst/dunstrc`:** Added `[terminal]` rule (`appname = st`, `timeout = 6`, `script = /run/current-system/sw/bin/dunst-terminal-chime`).

---

## Part 27: Obsidian `1.15.1` Electron 43 Pin (Stuck Indexing & Internal PDF Viewer Fix)

### Design Philosophy & Decisions
- **Why Pin `obsidian` to `electron_43` (Instead of Flatpak/AppImage or Patching `.asar`):**
  - Nixpkgs's `obsidian` (`1.15.1`) strips upstream's bundled Electron (`43.8.9`) and wraps `app.asar` with Nixpkgs's generic default `pkgs.electron` (currently **`45.4.1`**).
  - On Electron 45, `session.defaultSession.webRequest.onBeforeRequest` passes `details.frame === undefined` for requests originating from **Web Workers**. Obsidian `1.15.1`'s `app://*/*` filter (`main.js:76:1098`) unconditionally reads `details.frame.origin`, throwing `Uncaught Exception TypeError: Cannot read properties of undefined (reading 'origin')` before invoking its `callback({ cancel })`.
  - That single uncaught exception leaves every `app://` worker request hanging forever—breaking both vault indexing (indexing worker) and Obsidian's built-in PDF.js viewer (PDF worker).
  - Overriding `(obsidian.override { electron = electron_43; })` in `home.nix` keeps Obsidian 100% declarative in Nixpkgs on Electron `43.8.12` (matching upstream `43.8.9`), preserving all existing Matugen snippet theming, `oxwm` window rules, and `~/.config/obsidian/` state without introducing Flatpak or manual `.asar` patches.

### Files Changed
- **`home.nix`:** Replaced plain `obsidian` with `(obsidian.override { electron = electron_43; })` in `home.packages`.

---

## Part 28: System-Wide `nvim` Default Editor (`EDITOR` & `VISUAL`)

### Design Philosophy & Decisions
- **Why NixOS Defaulted to `nano` (Even With `nvim` Aliases & Yazi/MIME Overrides):**
  - NixOS enables `programs.nano.enable` (`default = true`) and `programs.nano.defaultEditor` (`default = cfg.enable`), which exports `EDITOR="nano"` into `/etc/set-environment`, while `$VISUAL` was unset.
  - Because `home.nix` only aliased `vi`/`vim` in Zsh, `config/yazi/yazi.toml` only overrode Yazi's `[opener].edit`, and `xdg-mime` only covered GUI `text/plain` (`nvim.desktop`), CLI tools that consult `$VISUAL`/`$EDITOR` (including `agy`, `git`, and `sudoedit`) still launched `nano`.
- **Why Avoid NixOS `programs.neovim = { enable = true; defaultEditor = true; }`:**
  - NixOS's `programs.neovim` module wraps `neovim` with `-u /nix/store/...-vimrc` and stops loading `~/.config/nvim/init.{vim,lua}` by default, which would break the Home Manager-symlinked Lua/Lazy config in `config/nvim/`.
  - Instead, setting `programs.nano.defaultEditor = false;` + `environment.variables = { EDITOR = "nvim"; VISUAL = "nvim"; };` + adding `neovim` to `environment.systemPackages` in `configuration.nix` (and mirroring `EDITOR`/`VISUAL` in `home.nix`'s `home.sessionVariables`) updates both `/etc/set-environment` and `hm-session-vars.sh`, keeps `nano` installed as a fallback, and exposes the exact same `pkgs.neovim` derivation system-wide (`root`/`sudoedit`/TTYs) while preserving `~/.config/nvim/init.lua`.

### Files Changed
- **`configuration.nix`:** Set `programs.nano.defaultEditor = false;`, `environment.variables = { EDITOR = "nvim"; VISUAL = "nvim"; };`, and added `neovim` to `environment.systemPackages`.
- **`home.nix`:** Added `EDITOR = "nvim";` and `VISUAL = "nvim";` to `home.sessionVariables`.

---

## Part 29: On-Demand `agy acp` WebSocket Bridge for Agmente iOS (`agy-acp.service`)

### Design Philosophy & Decisions
- **Why `@rebornix/stdio-to-ws` as a `systemd.user` Service (`home.nix`):**
  - `agy acp` is a `stdio`-only JSON-RPC 2.0 server, whereas **Agmente on iOS** connects over WebSockets (`ws://` or `wss://`) using `@rebornix/stdio-to-ws`.
  - Running `agy-acp.service` as an on-demand `systemd.user` service in `home.nix` (no `Install.WantedBy`, matching `antigravity-cli-daemon.service`) gives `agy acp` native access to `smalldog`'s `~/.gemini/antigravity-cli/` auth state and full user `$PATH`, requires **zero `sudo` rules** to toggle, and isolates bridged `agy acp` child processes inside the service's cgroup so stopping the service reaps remote sessions cleanly without touching local desktop `agy acp` sessions.
  - Passing `--persist --grace-period 604800` (7 days) keeps active ACP sessions alive across iOS sleep/network drops.
- **Tailscale-Only Exposure (`ws://`) Without Opening Public Firewall Ports:**
  - `stdio-to-ws` listens on port `8765`, which is **not** added to `networking.firewall.allowedTCPPorts`. Because `tailscale0` is in `networking.firewall.trustedInterfaces` (`units-nix/networking.nix`), Agmente reaches `ws://<tailscale-ip>:8765` directly over Tailscale's WireGuard-encrypted tunnel while port `8765` stays completely blocked on public Wi-Fi (e.g., UBCO Secure).
- **Unified Battery Shutdown & Toggle Surfaces:**
  - `battery-mode.service` (`units-nix/power.nix`) stops `agy-acp.service` alongside `antigravity-cli-daemon.service` via `systemctl --machine=smalldog@.host --user --no-block stop`; `ac-mode.service` leaves it off until manually started.
  - Toggled via `acp-start`/`acp-stop` and `remote-start`/`remote-stop` (`home.nix`), `rofi-power.sh`, and `rofi-wifi.sh`.

### Files Changed
- **`home.nix`:** Added on-demand `systemd.user.services.agy-acp` (`npx --yes @rebornix/stdio-to-ws@0.2.0 --persist --grace-period 604800 --port 8765 "<agy> acp"`), plus `acp-start`/`acp-stop` aliases and `agy-acp.service` in `remote-start`/`remote-stop`.
- **`units-nix/power.nix`:** Added `agy-acp.service` to `battery-mode.service`'s user-unit stop list alongside `antigravity-cli-daemon.service`.
- **`scripts/rofi-applets/rofi-power.sh` & `scripts/rofi-applets/rofi-wifi.sh`:** Added live `AGY ACP` `[ON]`/`[OFF]` badges (including `ACP:` in the Network header pill) and single-click `systemctl --user start|stop agy-acp.service` toggles.

---

## Part 30: Declarative Neovim Plugins (`pkgs.wrapNeovim`), HTML/Web Tooling & Jekyll Live-Reload Commands

### Design Philosophy & Decisions
- **Declarative Plugins + Live-Editable Lua (`pkgs.wrapNeovim` + `mkOutOfStoreSymlink`):**
  - Replaced the unpinned imperative Git-cloning manager (`config/nvim/lua/manage.lua` + `lua/plugin-list.lua` cloning into `~/.local/share/nvim/plugins/`) with `pkgs.wrapNeovim pkgs.neovim-unwrapped` in `modules/neovim.nix`, removing the duplicate unwrapped `neovim` from `configuration.nix`.
  - Unlike NixOS `programs.neovim` (with `customRC`/`initLua`) or `nixvim`, `pkgs.wrapNeovim` without `customRC` only injects `/nix/store` plugins into Neovim's `packpath` (`pack/myNeovimPackages/start/*`) while leaving `~/.config/nvim` untouched (`mkOutOfStoreSymlink` in `home.nix`). Lua edits still apply immediately without `nrs`, while plugin additions/removals/rollbacks are 100% declarative and atomic via `flake.lock` + NixOS generations with zero orphan directories.
  - All Nixpkgs-packaged plugins come directly from `pkgs.vimPlugins`; only the 2 non-Nixpkgs plugins (`Senal-D-A-Gunaratna/matugen.nvim`, `captbaritone/better-indent-support-for-php-with-html`) are pinned via `pkgs.vimUtils.buildVimPlugin` + `pkgs.fetchFromGitHub`.
- **Jekyll Live-Reload Commands Over Static Preview Plugins (`config/nvim/plugin/jekyll.lua`):**
  - `~/liljacuuzi.github.io/` is a Jekyll + Minimal Mistakes (`mmistakes/minimal-mistakes@4.28.1`) site using YAML front matter and Liquid tags (`{% include ... %}`), which static Neovim previewers like `live-preview.nvim` cannot render.
  - Adding `pkgs.ruby` (matching `vendor/bundle/ruby/3.4.0`) to `modules/neovim.nix` and native user commands (`:JekyllPreview [port]`, `:JekyllStop`, `:JekyllStatus`, `:JekyllLogs`) in `config/nvim/plugin/jekyll.lua` runs `bundle exec jekyll serve --livereload` in a background Neovim job, opens Firefox when ready, auto-reloads on `:w`, and cleans up on `VimLeavePre`.
- **Zero-Overlap HTML/Web Tooling:**
  - `vscode-langservers-extracted` (`html`, `cssls`, `jsonls`) + `emmet-language-server` (chosen over `emmet-vim` to integrate directly with `nvim-cmp` via native `vim.lsp.config`).
  - `nvim-ts-autotag` + Nixpkgs Tree-sitter grammars (`html`, `css`, `markdown`) for HTML tag auto-close/rename, paired with `nvim-autopairs` (chosen over `mini.pairs` for official `nvim-cmp` `confirm_done` integration) for quotes/brackets.
  - `conform.nvim` + `prettierd` (chosen over plain `prettier` for daemonized speed) owns formatting on save and `<F3>` for web/markdown/yaml filetypes; those filetypes are excluded from `plugin/lsp.lua`'s `BufWritePre` hook (and `html` sets `provideFormatter = false`) to prevent double-formatting.

### Files Changed
- **`modules/neovim.nix`:** Replaced plain `neovim` with `pkgs.wrapNeovim pkgs.neovim-unwrapped` (19 plugins + `html`/`css`/`markdown` Tree-sitter grammars, including `buildVimPlugin` pins for `matugen-nvim` and `better-indent-support-for-php-with-html`), and added `vscode-langservers-extracted`, `emmet-language-server`, `prettierd`, and `ruby`.
- **`configuration.nix`:** Removed duplicate unwrapped `neovim` from `environment.systemPackages` (keeping `vim` as root fallback and `EDITOR`/`VISUAL = "nvim"`).
- **`config/nvim/init.lua`:** Removed `require("manage").setup()`. Deleted `config/nvim/lua/manage.lua`, `config/nvim/lua/plugin-list.lua`, and `~/.local/share/nvim/plugins/`.
- **`config/nvim/plugin/lsp.lua`:** Added `html` and `emmet_language_server` configs and excluded web/markdown/yaml filetypes from `BufWritePre` LSP auto-formatting.
- **`config/nvim/after/plugin/web.lua`:** Configured `nvim-ts-autotag`, `nvim-autopairs` (wired into `nvim-cmp`), and `conform.nvim` (`prettierd` + `<F3>` fallback).
- **`config/nvim/plugin/jekyll.lua` & `config/nvim/plugin/jekyll_taint_shim.rb`:** Added `:JekyllPreview`, `:JekyllStop`, `:JekyllStatus`, and `:JekyllLogs` commands (launching `firefox` on ready and injecting a Ruby 3.2+ `Object#tainted?` + `Pathutil` kwargs shim via `RUBYOPT` for GitHub Pages' `jekyll 3.9.0` / `liquid 4.0.3` / `pathutil 0.16.2` on Ruby 3.4).

---

## Part 31: Rofi Clipboard Applet Clear Fix (`greenclip` Daemon Restart, Image Wipe & Declarative `greenclip.toml`)

### Design Philosophy & Decisions
- **Why Bare `greenclip clear` Fails (`erebe/greenclip` v4.3.1 Architecture):**
  - `greenclip clear` only executes `storeHistory mempty`, truncating `~/.cache/greenclip.history` to 8 bytes. It does **not** notify the running `greenclip daemon`, does **not** delete cached images in `/tmp/greenclip/`, and does **not** clear active X11 selections.
  - Because `greenclip daemon` loads `~/.cache/greenclip.history` into RAM once at startup (`innerloop`) and never re-reads it, leaving the daemon running caused two bugs: (1) re-copying the pre-clear item hit `selection == lastSel` / `history[0] == selection` and skipped `storeHistory`, leaving disk history empty so the copy never appeared in Rofi; (2) copying any *different* item flushed the daemon's entire stale in-memory history back to disk, resurrecting cleared entries.
  - Meanwhile, `rofi-clipboard.sh` scanned `/tmp/greenclip/` directly for `"Copied Images Grid (N)"`, so undeleted image files lingered until reboot.
- **Clean 4-Step `clear_history()` Sequence & Declarative `greenclip.toml`:**
  - `clear_history()` in `scripts/rofi-applets/rofi-clipboard.sh` (used by both `--clear` and the menu's clear row) stops `greenclip.service`, runs `greenclip clear` + deletes `~/.cache/greenclip.history` and all `.png`/`.jpeg`/`.jpg`/`.bmp` files in `/tmp/greenclip`, clears X11 `CLIPBOARD` and `PRIMARY` via `xclip -selection <sel> -i </dev/null >/dev/null 2>&1` (so `greenclip`'s `getSelection` sees `mempty` → `Nothing` on startup and nothing boomerangs back), and restarts `greenclip.service` with clean RAM state.
  - Moved `~/.config/greenclip.toml` into `config/greenclip.toml` symlinked via `home.nix` with `static_history = []`, removing `greenclip`'s auto-generated v4.1 upgrade notice that previously persisted in `greenclip print` even when empty.
  - Fixed `rofi-clipboard.sh`'s image-row parser from `^image/png[[:space:]]+([-0-9]+)$` to `^image/(png|jpeg|bmp)[[:space:]].*[[:space:]](-?[0-9]+)$` (matching upstream `toRofiStr` `"image/<ext> <appName> <hash>"`) and added `img_mime()` so titled-window copies and JPEG/BMP images preview and copy cleanly.

### Files Changed
- **`scripts/rofi-applets/rofi-clipboard.sh`:** Added `clear_history()` (stop daemon → wipe history & `/tmp/greenclip/*` → clear X11 `CLIPBOARD`/`PRIMARY` → restart daemon), added `img_mime()`, and updated regex/grid handling for `.png`/`.jpeg`/`.bmp` and non-empty `appName`.
- **`config/greenclip.toml` *(new)* & `home.nix`:** Added declarative `greenclip.toml` with `static_history = []` and registered `"greenclip.toml" = "greenclip.toml"` in `home.nix`'s `configs` symlink map.

---

## Part 32: Declarative Browserbase `browse` CLI (`modules/browse.nix`) & `chrome-debug` Alias for Antigravity CLI

### Design Philosophy & Decisions
- **Why `browse` Needed Packaging on NixOS:**
  - The installed `agy` CLI `browse` plugin (`~/.gemini/config/plugins/browse/`) requires the Browserbase `browse` CLI (`npm` package `browse`, Node `>=22.18.0`) plus Chrome/Chromium for `--local` sessions. While `pkgs.google-chrome` (`home.nix`) and `pkgs.nodejs` `v24.22.3` (`modules/neovim.nix`) were already present, `browse` is not in Nixpkgs and `npm prefix -g` points to the read-only `/nix/store/...-nodejs-slim-*`, causing the plugin's `npm install -g browse` fallback to fail and forcing slow imperative `npx -y browse` runs.
- **Self-Contained `pkgs.buildNpmPackage` Module (`modules/browse.nix`):**
  - Mirrors `modules/koharu.nix`: fetches the pinned pre-built `browse-0.12.0.tgz` tarball via `pkgs.fetchurl`, injects a committed `modules/browse-package-lock.json` in `postPatch` (since the npm tarball omits a lockfile), and builds with `dontNpmBuild = true` and `npmFlags = [ "--ignore-scripts" ]`.
  - Chosen over an `npx` wrapper (imperative `~/.npm/_npx` cache, per-call startup latency, breaks offline) and over a writable `~/.npm-global` prefix (imperative binary outside NixOS rollbacks).
  - Installs to `/etc/profiles/per-user/smalldog/bin/browse`, which is automatically on `PATH` for interactive shells, `agy`, and `agy-acp.service`, and uses user-writable `/tmp/browse-driver-1000` for daemon sockets/locks while discovering `/etc/profiles/per-user/smalldog/bin/google-chrome` automatically.
  - Scoped strictly to `--local` / `--auto-connect` mode (no `BROWSERBASE_API_KEY`); `browse skills install` is intentionally skipped because the marketplace plugin already provides the patched skill.
- **Dual `--auto-connect` Support (`chrome-debug` Alias + `local-cdp-discovery.js` TCP Fallback):**
  - Chrome 136+ (`158.0.8127.88`) silently ignores `--remote-debugging-port` on the default `~/.config/google-chrome` directory, and Chrome's `chrome://inspect/#remote-debugging` toggle disables the HTTP `/json/version` endpoint that `browse@0.12.0`'s `local-cdp-discovery.js` requires to validate `DevToolsActivePort`.
  - Both workflows now coexist cleanly:
    1. **Isolated persistent profile (`chrome-debug` in `home.nix`):** Launches `google-chrome --remote-debugging-port=9222 --remote-allow-origins=chrome-extension://eehocofokmabjeilfekfljabopnoakch --user-data-dir="$HOME/.config/google-chrome-debug"`, keeping main-profile passwords isolated while serving `/json/version` on `127.0.0.1:9222` (`--remote-allow-origins` scoped specifically to the extension origin Chrome 158 requires, avoiding `*`).
    2. **Main profile on-demand (`chrome://inspect/#remote-debugging`):** `modules/browse.nix` patches `dist/lib/driver/local-cdp-discovery.js` (`isDevToolsActivePortFresh`) via `substituteInPlace` to fall back to a `net.createConnection` TCP liveness check on `127.0.0.1:${info.port}` whenever `/json/version` returns `null`, allowing `browse --auto-connect` to discover `~/.config/google-chrome/DevToolsActivePort` without rejecting it (and without triggering Chrome's Allow dialog during `browse doctor`).
- **Chrome Browser Tool Selection (`browse` vs `browsermcp`):**
  | Tool | How It Connects | Best Used For |
  | :--- | :--- | :--- |
  | **`browse` (`--local`)** *(Primary, declarative)* | Spins up isolated headless/headed Chrome (`pkgs.google-chrome`, no extension) | Background/headless automation, parallel `--session <name>` tasks, Browse.sh skills, zero risk to personal profile/passwords. |
  | **`browse` (`--auto-connect` + `chrome-debug`)** | CDP on `127.0.0.1:9222` (`~/.config/google-chrome-debug`) | Persistent logged-in agent workflows & visible bot-check handoffs while keeping main Chrome passwords isolated. |
  | **`browse` (`--auto-connect` + `chrome://inspect/#remote-debugging`)** | `DevToolsActivePort` (one-time Allow prompt per session) | On-demand interactive actions inside the main `~/.config/google-chrome` profile without a Chrome extension. |
  | **`browsermcp`** (`~/.gemini/config/mcp_config.json`, `npx -y @browsermcp/mcp@latest`) | Browser MCP Chrome extension (no debug port) | Largely absorbed by `browse`; only prefer when using its extension-connected tab for batched multi-step commands or Playwright-style locators (`getByRole`/`getByLabel`) in fewer LLM turns. |

### Files Changed
- **`modules/browse.nix` *(new)* & `modules/browse-package-lock.json` *(new)*:** Declarative `pkgs.buildNpmPackage` derivation for `browse@0.12.0` (`dontNpmBuild = true`, `npmFlags = [ "--ignore-scripts" ]`), `postPatch` TCP liveness fallback in `dist/lib/driver/local-cdp-discovery.js`, and matching npm lockfile.
- **`home.nix`:** Added `./modules/browse.nix` to `imports` and added the `chrome-debug` Zsh alias alongside `firefox-mcp`.
- **`.gitignore`:** Added `docs/superpowers/` so local brainstorming/planning artifacts stay untracked.

---

## Part 33: Google Chrome Matugen Theming, Right-Click Menu Blur Fix & Headed Desktop/Browser Automation Workflow

### Design Philosophy & Decisions
- **Chrome UI (`BrowserThemeColor` Policy Tuned to `surface_container_high`):**
  - Exposes `/var/cache/matugen-chrome` directly as `/etc/opt/chrome/policies/managed` (`units-nix/desktop.nix`, mirroring `/var/cache/matugen-sddm`) rather than symlinking a single file inside `/etc/opt/chrome/policies/managed/`, because Linux `inotify` watches directory events and would miss writes to an out-of-directory symlink target. `scripts/theme-switch.sh` atomically swaps `matugen.json` via a temp file + `mv -f`.
  - Uses `colors.surface_container_high.default.hex` rather than raw `colors.source_color.default.hex` (which caused Chrome's GM3 engine to paint the top bar a loud saturated color), producing a dark, wallpaper-tinted Material You toolbar matching Firefox.
- **Live Website Theming (`matugen-chrome` MV3 Extension + Native Messaging Host):**
  - Mirrors `matugenfox-native` in `home.nix`: `matugen_chrome_host.py` watches `~/.config/matugen/generated/firefox_websites.css` and `~/.config/dusky_sites/*.css` (single source of truth with Firefox—no duplicated site CSS and no localhost HTTP daemon), unwraps `@-moz-document domain(...)` blocks with a brace-balanced parser, and pushes updates over stdio.
  - Because Chrome MV3 suspends idle service workers after ~30s (killing the native host and delaying `themeswitch` updates), `matugen_chrome_host.py` polls every `1.0s` and sends a `{"type": "ping"}` keepalive every `20.0s` so open YouTube, YouTube Music, and GitHub tabs hot-reload in ~1s with zero page reload.
  - `manifest.json` pins a deterministic RSA `"key"` (extension ID `cdpnbdmddbapmakcheeonlehdmgjnpop`) so `~/.config/google-chrome/NativeMessagingHosts/matugen_chrome.json` stays declaratively matched. Loaded once unpacked from `~/.local/share/matugen-chrome` (branded Chrome 158 rejects `file://` URLs in `ExtensionInstallForcelist`).
- **`picom` Chrome Right-Click Menu Blur Fix:**
  - `xprop` confirmed Chrome context menus are override-redirect windows with `_NET_WM_WINDOW_TYPE_MENU` (omitted from `units-nix/desktop.nix`'s `blur-background = false` catch-all rule, causing `picom` to apply `dual_kawase` blur to the menu's transparent drop-shadow padding). Adding `menu`, `combo`, `toolbar`, `dnd`, `splash`, and `unknown` to the non-blurred rule eliminated the halo while preserving frosted blur on `st`, `Rofi`, and `Dunst`.
- **Headed Desktop & Browser Automation Workflow (`browse` + X11/`oxwm` Manipulation):**
  - **Division of labor:** Use **`browse`** (`--local` or `--auto-connect`) for DOM/JS inspection, clicking, form fills, and headless/isolated web tasks. Pair it with **X11/`oxwm` tools** (`xdotool`, `maim`, `xprop`, `xwininfo`) whenever you need **compositor/WM-level verification** (`picom` blur, Chrome toolbar/GM3 frame, native right-click context menus, Dunst overlays, cross-app `themeswitch` visual checks) or when Chrome 144+'s `chrome://inspect/#remote-debugging` interactive Allow dialog blocks CDP attachment.
  - **Non-destructive `oxwm` tag navigation & restore:** Because `oxwm` does not expose `_NET_CURRENT_DESKTOP` / `_NET_WM_DESKTOP` and hides inactive-tag windows off-screen (`X < 0`), always:
    1. Record the currently visible foreground window ID (`X >= 0` via `xdotool search --onlyvisible` + `xdotool getwindowgeometry --shell <wid>`) before moving tags.
    2. Find the target browser window (`xdotool search --class "google-chrome"` → pick the main `2560x1600` window) and step through `xdotool key --clearmodifiers super+<1..9>` until its `X >= 0`.
    3. Perform the action/capture, then restore the user's exact starting tag by stepping `super+<1..9>` until the recorded foreground window has `X >= 0` again.
  - **Opening, testing, and cleaning up headed Chrome tabs without CDP stalls:** Launch `google-chrome "<url>" &` to open tabs directly in the running headed Chrome window (bypassing CDP Allow prompts when only visual verification is needed), capture full-frame or cropped screenshots with `maim` / `maim -g WxH+X+Y`, save/restore `~/.cache/matugen/wallpaper` around live `themeswitch` tests, and close temporary verification tabs cleanly with `xdotool windowactivate <wid>` + `xdotool key ctrl+w`.
  - **Diagnosing native X11 popups/menus:** Snapshot `xwininfo -root -children` (via `nix-shell -p xwininfo`, as `xwininfo` is not installed globally) before and after `xdotool mousemove X Y click 3`, diff with `comm -13` to isolate the popup window ID, inspect `_NET_WM_WINDOW_TYPE` / `WM_CLASS` / `_NET_WM_STATE` with `xprop -id <wid>`, screenshot with `maim`, and dismiss with `xdotool key Escape`.

### Files Changed
- **`config/matugen/templates/chrome-policy.json` *(new)*, `config/matugen/config.toml`, `scripts/theme-switch.sh`:** Generates `~/.cache/matugen/chrome-policy.json` (`BrowserThemeColor` = `surface_container_high`) and atomically syncs `/var/cache/matugen-chrome/matugen.json`.
- **`config/chrome/matugen-host/matugen_chrome_host.py` *(new)* & `test_matugen_chrome_host.py` *(new)*:** Brace-balanced `@-moz-document` parser, 1s mtime watcher + 20s MV3 keepalive heartbeat, and 4 unit tests.
- **`config/chrome/matugen-extension/{manifest.json,background.js,content.js}` *(new)* & `home.nix`:** Declarative MV3 extension (`~/.local/share/matugen-chrome`, fixed ID `cdpnbdmddbapmakcheeonlehdmgjnpop`) and native messaging host (`matugen-chrome-native` + `~/.config/google-chrome/NativeMessagingHosts/matugen_chrome.json`).
- **`units-nix/desktop.nix`:** Wired `/var/cache/matugen-chrome` → `/etc/opt/chrome/policies/managed` + activation seed, and added `menu`/`combo`/`toolbar`/`dnd`/`splash`/`unknown` to `picom`'s `blur-background = false` rule.

---

## Part 34: Dendritic `flake-parts` Migration — `modules/` Tree with `import-tree` Auto-Discovery (`8c19a445`)

### Design Philosophy & Decisions
- **Thin Root, Auto-Discovered Tree:** `flake.nix` is the sole root `.nix` file: it declares inputs and delegates everything to `inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules)`. `vic/import-tree` walks `modules/` and imports every file, skipping `_`-prefixed ones, so adding a module is a `git add` + one registration line in the host module — no `default.nix` hub to maintain and no risk of a module being loaded but unregistered (or vice versa).
- **Approach A — Feature-Unified Modules:** each domain is one `modules/features/<feature>.nix` exporting both its NixOS side (`flake.modules.nixos.<feature>`) and its Home Manager side (`flake.modules.homeManager.<feature>`) where relevant (e.g., `browsers.nix` owns Firefox/Chrome on both sides; `session.nix` is NixOS-only; `suckless.nix` is HM-only + `perSystem.devShells.suckless`). System-level and user-level config for one feature stay together, so grepping a feature finds everything.
- **No `specialArgs`/`extraSpecialArgs`:** flake `inputs` are captured lexically by each feature module's outer `{ inputs, ... }:` function (e.g., `session.nix` uses the `silentSDDM` input, `browsers.nix` fetches MatugenFox via `inputs`-derived nixpkgs tooling), so the host module passes plain `config.flake.modules.*` entries into `nixosSystem`/`home-manager.users.smalldog.imports` with zero extra plumbing.
- **Path Literals over `self + ...`:** modules reference repo files with Nix path literals (`../../config/...`, `../../scripts/...`), which copy only the referenced subtree into the store. `self + "/..."` would pin the whole ~120 MB repo (walls included) into every derivation's context, making unrelated wallpaper edits dirty `openrgb`/`dunst`/`st` rebuilds.
- **Verification-First Migration (Option 1):** a `nix eval --json` semantic manifest (system/home packages, xdg files, zsh aliases, sudo tuples, service `wantedBy`s, specialisations, session variables, Firefox policies/prefs, drv paths) is diffed against a pre-migration baseline (`/tmp/dendritic-verify.sh diff`), and a purity pass (`purity`) enforces: zero `self +` in `modules/`, zero `specialArgs`/`extraSpecialArgs`, `flake.nix` as sole root `.nix`, zero legacy `units-nix/`/`configuration.nix`/`home.nix`/`modules/_legacy/` paths, and unchanged `flake.lock` pins vs `master`. `nixos-rebuild test`-grade verification ran incrementally per extraction task on `refactor/dendritic`.
- **Sequential Qwen4 Execution:** the 10-task migration ran sequentially via `qwen-executor` on branch `refactor/dendritic` (scaffold → core/boot/graphics → hardware/power → session → browsers → desktop (+`scripts/notify.nix` absorption) → theming/gaming → networking/shell → ai → legacy cleanup), each task keeping the semantic manifest at 100% match.

### Files Changed
- **`flake.nix`:** thin `flake-parts` entry — inputs + `mkFlake { inherit inputs; } (inputs.import-tree ./modules)`; sole root `.nix` file.
- **`modules/flake/flake-parts.nix` *(new)*:** imports `flakeModules.modules` (enables the `flake.modules.*` namespace) and pins `systems = [ "x86_64-linux" ]`.
- **`modules/flake/overlays.nix` *(new)*:** `flake.modules.nixos.overlays` — CachyOS pinned kernel + XLibre `stripDamagePatch` xorg workaround.
- **`modules/hosts/nixos-laptop.nix` *(new)* & `modules/hosts/_hardware-configuration.nix`:** host wiring (`nixosSystem`, 14 nixos feature modules, home-manager block with 12 HM imports) and hardware-scan output.
- **`modules/features/{core,boot,graphics,session,browsers,desktop,theming,gaming,networking,power,hardware,shell,ai,suckless}.nix` *(new)*:** the 14 feature-unified modules absorbing everything previously in `configuration.nix`, `home.nix`, and `units-nix/*.nix` (per-file ownership in the placement table above).
- **Deleted:** `configuration.nix`, `home.nix`, `units-nix/` (hub + 9 domain modules), `modules/_legacy/`, and standalone `scripts/notify.nix` (absorbed into `modules/features/desktop.nix`).

---

## Quick Reference & Token-Saving Gotchas for Future Sessions

- **Do Not Re-Investigate Known OXWM Limits:** OXWM (`src/bar/bar.zig`, `src/bar/blocks/blocks.zig`) cannot natively center a bar block, treats `interval = 0` as disabled, has no `SIGRTMIN+N`/IPC block refresh, and has `interval = 1` as its fastest polling rate.
- **Never Finalize `st-flexipatch`:** Keep `config/st/` as `st-flexipatch` (do not run `flexipatch-finalizer`). Use `nix develop .#suckless` for manual builds; `st` has `ALPHA_PATCH=1` (`alpha = 0.75`), `XRESOURCES_RELOAD_PATCH=1`, `SIXEL_PATCH=1` (`imlib2`), and `WM_CLASS = "st", "St"`.
- **Changing the Matugen Scheme:** Edit `MATUGEN_SCHEME="scheme-fidelity"` at line 12 of `scripts/theme-switch.sh` (or test ad hoc with `themeswitch -t <scheme> <wall>`).
- **NixOS Wrapper Process Names:** Always check both unwrapped and wrapped `comm` names in `pgrep -x`/`pkill -x` (`.dunst-wrapped`, `.pcmanfm-qt-wra`, `.btop-wrapped`, `.nvim-wrapped`).
- **Yazi Config & Live Reload Rules:**
  - Keep `~/.config/yazi/` as a **real directory** containing individual file symlinks (`keymap.toml`, `yazi.toml`, `theme.toml`); never symlink `~/.config/yazi` itself to `config/yazi/` or Home Manager will create circular symlinks (`os error 40`).
  - Interactive Yazi runs through `scripts/yazi-matugen.sh` (`Super+E` and `yazi` Zsh alias) so `theme-switch.sh` can `SIGUSR1`-reload it in place without losing cwd.
- **Dunst Summary Formatting:** Dunst escapes Pango markup inside `%s`; use `category` matching + custom `format` rules (as in `[volume_muted]`) instead of embedding markup in summaries.
- **Idle Lock (`xidlehook` & `xss-lock`):** Keep `xidlehook` invoked directly in `config/oxwm/modules/screen-lock.lua` (never wrap in `sh -c "pkill ..."`). Idle chain: 4m30s `oxwm-lock-warn --auto` → 5m `oxwm-lock --auto` (`qylock`) → 60s `xscreensaver` via `oxwm-wait-input` (never use `xsecurelock`'s `until_nonidle`, which defaults to 7s). Both `xidlehook` and `programs.xss-lock` pass `--auto` so automatic locking is skipped whenever `rustdesk.service` or `rustdesk`/`.rustdesk-wrapp` is running; `Super+Shift+L` calls plain `oxwm-lock` without `--auto` so manual locking always works.
- **App Theme Output Paths:**
  - MatugenFox CSS: `~/.config/matugen/generated/firefox_websites.css` (polled every 2s) + site templates in `~/.config/dusky_sites/`.
  - Obsidian CSS snippet: `/home/smalldog/Documents/2026-2027 Term 1/.obsidian/snippets/matugen-colors.css` (enable `matugen-colors` in Obsidian Appearance → CSS snippets).
  - SilentSDDM cache: `/var/cache/matugen-sddm/{silent.conf,wallpaper.png}` (owned by `smalldog:users`, no `sudo` needed; `silent.conf` must include all QML layout properties).
  - Qt / PCManFM-Qt: `~/.config/qt{5,6}ct/colors/matugen.conf` + `~/.cache/matugen/pcmanfm-qt.qss` (injected by the `pcmanfm-qt` `symlinkJoin` wrapper in `modules/features/theming.nix`).
  - GTK 3/4 live reload: `matugen-a` ↔ `matugen-b` toggled in `~/.config/xsettingsd/xsettingsd.conf` (`SIGHUP` to `xsettingsd`).
  - Lockscreen colors & wallpaper: `~/.cache/matugen/qylock-colors.json` (generated by `matugen` from `config/matugen/templates/qylock-colors.json`).
  - Steam (Millennium `Material-Theme`): `~/.local/share/Steam/millennium/themes/Material-Theme/css/main/colors/matugen.css` (polled every 1.5s by `js/main/colors/matugen.js` for zero-restart live reload).
- **Testing UI/Lockscreen Changes Safely:** Run `Xvfb :99 -screen 0 1280x800x24 +extension GLX -nolisten tcp` with `LIBGL_ALWAYS_SOFTWARE=1` (so `Qt5Compat.GraphicalEffects` `ColorOverlay` renders accurately) and `maim` / `xdotool` on `DISPLAY=:99`. Never lock or screenshot `DISPLAY=:0` while the user is active. When testing `dunst` in `Xvfb`, wrap it in `dbus-run-session` so it gets an isolated D-Bus session and never collides with `:0`'s live notification daemon.
- **Picom v13 GLX, Rofi & Dunst X11 Styling Gotchas:** `picom` v13 uses a native `pkgs.writeText "picom.conf"` in `modules/features/desktop.nix` (do **not** put `rules` in `services.picom.settings`—NixOS serializes lists as `[...]` arrays which v13 rejects). Blur is opt-in only for `St`/`st-256color` (`0px`), `Rofi` (`28px`), and `Dunst` (`20px`) with `corner-radius` matching each app's M3 radius to prevent square blur bleed, and `picom` is pinned to Intel Mesa GLX in offload mode via `lib.mkIf config.hardware.nvidia.prime.offload.enable`. Keep `transparency: "real"` in `config/rofi/matugen.rasi` (note: in headless `Xvfb :99`, Rofi selects a BGRX depth-32 visual `0x21e` with `RGBA8880`/no alpha so it appears opaque and R/B-swapped in `Xvfb` screenshots, while real Intel Xorg on `:0` exposes true `ARGB8888` depth-32 visuals and blurs normally), and keep `min_icon_size = 32` + `transparency = 0` (per-color `#RRGGBBbf` backgrounds) in `dunstrc`.
- **Testing `themeswitch` Headlessly:** Prefix with `DISPLAY=` (`DISPLAY= ~/nixos-dotfiles/scripts/theme-switch.sh <wall>`) to regenerate `~/.cache/matugen/*` without touching `feh`, `xrdb`, `dunst`, or `oxwm` on `:0`.
- **Keyboard RGB Hardware & CLI:** `048d:c615` (`ITE Device(8258)`, 1-zone Lenovo Spectrum via `openrgbPatched` / `openrgb.service` in `modules/features/hardware.nix`). Control manually with `openrgb` or `oxwm-rgb-sync {sync|off|brightness [0-100]}`.
- **`btop` Dual-GPU Setup:** Installed in `modules/features/hardware.nix` as `pkgs.btop-cuda` (for `/run/opengl-driver/lib` ELF `DT_RUNPATH` → NVIDIA NVML) + `security.wrappers.btop` (`cap_perfmon+ep`, `root:wheel` → Intel `i915` + `power` PMU). Never switch the wrapper to `setuid` (breaks unprivileged `pkill -USR2 -x btop` in `theme-switch.sh`), and keep the `xdg.configFile.btop` out-of-store symlink in `modules/features/hardware.nix` HM.
- **Zsh Login Shell & Home Manager Conventions:** `smalldog` uses `pkgs.zsh` (`programs.zsh.enable = true` in `modules/features/shell.nix`; `programs.bash` is intentionally absent). Use `programs.zsh.initContent` (not deprecated `initExtra`), register prompt hooks via `add-zsh-hook` (never overwrite global `preexec`/`precmd`), quote flake refs containing `#` in aliases, and keep prompt/plugin colors on ANSI slots so `themeswitch` live-reloads open terminals. Note: `nix develop .#suckless` still spawns Bash unless invoked with `-c zsh`.
- **Koharu (`modules/features/ai.nix` HM):** Pinned AppImage (`koharu-rs/koharu`, tags have no `v` prefix) wrapped via `pkgs.appimageTools.wrapType2` (CEF + GTK4 `extraPkgs`). Requires NVIDIA R610+ (`hardware.nvidia.package = config.boot.kernelPackages.nvidiaPackages.latest;` in `modules/features/graphics.nix`) for CUDA `13.3` (`13030`) acceleration (known upstream note: `615.78.08` open module on Linux `7.3.5` currently reports `Runtime D3 status: Not supported`, keeping `0000:01:00.0` `active` until a driver/kernel update fixes it—left as-is intentionally); run `nvidia-offload koharu` to also offload UI rendering to the RTX 5060; upgrade by bumping `version` + `hash` in `modules/features/ai.nix`; remove cleanly by deleting its Koharu block and running `nrs`.
- **Antigravity Remote-Control Daemon (`antigravity-cli-daemon.service`):** Managed declaratively in `modules/features/ai.nix` HM (`systemd.user.services.antigravity-cli-daemon` with `ConditionACPower = true`) and toggled by `battery-mode` / `ac-mode` in `modules/features/power.nix` via `systemctl --machine=smalldog@.host --user --no-block stop|start`. Do **not** run imperative `agy remote-control start` (writes a hardcoded `/nix/store` unit that conflicts with Home Manager and breaks on GC) or `agy remote-control stop` (unregisters the machine's Remote Control instance name); use `agy remote-control status` or `systemctl --user` to inspect/control it.
- **OXWM Weather Block (`scripts/weather-status.sh`):** Open-Meteo's ECCC `models=gem_seamless` returns `uv_index: null` (and `current=` only evaluates the first listed model), so `weather-status.sh` fetches `temperature_2m`, `apparent_temperature`, and `sunrise`/`sunset` from `gem_seamless` and `uv_index` from default `best_match`. Both `location.json` (`ipinfo.io/json`, `ipinfo.io/loc` fallback) and `status.txt` are cached on disk in `~/.cache/oxwm-weather/` for 15 minutes (`900s`) so reboots/`Super+Shift+R` reloads make zero extra API calls; `config/oxwm/config.lua` uses `os.getenv("HOME")` in `command`/`click` and `--open` calls `oxwm-focus-firefox` after opening AccuWeather.
- **Tailscale (`tailscaled.service` & `tailscaled-set.service`):** Both units set `ConditionACPower = true` in `modules/features/networking.nix` and are stopped/started by `battery-mode` / `ac-mode` (`modules/features/power.nix`). Do **not** run `tailscale down` in power scripts (sets `WantRunning=false` and prevents automatic reconnect on AC); stopping `tailscaled.service` cleanly tears down `tailscale0` and restores DNS via `ExecStopPost=tailscaled --cleanup` while preserving `WantRunning=true`. `smalldog` is configured as operator (`--operator=smalldog`), so `tailscale up`/`status`/`set` run without `sudo`.
- **RustDesk Unattended Access (`rustdesk.service`):** Nixpkgs has no `services.rustdesk` client module; `pkgs.rustdesk-flutter` + custom `systemd.services.rustdesk` (`rustdesk --service` as `root`, `ConditionACPower = true`) live in `modules/features/networking.nix` and are stopped/started by `battery-mode`/`ac-mode` (`modules/features/power.nix`). Keep `"/run/wrappers"` and `"/run/current-system/sw"` in the service `path` so `rustdesk --service` can invoke `sudo` to launch `rustdesk --server` as `smalldog`. Keep `xhost +SI:localuser:smalldog` in `displayManager.sessionCommands` (`modules/features/desktop.nix`, because SDDM uses randomized `/tmp/xauth_*` cookies while `~/.Xauthority` is empty, so `rustdesk --server` fails with X11 auth errors without it), and keep Direct IP Access (`direct-server = 'Y'`, TCP `21118`) enabled in `~/.config/rustdesk/RustDesk2.toml` so Tailscale peers (`tailscale0`, trusted in firewall) can connect directly on restrictive campus Wi-Fi like UBCO Secure.
- **Dendritic NixOS Config (`modules/`) & Passwordless `nrs`:** Edit feature configs in `modules/features/<feature>.nix` (auto-imported by `import-tree` via `flake.nix` — no hub file). Inside `modules/features/*.nix`, repo-relative paths are `../../config/...` / `../../scripts/...` (two levels up to the repo root). **Any new file in the repo must be staged (`git add <file>`) before `nrs` or `nix eval` can see it**, and a new `modules/features/<feature>.nix` must additionally be registered in `modules/hosts/nixos-laptop.nix`. Rebuild passwordlessly from non-interactive Bash/AI tool shells via `zsh -ic nrs` (or `sudo /run/current-system/sw/bin/nixos-rebuild switch --flake "$HOME/nixos-dotfiles#nixos-laptop"`), backed by the `NOPASSWD` sudo rule in `modules/features/core.nix`.
- **Material You Rofi Applets (`config/rofi/applets/` & `scripts/rofi-applets/`):** Keep `border-radius: 28px` on all applet `.rasi` windows so `picom` v13's `class_g = 'Rofi'` blur mask aligns cleanly; use `wpctl` (not `pactl`, which is uninstalled) for PipeWire sink control; use `nmcli connection show --active` (never unscoped `nmcli dev wifi`) for instant active-SSID lookups; pass `printf '' |` + a brief `sleep` + `-me-accept-entry "" -me-select-entry ""` on any Rofi text/password sub-prompt so `popover-list.rasi`'s single-click `MousePrimary` setting doesn't auto-submit empty input; and manage `greenclip` via `systemd.user.services.greenclip` in `modules/features/desktop.nix` HM (Home Manager has no `services.greenclip` option).
- **Firefox Material You `userChrome.css` & Preferences Ownership:** Home Manager owns the active `firefox` binary (`/etc/profiles/per-user/smalldog/bin/firefox`), so Firefox prefs must be set in `modules/features/browsers.nix` HM under `programs.firefox.policies.Preferences` (not NixOS's `programs.firefox.preferences` in `modules/features/browsers.nix`, which does not wrap the Home Manager Firefox package). Keep `config/firefox/userChrome.css` bound to MatugenFox's live `browser.theme` CSS variables (`--lwt-accent-color`, `--toolbar-bgcolor`, `--toolbar-field-focus-border-color`, etc.) rather than static `@import`s so `themeswitch` updates Firefox chrome and right-click menus live without restarting Firefox. Profile CSS symlinks target the XDG profile `~/.config/mozilla/firefox/wkv3fy19.default/chrome/`.
- **Steam Millennium (`v3.6.3`) & `Material-Theme`:** Enabled via `programs.steam.package = pkgs.steamWithMillennium;` in `modules/features/gaming.nix` (no extra flake needed). Millennium `>=3.0.0` loads themes from `~/.local/share/Steam/millennium/themes/` (not legacy `steamui/skins/`). Keep `rm -f $out/css/main/colors/matugen.css` in `modules/features/gaming.nix`'s `material-theme-steam` derivation + `recursive = true` on `xdg.dataFile` so Matugen can write `matugen.css` as a normal file without hitting read-only `/nix/store` symlinks, and leave `~/.config/millennium/config.json` unmanaged so Steam UI theme/plugin toggles persist.
- **YouTube Music (`wnpcli` + `WebNowPlaying` + `ytm-wnp-fix.user.js`):** Always query `wnpcli` players by numeric index (`for idx in 0..7`) matching `platform == "web"` and `name == "YouTube Music"`—never parse `wnpcli -l` with `read -r pid _` (spaces in `"YouTube Music0"` split the ID), and never call plain `wnpcli` without `-p "$idx"` (defaults to `active`, which hits `playerctld1` MPRIS instead of the browser). `wnpcli metadata repeat` returns lowercase (`none`/`all`/`one`), `wnpcli v3.0.0-alpha.6` `toggle-repeat` always sends `setRepeat(1)` (worked around in `scripts/ytm-wnp-fix.user.js` v2.0 by patching `window._wnp.YouTubeMusic.events.setRepeat` directly), and `ytmusic-player-bar` exposes real toggleable shuffle via its `shuffle-on` attribute (`info.shuffle` patched in `ytm-wnp-fix.user.js`). When testing `rofi-music.sh` in `Xvfb :99`, preserve the real `XDG_RUNTIME_DIR=/run/user/1000` so `wnpcli` can reach `wnpcli.sock`. Note that Firefox launched with `--marionette` sets `navigator.webdriver = true`, which can trigger YouTube `ump.spsrejectfailure` playback drops after ~15–30s—always close temporary Marionette sessions after debugging.
- **Strata Local LLM (`strata.service` in `modules/features/ai.nix`):** On-demand service (`sudo systemctl start strata open-webui`, stop with `sudo systemctl stop strata open-webui`; auto-stopped on battery in `modules/features/power.nix`) serving `OS-Software/Qwen4-35B-A3B-Uncensored-Heretic-v2-GGUF` (`UD-IQ4_XS` + `mmproj-BF16`, 31 GiB total under `~/.local/share/strata/models/qwen4-35b-a3b-heretic-v2/`) at 200K context (~23 GiB total system RAM, ~7.1 GiB VRAM, ~70–77 tok/s) for Open WebUI (`:8080`) and Koharu's OpenAI-compatible custom endpoint (`http://127.0.0.1:8081/v1`). Six NixOS/Strata v0.2.28 gotchas to preserve: (1) run `addDriverRunpath` on `libcudart.so.13`/`libcublas*.so.13` as well as `strata`/`strata-q4-lite`/`strata-vision` (plus `LD_LIBRARY_PATH=/run/opengl-driver/lib`); (2) never set `model_name = "qwen4-35b-a3b"` verbatim—`strata_control/qwen4_family.py` maps the bare family name to the `.strata` `Compact` tier, which strips `--kv-grow`, `--prefill`, and `--vision` (use `qwen4-35b-a3b-heretic-v2`); (3) Unsloth UD GGUFs run on the `strata` binary (not `strata-q4-lite`) and require `qwen4_split_gguf.py` (`trunk40.gguf`), `iq_pack.py --compat-bf16` (`pack/native_experts.txt` for AVX2 CPUs + `pack/tokenizer/`), `write_uniform_profile` (`expert-profile-40x256.bin`), `--spec 2`, `--native-dense-gguf`, and `--ple-gguf` pointing at `00002-of-00002.gguf`; (4) use `--kv q4_0 --kv-grow --ram-keep-gib 5` (not `--kv fp4`) to stay under the 26 GB RAM cap; (5) keep `ENABLE_PERSISTENT_CONFIG = "False"` in `services.open-webui.environment` so NixOS `OPENAI_API_BASE_URL` overrides SQLite state; (6) stop `strata` before running Koharu's built-in local LLM or heavy GPU diffusion/inpainting (~7.1 GiB VRAM in use while loaded).
- **Terminal (`st`) & `agy` CLI Notifications:** `agy` CLI (`"notifications": true` in `~/.gemini/antigravity-cli/settings.json`) emits OSC 9 (`\a\x1b]9;<msg>\a`) plus ConEmu `9;4;...` progress sequences. `config/st/st.c` handles OSC 9 (ignoring `9;1..9` subcommands) and OSC 777 via `notify-send -a st`, matched by Dunst's `[terminal]` rule (`timeout = 6`, `script = /run/current-system/sw/bin/dunst-terminal-chime` playing `complete.oga` via `mpv --volume=160` since `pw-play` clamps at `1.0`). Remember that rebuilding `st` via `nrs` only applies to **newly spawned `st` windows**—already-open terminals keep running their old binary until reopened.
- **Obsidian (`1.15.1`) Electron Pin (`modules/features/core.nix` HM):** Keep `(obsidian.override { electron = electron_43; })` in `modules/features/core.nix` HM until upstream Obsidian or Nixpkgs fixes `main.js`'s `app://*/*` `onBeforeRequest` handler (`details.frame.origin` throws `TypeError` for Web Worker requests on Nixpkgs's default `electron_45`, hanging both vault indexing and internal PDF.js rendering). Upstream Obsidian `1.15.1` targets Electron `43.8.9`.
- **Default Editor (`EDITOR`/`VISUAL = "nvim"` without `programs.neovim`):** Never enable NixOS's system-level `programs.neovim.enable = true` (it wraps `nvim` with `-u /nix/store/...-vimrc` and ignores `~/.config/nvim/init.lua`). System-wide `EDITOR` and `VISUAL` are set to `"nvim"` via `programs.nano.defaultEditor = false;` + `environment.variables` in `modules/features/core.nix` (mirrored in its HM `home.sessionVariables`), while the wrapped `nvim` binary itself is provided declaratively by `modules/features/shell.nix` (`pkgs.wrapNeovim`). Note that existing `oxwm`/`st` sessions spawned before `nrs` keep their inherited environment until a new login session or `export EDITOR=nvim VISUAL=nvim`.
- **On-Demand `agy acp` WebSocket Bridge (`agy-acp.service` for Agmente iOS):** Managed declaratively in `modules/features/ai.nix` HM (`systemd.user.services.agy-acp`, no `Install.WantedBy`) running `@rebornix/stdio-to-ws@0.2.0 --persist --grace-period 604800 --port 8765 "<agy> acp"`. Port `8765` is intentionally left closed in `allowedTCPPorts` so it is reachable only over trusted `tailscale0` (`ws://<tailscale-ip>:8765`, e.g. `100.70.92.34:8765`) and blocked on public Wi-Fi. Stopped automatically on AC unplug by `battery-mode.service` (`modules/features/power.nix`), and toggled without `sudo` via `acp-start`/`acp-stop`, `remote-start`/`remote-stop`, `rofi-power.sh`, and `rofi-wifi.sh`.
- **Declarative Neovim (`modules/features/shell.nix`) & Jekyll Preview:** All Neovim plugins live in `modules/features/shell.nix` via `pkgs.wrapNeovim pkgs.neovim-unwrapped` (use kebab-case `neovim-unwrapped`, not `neovimUnwrapped`; plugins load into `pack/myNeovimPackages/start/*`), while `config/nvim/` stays live-editable via `mkOutOfStoreSymlink` (no `nrs` needed for Lua edits; `nrs` only needed when adding/removing plugins or LSP binaries). Keep web/markdown/yaml filetypes in `config/nvim/plugin/lsp.lua`'s `excluded_filetypes` so `conform.nvim` (`prettierd`) doesn't double-format with LSP `BufWritePre`. For `~/liljacuuzi.github.io/`, use `:JekyllPreview` / `:JekyllStop` / `:JekyllStatus` / `:JekyllLogs` (`config/nvim/plugin/jekyll.lua`, backed by `pkgs.ruby` + `bundle exec jekyll serve --livereload`).
- **Greenclip Clipboard Clearing (`scripts/rofi-applets/rofi-clipboard.sh` & `config/greenclip.toml`):** Never call bare `greenclip clear` while `greenclip.service` is running—it only truncates `~/.cache/greenclip.history`, leaving stale `history`/`lastSel` in daemon RAM (blocking re-copies or resurrecting old history), leaving `/tmp/greenclip/*` images behind, and leaving active X11 selections intact. Always clear via `rofi-clipboard.sh --clear` (stops `greenclip.service`, wipes history + `/tmp/greenclip/*.{png,jpeg,jpg,bmp}`, clears X11 `CLIPBOARD`/`PRIMARY` via `xclip -i </dev/null >/dev/null 2>&1`, restarts `greenclip.service`). Keep `config/greenclip.toml` declaratively symlinked in `modules/features/desktop.nix` HM with `static_history = []`.
- **Browserbase `browse` CLI, `chrome-debug` & `browsermcp` (`modules/features/browsers.nix`, `~/.gemini/config/mcp_config.json`):** `browse` is the primary declarative Chrome tool (`pkgs.buildNpmPackage`, `dontNpmBuild = true`, `npmFlags = [ "--ignore-scripts" ]`, no `BROWSERBASE_API_KEY`); prefer `browse --local` for isolated/parallel headless tasks, `chrome-debug` + `--auto-connect` for persistent logged-in agent sessions without exposing main-profile passwords, and `chrome://inspect/#remote-debugging` + `--auto-connect` for on-demand main-profile control (only prefer `browsermcp` when using its Chrome extension for batched Playwright-locator calls). Remember `npm prefix -g` is read-only in `/nix/store`, so never run `npm install -g browse` or `browse skills install` (the `agy` marketplace plugin already provides the patched skill). Both `--auto-connect` workflows coexist: `chrome-debug` uses `--remote-debugging-port=9222 --remote-allow-origins=chrome-extension://eehocofokmabjeilfekfljabopnoakch --user-data-dir="$HOME/.config/google-chrome-debug"` (Chrome 136+ rejects `--remote-debugging-port` on `~/.config/google-chrome` and Chrome 158 requires `--remote-allow-origins`), while `chrome://inspect/#remote-debugging` relies on the `postPatch` TCP liveness fallback in `modules/features/browsers.nix` (only run one on port `9222` at a time). Upgrade `browse` by updating `version`, `src.hash`, regenerating `modules/features/_browse-package-lock.json` + `npmDepsHash` (`nix run nixpkgs#prefetch-npm-deps`), staging both files, and running `nrs`; remove cleanly by deleting the browse block in `modules/features/browsers.nix` + `modules/features/_browse-package-lock.json`.
- **Google Chrome Matugen Theming & `picom` Menu Rule:** Chrome UI uses `BrowserThemeColor` = `surface_container_high` via `/var/cache/matugen-chrome/matugen.json` exposed directly as `/etc/opt/chrome/policies/managed` (directory-level symlink so `inotify` fires on atomic `mv -f`). Websites (`github.com`, `youtube.com`, `music.youtube.com`) share `config/dusky_sites/` + `firefox_websites.css` via `matugen-chrome` (`cdpnbdmddbapmakcheeonlehdmgjnpop`, loaded unpacked from `~/.local/share/matugen-chrome`); keep the 20s `{"type": "ping"}` keepalive in `matugen_chrome_host.py` so Chrome MV3 doesn't suspend the service worker after 30s. Keep `window_type = 'menu'` in `modules/features/desktop.nix`'s `picom` `blur-background = false` rule so Chrome right-click menus don't get a frosted blur halo.
- **Headed `DISPLAY=:0` + `oxwm` Desktop/Browser Automation Pattern:** Only touch `DISPLAY=:0` when the user explicitly requests headed mode (default visual tests still belong in `Xvfb :99`). Combine `browse` (DOM/JS/clicks) with X11 tools (`xdotool`, `maim`, `xprop`, `nix-shell -p xwininfo`) for WM/compositor/native-menu verification: save the visible foreground window (`X >= 0`) before switching tags, locate the target window across `super+<1..9>` by checking `X >= 0` (`oxwm` omits `_NET_CURRENT_DESKTOP`/`_NET_WM_DESKTOP` and parks inactive tags at `X < 0`), use `google-chrome "<url>" &` + `ctrl+w` for quick headed tab verification when CDP's Allow prompt isn't needed, diff `xwininfo -root -children` around clicks to capture native popup IDs for `xprop`, and always restore both the original wallpaper (`~/.cache/matugen/wallpaper`) and starting `oxwm` tag afterwards.
- **Dendritic Module Layout (`flake.nix` + `flake-parts` + `import-tree`):** `flake.nix` is the sole root `.nix` file and stays thin: `mkFlake { inherit inputs; } (import-tree ./modules)` auto-imports every non-`_`-prefixed file under `modules/` (`modules/flake/*` = flake-parts wiring + overlays, `modules/hosts/*` = host wiring, `modules/features/*` = the 14 feature modules). There is no `default.nix` hub and no `specialArgs`/`extraSpecialArgs` — feature modules capture `inputs` lexically from their outer `{ inputs, ... }:` function. `_`-prefixed files (`modules/hosts/_hardware-configuration.nix`, `modules/features/_browse-package-lock.json`) are skipped by `import-tree` and imported explicitly where needed.
- **Registering a New Feature Module:** create `modules/features/<feature>.nix` exporting `flake.modules.nixos.<feature>` and/or `flake.modules.homeManager.<feature>` (and/or `perSystem`), `git add` it (the Git-backed flake only sees staged files), then add `config.flake.modules.nixos.<feature>` to `modules = [...]` and/or `config.flake.modules.homeManager.<feature>` to `home-manager.users.smalldog.imports` in `modules/hosts/nixos-laptop.nix`. Verify with `nixos-rebuild build --flake "$HOME/nixos-dotfiles#nixos-laptop"` or `nrs` before committing.
- **Repo Paths in Modules — Path Literals, Never `self + ...`:** inside any `modules/**/*.nix`, reference repo files with Nix path literals (`../../config/st`, `../../scripts/theme-switch.sh` from `modules/features/`; `./_hardware-configuration.nix` from `modules/hosts/`). `self + "/config/..."` would pin the entire ~120 MB repo (walls included) into the store context, so every wallpaper edit dirties the closure and triggers rebuilds of `openrgb`/`dunst`/`st`. Prefer `mkOutOfStoreSymlink "${config.home.homeDirectory}/nixos-dotfiles/config/<app>"` for user dotfiles that must stay live-editable without `nrs`.
- **Host Wiring Checklist (`modules/hosts/nixos-laptop.nix`):** `system = "x86_64-linux"`, `./_hardware-configuration.nix`, all `config.flake.modules.nixos.*` features (`overlays`, `core`, `boot`, `graphics`, `hardware`, `power`, `session`, `browsers`, `desktop`, `theming`, `gaming`, `networking`, `shell`, `ai`), `inputs.home-manager.nixosModules.home-manager` with `useGlobalPkgs`/`useUserPackages` + `backupFileExtension = "backup"`, and all 12 HM imports (`suckless`, `core`, `graphics`, `hardware`, `power`, `browsers`, `desktop`, `theming`, `gaming`, `networking`, `shell`, `ai`). A missing entry here silently drops a feature even though `import-tree` loaded it.
