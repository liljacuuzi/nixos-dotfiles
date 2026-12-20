{ inputs, ... }:
{
  flake.modules.nixos.browsers = { config, pkgs, ... }:

  let
    # Focus Firefox across oxwm tags when a Firefox notification is clicked
    oxwm-focus-firefox = pkgs.writeShellApplication {
      name = "oxwm-focus-firefox";
      runtimeInputs = with pkgs; [ xdotool xprop gawk coreutils ];
      text = ''
        ff_win=$(xdotool search --class "firefox" 2>/dev/null | head -n 1 || true)
        if [ -z "$ff_win" ]; then
          ff_win=$(xdotool search --class "Navigator" 2>/dev/null | head -n 1 || true)
        fi
        [ -n "$ff_win" ] || exit 0

        # oxwm hides windows on inactive tags off-screen (X < 0); switch to tag 1 if hidden
        X=0
        eval "$(xdotool getwindowgeometry --shell "$ff_win" 2>/dev/null || true)"
        if [ "''${X:-0}" -lt 0 ]; then
          xdotool key --clearmodifiers super+1 2>/dev/null || true
          sleep 0.05
        fi

        # Focus Firefox if another window on the tag currently has focus
        active_hex=$(xprop -root _NET_ACTIVE_WINDOW 2>/dev/null | awk '{print $NF}' || true)
        active_dec=0
        if [[ "$active_hex" =~ ^0x[0-9a-fA-F]+$ ]]; then
          active_dec=$(( active_hex ))
        fi
        if [ "$active_dec" != "$ff_win" ]; then
          xdotool windowactivate "$ff_win" 2>/dev/null || true
          xdotool windowfocus "$ff_win" 2>/dev/null || true
        fi
      '';
    };
  in

  {
    environment.systemPackages = [ oxwm-focus-firefox ];

    environment.sessionVariables = {
      MOZ_X11_EGL = "1";                 # Critical for good X11 performance + VA-API
      MOZ_ENABLE_WAYLAND = "0";          # Force X11 path under OXWM
    };

    # Shared cache for Matugen Google Chrome managed policy (BrowserThemeColor)
    # Exposing /var/cache/matugen-chrome directly as /etc/opt/chrome/policies/managed
    # lets Chrome's inotify watcher live-reload BrowserThemeColor on every themeswitch.
    systemd.tmpfiles.rules = [
      "d /var/cache/matugen-chrome 0755 ${config.my.user.name} users -"
    ];

    environment.etc."opt/chrome/policies/managed".source = "/var/cache/matugen-chrome";

    system.activationScripts.chrome-matugen-init.text = ''
      mkdir -p /var/cache/matugen-chrome
      if [ -f /home/${config.my.user.name}/.cache/matugen/chrome-policy.json ]; then
        cp -f /home/${config.my.user.name}/.cache/matugen/chrome-policy.json /var/cache/matugen-chrome/matugen.json 2>/dev/null || true
      elif [ ! -f /var/cache/matugen-chrome/matugen.json ]; then
        printf '{}\n' > /var/cache/matugen-chrome/matugen.json
      fi
      chmod 755 /var/cache/matugen-chrome
      chmod 644 /var/cache/matugen-chrome/matugen.json 2>/dev/null || true
      chown -R ${config.my.user.name}:users /var/cache/matugen-chrome 2>/dev/null || true
    '';

    # Firefox 137 removed media.ffmpeg.vaapi.enabled; these are the current
    # equivalents for hardware decoding on X11.
    programs.firefox.preferences = {
      "media.hardware-video-decoding.force-enabled" = true;
      "gfx.x11-egl.force-enabled"                   = true;
      "widget.dmabuf.force-enabled"                 = true;
      "media.av1.enabled"                           = true;
    };
  };

  flake.modules.homeManager.browsers = { config, pkgs, lib, ... }:

  let
    matugenfox-src = pkgs.fetchFromGitHub {
      owner = "Ubaidullah-Web-Dev";
      repo = "MatugenFox";
      rev = "1eb7365ff03c859a5be18f422e2b630e4a248ab9";
      hash = "sha256-+sDvETSmJLrLNY6jnHNpUeScC+H3Brbhc+DE2lJn1cM=";
    };

    matugenfox-native = pkgs.stdenv.mkDerivation {
      pname = "matugenfox-native";
      version = "unstable-2026-07-28";
      src = matugenfox-src;
      dontBuild = true;
      installPhase = ''
        mkdir -p $out/bin $out/share/matugenfox/websites $out/lib/mozilla/native-messaging-hosts

        cp matugenfox_host.py $out/share/matugenfox/matugenfox_host.py
        substituteInPlace $out/share/matugenfox/matugenfox_host.py \
          --replace-fail \
            "(\"Firefox\",   os.path.join(home, '.mozilla', 'firefox'))," \
            "(\"Firefox (XDG)\", os.path.join(home, '.config', 'mozilla', 'firefox')), (\"Firefox\", os.path.join(home, '.mozilla', 'firefox')),"
        cp "Website Templates/"*.css $out/share/matugenfox/websites/

        printf '#!%s\nexec %s/bin/python3 %s/share/matugenfox/matugenfox_host.py "$@"\n' \
          "${pkgs.runtimeShell}" "${pkgs.python3}" "$out" > $out/bin/matugenfox-host
        chmod +x $out/bin/matugenfox-host

        cat > $out/lib/mozilla/native-messaging-hosts/matugenfox.json <<EOF
        {
          "name": "matugenfox",
          "description": "MatugenFox native messaging host for dynamic Material You Firefox theming",
          "path": "$out/bin/matugenfox-host",
          "type": "stdio",
          "allowed_extensions": [ "matugenfox@ubaid.com" ]
        }
        EOF
      '';
    };

    matugen-chrome-native = pkgs.stdenvNoCC.mkDerivation {
      pname = "matugen-chrome-native";
      version = "1.0.0";
      src = ../../config/chrome/matugen-host;
      dontBuild = true;
      installPhase = ''
        mkdir -p $out/bin $out/share/matugen-chrome
        cp matugen_chrome_host.py $out/share/matugen-chrome/matugen_chrome_host.py
        printf '#!%s\nexec %s/bin/python3 %s/share/matugen-chrome/matugen_chrome_host.py "$@"\n' \
          "${pkgs.runtimeShell}" "${pkgs.python3}" "$out" > $out/bin/matugen-chrome-host
        chmod +x $out/bin/matugen-chrome-host
      '';
    };

    pname = "browse";
    version = "0.12.0";

    browse = pkgs.buildNpmPackage {
      inherit pname version;

      src = pkgs.fetchurl {
        url = "https://registry.npmjs.org/browse/-/browse-${version}.tgz";
        hash = "sha256-ZnVNISaaYFY/TXaWNTgPTgZybMT45AQb+WCvggcfKiE=";
      };

      postPatch = ''
        cp ${./_browse-package-lock.json} package-lock.json
        # Chrome 144+ (chrome://inspect/#remote-debugging) disables HTTP /json/version
        # while still writing DevToolsActivePort and serving CDP over WebSocket.
        # Fall back to a TCP port liveness check when /json/version returns null so
        # `browse --auto-connect` works with both the main profile toggle and chrome-debug.
        substituteInPlace dist/lib/driver/local-cdp-discovery.js \
          --replace-fail \
            $'    if (!liveWsUrl)\n        return false;' \
            $'    if (!liveWsUrl) {\n        return await new Promise((resolve) => {\n            const s = net.createConnection({ host: "127.0.0.1", port: info.port });\n            const t = setTimeout(() => { s.destroy(); resolve(false); }, 1000);\n            s.on("connect", () => { clearTimeout(t); s.destroy(); resolve(true); });\n            s.on("error", () => { clearTimeout(t); resolve(false); });\n        });\n    }'

        # Ensure `browse tab list` initializes the browser session instead of returning
        # a misleading empty `{ "tabs": [] }` before connecting.
        substituteInPlace dist/lib/driver/commands/tabs.js \
          --replace-fail \
            $'    async "tab.list"(manager) {\n        return { tabs: await manager.pageSummaries() };\n    },' \
            $'    async "tab.list"(manager) {\n        await manager.browserContext();\n        return { tabs: await manager.pageSummaries() };\n    },'

        # For attached (`auto-connect`/`cdp`) sessions:
        # 1. Disconnect instead of sending Browser.close on `browse stop` so we never kill the user's Chrome.
        # 2. Do not cache initFailure backoff on `auto-connect` so resuming immediately after clicking
        #    Chrome's Allow dialog attempts a real connection instead of replaying a stale cached error.
        # 3. Proxy Stagehand's extension WebSocket over 127.0.0.1 stripping only `Origin: chrome-extension://...`
        #    so Chrome 144+'s `chrome://inspect/#remote-debugging` (which has no `--remote-allow-origins`)
        #    does not reject Stagehand's own extension with HTTP 403 right after the user clicks Allow.
        substituteInPlace dist/lib/driver/session-manager.js \
          --replace-fail \
            $'import { localBrowser, Stagehand } from "@browserbasehq/stagehand";' \
            $'import net from "node:net";\nimport { localBrowser, Stagehand } from "@browserbasehq/stagehand";\nasync function startExtensionCdpProxy(cdpUrl) {\n    const target = new URL(cdpUrl);\n    if (target.protocol !== "ws:" || (target.hostname !== "127.0.0.1" && target.hostname !== "localhost"))\n        return null;\n    const targetPort = Number.parseInt(target.port, 10) || 80;\n    const server = net.createServer((client) => {\n        let head = Buffer.alloc(0);\n        let piped = false;\n        const onData = (chunk) => {\n            if (piped) return;\n            head = Buffer.concat([head, chunk]);\n            const sep = head.indexOf("\\r\\n\\r\\n");\n            if (sep === -1) {\n                if (head.length > 16384) client.destroy();\n                return;\n            }\n            piped = true;\n            client.off("data", onData);\n            const rawHead = head.subarray(0, sep).toString("latin1");\n            const rest = head.subarray(sep + 4);\n            const lines = rawHead.split("\\r\\n");\n            const originLine = lines.find((l) => /^origin:/i.test(l));\n            if (originLine && !/^origin:\\s*chrome-extension:\\/\\//i.test(originLine)) {\n                client.destroy();\n                return;\n            }\n            const filtered = lines\n                .filter((l) => !/^origin:/i.test(l))\n                .map((l) => (/^host:/i.test(l) ? "Host: 127.0.0.1:" + targetPort : l));\n            const upstream = net.createConnection({ host: "127.0.0.1", port: targetPort });\n            upstream.on("error", () => client.destroy());\n            client.on("error", () => upstream.destroy());\n            upstream.write(filtered.join("\\r\\n") + "\\r\\n\\r\\n");\n            if (rest.length) upstream.write(rest);\n            client.pipe(upstream);\n            upstream.pipe(client);\n        };\n        client.on("data", onData);\n    });\n    await new Promise((resolve, reject) => {\n        server.once("error", reject);\n        server.listen(0, "127.0.0.1", () => { server.off("error", reject); resolve(); });\n    });\n    const addr = server.address();\n    const port = typeof addr === "object" && addr ? addr.port : 0;\n    return {\n        url: "ws://127.0.0.1:" + port + target.pathname + target.search,\n        close: () => new Promise((r) => server.close(() => r())),\n    };\n}' \
          --replace-fail \
            $'    browser = null;' \
            $'    browser = null;\n    extensionCdpProxy = null;' \
          --replace-fail \
            $'        if (browser) {\n            await browser.close().catch(() => undefined);\n        }' \
            $'        if (browser) {\n            const attached = this.target.kind === "auto-connect" || this.target.kind === "cdp";\n            await (attached ? browser.disconnect() : browser.close()).catch(() => undefined);\n        }\n        if (this.extensionCdpProxy) {\n            await this.extensionCdpProxy.close().catch(() => undefined);\n            this.extensionCdpProxy = null;\n        }' \
          --replace-fail \
            $'            this.initFailure = {\n                error: failure,\n                retryAt: Date.now() + initFailureBackoffMs(this.consecutiveInitFailures),\n            };' \
            $'            if (this.target.kind !== "auto-connect") {\n                this.initFailure = {\n                    error: failure,\n                    retryAt: Date.now() + initFailureBackoffMs(this.consecutiveInitFailures),\n                };\n            }' \
          --replace-fail \
            $'            else if (resolvedTarget.kind === "cdp") {\n                browser = await localBrowser.connect({\n                    cdpUrl: resolvedTarget.endpoint,\n                });\n            }' \
            $'            else if (resolvedTarget.kind === "cdp") {\n                if (this.extensionCdpProxy) {\n                    await this.extensionCdpProxy.close().catch(() => undefined);\n                    this.extensionCdpProxy = null;\n                }\n                this.extensionCdpProxy = await startExtensionCdpProxy(resolvedTarget.endpoint);\n                browser = await localBrowser.connect({\n                    cdpUrl: resolvedTarget.endpoint,\n                    ...(this.extensionCdpProxy ? { extensionCdpUrl: this.extensionCdpProxy.url } : {}),\n                });\n            }'

        # Cover Stagehand's 60s initialization deadline on non-open commands (like `tab list`)
        # so the CLI does not time out at 35s while Chrome's Allow dialog is still awaiting approval.
        substituteInPlace dist/lib/driver/daemon/client.js \
          --replace-fail \
            $'const DEFAULT_DAEMON_REQUEST_TIMEOUT_MS = 35_000;' \
            $'const DEFAULT_DAEMON_REQUEST_TIMEOUT_MS = 65_000;'
      '';

      npmDepsHash = "sha256-QPFVJTdIRcqGlZMSl8b3SLuC3Z+u4YnwSlusVrMMJ9E=";
      dontNpmBuild = true;
      npmFlags = [ "--ignore-scripts" ];

      meta = with lib; {
        description = "Browserbase CLI for local and remote browser automation";
        homepage = "https://github.com/browserbase/stagehand/tree/main/packages/cli";
        license = licenses.mit;
        mainProgram = pname;
        platforms = platforms.linux;
      };
    };
  in

  {
    imports = [ inputs.wnpcli.homeManagerModules.wnpcli ];

    home.packages = [ browse pkgs.google-chrome pkgs.firefox-devtools-mcp pkgs.playerctl ];

    home.sessionVariables.BROWSER = "firefox";

    # Set Firefox as the default browser (merged automatically with theming.nix's xdg.mimeApps)
    xdg.mimeApps = {
      enable = true;
      defaultApplications = {
        "text/html" = [ "firefox.desktop" ];
        "x-scheme-handler/http" = [ "firefox.desktop" ];
        "x-scheme-handler/https" = [ "firefox.desktop" ];
        "x-scheme-handler/about" = [ "firefox.desktop" ];
        "x-scheme-handler/unknown" = [ "firefox.desktop" ];
      };
    };

    # Track active MPRIS media player (Firefox, mpv, etc.) for playerctl
    services.playerctld.enable = true;

    # WebNowPlaying CLI daemon (bridges Firefox WebNowPlaying extension for Loop/Shuffle)
    programs.wnpcli = {
      enable = true;
      service.enable = true;
    };

    programs.zsh.shellAliases = {
      # tool for calling the version of firefox that can be remotely controlled by ai agents
      firefox-mcp = "firefox --marionette --remote-debugging-port";
      # tool for launching a dedicated Chrome profile that agy / browse (--auto-connect) can attach to
      chrome-debug = "google-chrome --remote-debugging-port=9222 --remote-allow-origins=chrome-extension://eehocofokmabjeilfekfljabopnoakch --user-data-dir=\"$HOME/.config/google-chrome-debug\"";
    };

    # Declarative Matugen Chrome MV3 extension (load unpacked from ~/.local/share/matugen-chrome)
    xdg.dataFile."matugen-chrome".source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nixos-dotfiles/config/chrome/matugen-extension";

    # Profile-agnostic Firefox chrome/ CSS symlinks (discovers every profile in
    # profiles.ini under both ~/.config/mozilla/firefox and ~/.mozilla/firefox so
    # a fresh machine gets userChrome.css/userContent.css without hardcoding a profile ID).
    home.activation.firefoxChromeSymlinks = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      dotfiles_ff="${config.home.homeDirectory}/nixos-dotfiles/config/firefox"
      matugen_css="${config.home.homeDirectory}/.config/matugen/generated/firefox_websites.css"
      for base in "${config.home.homeDirectory}/.config/mozilla/firefox" "${config.home.homeDirectory}/.mozilla/firefox"; do
        if [ -f "$base/profiles.ini" ]; then
          while IFS='=' read -r k v; do
            if [ "$k" = "Path" ] && [ -n "$v" ]; then
              case "$v" in
                /*) pdir="$v" ;;
                *)  pdir="$base/$v" ;;
              esac
              if [ -d "$pdir" ]; then
                mkdir -p "$pdir/chrome"
                ln -sfn "$dotfiles_ff/userChrome.css" "$pdir/chrome/userChrome.css"
                ln -sfn "$dotfiles_ff/userContent.css" "$pdir/chrome/userContent.css"
                ln -sfn "$matugen_css" "$pdir/chrome/matugen-colors.css"
              fi
            fi
          done < "$base/profiles.ini"
        fi
      done
    '';

    xdg.configFile = {
      "google-chrome/NativeMessagingHosts/matugen_chrome.json".text = builtins.toJSON {
        name = "matugen_chrome";
        description = "Matugen Chrome native messaging host for live Material You website theming";
        path = "${matugen-chrome-native}/bin/matugen-chrome-host";
        type = "stdio";
        allowed_origins = [ "chrome-extension://cdpnbdmddbapmakcheeonlehdmgjnpop/" ];
      };
    };

    programs.firefox = {
      enable = true;
      package = pkgs.firefox.override {
        extraAutoConfig = ''
          pref("general.config.sandbox_enabled", false);
        '';
        extraPrefs = ''
          try {
            const { AboutNewTab } = ChromeUtils.importESModule("resource:///modules/AboutNewTab.sys.mjs");
            AboutNewTab.newTabURL = "file://${config.home.homeDirectory}/.cache/matugen/firefox-homepage.html";
          } catch (e) {}
        '';
      };
      nativeMessagingHosts = [ matugenfox-native ];

      policies = {
        Homepage = {
          URL = "file://${config.home.homeDirectory}/.cache/matugen/firefox-homepage.html";
          StartPage = "homepage";
          Locked = false;
        };
        Preferences = {
          "toolkit.legacyUserProfileCustomizations.stylesheets" = {
            Value = true;
            Status = "default";
          };
          "svg.context-properties.content.enabled" = {
            Value = true;
            Status = "default";
          };
          "media.hardwaremediakeys.enabled" = {
            Value = true;
            Status = "default";
          };
        };
        ExtensionSettings = {
          # keep your existing extensions
          "uBlock0@raymondhill.net" = {
            install_url = "https://addons.mozilla.org/firefox/downloads/latest/ublock-origin/latest.xpi";
            installation_mode = "force_installed";
          };
          "addon@darkreader.org" = {
            install_url = "https://addons.mozilla.org/firefox/downloads/latest/addon@darkreader.org/latest.xpi";
            installation_mode = "force_installed";
          };
          "matugenfox@ubaid.com" = {
            install_url = "https://addons.mozilla.org/firefox/downloads/latest/matugenfox/latest.xpi";
            installation_mode = "force_installed";
          };
          "{64b2c525-24ed-4c05-aed1-95ff9e6cef70}" = {
            install_url = "https://addons.mozilla.org/firefox/downloads/latest/webnowplaying/latest.xpi";
            installation_mode = "force_installed";
          };
          "{aecec67f-0d10-4fa7-b7c7-609a2db280cf}" = {
            install_url = "https://addons.mozilla.org/firefox/downloads/latest/violentmonkey/latest.xpi";
            installation_mode = "force_installed";
          };
          "pywalfox@frewacom.org" = {
            installation_mode = "blocked";
          };
          "ATBC@EasonWong" = {
            installation_mode = "blocked";
          };
        };
      };
    };
  };
}