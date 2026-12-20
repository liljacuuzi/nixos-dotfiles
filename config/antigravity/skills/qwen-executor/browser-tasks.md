# Browser Tasks (`browse` CLI)

> Read this file **only** when the current task involves the `browse` CLI or Chrome remote debugging.

Qwen4 runs inside OpenCode with `/etc/profiles/per-user/smalldog/bin/browse` (and `google-chrome`) on `PATH` and the Browserbase `browse` skill loaded via `opencode.json`.

**Stay hands-off:** Give Qwen4 the **goal, browser mode (`--local` by default; `--auto-connect` only when attaching to the user's running Chrome is required), and acceptance criteria**—do **not** script individual `browse` steps for it. Qwen4 owns deciding how to navigate, inspect, interact, and verify using its `browse` skill.

1. **Forward user-provided guides verbatim:** If the user attached or referenced a guide (or `model_knowledge/model-setup.md`), include its exact file path in Qwen4's brief so Qwen4 reads it alongside its `browse` skill.
2. **Include these concise `browse` guardrails in every browser task brief:**
   - **Default to `--local`** with a dedicated `--session <name>` (e.g., `--session qwen-task-1`) for isolated/localhost/headless work (`--local` never triggers Chrome's Allow dialog). Never use `--remote` or `npm install -g browse`.
   - **When `--auto-connect` is required (attaching to Chrome's `chrome://inspect/#remote-debugging` or `chrome-debug`):**
     1. Run `browse doctor --json --auto-connect` (silent—never pops Allow). If `verdict != "ok"`, **stop immediately** and return `STATUS: NEED_HELP` with `REASON: CHROME_ALLOW`.
     2. Run `browse status --session <name>` (silent—never pops Allow). If `browserConnected: true`, you are already attached—**proceed immediately** using `--session <name>` without re-attaching.
     3. Run **one** attach command (`browse tab list --session <name> --auto-connect` or `browse open <url> --session <name> --auto-connect`).
     4. **Hard stop on ANY attach failure:** If that single attach command fails with `CDP websocket failed to open`, `Stagehand initialization timed out`, `Timed out waiting for driver daemon`, or `No debuggable local browser found`, **stop immediately** and return `STATUS: NEED_HELP` with `REASON: CHROME_ALLOW`.
        - **Forbidden after an attach failure:** Do NOT run `node -e "new WebSocket..."`, do NOT `sleep` and retry `browse open`/`tab list`, do NOT create a second `--session`, and do NOT run `browse stop` mid-task. (Every extra connection attempt spams Chrome with another Allow popup.)
     5. **Neon's handoff on `REASON: CHROME_ALLOW`:** Ask the user in minimal words:
        - Debugging off (`verdict != "ok"`): `"Enable chrome://inspect/#remote-debugging?"`
        - Allow needed/timed out: `"Watch Chrome & click Allow (may pop twice) — ready?"`
        - Once the user confirms, immediately resume the **same** Qwen4 thread:
          `qwen-task reply "<thread-id>" "Ready—check browse status first; if not connected, attach once now."`
     6. **On resume:** Qwen4 checks `browse status --session <name>` first (in case the daemon already finished attaching when the user clicked Allow). If `browserConnected: true`, proceed immediately; otherwise run **one** attach command.
   - Once attached, reuse that exact `--session <name>` for all remaining commands, and run `browse stop --session <name>` before returning `STATUS: DONE` (on `--auto-connect`, `browse stop` disconnects cleanly without closing Chrome).
   - For non-attach errors (selector not found, page load, etc.), never retry the identical failing command twice—inspect with `browse snapshot` or `browse doctor --json --session <name>` and adapt.
