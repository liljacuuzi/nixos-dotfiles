---
name: qwen-executor
description: >-
  Use when executing an approved Superpowers implementation plan or multi-step
  coding refactor as Neon High (in T3 Code or `agy` CLI) and delegating tasks
  sequentially to fresh local Qwen4-35B-A3B threads via `qwen-task`.
---

# Qwen4 Sequential Executioner (T3 Code & `agy` CLI)

Delegate implementation tasks sequentially from **Neon High (Gemini)** to local **Qwen4-35B-A3B** (`strata/qwen4-35b-a3b-heretic-v3`) via `qwen-task` (uses T3 Code threads when `t3 serve` is running, or headless `opencode run` when T3 Code is stopped).

## Core Rules

1. **Pre-flight health check:** Run `qwen-task health` first.
   - If it fails because Strata is stopped (e.g., on battery), inform the user briefly and fall back cleanly to normal Gemini execution. If Strata tripped its 503/10-minute cooldown mid-plan, follow `recovery.md`.
2. **Strictly sequential:** Never run more than one `qwen-task run` at a time (Strata serves one resident sequence behind a FIFO lock on an 8 GiB RTX 5060).
3. **Fresh Qwen4 per task:** Every implementation task gets a new `qwen-task run` so Qwen4 starts with a clean context.
4. **No micromanaging:** `qwen-task run` blocks until finished and prints a compact JSON summary (`backend`, `id`, `exit_code`, `outcome`, `tokens`, `context_limit_ratio`, `status`, `reason`, `signals`, `error`, `reply`). Do not poll or narrate tool calls.
5. **Gemini owns git on separate-branch plans:** Whenever the user asks to work on a separate git branch, **Gemini** runs every mutating git command—creating/switching to the branch before Task 1, writing commits after each task passes its light gate, and executing any requested merge or push at the end. Qwen4 leaves verified edits uncommitted and never runs `git checkout -b`/`switch`, `commit`, `merge`, or `push`.
6. **Gemini owns end-of-plan documentation:** If a plan ends with a task that writes or updates documentation (e.g., `model_knowledge/`, `README.md`, architecture/feature docs), **do not dispatch it to Qwen4**—Gemini inspects the full finished solution after verification and writes the documentation itself.
7. **On-demand references (read only when predicate matches):**
   - Task uses `browse` CLI or Chrome → read `browser-tasks.md` in this skill directory first.
   - Any failure, non-zero exit, `status != "DONE"`, or non-empty `signals` → read `recovery.md` in this skill directory and follow it.

## Dispatching a Task

Before dispatching each task, compute **fresh** line ranges and symbol anchors against the current working tree (line numbers from earlier tasks go stale). Pipe a self-contained brief on stdin:

```bash
qwen-task run \
  --project "<repo-path>" \
  --title "[Qwen <N>/<Total>] <short task name>" \
  - <<'EOF'
You are executing Task <N> of <Total> from an approved implementation plan.

## Goal
<1-3 sentences: exact outcome for this task>

## Targets (Read Only These Ranges)
- <path>:L<start>-L<end> (<symbol or section anchor>) — <what to read/change>
- <new file path> (create) — <purpose>

## Context Budget
- Read only the listed file line ranges using bounded reads (`offset`/`limit`).
- Pipe verbose build, test, or grep output through `| tail -n 80` so command output stays compact.

## Requirements & Constraints
- <concrete interfaces, values, conventions, and what NOT to touch>
- <if working on a separate git branch: Leave all verified edits uncommitted in the working tree; do NOT run mutating git commands (branch/checkout/switch, commit, merge, push)—Gemini owns git.>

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
- Stop and request help only if: (a) you are genuinely blocked after 2 real attempts (`BLOCKED`), (b) Chrome remote debugging / Allow approval is needed (`CHROME_ALLOW`), (c) context limits prevent finishing cleanly (`CONTEXT_LIMIT`), or (d) after genuinely attempting the task you deem it too hard for you and want Gemini to take over this single task (`TOO_HARD`):
  STATUS: NEED_HELP
  REASON: <BLOCKED | CONTEXT_LIMIT | TOO_HARD | CHROME_ALLOW>
  TRIED: <what you attempted>
  ERROR: <exact error output or context-size note>
  QUESTION: <what you need clarified, unblocked, split, or taken over>
EOF
```

## Light Gate Between Tasks

Inspect the compact JSON summary returned by `qwen-task run`:

1. **Clean success (`exit_code == 0`, `status == "DONE"`, and `signals` has no failure flags other than optional `high_context_usage`):**
   - Run `git status --short` and `git diff` to verify scope, strict red-green verification, and high code quality (concise, idiomatic, no duplication or bloat).
   - If you spot obvious duplication or bloat, send one concise cleanup request (`qwen-task reply` or fresh `qwen-task run`, requiring green verification).
   - On a separate-branch plan, **Gemini** stages and commits the verified task edits with a clear commit message, then advances directly to the next task without pausing for the user.
2. **Failure, help request, or warning (`exit_code != 0`, `status != "DONE"`, or `signals` includes `need_help` / `context_limit` / `too_hard` / `strata_cooldown` / `strata_context_400` / `nonzero_exit` / `parse_fallback`):**
   - Read `recovery.md` in this skill directory and follow it (handles compact diagnosis, conditional `qwen-task restart-strata`, high-bar partial-edit audit, concise dead-ends handoff, 3-attempt context-limit cap → Gemini takeover, and `TOO_HARD` single-task takeover).

## When All Tasks Finish

Once the final implementation task passes its light gate:
1. Run full project verification (full test suite, `nix flake check`/`nix eval`, or `nrs` as appropriate).
2. **Final Holistic Review:** Inspect the full cumulative diff across all tasks for performance, efficiency, DRYness, and architectural fit; dispatch one final cleanup Qwen4 task (with red-green verification) if cross-task regressions or bloat exist.
3. **End-of-Plan Documentation (Gemini-owned):** If the plan includes a documentation task, inspect the complete verified solution and write the full documentation updates directly as Gemini.
4. **Final Git Operations (separate-branch plans):** Commit any final changes/docs and execute the requested branch merge or push as Gemini.
5. Report the final summary, verification results, and review verdict to the user.
