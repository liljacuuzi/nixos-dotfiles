# Desktop, Window Manager (`oxwm`), Compositor (`picom`), Rofi, Dunst, Clipboard & Media

> **Master Router & Filing Rules:** [../model-setup.md](../model-setup.md)
> **Owns:** `modules/features/desktop.nix`, `config/{oxwm,picom,rofi,dunst,yazi,greenclip.toml}`, `scripts/{volume-status.sh,weather-status.sh,media-status.sh,yazi-matugen.sh,ytm-wnp-fix.user.js}`, `scripts/rofi-applets/*`
> **Scope:** OXWM bar blocks and constraints, `picom` v13 GLX frosted glass (75% opacity), Material 3 Rofi + 7 applets + Control Center Hub, Dunst notifications, `greenclip` clipboard clearing, Yazi live theme reload, and YouTube Music (`wnpcli`) integration.

---

## Quick Reference & Gotchas

- **Do Not Re-Investigate Known OXWM Limits:** OXWM (`src/bar/bar.zig`, `src/bar/blocks/blocks.zig`) cannot natively center a bar block, treats `interval = 0` as disabled, has no `SIGRTMIN+N`/IPC block refresh, and has `interval = 1` as its fastest polling rate.
- **Yazi Config & Live Reload Rules:**
  - Keep `~/.config/yazi/` as a **real directory** containing individual file symlinks (`keymap.toml`, `yazi.toml`, `theme.toml`); never symlink `~/.config/yazi` itself to `config/yazi/` or Home Manager will create circular symlinks (`os error 40`).
  - Interactive Yazi runs through `scripts/yazi-matugen.sh` (`Super+E` and `yazi` Zsh alias) so `theme-switch.sh` can `SIGUSR1`-reload it in place without losing cwd.
- **Dunst Summary Formatting:** Dunst escapes Pango markup inside `%s`; use `category` matching + custom `format` rules (as in `[volume_muted]`) instead of embedding markup in summaries.
- **Picom v13 GLX, Rofi & Dunst X11 Styling Gotchas:** `picom` v13 uses a native `pkgs.writeText "picom.conf"` in `modules/features/desktop.nix` (do **not** put `rules` in `services.picom.settings`—NixOS serializes lists as `[...]` arrays which v13 rejects). Blur is opt-in only for `St`/`st-256color` (`0px`), `Rofi` (`28px`), and `Dunst` (`20px`) with `corner-radius` matching each app's M3 radius to prevent square blur bleed, and `picom` is pinned to Intel Mesa GLX in offload mode via `lib.mkIf config.hardware.nvidia.prime.offload.enable`. Keep `transparency: "real"` in `config/rofi/matugen.rasi` (note: in headless `Xvfb :99`, Rofi selects a BGRX depth-32 visual `0x21e` with `RGBA8880`/no alpha so it appears opaque and R/B-swapped in `Xvfb` screenshots, while real Intel Xorg on `:0` exposes true `ARGB8888` depth-32 visuals and blurs normally), and keep `min_icon_size = 32` + `transparency = 0` (per-color `#RRGGBBbf` backgrounds) in `dunstrc`.
- **OXWM Weather Block (`scripts/weather-status.sh`):** Open-Meteo's ECCC `models=gem_seamless` returns `uv_index: null` (and `current=` only evaluates the first listed model), so `weather-status.sh` fetches `temperature_2m`, `apparent_temperature`, and `sunrise`/`sunset` from `gem_seamless` and `uv_index` from default `best_match`. Both `location.json` (`ipinfo.io/json`, `ipinfo.io/loc` fallback) and `status.txt` are cached on disk in `~/.cache/oxwm-weather/` for 15 minutes (`900s`) so reboots/`Super+Shift+R` reloads make zero extra API calls; `config/oxwm/config.lua` uses `os.getenv("HOME")` in `command`/`click` and `--open` calls `oxwm-focus-firefox` after opening AccuWeather.
- **Material You Rofi Applets (`config/rofi/applets/` & `scripts/rofi-applets/`):** Keep `border-radius: 28px` on all applet `.rasi` windows so `picom` v13's `class_g = 'Rofi'` blur mask aligns cleanly; use `wpctl` (not `pactl`, which is uninstalled) for PipeWire sink control; use `nmcli connection show --active` (never unscoped `nmcli dev wifi`) for instant active-SSID lookups; pass `printf '' |` + a brief `sleep` + `-me-accept-entry "" -me-select-entry ""` on any Rofi text/password sub-prompt so `popover-list.rasi`'s single-click `MousePrimary` setting doesn't auto-submit empty input; and manage `greenclip` via `systemd.user.services.greenclip` in `modules/features/desktop.nix` HM (Home Manager has no `services.greenclip` option).
- **YouTube Music (`wnpcli` + `WebNowPlaying` + `ytm-wnp-fix.user.js`):** Always query `wnpcli` players by numeric index (`for idx in 0..7`) matching `platform == "web"` and `name == "YouTube Music"`—never parse `wnpcli -l` with `read -r pid _` (spaces in `"YouTube Music0"` split the ID), and never call plain `wnpcli` without `-p "$idx"` (defaults to `active`, which hits `playerctld1` MPRIS instead of the browser). `wnpcli metadata repeat` returns lowercase (`none`/`all`/`one`), `wnpcli v3.0.0-alpha.6` `toggle-repeat` always sends `setRepeat(1)` (worked around in `scripts/ytm-wnp-fix.user.js` v2.0 by patching `window._wnp.YouTubeMusic.events.setRepeat` directly), and `ytmusic-player-bar` exposes real toggleable shuffle via its `shuffle-on` attribute (`info.shuffle` patched in `ytm-wnp-fix.user.js`). When testing `rofi-music.sh` in `Xvfb :99`, preserve the real `XDG_RUNTIME_DIR=/run/user/1000` so `wnpcli` can reach `wnpcli.sock`. Note that Firefox launched with `--marionette` sets `navigator.webdriver = true`, which can trigger YouTube `ump.spsrejectfailure` playback drops after ~15–30s—always close temporary Marionette sessions after debugging.
- **Greenclip Clipboard Clearing (`scripts/rofi-applets/rofi-clipboard.sh` & `config/greenclip.toml`):** Never call bare `greenclip clear` while `greenclip.service` is running—it only truncates `~/.cache/greenclip.history`, leaving stale `history`/`lastSel` in daemon RAM (blocking re-copies or resurrecting old history), leaving `/tmp/greenclip/*` images behind, and leaving active X11 selections intact. Always clear via `rofi-clipboard.sh --clear` (stops `greenclip.service`, wipes history + `/tmp/greenclip/*.{png,jpeg,jpg,bmp}`, clears X11 `CLIPBOARD`/`PRIMARY` via `xclip -i </dev/null >/dev/null 2>&1`, restarts `greenclip.service`). Keep `config/greenclip.toml` declaratively symlinked in `modules/features/desktop.nix` HM with `static_history = []`.
- **Noctalia `yt-music` Plugin & NixOS `mpv-mpris` Wrapping:** On NixOS, installing `mpvScripts.mpris` as a standalone package does **not** load `mpris.so` into `mpv`; keep `mpv` wrapped as `(mpv.override { scripts = [ mpvScripts.mpris ]; })` in `modules/features/desktop.nix` so Noctalia's media widget, `playerctl`, and `XF86Audio*` keys control playback without package collisions. Note that `yt-music`'s Firefox sign-in uses `yt-dlp --cookies-from-browser firefox` (now installed globally in `modules/features/core.nix`), whereas Chrome CDP sign-in (`scripts/cookies.sh`) also pipes through `strings` (`binutils`, not installed unless needed).

---

## User Prompts & Approved Requirements

7. **OXWM Volume Block, Muted Notification & Live Yazi Theme Reload ([`afb9a93c`](conversation://afb9a93c-89cc-4866-b24a-552e7e54de62), 2026-11-21):**
   - _Prompts:_
     - _"replace the command that runs for the volume block in `config/oxwm` with a script in `scripts/` that has minimal on-change delay and switches to a muted icon from JetBrainsMono Nerd Font while keeping the current unmuted icon."_
     - _"are you sure the 1s interval can't be bypassed by not setting an interval or something?"_ _(Confirmed via OXWM source that `interval = 0` disables updates and `1` is the minimum.)_
     - _"have my volume notification show `(muted)` in brackets next to the bold **Volume** header, preferably not bold, cleanly using `config/dunst`."_
     - _"make sure Yazi properly switches themes, as it has sometimes failed to switch or fallen back to default Tokyo Night — use screenshots and test extensively."_

13. **Material You (M3) Structural Redesign for Rofi & Dunst ([`5584d63f`](conversation://5584d63f-1646-42c3-b406-b35853958d5f), 2026-11-29):**
    - _Prompts:_
      - _"can you look over my current dunt and rofi theming (the actual style of the two and not just the colors, i still want matugen coloring) and see if they fit my current material you theming. If not, can you find popular github projects online and either directly use them or be inspired by them to make them match my theming, while making sure that its still matugen themeing. An example of a github would be dctxmei/rofi-themes. You can use `model_knowledge/model-setup.md` if needed. Use screenshots if needed to see how the two programs look and for before and afters."_
      - _"go ahead and log it in the .md file following the exact specifications it has listed at the top. Think exactly as how it requests you to"_
    - _User decisions:_ Replace legacy pywal-era boxy geometry in both Rofi and Dunst with Material 3 (M3) tonal-elevation cards, pill controls, and `JetBrainsMono Nerd Font Propo` typography (inspired by `adi1090x/rofi`, `lr-tech/rofi-themes-collection`, `Soulsagate/hypr-material-you`, and `InioX/matugen-themes`), keeping 100% Matugen dynamic theming and all existing Dunst/Rofi keybinds and rules intact.

14. **OXWM Bar Weather Block (`ipinfo.io` + Open-Meteo `gem_seamless` + AccuWeather Click) ([`09adf773`](conversation://09adf773-ea26-46aa-b2b0-05e526d32f40), 2026-11-29):**
    - _Prompts:_
      - _"can you make a weather block for my oxwm bar `config/oxwm`. I want it to simply just display the Temperature, Current UV, Sunrise and Sunset times. I dont need text distingiushing which is which, just make sure the information is showing in the way I just described, just make sure to include the degree symbol. Once clicked upon, it should bring me to accuweather of my approximate city. All of this logic should be run on a command llike `curl ipinfo.io/loc` to get info to curl weather for oxwm bar and for the link that goes to accuweather. This could be done through a script placed in `scripts`."_
      - _"im just making sure, but does open-meteo allow generous api usage to where i most liekyl wont be banned if i just do regular laptop usage, and maybe sometimes a bit of rebooting as i do tend to configure my system and test things out."_ → _"are there any alternatives to open-meteo and what are there rate limits. Preferbally one that uses the best quality Canadian data"_ → _"stay on open-meteo and pin gem_seamless. Finally, add this into `model_knowledge/model-setup.md` following its strict requirements written (which are located at the top)"_ → _"update it so that it shows the real temperature and then the feels like in round brackets right next to it with no spaces then the degree symbol"_
    - _User decisions:_ Display minimal label-free `<temp>(<feels_like>)° <uv> <sunrise> <sunset>` on the OXWM bar, stay on keyless Open-Meteo pinned to Environment Canada's `gem_seamless` model for Canadian accuracy (supplemented by Open-Meteo's default model for current UV), and open AccuWeather for the approximate `ipinfo.io` city on click.

15. **Material You Frosted Glass (`st`, Rofi, Dunst) & Intel-Pinned `picom` v13 GLX ([`7a0b4db8`](conversation://7a0b4db8-d2c3-4244-bf95-3fa0a4f89688), 2026-11-29):**
    - _Prompts:_
      - _"/plan Im wondering if having a 95% transparency plus frost glass look for my terminal st, alongside dunst and rofi would look good as I currently have a material you theme. Use screenshots if necessary to see what my system currently looks like. Use `model_knowledge/model-setup.md` if necessary"_
      - _"for question 1 do the recommended split of 95% st and 88% rofi/dunst, for question 2 do a heavier frost, for question 3, im okay with switching to glx but make sure it runs with intel igpu in offload mode as i wont to optimize my setup for battery life when im not plugged into ac. dont change how rounded rofi and dunst currently are. Write this into `model_knowledge/model-setup.md` once ive confirmed the setup is working as intended"_
      - _"everything else seems good, but for some reason the rtx 5060 doesnt stay suspeneded on battery, instead saying active, coudl you diagnose the reason behind this"_ → _"go ahead and confirm the document, and leave it as-is for now for the rtx 5060 d3cold regression"_
    - _User decisions:_ Use split background-only ARGB opacity (**95%** on `st`, **88%** `#...e0` on Rofi and Dunst) with heavier `dual_kawase` blur (`blur-strength = 7`), preserve existing M3 corner rounding (`28px` Rofi, `20px` Dunst), pin `picom --backend glx` to Intel Mesa GLX in PRIME offload mode, and leave `hardware.nvidia.package` (`615.78.08`) as-is despite the upstream Linux `7.3.5` RTD3 regression.

20. **Material You Rofi Applets & Control Center Hub ([`af89ef90`](conversation://af89ef90-5961-453b-bb05-b447759012c2), 2026-11-29):**
    - _Prompts:_
      - _"/plan alright then considering how barebone oxwm bar is, what are some potential ways that I could do a rofi applet type thing for my system that extends the functionality of my system while adhering to the material you themeing. Use online github repositories like adi1090x/rofi and any other popular noes you find as inspiration. Use `nixos-dotfiles/model_knowledge/model-setup.md` if nessary"_
      - _"yes, options 1 and 2 look good. Make sure that this is all done in the rofi-applets branch and implement everything"_
      - _"can you just make sure all of the options inside the applets only take one click to activate instead of taking two clicks"_
      - _"i noticed that when trying to join a different wifi network, that the applet didnt work well and i cant enter anything, it just cloeses the applet"_
      - _"alright then can you merge and follow the script requirements written at the top of `nixos-dotfiles/model_knowledge` and add to the document, documenting everything according to what it says"_
    - _User decisions:_ Hybrid architecture (clickable `oxwm` bar popovers + unified Control Center hub keybind `Super+C`), top-right anchored cards under the bar + centered 4×2 visual wallpaper grid, all 7 applets (Audio/PipeWire, Wi-Fi+Tailscale/RustDesk, Bluetooth+`rfkill`, Power/Services, Wallpaper+Matugen scheme picker, Screenshot tile menu, `greenclip` Clipboard), single-click activation across all applets, narrowly-scoped `NOPASSWD` sudo rules for Bluetooth/RustDesk GUI toggles, and `Super+C` / `Super+V` / `Super+W` / `Super+Shift+P` keybinds.

23. **Unified 75% Frosted Glass Opacity (`st`, Rofi, Dunst) ([`b2397e91`](conversation://b2397e91-c7b7-4e7e-8cc1-407b48e34525), 2026-11-30):**
    - _Prompts:_
      - _"while `model_knowledge/model-setup.md` does say that both rofi and dunst have the dual_kawase frosted glass look applied to them, i visually cant tell. Can you visually verify if this is the case. If it it is, could you tell me where i could modify the values to make it look more apparent"_
      - _"would it look good for the st terminal background to also be 75% / bf, if so can you change it so it is like that. Would this pair together with rofi and dunst, and can you visually check to see if this combo looks good, and check what dunst looks like on top of a st termianl once the change is applied"_
      - _"can you add all of this to `model_knowledge/model-setup.md` , following its strict rules"_
    - _User decisions:_ Lower frosted-glass background opacity uniformly across `st` (`alpha = 0.75`), Rofi (`#RRGGBBbf`), and Dunst (`#RRGGBBbf`) while keeping `picom`'s `dual_kawase` (`blur-strength = 7`) and existing M3 corner radii unchanged.

24. **YouTube Music Desktop Integration (`wnpcli`, `WebNowPlaying`, Rofi Media Applet, Dunst & OXWM Bar) ([`49f66c19`](conversation://49f66c19-ceaf-41bb-9f05-b5a14eb1ff40), 2026-12-01):**
    - _Prompts:_
      - _"looking at `model_knowledge/model-setup.md`, can you suggest which music players would best match how my system functions, the way I design my system and the aesthetics"_ → _"/plan for the youtube music option inside firefox, how would I enable playerctl so I could control it via keyboard even if I'm on a different tab, and how would I hook it up to my rofi/oxwm setup so it sends notifications."_
      - _"add the compact block, notify on every track change + play/pause, add a media tile to the control center."_
      - _"have it so that playerctl notifications only pop up when I'm on youtube music and not regular youtube. Also, add controls for loop and shuffle in both the rofi media applet menu and with shortcuts, make all the new media shortcuts similar so they're easy to remember."_
      - _"is that extension available on firefox extensions or is this artisanal?"_ → _"do option 1"_ _(signed AMO `WebNowPlaying` + `wnpcli` + `Violentmonkey` shim)._
      - _"the shuffle shortcuts work but in the media applet it doesn't properly update to say if it's shuffled or not... the loop shortcut displays the notification but doesn't actually toggle the option in youtube music. Finally, when I have youtube music open and then have a youtube tab open, the new youtube tab takes priority and accepts playerctl shortcuts — I want youtube.com to not access playerctl at all so my media controls only control youtube music."_
      - _"add all the logic behind every action leading to the polished final product to `model_knowledge/model-setup.md`, following every single one of its strict documentation rules."_
    - _User decisions:_ Keep YouTube Music inside Firefox (already themed via MatugenFox) with signed AMO extensions only (no unsigned extension hacks), add a compact clickable OXWM bar now-playing block (`interval = 2`), fire Material You Dunst cards on track change and play/pause exclusively for `music.youtube.com`, expose live Loop (`Off`/`All`/`One`) and Shuffle (`On`/`Off`) in both `rofi-music.sh` (plus a Control Center `Media` tile) and cohesive `Super+Alt+*` shortcuts, and isolate `youtube.com` so media controls/bar/applet always target YouTube Music and ignore regular YouTube tabs.

31. **Rofi Clipboard Applet History Clear & Post-Clear Copy Capture Fix ([`fd769c95`](conversation://fd769c95-17f9-4a7d-8eab-dc0de94977dc), 2026-12-03):**
    - _Prompts:_
      - _"/plan looking at `@[model_knowledge/model-setup.md]` , can you figure out why clearing clipboard history in the rofi applet menu for clipboard doesnt truly wipe out everything, images included, and why after cleaing that ive copied something to my clipboard and yet it wont show in the clipboard. Implement immediately after plan has been approved"_ → _"[Approved] implementation_plan.md"_ → _"log this into the .md file following its strict rules"_
    - _User decisions:_ Replace bare `greenclip clear` in `scripts/rofi-applets/rofi-clipboard.sh` with a full daemon-aware `clear_history()` sequence (stop `greenclip.service`, wipe history + `/tmp/greenclip/*` images, clear X11 `CLIPBOARD`/`PRIMARY` selections, restart `greenclip.service`), manage `~/.config/greenclip.toml` declaratively with `static_history = []`, and fix `rofi-clipboard.sh` image parsing for non-empty `appName` and JPEG/BMP formats.

35. **Noctalia `yt-music` Plugin Dependencies (`mpv-mpris` + Global `yt-dlp`) ([`2431a188`](conversation://2431a188-bb72-4081-a521-a52db2917c93), 2026-12-07):**
    - _Prompts:_
      - _"can you diagnose why the noctalia plugin yt-music isnt working, this is its https://github.com/noctalia-dev/community-plugins/tree/main/yt-music github page. Am i missing requirements, and if i am tell me where they should be installed on my system according to `@[model-setup.md]`"_
      - _"add mpv-mpris, and for yt-dlp download it globally."_
    - _User decisions:_ Wrap `mpv` with `mpvScripts.mpris` inside `modules/features/desktop.nix` (single owner of `mpv`), and install `yt-dlp` globally in `modules/features/core.nix` (`environment.systemPackages`) as a general CLI tool.

38. **Hardware OLED Brightness (i915 DPCD) & Luciole in Umbriel ([`3c7d17f0`](conversation://3c7d17f0-1ec4-4e45-8b67-8a6f75856264), 2026-12-07):**
    - _Prompts:_
      - _"plan how to fix the brightness not working in noctalia shell like it does in oxwm (additionally just check if lowering brightness in oxwm actually lowers power usage). ... Its fine if you need to do a full rewrite in order to get it working for both oxwm and umbriel. ... Additionally, could you install luciole as an alternative file manager and have the same matugen theming. Ideally the matugen theming would be doe through noctalias built in methods and modes."_
    - _User decisions:_ Hardware eDP DPCD AUX backlight (`i915.enable_dpcd_backlight=1` + `acpi_backlight=native`) so `/sys/class/backlight/intel_backlight` dims the OLED in hardware for both sessions; `brightness-notify` prefers `brightnessctl -d intel_backlight` with automatic `xrandr` fallback; `oxwm-rgb-sync` reads the intel sysfs under Wayland; Luciole via the `noctalia-dev/luciole` flake input, bound to `Mod+E` in Umbriel and scoped as the `inode/directory` default strictly inside Umbriel via `umbriel-mimeapps.list`.

---

## Architecture, Design Philosophy & Files Changed

### Part 7: OXWM Volume Block, Muted Notification & Live Yazi Theme Reload

#### Design Philosophy

- **Minimal-Overhead Volume Polling (`volume-status.sh`):** `scripts/volume-status.sh` makes a single `wpctl get-volume @DEFAULT_AUDIO_SINK@` call and outputs ` <vol>` (`U+EFCF`) when unmuted or ` <vol>` (`U+EEE8`) when `[MUTED]`. It runs at `interval = 1` in `config/oxwm/config.lua` because OXWM's bar scheduler only supports integer-second polling (`interval = 0` disables updates) and has no signal-based refresh.
- **Dunst Category Rule for Non-Bold `(muted)`:** Because Dunst escapes Pango markup inside `%s`, putting `<span>` tags in the summary string fails. Instead, `volume-notify` passes `-c volume-muted` when `[MUTED]` (and `-c volume` otherwise), and Dunst matches `category = volume-muted` with `format = "<b>%s</b> (muted)\n%b"`, keeping **Volume** bold and `(muted)` regular weight while stacking via `stack_tag = volume`.
- **Three-Part Yazi Live Theme Reload & Reboot Fix:**
  1. **Always `xrdb -merge` on OXWM Startup:** `oxwm.autostart` previously skipped `xrdb -merge ~/.cache/matugen/colors.Xresources` whenever `colors.lua` already existed, causing `Super+E` (`st -e ...`, which bypasses `~/.bashrc` and `sequences`) to fall back to `st`'s compiled-in Tokyo Night colors after reboot. Now `oxwm.autostart` unconditionally merges `colors.Xresources`.
  2. **Graceful `SIGUSR1` Restart Wrapper (`yazi-matugen.sh`):** Because Yazi `26.8.15` only reads `theme.toml` at startup, `scripts/yazi-matugen.sh` registers each instance PID in `$XDG_RUNTIME_DIR/yazi-matugen/`, passes `--client-id` and `--cwd-file`, traps `SIGUSR1` (sent by `theme-switch.sh`) to emit `ya emit-to <id> quit`, and immediately reopens Yazi in the saved directory with the new Material You theme (passing through non-interactive / `--chooser-file` / `--version` invocations untouched).
  3. **Themed Code Previews:** `config/matugen/templates/yazi-theme.toml` sets `syntect_theme = "~/.cache/matugen/bat.tmTheme"` under `[mgr]` so Yazi's file preview pane matches the active Material You palette.

#### Files Changed

- **`scripts/volume-status.sh` & `config/oxwm/config.lua`:** Added `volume-status.sh` and wired it into `oxwm.bar.block.shell` (`interval = 1`, `format = "{}"`).
- **`scripts/notify.nix`, `config/dunst/dunstrc`, `config/matugen/templates/dunstrc`:** Unified `volume-notify` onto `dunstify -c volume|volume-muted` and added the `[volume_muted]` Dunst rule (`format = "<b>%s</b> (muted)\n%b"`).
- **`scripts/yazi-matugen.sh`, `scripts/theme-switch.sh`, `config/oxwm/keybinds/keys.lua`, `config/oxwm/config.lua`, `home.nix`, `config/matugen/templates/yazi-theme.toml`:** Added `yazi-matugen.sh` live reload wrapper, `SIGUSR1` broadcast in `theme-switch.sh`, `Super+E` binding (`keys.lua`), `yazi` shell alias (`home.nix`), unconditional `xrdb -merge` on startup (`config.lua`), and `syntect_theme = "~/.cache/matugen/bat.tmTheme"` (`yazi-theme.toml`).

---

### Part 13: Material You (M3) Structural Redesign for Rofi & Dunst

#### Design Philosophy & Decisions

- **True M3 Geometry & Tonal Elevation (Not Just Color Swaps):** After the pywal → Matugen migration, both Rofi and Dunst kept legacy boxy tiling-WM geometry (`6px` window radius, `0px` square selection, `3px` outlines, `Monospace 11` in Rofi; `10px` radius and heavy `2px` bright `primary` borders in Dunst). Aligning them with `qylock` (`material-you-dark`) and M3 guidelines uses **tonal surface hierarchy** (`surface_container*` + subtle `1px` `outline_variant` hairlines) instead of thick accent borders, paired with large rounded containers and pill interactive elements.
- **Rofi (`adi1090x/rofi` `type-7` + `Soulsagate/hypr-material-you` + `InioX/matugen-themes`):**
  - Expanded `config/matugen/templates/rofi-colors.rasi` from 6 pywal variables to the full Material 3 dark token set (`surface_container*`, `primary_container`, `secondary_container`, `on_surface_variant`, `outline_variant`, `error_container`).
  - Uses an `840px` `surface_container` dialog (`border-radius: 28px`, `1px` `outline_variant`), elevated `surface_container_highest` capsule search bar (`999px` pill with `"Search..."` placeholder), `16px`-rounded `primary`/`on_primary` active item highlight, `JetBrainsMono Nerd Font Propo 11`, and a bottom M3 pill `mode-switcher` (`secondary_container` active tab) exposing all 4 configured modes (`drun`, `window`, `run`, `power-menu`).
  - Uses `transparency: "screenshot"` instead of `"real"` so `28px` rounded corners render cleanly without black ARGB corner artifacts on X11 with `picom`'s `xrender` backend (no GLX blur/glassmorphism dependency).
- **Dunst (Material 3 Floating Cards):**
  - Uses `20px` rounded `surface_container_high` (normal/OSD) and `surface_container_low` (low) cards (`error_container`/`error` for critical), `1px` `outline_variant` borders, `10px` card gaps, `16px`/`18px` padding, `icon_corner_radius = 10`, and `transparency = 0` (matching `configuration.nix`'s `100:class_g = 'Dunst'` picom rule).
  - Applies M3 typographic hierarchy (`<span weight='bold' size='105%'>%s</span>\n<span alpha='80%'>%b</span>`, `line_height = 3`) and `8px` pill progress bars (`progress_bar_corner_radius = 4`, `1px` `outline_variant` track), while keeping `min_icon_size = 32` (required for `Papirus-Dark` icon directory resolution), `[volume_muted]`'s non-bold `(muted)` format, and `[firefox]`'s click-to-focus (`mouse_left_click = do_action, close_current`).

#### Files Changed

- **`config/matugen/templates/rofi-colors.rasi`:** Full Material 3 dark token export for Rofi (`~/.cache/matugen/rofi-colors.rasi`).
- **`config/rofi/matugen.rasi` & `config/rofi/config.rasi`:** M3 `28px` rounded dialog, capsule search bar, `16px` rounded selections, `JetBrainsMono Nerd Font Propo 11`, and pill `mode-switcher` (`Apps`, `Windows`, `Run`, `Power menu`).
- **`config/matugen/templates/dunstrc` & `config/dunst/dunstrc`:** Synced M3 floating notification cards (`corner_radius = 20`, `icon_corner_radius = 10`, tonal surfaces, `1px` `outline_variant` borders, M3 typography hierarchy, and pill progress bars).

---

### Part 14: OXWM Bar Weather Block (`ipinfo.io` + Open-Meteo `gem_seamless` + AccuWeather Click)

#### Design Philosophy & Decisions

- **Keyless Canadian-Grade Weather (`gem_seamless` + Open-Meteo UV):** Open-Meteo provides keyless non-commercial access (`10,000` calls/day, `5,000`/hr) and ingests Environment and Climate Change Canada's (ECCC) high-resolution **GEM** suite (`HRDPS` 2.5 km / `HRDPS West` 1 km / `RDPS` / `GDPS`). Because ECCC GEM does not publish a `uv_index` field (`models=gem_seamless` returns `uv_index: null` and Open-Meteo's `current=` endpoint only evaluates the first model listed), `scripts/weather-status.sh` makes two lightweight requests per refresh: `models=gem_seamless` for `temperature_2m`, `apparent_temperature`, and `daily=sunrise,sunset`, and default `best_match` for `current=uv_index` (~192 calls/day max, <2% of the free quota), formatting them strictly as `<temp>(<feels_like>)° <uv> <sunrise> <sunset>` with no extra labels.
- **Persistent Disk Cache & Fast Recovery (`~/.cache/oxwm-weather/`):** Rather than polling network APIs directly on OXWM's block timer (which would waste quota on reboots/`Super+Shift+R` reloads or show `--` for 15 minutes if Wi-Fi isn't up at boot), `oxwm.bar.block.shell` runs at `interval = 60` while `weather-status.sh` caches `location.json` and `status.txt` on disk with a 15-minute (`900s`) TTL. Fresh reads take ~8ms with zero network calls, reboots/reloads make zero extra API calls, and offline/429 blips (e.g. `ipinfo.io`'s 1,000/day unauthenticated shared-IP cap) fall back to the last cached location/status.
- **Single-Script Click-to-AccuWeather (`--open` + `oxwm-focus-firefox`):** Location comes from `https://ipinfo.io/json` (falling back to `https://ipinfo.io/loc`), giving both `lat,lon` for Open-Meteo and `city, region, country` for `https://www.accuweather.com/en/search-locations?query=<uri>`. Passing `--open` reuses the fresh location cache for instant opens, launches Firefox via `firefox --new-tab` (fallback `xdg-open`), and invokes `oxwm-focus-firefox` so clicking from another tag jumps straight to Firefox on tag 1. `config/oxwm/config.lua` builds the `command` and `click` paths with `os.getenv("HOME")` rather than `~` to guarantee path expansion regardless of how OXWM invokes `click`.

#### Files Changed

- **`scripts/weather-status.sh`:** Executable Bash script handling `ipinfo.io` geolocation, Open-Meteo `gem_seamless` + UV fetching, 15-minute disk caching in `~/.cache/oxwm-weather/`, label-free `<temp>(<feels_like>)° <uv> <sunrise> <sunset>` output, and `--open` AccuWeather launch + `oxwm-focus-firefox`.
- **`config/oxwm/config.lua`:** Added `oxwm.bar.block.shell` for `weather-status.sh` (`interval = 60`, `click = "... --open"`, Matugen `block_color`, `underline = true`) and divider right before the `datetime` block.

---

### Part 15: Material You Frosted Glass (`st`, Rofi, Dunst) & Intel-Pinned `picom` v13 GLX

#### Design Philosophy & Decisions

- **Background-Only ARGB Opacity + Heavy Frost:** All three frosted surfaces (`st`, `Rofi`, and `Dunst`) use background-only ARGB opacity (**75%**, unified in Part 23: `alpha = 0.75` in `config/st/config.h` and `bf` hex alpha suffix on Matugen `surface_container` / `surface_container_high` / `surface_container_low` / `error_container`, superseding the initial 95%/88% `e0` split) with `dual_kawase` blur (`blur-strength = 7`) so frosted glass reads clearly without dimming text, icons, `1px` `outline_variant` borders, or M3 pills.
- **Native `picom` v13 `rules` via `pkgs.writeText`:** `picom` v13 requires libconfig lists `( { ... }, { ... } )` for `rules`, whereas NixOS's `services.picom.settings` serializes Nix lists as `[ ... ]` arrays (syntax error in v13) and injects legacy `wintypes`/`active-opacity` keys. Keeping `services.picom = { enable = true; backend = "glx"; };` for systemd unit scaffolding while overriding `systemd.user.services.picom.serviceConfig.ExecStart` to load `pkgs.writeText "picom.conf"` gives clean, warning-free per-window `blur-background` and exact `corner-radius` clipping (`28` for `Rofi`, `20` for `Dunst`, `0` for `St`/`st-256color` and all other windows) so blur never bleeds past rounded M3 corners and never runs on Firefox, `mpv`, or `quickshell` (`qylock`).
- **Intel iGPU Offload Pin & Docked Sync Compatibility:** Setting `Environment = lib.mkIf config.hardware.nvidia.prime.offload.enable [ "__GLX_VENDOR_LIBRARY_NAME=mesa" "__NV_PRIME_RENDER_OFFLOAD=0" ];` on `systemd.user.services.picom.serviceConfig` guarantees `picom --backend glx` opens only Intel Mesa (`/dev/dri/renderD128`, `libGLX_mesa.so`) in default PRIME offload mode while automatically omitting the Mesa pin in `specialisation.docked` (preserving `allow_rgb10_configs=false` in both modes).
- **Rofi & Dunst ARGB Surface Transitions:** Rofi switches from XRender-era `transparency: "screenshot"` to `transparency: "real"` with `@surface-container-glass` (`{{ colors.surface_container.default.hex }}bf`); Dunst keeps `transparency = 0` and uses `#RRGGBBbf` on card `background` fields so typography, `Papirus-Dark` icons, and pill progress bars stay 100% opaque.

#### Files Changed

- **`configuration.nix`:** Switched `services.picom` to `backend = "glx"`, added native `picom` v13 `pkgs.writeText "picom.conf"` (`dual_kawase`, `blur-strength = 7`, scoped `rules` for `St`/`st-256color`, `Rofi` `28px`, `Dunst` `20px`, `quickshell`), and added `lib.mkIf config.hardware.nvidia.prime.offload.enable` Intel Mesa GLX env pins.
- **`config/matugen/templates/rofi-colors.rasi` & `config/rofi/matugen.rasi`:** Added `surface-container-glass` (`#RRGGBBbf`) and switched `window` to `transparency: "real"` + `background-color: @surface-container-glass` (preserving `border-radius: 28px`).
- **`config/matugen/templates/dunstrc` & `config/dunst/dunstrc`:** Appended `bf` alpha to card `background` colors while keeping `transparency = 0` and `corner_radius = 20`.

---

### Part 20: Material You Rofi Applets & Control Center Hub

#### Design Philosophy & Decisions

- **Zero Extra Matugen Templates & Frosted Glass Alignment:** All three applet themes (`popover-grid.rasi`, `popover-list.rasi`, `wallpaper-grid.rasi`) `@import "~/.cache/matugen/rofi-colors.rasi"` and preserve `border-radius: 28px` + `background-color: @surface-container-glass`, automatically inheriting live `themeswitch` Material You tokens and `picom` v13's `class_g = 'Rofi'` `dual_kawase` blur (`corner-radius = 28`) without adding any Matugen templates.
- **Hybrid OXWM Bar Popovers + Control Center Hub:** Because `oxwm`'s bar has no native popups/sliders, clicking **Battery** opens `rofi-power.sh`, clicking **Volume** opens `rofi-audio.sh`, and clicking the far-right `󰒓` block (or pressing `Super+C`) opens `rofi-control-center.sh` (an `adi1090x/rofi`-inspired 2×4 M3 tile grid with live Wi-Fi/Volume/Battery/Profile status and `← Back` drill-down navigation).
- **Single-Click Activation (`MousePrimary`) with Safe Password Prompt Override:** All three applet `.rasi` themes set `hover-select: true; me-select-entry: ""; me-accept-entry: "MousePrimary";` so hovering highlights an item and a single left-click activates it. For the Wi-Fi password prompt in `rofi-wifi.sh`, passing `printf '' |`, a `0.15s` X11 grab-release delay, and `-me-accept-entry "" -me-select-entry ""` prevents clicking the prompt from immediately submitting an empty password; unsaved `802.1X` enterprise networks (e.g., `eduroam`) fall back to `st -e nmtui`.
- **Native System Backends & Instant Startup:** `rofi-audio.sh` parses `wpctl status` and switches sinks via `wpctl set-default` (avoiding `pactl`, which is not installed); `rofi-control-center.sh` and `rofi-wifi.sh` read the active SSID via `nmcli connection show --active` (never triggering a slow Wi-Fi rescan on open); `rofi-wallpaper.sh` caches `320x200` thumbnails in `~/.cache/rofi-wall-thumbs/` via `imagemagick` (`magick`) for instant 4×2 grid previews alongside a Matugen scheme switcher; `rofi-clipboard.sh` uses `pkgs.haskellPackages.greenclip` backed by a declarative `systemd.user.services.greenclip` unit in `home.nix` (Home Manager has no built-in `services.greenclip` module).
- **Least-Privilege Passwordless GUI Toggles:** Six narrowly-scoped `NOPASSWD` rules in `configuration.nix` (`rfkill {unblock,block} bluetooth`, `systemctl {start,stop} bluetooth.service`, `systemctl {start,stop} rustdesk.service`) allow `rofi-bluetooth.sh`, `rofi-wifi.sh`, and `rofi-power.sh` to toggle battery-mode Bluetooth and on-demand services without a terminal password prompt.

#### Files Changed

- **`config/rofi/applets/themes/{popover-grid,popover-list,wallpaper-grid}.rasi`:** Three M3 frosted-glass Rofi layouts (`510px` top-right tile grid, `470px` top-right list card, `980px` centered 4×2 wallpaper grid) with single-click activation.
- **`scripts/rofi-applets/{rofi-control-center,rofi-audio,rofi-wifi,rofi-bluetooth,rofi-power,rofi-wallpaper,rofi-screenshot,rofi-clipboard}.sh`:** Eight self-contained applet scripts covering Control Center, PipeWire sinks/volume, NetworkManager Wi-Fi + Tailscale/RustDesk, Bluetooth + `rfkill`, Power profiles + Legion battery conservation + refresh rate + on-demand services, Wallpaper + Matugen scheme picker, `maim`/`xclip` Screenshot tiles, and `greenclip` Clipboard history.
- **`config/oxwm/config.lua` & `config/oxwm/keybinds/keys.lua`:** Wired `click` handlers on Battery, Volume, and `󰒓` Control Center blocks; added `Super+C`, `Super+V`, `Super+W`, and `Super+Shift+P`.
- **`home.nix`:** Added `pkgs.haskellPackages.greenclip`, `pkgs.imagemagick`, and `systemd.user.services.greenclip` (`WantedBy = [ "graphical-session.target" ]`).
- **`configuration.nix`:** Added 6 scoped `NOPASSWD` `sudo` rules for `rfkill` Bluetooth and `systemctl` `bluetooth.service`/`rustdesk.service`.

---

### Part 23: Unified 75% Frosted Glass Opacity (`st`, Rofi, Dunst)

#### Design Philosophy & Decisions

- **Why 88% (`e0`) Felt Visually Invisible:** With `picom`'s `dual_kawase` at `blur-strength = 7`, an 88% opaque dark surface only lets 12% of an already heavily diffused backdrop through, making Rofi and Dunst appear nearly solid over dark apps or low-contrast wallpaper regions.
- **Unified 75% (`0.75` / `bf`) Across `st`, Rofi & Dunst:** Lowering all three to **75% background opacity** makes the frosted glass immediately legible while keeping monospace terminal text, ANSI colors, and notification typography sharp even over bright wallpaper areas. Layered glass (Dunst over `st`) remains cleanly separated via Material 3 tonal elevation (`surface` on `st` < `surface_container` on Rofi < `surface_container_high` on Dunst + `1px` `outline_variant` border). `st` retains `Ctrl+Shift+O` / `Ctrl+Shift+P` (`changealpha` ±`0.05`) for per-window overrides.
- **`Xvfb :99` Rofi Visual Quirk vs. Real Intel Xorg:** In headless `Xvfb :99`, Rofi's `transparency: "real"` selects a BGRX depth-32 visual (`0x21e`, `RGBA8880` with no alpha mask) that `picom` binds with `rgba 0` (rendering opaque + R/B-swapped in `Xvfb`), whereas real Intel Xorg on `DISPLAY=:0` exposes true `ARGB8888` depth-32 visuals (`0xff0000, 0xff00, 0xff`) so `dual_kawase` blur composites normally.

#### Files Changed

- **`config/st/config.h`:** Changed `float alpha = 0.95;` → `float alpha = 0.75;`.
- **`config/matugen/templates/rofi-colors.rasi`:** Changed `surface-container-glass` suffix from `e0` → `bf` (`75%`, inherited by main Rofi and all applets).
- **`config/matugen/templates/dunstrc` & `config/dunst/dunstrc`:** Changed card `background` alpha suffixes from `e0` → `bf` (`[urgency_low]`, `[urgency_normal]`, `[urgency_critical]`, `[volume]`, `[brightness]`, `[opacity]`).

---

### Part 24: YouTube Music Desktop Integration (`wnpcli`, `WebNowPlaying`, Rofi Media Applet, Dunst & OXWM Bar)

#### Design Philosophy & Decisions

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

#### Files Changed

- **`flake.nix` & `flake.lock`:** Added `wnpcli` flake input (`github:keifufu/WebNowPlaying-CLI`, `nixpkgs.follows`).
- **`home.nix`:** Imported `inputs.wnpcli.homeManagerModules.wnpcli`; enabled `pkgs.playerctl`, `services.playerctld`, and `programs.wnpcli` (+ `service.enable = true`); enabled Firefox `media.hardwaremediakeys.enabled` and force-installed signed AMO `WebNowPlaying` + `Violentmonkey` via `programs.firefox.policies.ExtensionSettings`.
- **`scripts/notify.nix`:** Added `media-notify` (`play-pause|next|prev|stop|loop|shuffle|status`, YTM-first via `wnpcli` with non-YTM Firefox blocking) and event-driven `music-notify-daemon` + `systemd.user.services.music-notify` (with `pkgs.dunst` in `runtimeInputs`).
- **`scripts/ytm-wnp-fix.user.js`:** Violentmonkey userscript (v2.0) restoring `ytmusic-player-bar.playerApi`, exposing live `shuffle-on` via `window._wnp.YouTubeMusic.info.shuffle`, and fixing `setRepeat`/`setShuffle` inner-button clicks.
- **`scripts/rofi-applets/rofi-music.sh` & `scripts/rofi-applets/rofi-control-center.sh` & `config/rofi/applets/themes/popover-grid.rasi`:** Added single-click M3 Media applet (displaying live `Loop (Off/All/One)` and `Shuffle (On/Off)`, routing controls via `media-notify`), added `Media (Playing/Paused)` tile to Control Center, and bumped `popover-grid.rasi` `listview.lines` from `4` → `5`.
- **`scripts/media-status.sh`, `config/oxwm/config.lua`, `config/oxwm/keybinds/keys.lua`:** Added compact clickable OXWM bar now-playing block (`interval = 2`, 28-char truncation, opens `rofi-music.sh` on click) and cohesive `Super+Alt+*` + `XF86Audio*` media keybinds.
- **`config/matugen/templates/dunstrc` & `config/dunst/dunstrc`:** Added `[media]` rule (`stack_tag = media`, `75%` `surface_container_high` `#...bf`, `timeout = 4`).

---

### Part 31: Rofi Clipboard Applet Clear Fix (`greenclip` Daemon Restart, Image Wipe & Declarative `greenclip.toml`)

#### Design Philosophy & Decisions

- **Why Bare `greenclip clear` Fails (`erebe/greenclip` v4.3.1 Architecture):**
  - `greenclip clear` only executes `storeHistory mempty`, truncating `~/.cache/greenclip.history` to 8 bytes. It does **not** notify the running `greenclip daemon`, does **not** delete cached images in `/tmp/greenclip/`, and does **not** clear active X11 selections.
  - Because `greenclip daemon` loads `~/.cache/greenclip.history` into RAM once at startup (`innerloop`) and never re-reads it, leaving the daemon running caused two bugs: (1) re-copying the pre-clear item hit `selection == lastSel` / `history[0] == selection` and skipped `storeHistory`, leaving disk history empty so the copy never appeared in Rofi; (2) copying any _different_ item flushed the daemon's entire stale in-memory history back to disk, resurrecting cleared entries.
  - Meanwhile, `rofi-clipboard.sh` scanned `/tmp/greenclip/` directly for `"Copied Images Grid (N)"`, so undeleted image files lingered until reboot.
- **Clean 4-Step `clear_history()` Sequence & Declarative `greenclip.toml`:**
  - `clear_history()` in `scripts/rofi-applets/rofi-clipboard.sh` (used by both `--clear` and the menu's clear row) stops `greenclip.service`, runs `greenclip clear` + deletes `~/.cache/greenclip.history` and all `.png`/`.jpeg`/`.jpg`/`.bmp` files in `/tmp/greenclip`, clears X11 `CLIPBOARD` and `PRIMARY` via `xclip -selection <sel> -i </dev/null >/dev/null 2>&1` (so `greenclip`'s `getSelection` sees `mempty` → `Nothing` on startup and nothing boomerangs back), and restarts `greenclip.service` with clean RAM state.
  - Moved `~/.config/greenclip.toml` into `config/greenclip.toml` symlinked via `home.nix` with `static_history = []`, removing `greenclip`'s auto-generated v4.1 upgrade notice that previously persisted in `greenclip print` even when empty.
  - Fixed `rofi-clipboard.sh`'s image-row parser from `^image/png[[:space:]]+([-0-9]+)$` to `^image/(png|jpeg|bmp)[[:space:]].*[[:space:]](-?[0-9]+)$` (matching upstream `toRofiStr` `"image/<ext> <appName> <hash>"`) and added `img_mime()` so titled-window copies and JPEG/BMP images preview and copy cleanly.

#### Files Changed

- **`scripts/rofi-applets/rofi-clipboard.sh`:** Added `clear_history()` (stop daemon → wipe history & `/tmp/greenclip/*` → clear X11 `CLIPBOARD`/`PRIMARY` → restart daemon), added `img_mime()`, and updated regex/grid handling for `.png`/`.jpeg`/`.bmp` and non-empty `appName`.
- **`config/greenclip.toml` _(new)_ & `home.nix`:** Added declarative `greenclip.toml` with `static_history = []` and registered `"greenclip.toml" = "greenclip.toml"` in `home.nix`'s `configs` symlink map.

---

### Part 35: Noctalia `yt-music` Plugin Dependencies (`mpv-mpris` + Global `yt-dlp`)

#### Design Philosophy & Decisions

- **Single-Owner `mpv` Wrapping (`modules/features/desktop.nix`):** On NixOS, `mpv` only loads `mpris.so` when wrapped with `mpv.override { scripts = [ mpvScripts.mpris ]; }`. Replacing bare `mpv` in `desktop.nix` (rather than adding a second wrapped `mpv` in `noctalia.nix`) avoids a package collision while enabling MPRIS transport controls for `yt-music`, `playerctl`, and Noctalia's media widget.
- **Global `yt-dlp` (`modules/features/core.nix`):** Placed in `core.nix`'s `environment.systemPackages` per the user's request for a global CLI install, satisfying `yt-music`'s cookie extraction (`yt-dlp --cookies-from-browser firefox`), stream resolution, offline downloads, and track stats (verified all 5 `scripts/health.sh` checks passing: `ytdlp`, `mpv`, `nc`, `curl`, `jq`).

#### Files Changed

- **`modules/features/desktop.nix`:** Replaced `mpv` with `(mpv.override { scripts = [ mpvScripts.mpris ]; })` in `environment.systemPackages`.
- **`modules/features/core.nix`:** Added `yt-dlp` to `environment.systemPackages`.

---

### Part 38: Hardware OLED Brightness (i915 DPCD) & Luciole in Umbriel (`3c7d17f0`)

_(Companion to [theming-and-session.md](theming-and-session.md) Part 37 — the Noctalia `[theme]`/template pipeline and `theme-switch.sh`/`theme-reload.sh` unification are documented there.)_

#### Design Philosophy & Decisions

- **Hardware eDP DPCD AUX backlight (`modules/features/boot.nix`):** Added `"i915.enable_dpcd_backlight=1"` and `"acpi_backlight=native"` to `boot.kernelParams`, exposing `/sys/class/backlight/intel_backlight` so the OLED panel dims at hardware bit-depth in **both** sessions (Noctalia Wayland and oxwm X11) — no software gamma crushing, HDR-safe, and lowering brightness genuinely lowers panel power draw. Noctalia pins the device via `[brightness.monitor."eDP-1"]` (`backend = "backlight"`, `backlight_device = "intel_backlight"`, `minimum_brightness = 0.0` — 0% black allowed).
- **Dual-mode `brightness-notify` (`modules/features/desktop.nix`):** 90 ms throttle (`/tmp/brightness-notify.throttle`) then a two-tier path. **Hardware path** (active when `i915.enable_dpcd_backlight=` is in `/proc/cmdline` and `intel_backlight/max_brightness` exists): `brightnessctl -d intel_backlight set 5%±`, percent read back from sysfs (`int(brightness * 100 / max_brightness + 0.5)`). **xrandr fallback** (pre-reboot or `brightnessctl` failure): finds the connected `eDP*` output, reads current `Brightness:` from `xrandr --verbose --current`, steps ±0.05 clamped to `[0.0, 1.0]`, applies `xrandr --output <out> --brightness <new>`. Then fires `oxwm-rgb-sync brightness "$bright" &` (non-blocking) and the stacked `dunstify -a brightness -r 9991 -t 1500 -u low -h int:value:"$bright"` OSD.
- **Wayland/backlight-aware `oxwm-rgb-sync` (`modules/features/hardware.nix`):** `get_screen_brightness()` reads the `intel_backlight` sysfs (`brightness/max_brightness`) whenever `i915.enable_dpcd_backlight=` is on the cmdline **or** `WAYLAND_DISPLAY` is set (where `xrandr` doesn't exist), falling back to `xrandr` otherwise; clamps to `[0, 100]` with a 12% floor. The `brightness <pct>` subcommand drives OpenRGB device 0 LED brightness; full `sync` reads the Material You `primary` from `~/.cache/matugen/qylock-colors.json`, boosts saturation ×1.8 with gamma 1.8 (`vivid_led_hex`), and is AC-only (battery → `off` via the `off` subcommand). Umbriel's `XF86MonBrightnessUp/Down` keybinds chain `noctalia msg brightness-up/down` + `oxwm-rgb-sync brightness &` so keyboard RGB always mirrors screen brightness in the Wayland session too.
- **Luciole as Umbriel's default file manager:** Added the `luciole = { url = "github:noctalia-dev/luciole"; inputs.nixpkgs.follows = "nixpkgs"; };` flake input; `modules/features/noctalia.nix` imports `inputs.luciole.nixosModules.default` and sets `programs.luciole.enable = true` (desktop id `dev.noctalia.luciole.desktop`). `Mod+E` spawns Luciole inside Umbriel (oxwm keeps `Super+E` → Yazi via `yazi-matugen.sh`). Session scoping uses the XDG MIME Apps spec: Umbriel exports `XDG_CURRENT_DESKTOP=umbriel`, so `~/.config/umbriel-mimeapps.list` (`[Default Applications] inode/directory=dev.noctalia.luciole.desktop`) overrides the default strictly inside Umbriel, while oxwm keeps `pcmanfm-qt.desktop` via `xdg.mimeApps` in `theming.nix`. Verified live: `XDG_CURRENT_DESKTOP=umbriel xdg-mime query default inode/directory` → `dev.noctalia.luciole.desktop`; `XDG_CURRENT_DESKTOP=oxwm ...` → `pcmanfm-qt.desktop`. Luciole picks up the active palette through Noctalia's `luciole` builtin template (`~/.config/luciole/colors.toml`).

#### Files Changed

- **`modules/features/boot.nix`:** Added `i915.enable_dpcd_backlight=1` + `acpi_backlight=native` kernel params.
- **`modules/features/desktop.nix`:** Rewrote `brightness-notify` with the hardware `intel_backlight` path + `xrandr` fallback + `oxwm-rgb-sync brightness` sync.
- **`modules/features/hardware.nix`:** `oxwm-rgb-sync` `get_screen_brightness()` sysfs/Wayland-aware read + `brightness` subcommand clamping.
- **`flake.nix` & `flake.lock`:** Added the `luciole` flake input (`github:noctalia-dev/luciole`, `nixpkgs` follows).
- **`modules/features/noctalia.nix`:** `programs.luciole.enable`, `Mod+E` keybind, `[brightness]` settings, and `umbriel-mimeapps.list` (detailed in theming-and-session.md Part 37).
