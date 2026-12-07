#!/usr/bin/env bash
set -euo pipefail

STRATA_URL="${STRATA_URL:-http://127.0.0.1:8081}"
T3CODE_HOME="${T3CODE_HOME:-$HOME/.t3}"
QWEN_PROVIDER="${QWEN_PROVIDER:-opencode}"
QWEN_MODEL="${QWEN_MODEL:-strata/qwen4-35b-a3b-heretic-v2}"

usage() {
  cat >&2 <<'EOF'
Usage:
  qwen-task health
  qwen-task run --project <path> [--title <title>] <message | ->
  qwen-task reply <thread-id> <message | ->
  qwen-task show <thread-id> [messages]
EOF
}

check_health() {
  local strata_json status loaded model runtime_file pid origin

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

  runtime_file="${T3CODE_HOME}/userdata/server-runtime.json"
  if [ ! -f "$runtime_file" ]; then
    echo "qwen-task: T3 Code server runtime file not found at ${runtime_file}" >&2
    return 1
  fi

  pid="$(jq -r '.pid // empty' "$runtime_file" 2>/dev/null || true)"
  origin="$(jq -r '.origin // "http://127.0.0.1:3773"' "$runtime_file" 2>/dev/null || true)"

  if [ -z "$pid" ] || ! kill -0 "$pid" 2>/dev/null; then
    echo "qwen-task: T3 Code server (pid=${pid:-none}) is not running" >&2
    return 1
  fi

  jq -nc \
    --arg strata "ok" \
    --arg model "$model" \
    --arg t3 "ok" \
    --arg origin "$origin" \
    '{strata: $strata, model: $model, t3: $t3, origin: $origin}'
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

  check_health >/dev/null

  # Auto-register a local directory as a T3 Code project if not already tracked
  if [ -d "$project" ] && ! t3 thread list --project "$project" >/dev/null 2>&1; then
    t3 project add "$project" >/dev/null 2>&1 || true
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

  local rc=0
  if [ "$msg" = "-" ]; then
    t3 "${args[@]}" || rc=$?
  else
    printf '%s' "$msg" | t3 "${args[@]}" || rc=$?
  fi
  return "$rc"
}

cmd_reply() {
  local thread_id="${1:-}"
  local msg="${2:-}"
  if [ -z "$thread_id" ] || [ -z "$msg" ]; then
    echo "qwen-task reply: <thread-id> and <message | -> are required" >&2
    usage
    return 1
  fi

  local rc=0
  if [ "$msg" = "-" ]; then
    t3 thread send --wait --json "$thread_id" "-" || rc=$?
  else
    printf '%s' "$msg" | t3 thread send --wait --json "$thread_id" "-" || rc=$?
  fi
  return "$rc"
}

cmd_show() {
  local thread_id="${1:-}"
  local messages="${2:-10}"
  if [ -z "$thread_id" ]; then
    echo "qwen-task show: <thread-id> is required" >&2
    usage
    return 1
  fi
  t3 thread show --messages "$messages" --json "$thread_id"
}

cmd="${1:-}"
shift || true

case "$cmd" in
  health)
    check_health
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
