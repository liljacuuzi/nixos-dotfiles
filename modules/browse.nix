{ pkgs, lib, ... }:

let
  pname = "browse";
  version = "0.12.0";

  browse = pkgs.buildNpmPackage {
    inherit pname version;

    src = pkgs.fetchurl {
      url = "https://registry.npmjs.org/browse/-/browse-${version}.tgz";
      hash = "sha256-ZnVNISaaYFY/TXaWNTgPTgZybMT45AQb+WCvggcfKiE=";
    };

    postPatch = ''
      cp ${./browse-package-lock.json} package-lock.json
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
  home.packages = [ browse ];
}
