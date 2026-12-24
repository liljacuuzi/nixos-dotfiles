# Networking & Remote Access (Tailscale, RustDesk, Syncthing)

> **Master Router & Filing Rules:** [../model-setup.md](../model-setup.md)
> **Owns:** `modules/features/networking.nix`
> **Scope:** Declarative Tailscale + AC-only battery optimization, RustDesk unattended access (`rustdesk.service`), Direct IP over Tailscale (`21118`), SDDM `xhost +SI` X11 authorization, and auto-lock inhibition while RustDesk is running.

---

## Quick Reference & Gotchas

- **Tailscale (`tailscaled.service` & `tailscaled-set.service`):** Both units set `ConditionACPower = true` in `modules/features/networking.nix` and are stopped/started by `battery-mode` / `ac-mode` (`modules/features/power.nix`). Do **not** run `tailscale down` in power scripts (sets `WantRunning=false` and prevents automatic reconnect on AC); stopping `tailscaled.service` cleanly tears down `tailscale0` and restores DNS via `ExecStopPost=tailscaled --cleanup` while preserving `WantRunning=true`. `smalldog` is configured as operator (`--operator=smalldog`), so `tailscale up`/`status`/`set` run without `sudo`.
- **RustDesk Unattended Access (`rustdesk.service`):** Nixpkgs has no `services.rustdesk` client module; `pkgs.rustdesk-flutter` + custom `systemd.services.rustdesk` (`rustdesk --service` as `root`, `ConditionACPower = true`) live in `modules/features/networking.nix` and are stopped/started by `battery-mode`/`ac-mode` (`modules/features/power.nix`). Keep `"/run/wrappers"` and `"/run/current-system/sw"` in the service `path` so `rustdesk --service` can invoke `sudo` to launch `rustdesk --server` as `smalldog`. Keep `xhost +SI:localuser:smalldog` in `displayManager.sessionCommands` (`modules/features/desktop.nix`, because SDDM uses randomized `/tmp/xauth_*` cookies while `~/.Xauthority` is empty, so `rustdesk --server` fails with X11 auth errors without it), and keep Direct IP Access (`direct-server = 'Y'`, TCP `21118`) enabled in `~/.config/rustdesk/RustDesk2.toml` so Tailscale peers (`tailscale0`, trusted in firewall) can connect directly on restrictive campus Wi-Fi like UBCO Secure.
- **UxPlay AirPlay Mirroring + Avahi (`uxplay.service`):** Use `services.avahi.settings.publish.{disable-publishing,disable-user-service-publishing,publish-addresses}` (not the obsolete `services.avahi.publish.{enable,userServices}` options). Always pass `-p` (fixed ports: TCP `7000,7001,7100`, UDP `6000,6001,7011`), `-s 2560x1600@30`, `-fps 30`, `-h265`, `-FPSdata`, and `LIBVA_DRIVER_NAME=iHD` so GStreamer VA-API decodes on the Intel iGPU without waking the RTX 5060. **Do NOT use `-pin` with modern iPadOS (`AirPlay/1005.13.1`)**: `uxplay 1.73.7`'s `pair-setup-pin` rejects the iPad's 20-byte SRP proof with `Client Authentication Failure (client_proof_len 20 invalid)`, causing an infinite PIN prompt loop. Use `-restrict -allow <device_id>` (`UXPLAY_ALLOWED_DEVICES="16:61:6F:57:D5:6B"`, plus optional `~/.config/uxplay/allowed-devices`) for zero-friction device-ID access control instead. `scripts/uxplay-daemon.sh` writes atomic telemetry to `$XDG_RUNTIME_DIR/uxplay/status.json`; `uxplay.service` is registered in `my.power.batteryStopUserServices`.

---

## User Prompts & Approved Requirements

16. **Declarative RustDesk Unattended Access (`rustdesk-flutter`) & AC/Battery Power Switching ([`19c2f778`](conversation://19c2f778-e8d8-4217-b3ab-c02403176102), 2026-11-29):**
    - _Prompts:_
      - _"how do i enable unattended acess for rustdesk"_ → _"yes please go ahead, use `model_knowledge/model-setup.md` if necessary"_
      - _"can you do the optional thing you stated, where it stops on battery and restarts on ac like the other programs. Also try using nrs, i enabled sudoless execution for it im pretty sure"_ → _"yes please go ahead"_
    - _User decisions:_ Install `pkgs.rustdesk-flutter` system-wide with a declarative `systemd.services.rustdesk` (`rustdesk --service`), gate startup on AC power (`ConditionACPower = true`), and wire stop/start into `battery-mode` / `ac-mode` alongside `tailscaled`, `syncthing`, and `antigravity-cli-daemon`.

17. **Declarative Tailscale Networking & AC-Only Battery Optimization ([`f0351224`](conversation://f0351224-9744-49ba-a0b0-2c89cbb093bb), 2026-11-29):**
    - _Prompts:_
      - _"can you make it so that tailscale works on my system, but make sure it still follows my overall battery saving optimization of my system where it turns on when my laptop is plugged in and turns off when it is disconnected from ac power. Use `model_knowledge/model-setup.md` if necessary."_
      - _"can you make sure it works, just know that now nrs runs without needing password so run that instead of doing your previous command"_ → _"go ahead and document it"_
    - _User decisions:_ Keep Tailscale fully declarative in `configuration.nix` with firewall/routing/operator support and `ConditionACPower = true` guards paired with existing `battery-mode` / `ac-mode` unit control.

18. **RustDesk iPhone Remote-Control Fix (Tailscale Direct IP, SDDM X11 Auth & Auto-Lock Inhibition) ([`d147f0e3`](conversation://d147f0e3-cbce-4be8-b778-747f61132e1a), 2026-11-29–30):**
    - _Prompts:_
      - _"can you figure out why when trying to connect to rustdesk and remotely control my laptop from iphone that it just says connection refused. Use `model_knowledge/model-setup.md` if necessary. It may help that all of this is being done on a university network, specfically ubco secure"_ → _"yes go ahead"_ → _"go ahead"_
      - _"can you change it so that the screenlock doesnt automatically apply if i have rustdesk running at all, doesnt matter if connection is happening or not. manually pressing the screenlock shortcut should still work though"_ → _"update model-setup"_
    - _User decisions:_ Enable Direct IP Access (`direct-server = 'Y'`, TCP `21118`) in RustDesk so the iPhone connects over Tailscale (`tailscale0`, bypassing UBCO Secure client isolation and RustDesk public relays), add `xhost +SI:localuser:smalldog` declaratively so `rustdesk --server` can access X11 `:0` under SDDM's randomized `/tmp/xauth_*` cookie, and inhibit automatic locking (`xidlehook` + `xss-lock` via `--auto`) whenever RustDesk is running while keeping `Super+Shift+L` manual locking unconditional.

19. **UxPlay AirPlay iPad Mirroring, Always-On Avahi, Shell Shortcuts & Noctalia Bar Widget ([`ab467356`](conversation://ab467356-fe95-49d9-8755-f8a9332256d5), 2026-12-24):**
    - _Prompts:_
      - _"can you make a plan to add uxplay to my system, alongside avahi for network discovery so i can view my ipad screen on this laptop, and make a shell shortcut for all of this... Could you also plan how would implement a widget for nocatalia bar so that i can turn on or off uxplay background daemon with left click, hover shows a tooltip showing local ip and connection status, on idel (server off) it displays a dimmed tablet icon, waiting (server on) displays accent-coloured capsule showing iPad (with resolution + fps when hovered) abd mirroring active has highlighted capsule showing 'iPad' (plus live resolution and fps when hovered)."_
      - _"go with recomendded... go with option 1, also would it perform well if it was all streamed on the intel igpu only?"_ → _"go with approach A, and i prefer a small quick-info/controls popover panel"_ → _"go native, and make sure that noctalias desktop-wide themeing works on the widget"_
    - _User decisions:_ Always-on `avahi-daemon` + on-demand user `uxplay.service` (auto-stopped on battery), `2560x1600@30` HEVC, PipeWire audio (with popover toggle), `-pin -reg` pairing, Intel iGPU VA-API (`LIBVA_DRIVER_NAME=iHD`), fixed `-p` AirPlay firewall ports, Approach A (`scripts/uxplay-daemon.sh` atomic `status.json` + PIN `notify-send` + native `local/uxplay` Noctalia Luau plugin with 3-state M3-themed bar capsule and right-click quick-controls popover).

---

## Architecture, Design Philosophy & Files Changed

### Part 16: Declarative RustDesk Unattended Access (`rustdesk-flutter`) & AC/Battery Power Switching

#### Design Philosophy & Decisions

- **Custom Systemd Client Unit (No Upstream NixOS Client Module):** Nixpkgs provides `services.rustdesk-server` (`hbbs`/`hbbr`) for self-hosting relays, but no `services.rustdesk` module for the client. Installing `pkgs.rustdesk-flutter` in `environment.systemPackages` and defining `systemd.services.rustdesk` (`User = "root"`, `ExecStart = "${pkgs.rustdesk-flutter}/bin/rustdesk --service"`, `KillMode = "mixed"`, `LimitNOFILE = 100000`, `Restart = "on-failure"`) mirrors RustDesk's upstream Linux daemon so it survives reboots and lock/login screens (SDDM + `oxwm` X11) and spawns `rustdesk --server` for `smalldog`.
- **NixOS Runtime `path` & Existing X11/Firewall Fit:** Because `rustdesk --service` shells out to `sudo`/`loginctl`/`ps`/`awk`/`grep` when managing user sessions, `systemd.services.rustdesk.path` explicitly includes `rustdesk-flutter`, core utilities, `systemd`, `util-linux`, `"/run/wrappers"`, and `"/run/current-system/sw"`. Existing X11 (`oxwm` + `SilentSDDM`, avoiding Wayland screen-capture portal prompts), `security.polkit.enable = true`, `xhost +SI:localuser:root` + `xhost +SI:localuser:smalldog`, and `tailscale0` in `networking.firewall.trustedInterfaces` satisfy display, auth, and direct-IP needs without extra plumbing.
- **AC-Only Power Management (`ConditionACPower = true` + `battery-mode`/`ac-mode`):** Consistent with `tailscaled`, `syncthing`, and `antigravity-cli-daemon`, `systemd.services.rustdesk` sets `unitConfig.ConditionACPower = true` so boots/rebuilds on battery never launch it, while `battery-mode` stops `rustdesk.service` on unplug and `ac-mode` restarts it when AC returns.

#### Files Changed

- **`configuration.nix`:** Added `pkgs.rustdesk-flutter` to `environment.systemPackages`, added `systemd.services.rustdesk` (`ConditionACPower = true`, `rustdesk --service`), and added `rustdesk.service` to `systemd.services.battery-mode` (stop) and `systemd.services.ac-mode` (start).

---

### Part 17: Declarative Tailscale Networking & AC-Only Battery Optimization

#### Design Philosophy & Decisions

- **Complete NixOS Firewall & Routing Integration:** Enabling only `services.tailscale.enable = true` leaves UDP `41641` firewalled (forcing DERP relays), `tailscale0` untrusted (dropping incoming peer traffic), and strict `rp_filter = 1` (breaking exit nodes / subnet routes). Configuring `openFirewall = true`, `useRoutingFeatures = "client"` (`rp_filter = 2` loose mode), `networking.firewall.trustedInterfaces = [ "tailscale0" ]`, and `extraSetFlags = [ "--operator=smalldog" ]` enables direct WireGuard peering, tailnet reachability, MagicDNS (`openresolv`), and passwordless `tailscale` CLI control for `smalldog`.
- **AC-Only Boot/Rebuild Guard + Automatic Reconnect:** Adding `ConditionACPower = true` to both `systemd.services.tailscaled` and `systemd.services.tailscaled-set` ensures booting or running `nrs` on battery never starts `tailscaled` (and prevents `tailscaled-set` from failing when `tailscaled` is skipped). On AC disconnect, `battery-mode.service` stops `tailscaled.service` (running `ExecStopPost=tailscaled --cleanup` to tear down `tailscale0` and restore DNS without setting `WantRunning=false`); on AC reconnect, `ac-mode.service` starts `tailscaled.service`, which automatically rejoins the tailnet from persisted `/var/lib/tailscale/tailscaled.state` (`WantRunning = true`).

#### Files Changed

- **`configuration.nix`:** Expanded `services.tailscale` (`openFirewall = true`, `useRoutingFeatures = "client"`, `extraSetFlags = [ "--operator=smalldog" ]`), added `ConditionACPower = true` to `systemd.services.tailscaled` and `systemd.services.tailscaled-set`, and added `networking.firewall.trustedInterfaces = [ "tailscale0" ]`.

---

### Part 18: RustDesk Direct IP (Tailscale), SDDM X11 Authorization & Auto-Lock Inhibition

#### Design Philosophy & Decisions

- **Direct IP Over Tailscale for Restricted Networks (UBCO Secure):** University Wi-Fi (`ubco secure`) enforces client isolation and intermittently drops STUN/WebRTC hole-punching and RustDesk public relays. Enabling Direct IP Access (`direct-server = 'Y'` under `[options]` in `~/.config/rustdesk/RustDesk2.toml`) makes `rustdesk --server` listen on TCP `21118`, which is automatically reachable over `tailscale0` (already in `networking.firewall.trustedInterfaces`) without opening port `21118` on the public Wi-Fi interface.
- **SDDM Randomized `XAUTHORITY` & Local X11 Access (`xhost +SI:localuser:smalldog`):** SDDM stores the active session's X11 cookie in a randomized `/tmp/xauth_*` path while `~/.Xauthority` remains 0 bytes. Because `rustdesk --service` spawns `rustdesk --server` as `smalldog` with `XAUTHORITY=/home/smalldog/.Xauthority`, having only `xhost +SI:localuser:root` caused Xorg to reject `rustdesk --server` (`Authorization required, but no authorization protocol specified`, breaking screen capture, `cm`, and `xdo` input). Adding `${pkgs.xhost}/bin/xhost +SI:localuser:smalldog || true` to `services.xserver.displayManager.sessionCommands` authorizes `smalldog`'s background X11 clients across every login without relying on `~/.Xauthority`.
- **Auto-Lock Inhibition While RustDesk Is Running (`--auto` Guard):** Both `oxwm-lock-warn` and `oxwm-lock` in `units-nix/session.nix` accept an optional `--auto` flag that exits early via `rustdeskRunning` (`systemctl is-active --quiet rustdesk.service` or `pgrep -x 'rustdesk|\.rustdesk-wrapp'`). Both automated lock triggers—`xidlehook` (`config/oxwm/modules/screen-lock.lua`) and `programs.xss-lock` (`units-nix/session.nix`, which also fires on X11's 10-minute ScreenSaver timeout)—pass `--auto`, preventing automatic idle locking whenever RustDesk is running, while `Super+Shift+L` (`config/oxwm/keybinds/keys.lua`) still invokes plain `oxwm-lock` so manual locking always works.

#### Files Changed

- **`units-nix/desktop.nix` (originally `configuration.nix`):** Added `${pkgs.xhost}/bin/xhost +SI:localuser:smalldog || true` to `services.xserver.displayManager.sessionCommands`.
- **`units-nix/session.nix`:** Added `rustdeskRunning` `--auto` guard to `oxwm-lock-warn` and `oxwm-lock`, and set `programs.xss-lock.lockerCommand = "/run/current-system/sw/bin/oxwm-lock --auto"`.
- **`config/oxwm/modules/screen-lock.lua`:** Passed `--auto` to `oxwm-lock-warn` and `oxwm-lock` in `xidlehook` timers.
- **`~/.config/rustdesk/RustDesk2.toml` (runtime user config):** Enabled `direct-server = 'Y'` under `[options]` so `rustdesk --server` listens on TCP `21118` for Tailscale Direct IP connections.

---

### Part 19: UxPlay AirPlay Mirroring, Avahi Discovery, Shell Shortcuts & Noctalia Bar Widget

#### Design Philosophy & Decisions

- **Always-On Avahi + On-Demand User `uxplay.service`:** `services.avahi` stays enabled at boot (`openFirewall = true`, `nssmdns4 = true`, `settings.publish` enabled) with negligible idle overhead, while `uxplay.service` is a user systemd unit (`wantedBy = []`, registered in `my.power.batteryStopUserServices`) so the Noctalia bar widget and `ipad-*` shell aliases toggle it without `sudo`.
- **Fixed AirPlay Ports & Low-iGPU Native Wayland Rendering (`uxplay -vrtp` → `mpv`):** Passing `-p` pins UxPlay to TCP `7000,7001,7100` and UDP `6000,6001,7011`, keeping the firewall tight. All three GStreamer Wayland sinks had severe trade-offs on Umbriel (`scale = 1.5`): raw `waylandsink` rendered black on wlroots `wl_subsurface` NV12 Tile4 DMA-BUF, raw `glimagesink` ignored fractional scaling and cropped fullscreen windows, and GTK3 `gtkglsink` upscaled to integer `scale = 2` (`3412x2132`) burning ~50% iGPU. Instead, `uxplay` runs with `-h265` (HEVC + H.264 auto-switching SDP) and forwards raw video over localhost RTP (`-vrtp "config-interval=1 pt=96 ! udpsink host=127.0.0.1 port=5012"`) to `mpv` (`--vo=gpu-next --gpu-context=wayland --hwdec=vaapi --vaapi-device=/dev/dri/renderD128 --profile=low-latency --untimed --scale=spline36 --dscale=mitchell --cscale=catmull_rom --correct-downscaling=yes --linear-downscaling=no --sigmoid-upscaling=no --dither-depth=no --wayland-app-id=uxplay-mirror`), which supports native `wp_fractional_scale_v1` (pixel-exact 2560x1600), zero-copy Intel Quick Sync DMA-BUF, sharp text/handwriting downscaling for GoodNotes screenshots, dynamic aspect-ratio fitting without cropping, and `blur = false` in Umbriel.
- **Shared Atomic Telemetry (`scripts/uxplay-daemon.sh`):** Wrapping `uxplay` lets a single parser track `-pin` prompts (firing `notify-send` so the 4-digit PIN is visible without `journalctl`), live `begin video stream wxh = ...` dimensions (including mid-session portrait/landscape rotation), `-FPSdata` updates, and disconnects, atomically updating `$XDG_RUNTIME_DIR/uxplay/status.json` for both `ipad-status` and the Noctalia plugin.
- **Native Noctalia Luau Plugin (`local/uxplay`):** Uses Noctalia's native bar capsule (`widget.uxplay.capsule = true`, avoiding nested inner pills that cause double borders on hover) with Material 3 semantic color roles (`on_surface_variant` dimmed idle icon, `tertiary` waiting icon + `"iPad"`, `primary` bold mirroring icon + `"iPad"`), so desktop-wide wallpaper, light/dark, and OLED theming updates the widget and attached popover live.

#### Files Changed

- **`scripts/uxplay-daemon.sh` & `scripts/test-uxplay-daemon.sh`:** UxPlay telemetry wrapper, PIN notifier, audio-disable flag reader, and 17-assertion stub test suite (wired as `uxplay-daemon-test` in `modules/flake/checks.nix`).
- **`modules/features/networking.nix`:** Always-on `services.avahi`, fixed AirPlay firewall ports, `my.power.batteryStopUserServices = [ "uxplay.service" ]`, HM `uxplay-daemon` + `ipad-status` + `systemd.user.services.uxplay` + `ipad-{start,stop,toggle}` Zsh aliases.
- **`config/noctalia/plugins/uxplay/{plugin.toml,service.luau,widget.luau,panel.luau}`:** Local Noctalia Luau plugin (background poller, 3-state bar capsule + two-column tooltip, right-click attached quick-controls popover).
- **`modules/features/noctalia.nix`:** Added `plugins.source` (`official`, `community`, `local`), enabled `local/uxplay`, and placed standalone `uxplay` capsule widget in `bar.default.end`.
