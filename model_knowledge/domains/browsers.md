# Browsers (Firefox, Chrome), `browse` CLI & Headed Desktop/Browser Automation

> **Master Router & Filing Rules:** [../model-setup.md](../model-setup.md)
> **Owns:** `modules/features/browsers.nix`, `modules/features/_browse-package-lock.json`, `config/firefox/*`, `config/chrome/*`
> **Scope:** Firefox MatugenFox + M3 `userChrome.css` + click-to-focus tab notifications, Google Chrome native Material You policy + MV3 `matugen-chrome` extension, Browserbase `browse` CLI + `chrome-debug`, and headed `DISPLAY=:0` + `oxwm` automation patterns.

---

## Quick Reference & Gotchas

- **Firefox Material You `userChrome.css`, Light/Dark Support & Preferences Ownership:** Home Manager owns the active `firefox` binary (`/etc/profiles/per-user/${user}/bin/firefox`), so Firefox prefs/policies live in `modules/features/browsers.nix` HM under `programs.firefox.policies` (`ATBC@EasonWong` is explicitly blocked via `ExtensionSettings` so `MatugenFox` themes every tab uniformly). Keep `config/firefox/userChrome.css` bound to MatugenFox's live `browser.theme` CSS variables and `prefers-color-scheme: light` rules so `themeswitch` updates Firefox chrome/menus/homepage live in both dark and light modes. Profile CSS symlinks are managed profile-agnostically by `home.activation.firefoxChromeSymlinks` (discovers `*.default*` profiles in `~/.config/mozilla/firefox` and `~/.mozilla/firefox` instead of hardcoding a profile hash).
- **Browserbase `browse` CLI, `chrome-debug` & `browsermcp` (`modules/features/browsers.nix`, `~/.gemini/config/mcp_config.json`):** `browse` is the primary declarative Chrome tool (`pkgs.buildNpmPackage`, `dontNpmBuild = true`, `npmFlags = [ "--ignore-scripts" ]`, no `BROWSERBASE_API_KEY`); prefer `browse --local` for isolated/parallel headless tasks, `chrome-debug` + `--auto-connect` for persistent logged-in agent sessions without exposing main-profile passwords, and `chrome://inspect/#remote-debugging` + `--auto-connect` for on-demand main-profile control (only prefer `browsermcp` when using its Chrome extension for batched Playwright-locator calls). Remember `npm prefix -g` is read-only in `/nix/store`, so never run `npm install -g browse` or `browse skills install` (the `agy` marketplace plugin already provides the patched skill). Both `--auto-connect` workflows coexist: `chrome-debug` uses `--remote-debugging-port=9222 --remote-allow-origins=chrome-extension://eehocofokmabjeilfekfljabopnoakch --user-data-dir="$HOME/.config/google-chrome-debug"` (Chrome 136+ rejects `--remote-debugging-port` on `~/.config/google-chrome` and Chrome 158 requires `--remote-allow-origins`), while `chrome://inspect/#remote-debugging` relies on the `postPatch` TCP liveness fallback in `modules/features/browsers.nix` (only run one on port `9222` at a time). Upgrade `browse` by updating `version`, `src.hash`, regenerating `modules/features/_browse-package-lock.json` + `npmDepsHash` (`nix run nixpkgs#prefetch-npm-deps`), staging both files, and running `nrs`; remove cleanly by deleting the browse block in `modules/features/browsers.nix` + `modules/features/_browse-package-lock.json`.
- **Google Chrome Matugen Theming & `picom` Menu Rule:** Chrome UI uses `BrowserThemeColor` = `surface_container_high` via `/var/cache/matugen-chrome/matugen.json` exposed directly as `/etc/opt/chrome/policies/managed` (directory-level symlink so `inotify` fires on atomic `mv -f`). Websites (`github.com`, `youtube.com`, `music.youtube.com`) share `config/dusky_sites/` + `firefox_websites.css` via `matugen-chrome` (`cdpnbdmddbapmakcheeonlehdmgjnpop`, loaded unpacked from `~/.local/share/matugen-chrome`); keep the 20s `{"type": "ping"}` keepalive in `matugen_chrome_host.py` so Chrome MV3 doesn't suspend the service worker after 30s. Keep `window_type = 'menu'` in `modules/features/desktop.nix`'s `picom` `blur-background = false` rule so Chrome right-click menus don't get a frosted blur halo.
- **Headed `DISPLAY=:0` + `oxwm` Desktop/Browser Automation Pattern:** Only touch `DISPLAY=:0` when the user explicitly requests headed mode (default visual tests still belong in `Xvfb :99`). Combine `browse` (DOM/JS/clicks) with X11 tools (`xdotool`, `maim`, `xprop`, `nix-shell -p xwininfo`) for WM/compositor/native-menu verification: save the visible foreground window (`X >= 0`) before switching tags, locate the target window across `super+<1..9>` by checking `X >= 0` (`oxwm` omits `_NET_CURRENT_DESKTOP`/`_NET_WM_DESKTOP` and parks inactive tags at `X < 0`), use `google-chrome "<url>" &` + `ctrl+w` for quick headed tab verification when CDP's Allow prompt isn't needed, diff `xwininfo -root -children` around clicks to capture native popup IDs for `xprop`, and always restore both the original wallpaper (`~/.cache/matugen/wallpaper`) and starting `oxwm` tag afterwards.
- **Declarative Default Browser (`xdg.mimeApps` Dendritic Merge):** `~/.config/mimeapps.list` is a read-only Home Manager symlink, so clicking "Make Default" in Firefox or running `xdg-settings set` cannot persist; without explicit `http`/`https` handlers, `xdg-open` falls back alphabetically to `com.google.Chrome.desktop`. Keep Firefox's `xdg.mimeApps.defaultApplications` + `home.sessionVariables.BROWSER = "firefox"` inside `modules/features/browsers.nix` HM (Home Manager automatically merges `xdg.mimeApps.defaultApplications` with `modules/features/theming.nix`'s `inode/directory = pcmanfm-qt.desktop`).

---

## User Prompts & Approved Requirements

5. **Firefox Tab Notifications — Click-to-Focus & Markdown Formatting ([`2e01c21b`](conversation://2e01c21b-e994-42dd-9ea6-77db22e37414), 2026-11-21):**
   - _Prompts:_
     - _"fix the notification for Firefox so when tabs send a notification to desktop, I immediately go to Firefox and to that specific tab, and make sure formatting doesn't just display raw characters like `_` (e.g., Gemini chat notifications)."\*
     - _"is this implementation performant compared to standard, should I expect any noticeable lag?"_
   - _User decisions:_ Trigger jump on **left-click** (not automatically on arrival).

21. **Material You (M3) Firefox Chrome, Right-Click Menus, New Tab & GTK Popovers ([`988ac8c4`](conversation://988ac8c4-4a7c-4e16-8f02-65a18158e787), 2026-11-30):**
    - _Prompts:_
      - _"is there any way to modify firefox and its right click menu so that it uses material you themeing and uses matguen coloring. use `model_knowledge/model-setup.md` if necessary."_
      - _"go with option 1. Follow material you theming. Ask me if its something that is up to personal preference."_ → _(Selected: floating M3 pill tabs, filled primary accent pill hover on right-click menu items, and also style `about:newtab` + round GTK menus/popovers.)_
      - _"go ahead and log it inot model-setup.md"_
    - _User decisions:_ Custom declarative `userChrome.css` bound to MatugenFox's live `browser.theme` variables (zero-restart `themeswitch`) with floating M3 pill tabs, pill URL bar, rounded `16px` floating right-click context menus with filled primary accent pill hover states, matching M3 `userContent.css` for `about:newtab`/`about:home`, and rounded `16px` GTK3/GTK4 menus/popovers in `colors-gtk.css`.

32. **Declarative Browserbase `browse` CLI & `chrome-debug` Profile for Antigravity CLI `browse` Plugin (`--local` / `--auto-connect`) ([`1ad6938a`](conversation://1ad6938a-059b-45d8-80ea-0182e47f52fe), 2026-12-03):**
    - _Prompts:_
      - _"can you plan before implementing. does my system currently fully support the browse plugin i installed for agy cli in its built in plugin manager. If not, can you add it"_ → _"make sure to follow `@[model_knowledge/model-setup.md]` if you need info"_
      - _"i plan to use browse strictly in --local mode with my installed chrome."_ → _"go with option 1"_ → _"yup, looks good, go ahead and write the implementation plan and built it."_ → _"add it to .gitignore and document everything following its strict documentation rules in the model-setup.md file."_
      - _"is my current chrome profile set up correctly so that i could have browse agy attach to it? if not write up an implementation plan addressing this issue"_ → _"do option 1 then"_ → _"alright, add it to model-setup.md following its strict documentation rules."_ → _"what if i want to customize my main google chrome profile using agy, wouldnt this temporary profile stop me from doing that?"_ → _"alright, add it do option 2"_
    - _User decisions:_ Scope strictly to `--local` / `--auto-connect` mode using `pkgs.google-chrome` (no `BROWSERBASE_API_KEY` or `--remote` wiring), package `browse@0.12.0` declaratively in a self-contained Home Manager module (`modules/browse.nix` via `pkgs.buildNpmPackage`, matching `modules/koharu.nix`), patch `local-cdp-discovery.js` in `modules/browse.nix` with a TCP liveness fallback so `browse --auto-connect` also discovers Chrome's main profile when `chrome://inspect/#remote-debugging` is toggled on, add an on-demand `chrome-debug` Zsh alias in `home.nix` (`--remote-debugging-port=9222`, `--remote-allow-origins=chrome-extension://eehocofokmabjeilfekfljabopnoakch`, dedicated `--user-data-dir="$HOME/.config/google-chrome-debug"`) for isolated persistent agent sessions, and ignore `docs/superpowers/` in `.gitignore`.

33. **Google Chrome Matugen Theming, Right-Click Menu Blur Fix & Headed Desktop/Browser Automation Workflow ([`7efee0de`](conversation://7efee0de-8d5b-4465-9a22-c9ed9048444f), 2026-12-03):**
    - _Prompts:_
      - _"can you add matugen theming to google chrome like I currently have in firefox. I want the websites that are mtugen themed in firefox to also be matugen themed in google chrome. Verify with screenshots. Ask me about any option where its up to user preference. Additionally, i noticed that theres a weird blur around right click menus in google chrome. Run this in my current browser session in headed mode."_
      - _"go with the native chrome maerial you option."_ → _"go with option 1"_ → _"lgtm"_ → _"use native model and execute the plan"_
      - _"alright go ahead, but one complaint i have is that the matugen theme in chrome is really ugly compared to firefox, is there a theme or browser theming that could fix how ugly it looks (still kept it material you) and still have it be dynamically loaded. Also dynamic loading in chrome seems to be very slow compared to firefox, is that an issue that can be easily resolved. If it requires a hacky solution, ignore the problem"_
      - _"can you put in `@[nixos-dotfiles/model_knowledge/model-setup.md]` how you manipulated my desktop to do what you wanted to do as it seemed to enhance the capability of browse and what you were able to do with the browser. Put in your workflow for browse and manipulating the desktop to get to where you want to go"_
    - _User decisions:_ Use Chrome's native Material You (`BrowserThemeColor` policy, tuned to `surface_container_high` so the toolbar stays a sleek dark Material You surface instead of loud saturated `source_color`), build a declarative MV3 Chrome extension + Python native messaging host (`matugen-chrome`) sharing `config/dusky_sites/` and `firefox_websites.css` as the single source of truth with a 1s poll + 20s keepalive heartbeat (leaving Chromium's hardcoded policy-loader debounce un-hacked), fix the Chrome right-click menu blur halo in `picom`, and document the combined `browse` + X11/`oxwm` headed desktop manipulation workflow in `model-setup.md`.

36. **Declarative Firefox Default Browser via Dendritic `xdg.mimeApps` Merge ([`2431a188`](conversation://2431a188-bb72-4081-a521-a52db2917c93), 2026-12-07):**
    - _Prompts:_
      - _"Also how do i make firefox my default browser again?"_ → _"apply it yourself, do it in the way thats most true to dendritic philosphy for nixos"_
    - _User decisions:_ Declare Firefox's web MIME associations and `BROWSER = "firefox"` directly in `modules/features/browsers.nix` HM rather than `modules/features/theming.nix`, letting Home Manager merge `xdg.mimeApps` across feature modules.

---

## Architecture, Design Philosophy & Files Changed

### Part 5: Firefox Tab Notifications — Click-to-Focus & Markdown Formatting

#### Design Philosophy

- **Two-Part Focus Chain (`oxwm` + Firefox):** Previously, Dunst mapped `mouse_left_click = close_current`, so clicking a notification dismissed it without invoking Firefox's `"default"` D-Bus action. Furthermore, `oxwm` hides windows on inactive tags off-screen (`X < 0`) and ignores cross-tag `_NET_ACTIVE_WINDOW` client messages. Switching `mouse_left_click` to `do_action, close_current` emits `ActionInvoked(id, "default")` (so Firefox switches to the exact originating tab), while a small C hook in `dunstPatched` spawns `oxwm-focus-firefox` asynchronously to switch `oxwm` to tag 1 (`Super+1`) whenever Firefox is off-screen (`X < 0`) and ensure Firefox receives focus.
- **Native Markdown-to-Pango in Dunst (No D-Bus Proxy):** Rather than running a fragile D-Bus proxy or replacing notifications via `dunstify -r` (which would destroy Firefox's `default` action), `dunstPatched` converts Markdown (`**bold**`, `*italic*`, `***bold italic***`, word-boundary `__bold__`/`_italic_`, `` `code` ``, fenced code blocks, `~~strike~~`, `# Headings`, `* `/`-` bullets → `• `, `[label](url)` → `<u>label</u>`, backslash escapes) directly in `src/markup.c` while preserving existing Pango/XML tags, snake_case identifiers, and math expressions (`2 * 3 * 4`). Every converted string is validated with `pango_parse_markup()`, falling back to the original text if Pango ever rejects it.
- **Consistent Matugen Dunst Startup:** Updated `oxwm.autostart` to launch `dunst -config ~/.cache/matugen/dunstrc` when available (instead of starting with the static fallback until `themeswitch` runs), and synced both `config/matugen/templates/dunstrc` and `config/dunst/dunstrc`.

#### Files Changed

- **`config/dunst/dunst-firefox-markdown.patch`:** Unified diff against Dunst `1.13.2` adding `markup_markdown_to_pango()` in `src/markup.c`/`src/markup.h`, applying it to `MARKUP_FULL` bodies and summaries, and invoking `oxwm-focus-firefox` from `notification_do_action()` in `src/notification.c` for Firefox notifications.
- **`configuration.nix`:** Added `oxwm-focus-firefox` (`writeShellApplication`) and `dunstPatched` (`pkgs.dunst.overrideAttrs`), replacing `pkgs.dunst` in `environment.systemPackages`.
- **`config/matugen/templates/dunstrc` & `config/dunst/dunstrc`:** Set `mouse_left_click = do_action, close_current`, `mouse_middle_click = close_current`, fixed `/usr/bin/` paths in the fallback `dunstrc`, and added a `[firefox]` rule (`appname = Firefox`, `timeout = 6`).
- **`config/oxwm/config.lua`:** Updated `oxwm.autostart` to launch `dunst` with `~/.cache/matugen/dunstrc` if present.

---

### Part 21: Material You (M3) Firefox Chrome, Right-Click Context Menus, New Tab & GTK Popovers

#### Design Philosophy & Decisions

- **Zero-Restart Live `themeswitch` via MatugenFox CSS Variables:** Firefox only parses `userChrome.css` once at startup, so `@import`ing a generated Matugen palette directly would require restarting Firefox on every wallpaper change. Instead, `config/firefox/userChrome.css` derives all Material 3 surface, container, outline, and accent tokens via `color-mix(in srgb, ...)` from Firefox's live `browser.theme.update()` variables (`--lwt-accent-color`, `--toolbar-bgcolor`, `--toolbar-field-background-color`, `--toolbar-field-focus-border-color`, `--autocomplete-popup-highlight-color`, etc.) that `MatugenFox` already updates live every 2s.
- **Material 3 Geometry Across Chrome, Context Menus & Panels:** Styled floating pill tabs (`--m3-radius-pill`), pill URL bar with a `2px` primary focus ring and `20px` elevated dropdown card, and `16px` rounded floating `menupopup`/`panel` cards (targeting Firefox's `--panel-*` tokens + `menupopup::part(content)` so rounded corners don't clip behind square outer boxes). Right-click menu items (`menuitem`/`menu`) and the `#context-navigation` Back/Forward/Reload/Bookmark pill row highlight with a filled Matugen primary accent pill (`--m3-primary` / `--m3-on-primary`), matching Rofi and GTK menus.
- **Cohesive New Tab & GTK Menus:** `config/firefox/userContent.css` styles `about:newtab`, `about:home`, and `about:privatebrowsing` (pill search bar, `20px` rounded shortcut tiles/cards) by `@import`ing `matugen-colors.css` (symlinked to `~/.config/matugen/generated/firefox_websites.css`). `config/matugen/templates/colors-gtk.css` was updated with matching `16px` rounded menus/popovers and `12px` pill hover states so GTK dialogs/menus match Firefox.
- **Home Manager Owns the Active `firefox` Binary:** `which firefox` resolves to `/etc/profiles/per-user/smalldog/bin/firefox` (built by `home.nix`'s `programs.firefox`), not NixOS's system-level `programs.firefox`. Enabling `toolkit.legacyUserProfileCustomizations.stylesheets` and `svg.context-properties.content.enabled` via `programs.firefox.policies.Preferences` (`Status = "default"`) in `home.nix` writes them directly into the active Firefox wrapper's `distribution/policies.json`, while out-of-store `xdg.configFile` symlinks place the CSS files into the XDG profile `~/.config/mozilla/firefox/wkv3fy19.default/chrome/`.

#### Files Changed

- **`config/firefox/userChrome.css`:** Material You (M3) styling for Firefox's tab strip (floating pill tabs), toolbar, pill URL bar, `menupopup` right-click menus (`#context-navigation` + filled primary hover pills), arrow panels, findbar, and sidebar bound to MatugenFox's live theme variables.
- **`config/firefox/userContent.css`:** Material You (M3) styling for `about:newtab`, `about:home`, and `about:privatebrowsing` consuming `matugen-colors.css`.
- **`config/matugen/templates/colors-gtk.css`:** Added `16px` rounded corners, `6px` padding, `12px` pill `menuitem`/`modelbutton` hover states, and subtle dividers for GTK3/GTK4 menus and popovers.
- **`home.nix`:** Added `toolkit.legacyUserProfileCustomizations.stylesheets` and `svg.context-properties.content.enabled` to `programs.firefox.policies.Preferences`, and out-of-store symlinked `userChrome.css`, `userContent.css`, and `matugen-colors.css` into `~/.config/mozilla/firefox/wkv3fy19.default/chrome/`.

---

### Part 32: Declarative Browserbase `browse` CLI (`modules/browse.nix`) & `chrome-debug` Alias for Antigravity CLI

#### Design Philosophy & Decisions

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
  | **`browse` (`--local`)** _(Primary, declarative)_ | Spins up isolated headless/headed Chrome (`pkgs.google-chrome`, no extension) | Background/headless automation, parallel `--session <name>` tasks, Browse.sh skills, zero risk to personal profile/passwords. |
  | **`browse` (`--auto-connect` + `chrome-debug`)** | CDP on `127.0.0.1:9222` (`~/.config/google-chrome-debug`) | Persistent logged-in agent workflows & visible bot-check handoffs while keeping main Chrome passwords isolated. |
  | **`browse` (`--auto-connect` + `chrome://inspect/#remote-debugging`)** | `DevToolsActivePort` (one-time Allow prompt per session) | On-demand interactive actions inside the main `~/.config/google-chrome` profile without a Chrome extension. |
  | **`browsermcp`** (`~/.gemini/config/mcp_config.json`, `npx -y @browsermcp/mcp@latest`) | Browser MCP Chrome extension (no debug port) | Largely absorbed by `browse`; only prefer when using its extension-connected tab for batched multi-step commands or Playwright-style locators (`getByRole`/`getByLabel`) in fewer LLM turns. |

#### Files Changed

- **`modules/browse.nix` _(new)_ & `modules/browse-package-lock.json` _(new)_:** Declarative `pkgs.buildNpmPackage` derivation for `browse@0.12.0` (`dontNpmBuild = true`, `npmFlags = [ "--ignore-scripts" ]`), `postPatch` TCP liveness fallback in `dist/lib/driver/local-cdp-discovery.js`, and matching npm lockfile.
- **`home.nix`:** Added `./modules/browse.nix` to `imports` and added the `chrome-debug` Zsh alias alongside `firefox-mcp`.
- **`.gitignore`:** Added `docs/superpowers/` so local brainstorming/planning artifacts stay untracked.

---

### Part 33: Google Chrome Matugen Theming, Right-Click Menu Blur Fix & Headed Desktop/Browser Automation Workflow

#### Design Philosophy & Decisions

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

#### Files Changed

- **`config/matugen/templates/chrome-policy.json` _(new)_, `config/matugen/config.toml`, `scripts/theme-switch.sh`:** Generates `~/.cache/matugen/chrome-policy.json` (`BrowserThemeColor` = `surface_container_high`) and atomically syncs `/var/cache/matugen-chrome/matugen.json`.
- **`config/chrome/matugen-host/matugen_chrome_host.py` _(new)_ & `test_matugen_chrome_host.py` _(new)_:** Brace-balanced `@-moz-document` parser, 1s mtime watcher + 20s MV3 keepalive heartbeat, and 4 unit tests.
- **`config/chrome/matugen-extension/{manifest.json,background.js,content.js}` _(new)_ & `home.nix`:** Declarative MV3 extension (`~/.local/share/matugen-chrome`, fixed ID `cdpnbdmddbapmakcheeonlehdmgjnpop`) and native messaging host (`matugen-chrome-native` + `~/.config/google-chrome/NativeMessagingHosts/matugen_chrome.json`).
- **`units-nix/desktop.nix`:** Wired `/var/cache/matugen-chrome` → `/etc/opt/chrome/policies/managed` + activation seed, and added `menu`/`combo`/`toolbar`/`dnd`/`splash`/`unknown` to `picom`'s `blur-background = false` rule.

---

### Part 36: Declarative Firefox Default Browser via Dendritic `xdg.mimeApps` Merge

#### Design Philosophy & Decisions

- **Feature-Owned `xdg.mimeApps` (Dendritic Option Merging):** Because Home Manager manages `~/.config/mimeapps.list` as a read-only Nix store symlink, imperative `xdg-settings set` / in-browser "Make Default" cannot persist, and undeclared web MIME types fall back alphabetically to `com.google.Chrome.desktop`. Rather than piling browser MIME types into `modules/features/theming.nix` (which owns `pcmanfm-qt`'s `inode/directory`), `modules/features/browsers.nix` declares `xdg.mimeApps.enable = true`, all five `firefox.desktop` web handlers (`text/html`, `x-scheme-handler/{http,https,about,unknown}`), and `home.sessionVariables.BROWSER = "firefox"`. Home Manager merges `xdg.mimeApps.defaultApplications` across both feature modules cleanly (verified via `xdg-settings get default-web-browser` → `firefox.desktop` and merged `~/.config/mimeapps.list`).

#### Files Changed

- **`modules/features/browsers.nix`:** Added `home.sessionVariables.BROWSER = "firefox"` and `xdg.mimeApps` (`firefox.desktop` for `text/html` and `x-scheme-handler/{http,https,about,unknown}`) inside `flake.modules.homeManager.browsers`.
