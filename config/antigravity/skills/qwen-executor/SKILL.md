---
name: qwen-executor
description: >-
  Delegate implementation tasks sequentially to a fresh local Qwen4-35B-A3B
  thread in T3 Code (`strata/qwen4-35b-a3b-heretic-v2`). Use when executing an
  approved Superpowers implementation plan or multi-step coding refactor in T3
  Code so Neon High handles planning/review while local Qwen4 handles execution
  with a fresh context per task.
---

# Qwen4 Sequential Executioner (T3 Code & `agy` CLI)

Use this skill when you are **Neon High** acting as the Superpowers planner/architect (in T3 Code or standalone `agy` CLI) and delegating implementation tasks to local **Qwen4-35B-A3B** (`strata/qwen4-35b-a3b-heretic-v2`). `qwen-task` automatically uses live T3 Code threads when `t3 serve` is running, and falls back to headless `opencode run` when T3 Code is stopped.

## Core Rules

1. **Pre-flight health check first:** Run `qwen-task health`.
   - If it fails (e.g., `strata.service` is stopped on battery), tell the user briefly and fall back cleanly to normal Neon execution. Do not retry in a loop.
2. **Strictly sequential:** Never dispatch more than one `qwen-task run` at a time. Local Strata serves one resident sequence behind a FIFO lock on an 8 GiB RTX 5060; parallel Qwen4 calls only queue and thrash KV cache.
3. **Fresh Qwen4 per task:** Every task in the approved plan gets its own new `qwen-task run` call so Qwen4 starts with a clean context and never drifts.
4. **No micromanaging:** `qwen-task run` blocks (`--wait`) until Qwen4 finishes or pauses for help. Do not poll, interrupt, or narrate every tool call Qwen4 makes.

## Dispatching a Task

Pipe a self-contained task brief on stdin so multiline text and quotes are preserved:

```bash
qwen-task run \
  --project "<repo-path>" \
  --title "[Qwen <N>/<Total>] <short task name>" \
  - <<'EOF'
You are executing Task <N> of <Total> from an approved implementation plan.

## Goal
<1-3 sentences: exact outcome for this task>

## Files in Scope
- <exact file paths to create or modify>

## Requirements & Constraints
- <concrete interfaces, values, conventions, and what NOT to touch>

## Verification
Follow strict red-green verification before finishing:
- Confirm the failing test/check first (red) when adding or changing behavior, then implement the minimal change and re-run until green:
- `<verification command>`

## Response Contract
Work autonomously until verification passes. Do NOT ask for confirmation on routine implementation choices.
- When finished and verification passes, end your reply with:
  STATUS: DONE
  FILES: <comma-separated changed files>
  VERIFICATION: <red-green command and result summary>
- Only if you are genuinely blocked after 2 real attempts, if Chrome remote debugging / Allow approval is needed, or if the task is too large for your context window, stop and end your reply with:
  STATUS: NEED_HELP
  REASON: <BLOCKED | CONTEXT_LIMIT | CHROME_ALLOW>
  TRIED: <what you attempted>
  ERROR: <exact error output or context-size note>
  QUESTION: <what you need clarified, unblocked, or split>
EOF
```

## Browser Tasks (`browse` CLI)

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

## Light Gate Between Tasks

When `qwen-task run` returns, check the exit code, JSON output, and working tree:

1. **Success (`rc == 0` and `STATUS: DONE`):**
   - Run `git status --short` and `git diff` to verify Qwen4 stayed in scope, didn't leave broken changes, and satisfied strict red-green verification.
   - **Static code quality check (do not re-execute yet):** Inspect the diff to confirm the code looks efficient, concise, and free of unnecessary repetition, copy-paste duplication, or bloated/lengthy logic.
   - If clean, proceed directly to the next task in the plan without pausing for the user.
   - If you spot obvious duplication, bloat, or inefficiency, send one concise cleanup request to Qwen4 (`qwen-task reply` or a fresh `qwen-task run`, requiring the same green verification) before advancing.
2. **Stuck or Context-Limited (`rc == 2`, `STATUS: NEED_HELP`, `rc == 1`, or failed verification):**
   - Decide between three recovery paths:
     - **Help in-place** (best when Qwen4 is 90% done and just needs one specific answer):
       ```bash
       qwen-task reply "<thread-id>" - <<'EOF'
       <concise, direct answer or fix direction>
       EOF
       ```
     - **Re-spool a fresh Qwen4** (best when Qwen4 went down a rabbit hole or polluted its context): revert any broken partial edits if needed, then call `qwen-task run` with a sharper, tighter brief.
     - **Split and re-dispatch** (when `REASON: CONTEXT_LIMIT`, context exhaustion/truncation occurs, or the task is simply too big for one Qwen4 window): revert any broken partial edits, split the task into smaller self-contained subtasks (e.g., `[Qwen 3a/6]`, `[Qwen 3b/6]`), and dispatch each subtask sequentially to a fresh Qwen4 thread. **Do not relax verification:** each split subtask must still pass strict red-green verification (plus the full task's verification check once the final subtask completes).
   - **Retry cap:** At most **2 retries** per task (or per split subtask). If it still fails after 2 retries, stop and escalate clearly to the user with the error and diff.

## When All Tasks Finish

Once the final task passes its light gate:
1. Run the full project verification (e.g., full test suite, `nix eval`, or `nrs` as appropriate for the plan).
2. **Final Holistic Review:** Review the full cumulative diff across the codebase to judge whether overall **performance, efficiency, code clarity/DRYness, and architectural fit** are acceptable. If anything across tasks introduced duplication, regressions, or unnecessary bloat, dispatch one final cleanup task to Qwen4 (with strict red-green verification) before wrapping up.
3. Report the final summary, verification results, and your review verdict to the user.
