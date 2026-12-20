# Rofi Applets, Dunst Notifications & Greenclip Clipboard

> **Master Router & Filing Rules:** [../model-setup.md](../model-setup.md)
> **Owns:** `config/{rofi,dunst,greenclip.toml}`, `scripts/rofi-applets/*` (plus `dunstPatched`, `rofi`, and `greenclip` in `modules/features/desktop.nix`)
> **Scope:** Material 3 Rofi launcher + 7 applets + Control Center Hub, Dunst frosted-glass notifications (with Firefox focus & terminal chime), and `greenclip` X11 clipboard history.

---

## Quick Reference & Gotchas

- **Font Stack (`Inter` + Nerd Font Symbols):** Rofi and Dunst use `Inter` UI typography (falling back via fontconfig to `Symbols Nerd Font` + `Noto Color Emoji`); keep `JetBrainsMono Nerd Font` for monospace terminals/metrics.
- **Wayland Isolation:** `greenclip.service` and `music-notify.service` are gated with `ConditionEnvironment = "!WAYLAND_DISPLAY"` so they run exclusively in the `oxwm` X11 fallback and never fire into Noctalia/Umbriel.
- **Isolated Testing:** Always test `dunst` inside `Xvfb :99` wrapped in `dbus-run-session` so `:0`'s live daemon is never disturbed.

---

## Architecture, Design Philosophy & Files Changed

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

