#!/usr/bin/env bash
set -euo pipefail

STRATA_URL="${STRATA_URL:-http://127.0.0.1:8081}"
T3CODE_HOME="${T3CODE_HOME:-$HOME/.t3}"
QWEN_PROVIDER="${QWEN_PROVIDER:-opencode}"
QWEN_MODEL="${QWEN_MODEL:-strata/qwen4-35b-a3b-heretic-v3}"
QWEN_CONTEXT_LIMIT="${QWEN_CONTEXT_LIMIT:-204800}"
SUDO_BIN="${SUDO_BIN:-/run/wrappers/bin/sudo}"
SYSTEMCTL_BIN="${SYSTEMCTL_BIN:-/run/current-system/sw/bin/systemctl}"
STRATA_WAIT_TIMEOUT_S="${STRATA_WAIT_TIMEOUT_S:-180}"
STRATA_POLL_INTERVAL_S="${STRATA_POLL_INTERVAL_S:-2}"

usage() {
  cat >&2 <<'EOF'
Usage:
  qwen-task health
  qwen-task restart-strata
  qwen-task run --project <path> [--title <title>] <message | ->
  qwen-task reply <thread-or-session-id> <message | ->
  qwen-task show <thread-or-session-id> [messages]
EOF
}

check_strata() {
  local strata_json status loaded model

  if ! strata_json="$(curl -fsS --max-time 3 "${STRATA_URL}/health" 2>/dev/null)"; then
    echo "qwen-task: Strata server unreachable at ${STRATA_URL}/health (start strata.service first)" >&2
    return 1
  fi

  status="$(printf '%s' "$strata_json" | jq -r '.status // empty' 2>/dev/null || true)"
  loaded="$(printf '%s' "$strata_json" | jq -r '.loaded // false' 2>/dev/null || true)"
  model="$(printf '%s' "$strata_json" | jq -r '.model // "unknown"' 2>/dev/null || true)"

  if [ "$status" != "ok" ]; then
    echo "qwen-task: Strata health status is '${status:-unknown}' (expected 'ok')" >&2
    return 1
  fi

  if [ "$loaded" != "true" ]; then
    echo "qwen-task: Strata model '${model}' is not loaded yet (loaded=${loaded})" >&2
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
  model="$(check_strata)"

  if origin="$(t3_origin_if_running)"; then
    jq -nc \
      --arg strata "ok" \
      --arg model "$model" \
      --arg backend "t3" \
      --arg t3 "ok" \
      --arg origin "$origin" \
      '{strata: $strata, model: $model, backend: $backend, t3: $t3, origin: $origin}'
    return 0
  fi

  if command -v opencode >/dev/null 2>&1; then
    jq -nc \
      --arg strata "ok" \
      --arg model "$model" \
      --arg backend "opencode" \
      --arg t3 "stopped" \
      '{strata: $strata, model: $model, backend: $backend, t3: $t3}'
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

  check_strata >/dev/null

  local rc=0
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
      t3 "${args[@]}" || rc=$?
    else
      printf '%s' "$msg" | t3 "${args[@]}" || rc=$?
    fi
    return "$rc"
  fi

  # Fallback: headless OpenCode when T3 Code server is not running (e.g. standalone agy CLI)
  if ! command -v opencode >/dev/null 2>&1; then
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
    (cd "$project" && opencode "${oc_args[@]}") || rc=$?
  else
    opencode "${oc_args[@]}" || rc=$?
  fi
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

  local rc=0
  if [[ "$thread_id" != ses_* ]] && t3_origin_if_running >/dev/null; then
    if [ "$msg" = "-" ]; then
      t3 thread send --wait --json "$thread_id" "-" || rc=$?
    else
      printf '%s' "$msg" | t3 thread send --wait --json "$thread_id" "-" || rc=$?
    fi
    return "$rc"
  fi

  if ! command -v opencode >/dev/null 2>&1; then
    echo "qwen-task reply: T3 Code is stopped and opencode CLI is not on PATH" >&2
    return 1
  fi

  local prompt_text
  prompt_text="$(read_message "$msg")"
  opencode run --model "$QWEN_MODEL" --auto --format json --session "$thread_id" -- "$prompt_text" || rc=$?
  return "$rc"
}

cmd_restart_strata() {
  local sudo_err=""
  if ! sudo_err="$("$SUDO_BIN" -n "$SYSTEMCTL_BIN" restart strata.service 2>&1)"; then
    echo "qwen-task restart-strata: failed to restart strata.service via sudo: ${sudo_err:-permission denied}" >&2
    return 1
  fi

  local deadline=$((SECONDS + STRATA_WAIT_TIMEOUT_S))
  local model=""
  while true; do
    if model="$(check_strata 2>/dev/null)"; then
      jq -nc \
        --arg strata "ok" \
        --arg model "$model" \
        '{strata: $strata, restarted: true, model: $model}'
      return 0
    fi
    if [ "$SECONDS" -ge "$deadline" ]; then
      echo "qwen-task restart-strata: timed out after ${STRATA_WAIT_TIMEOUT_S}s waiting for Strata to load" >&2
      return 1
    fi
    if [ "$STRATA_POLL_INTERVAL_S" = "0" ]; then
      sleep 0.05
    else
      sleep "$STRATA_POLL_INTERVAL_S"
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
  restart-strata)
    cmd_restart_strata "$@"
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
