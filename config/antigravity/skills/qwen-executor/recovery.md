# Recovery & Escalation Playbook

> Read this file **only** when `qwen-task run` / `reply` returns `exit_code != 0`, `status != "DONE"`, a non-empty `signals` array (`need_help`, `context_limit`, `too_hard`, `blocked`, `chrome_allow`, `strata_cooldown`, `strata_context_400`, `high_context_usage`, `nonzero_exit`, `parse_fallback`), or when `qwen-task health` fails mid-plan.

## 1. Compact Diagnosis (Protect Gemini's Context)
Inspect only the compact evidence in order:
1. The JSON summary printed by `qwen-task run` (`id`, `exit_code`, `status`, `reason`, `signals`, `tokens`/`context_limit_ratio`, `error`, `reply`).
2. `git status --short` and `git diff` in the repo.
3. Call `qwen-task show <id> 10` (works for both T3 threads and headless `ses_*` OpenCode sessions) **only** if the summary and diff do not explain what Qwen4 attempted. Never dump full raw logs into Gemini's context.

## 2. Conditional Strata Restart
- **When to restart:** Run `qwen-task restart-strata` **only** if `signals` includes `strata_cooldown` (HTTP `503` / 10-minute crash-loop or fatal-GPU breaker / engine stall) or `qwen-task health` fails mid-plan while on AC power.
- `qwen-task restart-strata` runs passwordless `sudo systemctl restart strata.service` and polls `/health` until `loaded == true`. If it fails (e.g., laptop on battery or hardware error), stop retrying Qwen4 and finish cleanly as Gemini.
- **When NOT to restart:** On healthy retries (including normal `CONTEXT_LIMIT` or logic retries where Strata is up), do **not** run `restart-strata`—a fresh `qwen-task run` already opens a brand-new thread/session with zero history and avoids a 32 GiB model reload.

## 3. High-Bar Partial-Edit Audit (Before Any Fresh Retry)
Evaluate `git diff` against a **highest-quality bar**—never settle for "good enough":
- **Keep partial edits on disk** *only* when the existing changes are clean, idiomatic, strictly in-scope, and verified. Narrow the next Qwen4 brief to only the remaining work and add an `## Already Implemented` section summarizing what is done and verified.
- **Revert cleanly** (`git checkout -- <files>` and remove untracked partial files) whenever the partial work is sloppy, wrong-headed, bloated, or unverified, so the fresh Qwen4 implements the clean approach from scratch.

## 4. Routing by Signal / Reason

| Signal / Reason | Action |
|---|---|
| `CONTEXT_LIMIT`, `STRATA_CONTEXT_400`, or compaction loop | Run Steps 1–3 above, then dispatch a **fresh** `qwen-task run` using the Dead-Ends Handoff recipe below (or split into `Na`/`Nb` subtasks if the task itself is purely too large). **Retry cap: at most 2 retries (3 total attempts).** If attempt 3 still hits context limits, **Gemini completes that single task itself** (with the same strict red-green verification, and commits if on a separate-branch plan), then **resumes Qwen4** for subsequent tasks. |
| `REASON: TOO_HARD` | Verify Qwen4 genuinely attempted the task (`git diff` / `TRIED:`). If legitimate, clean up or keep verified partial edits per Step 3, **Gemini completes that single task itself** (with strict red-green verification, and commits if on a separate-branch plan), then **resumes Qwen4** for subsequent tasks. |
| `REASON: BLOCKED` | If one direct answer unblocks Qwen4, send `qwen-task reply "<id>" "<concise direction>"`. If Qwen4 went down a rabbit hole, run Steps 3–4 (up to 2 retries). If requirements are genuinely ambiguous, stop and ask the user. |
| `REASON: CHROME_ALLOW` | Follow the minimal user handoff in `browser-tasks.md`, then resume the same thread with `qwen-task reply`. |
| `signals` has only `high_context_usage` (`status == "DONE"`, `exit_code == 0`) | No retry needed; inspect `git diff` normally and tighten line ranges on future tasks. |

## 5. Dead-Ends Handoff Recipe (Required on Every Fresh Retry)
Every fresh retry brief must include these three sections in order right after `## Goal`:
1. **`## Targets (Read Only These Ranges)`** — fresh `path:Lstart-Lend (symbol/section)` ranges recomputed against the *current* working tree (accounting for any kept edits).
2. **`## Already Implemented` *(include only when verified high-quality partial edits were kept)*** — 2–4 concise bullets of what is already on disk and passing, plus what remains.
3. **`## Working Direction`** — concrete instructions based on the best working approach identified during diagnosis.
4. **`## Dead Ends (Do Not Repeat)`** — 2–5 ultra-concise bullets naming each failed attempt and why it failed, so the fresh Qwen4 never wastes tokens repeating it.
