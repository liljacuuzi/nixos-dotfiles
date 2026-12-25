#!/usr/bin/env bash
set -euo pipefail

BASALT_URL="${BASALT_URL:-http://127.0.0.1:8081}"
T3CODE_HOME="${T3CODE_HOME:-$HOME/.t3}"
QWEN_PROVIDER="${QWEN_PROVIDER:-opencode}"
QWEN_MODEL="${QWEN_MODEL:-basalt/qwen4-35b-a3b-unbound}"
QWEN_CONTEXT_LIMIT="${QWEN_CONTEXT_LIMIT:-204800}"
SUDO_BIN="${SUDO_BIN:-/run/wrappers/bin/sudo}"
SYSTEMCTL_BIN="${SYSTEMCTL_BIN:-/run/current-system/sw/bin/systemctl}"
BASALT_WAIT_TIMEOUT_S="${BASALT_WAIT_TIMEOUT_S:-180}"
BASALT_POLL_INTERVAL_S="${BASALT_POLL_INTERVAL_S:-2}"

usage() {
  cat >&2 <<'EOF'
Usage:
  qwen-task health
  qwen-task restart-basalt
  qwen-task run --project <path> [--title <title>] <message | ->
  qwen-task reply <thread-or-session-id> <message | ->
  qwen-task show <thread-or-session-id> [messages]
EOF
}

check_basalt() {
  local resp http_code basalt_json status loaded model

  if ! resp="$(curl -sS --max-time 3 -w '\n%{http_code}' "${BASALT_URL}/health" 2>/dev/null)"; then
    echo "qwen-task: Basalt server unreachable at ${BASALT_URL}/health (start basalt.service first)" >&2
    return 1
  fi

  http_code="${resp##*$'\n'}"
  basalt_json="${resp%$'\n'*}"

  status="$(printf '%s' "$basalt_json" | jq -r '.status // empty' 2>/dev/null || true)"
  loaded="$(printf '%s' "$basalt_json" | jq -r '.loaded // false' 2>/dev/null || true)"
  model="$(printf '%s' "$basalt_json" | jq -r '.model // "unknown"' 2>/dev/null || true)"

  if [ "$status" != "ok" ]; then
    echo "qwen-task: Basalt health status is '${status:-http-${http_code}}' (expected 'ok')" >&2
    return 1
  fi

  if [ "$http_code" != "200" ]; then
    echo "qwen-task: Basalt health HTTP status is '${http_code}' (expected '200')" >&2
    return 1
  fi

  if [ "$loaded" != "true" ]; then
    echo "qwen-task: Basalt model '${model}' is not loaded yet (loaded=${loaded})" >&2
    return 1
  fi

  printf '%s' "$model"
}

t3_origin_if_running() {
  local runtime_file pid origin
  runtime_file="${T3CODE_HOME}/userdata/server-runtime.json"
  if [ ! -f "$runtime_file" ]; then
    return 1
  fi

  pid="$(jq -r '.pid // empty' "$runtime_file" 2>/dev/null || true)"
  origin="$(jq -r '.origin // "http://127.0.0.1:3773"' "$runtime_file" 2>/dev/null || true)"

  if [ -z "$pid" ] || ! kill -0 "$pid" 2>/dev/null; then
    return 1
  fi

  printf '%s' "$origin"
}

check_health() {
  local model origin
  model="$(check_basalt)"

  if origin="$(t3_origin_if_running)"; then
    jq -nc \
      --arg basalt "ok" \
      --arg model "$model" \
      --arg backend "t3" \
      --arg t3 "ok" \
      --arg origin "$origin" \
      '{basalt: $basalt, model: $model, backend: $backend, t3: $t3, origin: $origin}'
    return 0
  fi

  if command -v opencode >/dev/null 2>&1; then
    jq -nc \
      --arg basalt "ok" \
      --arg model "$model" \
      --arg backend "opencode" \
      --arg t3 "stopped" \
      '{basalt: $basalt, model: $model, backend: $backend, t3: $t3}'
    return 0
  fi

  echo "qwen-task: neither T3 Code server nor opencode CLI is available" >&2
  return 1
}

read_message() {
  local msg="$1"
  if [ "$msg" = "-" ]; then
    cat
  else
    printf '%s' "$msg"
  fi
}

summarize_run_output() {
  local backend="$1"
  local rc="$2"
  local out_file="$3"
  local err_file="$4"

  local events_json="[]"
  local parse_fallback="false"
  local raw_out_tail=""

  if [ -s "$out_file" ]; then
    if ! events_json="$(jq -sc 'if all(type == "object") then . else error("non-object") end' "$out_file" 2>/dev/null)"; then
      events_json="[]"
      parse_fallback="true"
      raw_out_tail="$(tail -c 600 "$out_file" 2>/dev/null || true)"
    fi
  else
    if [ "$rc" -ne 0 ]; then
      parse_fallback="true"
    fi
  fi

  local stderr_text=""
  if [ -s "$err_file" ]; then
    stderr_text="$(tail -c 1200 "$err_file" 2>/dev/null || true)"
  fi

  local extracted
  extracted="$(printf '%s' "$events_json" | jq -c '
    def first_str(f): ([ .[] | objects | f | select(type == "string" and length > 0) ] | first // null);
    def last_str(f): ([ .[] | objects | f | select(type == "string" and length > 0) ] | last // null);
    def msg_text:
      if (.reply | type) == "string" and (.reply | length) > 0 then .reply
      elif (.output | type) == "string" and (.output | length) > 0 then .output
      elif ((.part.type? == "text" or .type == "text") and (.part.text? | type) == "string" and (.part.text | length) > 0) then .part.text
      elif (.type == "text" and (.text | type) == "string" and (.text | length) > 0) then .text
      elif (.message | type) == "string" and (.message | length) > 0 then .message
      elif (.content | type) == "string" and (.content | length) > 0 then .content
      elif (.content | type) == "array" then ([.content[]? | select(.type == "text" and (.text | type) == "string" and (.text | length) > 0) | .text] | last // empty)
      else empty
      end;
    {
      id: first_str(.threadId // .thread.id // .sessionID // .sessionId // .session.id // .info.id // .id),
      outcome: last_str(.outcome // .status // .info.outcome),
      tokens: ([ .[] | objects | (.tokens // .usage // .info.tokens // .part.tokens) | select(type == "object") ] | last // null),
      reply: (
        [
          .[] | objects |
          select((.type == null) or (.type == "text") or (.type == "assistant") or (.type == "result")) |
          msg_text
        ] | last // ""
      ),
      json_error: (
        [
          .[] | objects |
          (
            (.error | select(type == "string" and length > 0)),
            (.error.message? | select(type == "string" and length > 0)),
            (.part.error? | select(type == "string" and length > 0)),
            (select(.type == "error" or .part.type? == "error") | (.message // .part.message // .part.text // .text) | select(type == "string" and length > 0))
          )
        ] | join("\n") | if length > 1200 then .[-1200:] else . end
      )
    }
  ')"

  local run_id tokens_json outcome_val
  run_id="$(printf '%s' "$extracted" | jq -r '.id // empty')"
  tokens_json="$(printf '%s' "$extracted" | jq -c '.tokens')"
  outcome_val="$(printf '%s' "$extracted" | jq -r '.outcome // empty')"

  if [ "$backend" = "opencode" ] && [ "$tokens_json" = "null" ] && [[ "$run_id" == ses_* ]] && command -v opencode >/dev/null 2>&1; then
    local exported=""
    if exported="$(opencode session export "$run_id" </dev/null 2>/dev/null)"; then
      local exp_tokens exp_outcome
      exp_tokens="$(printf '%s' "$exported" | jq -c 'if (.info.tokens | type) == "object" then .info.tokens else null end' 2>/dev/null || printf 'null')"
      if [ "$exp_tokens" != "null" ]; then
        tokens_json="$exp_tokens"
      fi
      if [ -z "$outcome_val" ]; then
        exp_outcome="$(printf '%s' "$exported" | jq -r '.info.outcome // empty' 2>/dev/null || true)"
        if [ -n "$exp_outcome" ]; then
          outcome_val="$exp_outcome"
        fi
      fi
    fi
  fi

  printf '%s' "$extracted" | jq -c \
    --arg backend "$backend" \
    --argjson rc "$rc" \
    --argjson ctx "$QWEN_CONTEXT_LIMIT" \
    --argjson parse_fallback "$parse_fallback" \
    --argjson tokens "$tokens_json" \
    --arg outcome_override "$outcome_val" \
    --arg stderr_text "$stderr_text" \
    --arg raw_out_tail "$raw_out_tail" \
    '
    def last_capture($text; $re):
      ([$text | match($re; "g") | .captures[0].string] | last // null);

    (.reply // "") as $reply |
    ([
      (.json_error | select(length > 0)),
      ($stderr_text | select(length > 0)),
      ($raw_out_tail | select(length > 0))
    ] | join("\n")) as $err_joined |
    (if ($err_joined | length) == 0 then null
     elif ($err_joined | length) > 1200 then $err_joined[-1200:]
     else $err_joined end) as $error |

    last_capture($reply; "(?:^|\\n)STATUS:[ \\t]*([A-Z_]+)") as $reply_status |
    (if ($reply_status == "NEED_HELP" or $reply_status == null) then
       last_capture($reply; "(?:^|\\n)REASON:[ \\t]*([A-Z_]+)")
     else null end) as $reply_reason |

    (if ($rc == 0 and $reply_status == "DONE") then ($error // "")
     else (($error // "") + "\n" + $reply) end) as $haystack |

    ((($haystack | test("(\\b503\\b|fatal error|stopped [0-9]+ times|quarantine|basalt crash)"; "i"))
      and ($haystack | test("(10[ \\t]*min|ten[ \\t]*min|minutes|not started again|quarantine|cooldown|still releasing|starting|failed to load)"; "i")))
     or ($haystack | test("(Basalt|Strata) is still releasing GPU/RAM"; "i"))) as $is_cooldown |
    ($haystack | test("(\\b400\\b.*(context|prompt)|(context|prompt).*\\b400\\b|context length exceeded|prompt too long|exceeds (engine |the )?context|context window exceeded)"; "i")) as $is_ctx400 |

    (if ($tokens != null) and ($ctx > 0) then
       ((($tokens.input // 0) + ($tokens.output // 0) + ($tokens.reasoning // 0)) / $ctx)
     else null end) as $ratio |

    (if ($reply_status == "DONE" or $reply_status == "NEED_HELP") then $reply_status
     elif ($rc != 0 or $is_cooldown or $is_ctx400 or $parse_fallback) then "ERROR"
     elif ($outcome_override == "done" or $outcome_override == "succeeded") then "DONE"
     else "UNKNOWN" end) as $status |

    (if $reply_reason != null then $reply_reason
     elif $is_cooldown then "BASALT_COOLDOWN"
     elif $is_ctx400 then "BASALT_CONTEXT_400"
     else null end) as $reason |

    (if ($outcome_override | length) > 0 then $outcome_override
     elif $status == "NEED_HELP" then "need_help"
     elif $rc == 0 then "done"
     else "failed" end) as $outcome |

    ([
      (if $status == "NEED_HELP" then "need_help" else empty end),
      (if ($reason == "CONTEXT_LIMIT" or $is_ctx400) then "context_limit" else empty end),
      (if $reason == "TOO_HARD" then "too_hard" else empty end),
      (if $reason == "BLOCKED" then "blocked" else empty end),
      (if $reason == "CHROME_ALLOW" then "chrome_allow" else empty end),
      (if $is_cooldown then "basalt_cooldown" else empty end),
      (if $is_ctx400 then "basalt_context_400" else empty end),
      (if ($ratio != null and $ratio >= 0.85) then "high_context_usage" else empty end),
      (if $rc != 0 then "nonzero_exit" else empty end),
      (if $parse_fallback then "parse_fallback" else empty end)
    ] | unique) as $signals |

    {
      backend: $backend,
      id: .id,
      exit_code: $rc,
      outcome: $outcome,
      tokens: $tokens,
      context_limit: $ctx,
      context_limit_ratio: $ratio,
      status: $status,
      reason: $reason,
      signals: $signals,
      error: $error,
      reply: $reply
    }
    '
}

cmd_run() {
  local project="" title="" msg=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --project)
        project="${2:-}"
        shift 2
        ;;
      --title)
        title="${2:-}"
        shift 2
        ;;
      --)
        shift
        break
        ;;
      -*)
        if [ "$1" = "-" ]; then
          msg="-"
          shift
          break
        fi
        echo "qwen-task run: unknown flag '$1'" >&2
        usage
        return 1
        ;;
      *)
        msg="$1"
        shift
        break
        ;;
    esac
  done

  if [ -z "$msg" ] && [ $# -gt 0 ]; then
    msg="$1"
  fi

  if [ -z "$project" ] || [ -z "$msg" ]; then
    echo "qwen-task run: --project and <message | -> are required" >&2
    usage
    return 1
  fi

  check_basalt >/dev/null

  local rc=0 out_file err_file
  out_file="$(mktemp)"
  err_file="$(mktemp)"

  if t3_origin_if_running >/dev/null; then
    # Auto-register a local directory as a T3 Code project if not already tracked
    if [ -d "$project" ] && ! t3 thread list --project "$project" </dev/null >/dev/null 2>&1; then
      t3 project add "$project" </dev/null >/dev/null 2>&1 || true
    fi

    local args=(
      thread start
      --provider "$QWEN_PROVIDER"
      --model "$QWEN_MODEL"
      --wait
      --json
    )
    if [ -n "$title" ]; then
      args+=(--title "$title")
    fi
    args+=("$project" "-")

    if [ "$msg" = "-" ]; then
      t3 "${args[@]}" >"$out_file" 2>"$err_file" || rc=$?
    else
      printf '%s' "$msg" | t3 "${args[@]}" >"$out_file" 2>"$err_file" || rc=$?
    fi
    summarize_run_output "t3" "$rc" "$out_file" "$err_file"
    rm -f "$out_file" "$err_file"
    return "$rc"
  fi

  # Fallback: headless OpenCode when T3 Code server is not running (e.g. standalone agy CLI)
  if ! command -v opencode >/dev/null 2>&1; then
    rm -f "$out_file" "$err_file"
    echo "qwen-task run: T3 Code is stopped and opencode CLI is not on PATH" >&2
    return 1
  fi

  local prompt_text
  prompt_text="$(read_message "$msg")"

  local oc_args=(
    run
    --model "$QWEN_MODEL"
    --auto
    --format json
  )
  if [ -n "$title" ]; then
    oc_args+=(--title "$title")
  fi
  oc_args+=(-- "$prompt_text")

  if [ -d "$project" ]; then
    (cd "$project" && opencode "${oc_args[@]}") >"$out_file" 2>"$err_file" || rc=$?
  else
    opencode "${oc_args[@]}" >"$out_file" 2>"$err_file" || rc=$?
  fi
  summarize_run_output "opencode" "$rc" "$out_file" "$err_file"
  rm -f "$out_file" "$err_file"
  return "$rc"
}

cmd_reply() {
  local thread_id="${1:-}"
  local msg="${2:-}"
  if [ -z "$thread_id" ] || [ -z "$msg" ]; then
    echo "qwen-task reply: <thread-or-session-id> and <message | -> are required" >&2
    usage
    return 1
  fi

  local rc=0 out_file err_file
  out_file="$(mktemp)"
  err_file="$(mktemp)"

  if [[ "$thread_id" != ses_* ]] && t3_origin_if_running >/dev/null; then
    if [ "$msg" = "-" ]; then
      t3 thread send --wait --json "$thread_id" "-" >"$out_file" 2>"$err_file" || rc=$?
    else
      printf '%s' "$msg" | t3 thread send --wait --json "$thread_id" "-" >"$out_file" 2>"$err_file" || rc=$?
    fi
    summarize_run_output "t3" "$rc" "$out_file" "$err_file"
    rm -f "$out_file" "$err_file"
    return "$rc"
  fi

  if ! command -v opencode >/dev/null 2>&1; then
    rm -f "$out_file" "$err_file"
    echo "qwen-task reply: T3 Code is stopped and opencode CLI is not on PATH" >&2
    return 1
  fi

  local prompt_text
  prompt_text="$(read_message "$msg")"
  opencode run --model "$QWEN_MODEL" --auto --format json --session "$thread_id" -- "$prompt_text" >"$out_file" 2>"$err_file" || rc=$?
  summarize_run_output "opencode" "$rc" "$out_file" "$err_file"
  rm -f "$out_file" "$err_file"
  return "$rc"
}

cmd_restart_basalt() {
  local sudo_err=""
  if ! sudo_err="$("$SUDO_BIN" -n "$SYSTEMCTL_BIN" restart basalt.service 2>&1)"; then
    echo "qwen-task restart-basalt: failed to restart basalt.service via sudo: ${sudo_err:-permission denied}" >&2
    return 1
  fi

  local deadline=$((SECONDS + BASALT_WAIT_TIMEOUT_S))
  local model=""
  while true; do
    if model="$(check_basalt 2>/dev/null)"; then
      jq -nc \
        --arg basalt "ok" \
        --arg model "$model" \
        '{basalt: $basalt, restarted: true, model: $model}'
      return 0
    fi
    if [ "$SECONDS" -ge "$deadline" ]; then
      echo "qwen-task restart-basalt: timed out after ${BASALT_WAIT_TIMEOUT_S}s waiting for Basalt to load" >&2
      return 1
    fi
    if [ "$BASALT_POLL_INTERVAL_S" = "0" ]; then
      sleep 0.05
    else
      sleep "$BASALT_POLL_INTERVAL_S"
    fi
  done
}

cmd_show() {
  local thread_id="${1:-}"
  local messages="${2:-10}"
  if [ -z "$thread_id" ]; then
    echo "qwen-task show: <thread-or-session-id> is required" >&2
    usage
    return 1
  fi
  if ! [[ "$messages" =~ ^[1-9][0-9]*$ ]]; then
    echo "qwen-task show: messages must be a positive integer (got '$messages')" >&2
    usage
    return 1
  fi

  if [[ "$thread_id" != ses_* ]] && t3_origin_if_running >/dev/null; then
    t3 thread show --messages "$messages" --json "$thread_id" </dev/null
    return $?
  fi

  if ! command -v opencode >/dev/null 2>&1; then
    echo "qwen-task show: T3 Code is stopped and opencode CLI is not on PATH" >&2
    return 1
  fi

  local exported
  if ! exported="$(opencode session export "$thread_id" </dev/null)"; then
    echo "qwen-task show: failed to export OpenCode session '$thread_id'" >&2
    return 1
  fi

  printf '%s' "$exported" | jq -c \
    --argjson limit "$messages" \
    --argjson ctx "$QWEN_CONTEXT_LIMIT" \
    --arg fallback_id "$thread_id" \
    '{
      backend: "opencode",
      id: (.info.id // $fallback_id),
      outcome: (.info.outcome // "unknown"),
      tokens: (.info.tokens // null),
      context_limit: $ctx,
      context_limit_ratio: (
        if (.info.tokens != null) and ($ctx > 0) then
          (((.info.tokens.input // 0) + (.info.tokens.output // 0) + (.info.tokens.reasoning // 0)) / $ctx)
        else
          null
        end
      ),
      messages: (
        (.messages // []) | .[-$limit:] | map({
          id: (.id // null),
          type: (.type // .info.role // null),
          text: (
            [
              (.text // empty),
              ((.content // [])[]? | select(.type == "text" or .type == "error") | (.text // .message // empty))
            ] | join("\n")
          ),
          error: (.error // .info.error // null)
        })
      )
    }'
}

cmd="${1:-}"
shift || true

case "$cmd" in
  health)
    check_health
    ;;
  restart-basalt)
    cmd_restart_basalt "$@"
    ;;
  run)
    cmd_run "$@"
    ;;
  reply)
    cmd_reply "$@"
    ;;
  show)
    cmd_show "$@"
    ;;
  -h|--help|"")
    usage
    [ -n "$cmd" ] && exit 0 || exit 1
    ;;
  *)
    echo "qwen-task: unknown subcommand '$cmd'" >&2
    usage
    exit 1
    ;;
esac
