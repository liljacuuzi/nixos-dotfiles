#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${SCRIPT_DIR}/qwen-task.sh"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
FAIL=0

assert_eq() {
  local expected="$1" actual="$2" label="$3"
  if [ "$expected" = "$actual" ]; then
    PASS=$((PASS + 1))
  else
    echo "FAIL [$label]: expected '$expected', got '$actual'" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_contains() {
  local needle="$1" haystack="$2" label="$3"
  if [[ "$haystack" == *"$needle"* ]]; then
    PASS=$((PASS + 1))
  else
    echo "FAIL [$label]: expected output to contain '$needle', got: $haystack" >&2
    FAIL=$((FAIL + 1))
  fi
}

setup_env() {
  rm -rf "$TMP_DIR/bin" "$TMP_DIR/t3home" "$TMP_DIR/logs"
  mkdir -p "$TMP_DIR/bin" "$TMP_DIR/t3home/userdata" "$TMP_DIR/logs"
  printf '{"pid":%d,"origin":"http://127.0.0.1:3773"}\n' "$$" > "$TMP_DIR/t3home/userdata/server-runtime.json"
  cat > "$TMP_DIR/bin/curl" <<'EOF'
#!/usr/bin/env bash
printf '{"status":"ok","loaded":true,"model":"qwen4-35b-a3b-heretic-v2"}\n'
EOF
  cat > "$TMP_DIR/bin/t3" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$@" > "$TMP_DIR/logs/t3_args.txt"
cat > "$TMP_DIR/logs/t3_stdin.txt"
printf '{"threadId":"t-1","status":"done"}\n'
exit "\${STUB_T3_EXIT:-0}"
EOF
  chmod +x "$TMP_DIR/bin/curl" "$TMP_DIR/bin/t3"
}

run_target() {
  PATH="$TMP_DIR/bin:$PATH" T3CODE_HOME="$TMP_DIR/t3home" bash "$TARGET" "$@"
}

# 1. test_health_ok
setup_env
out="$(run_target health)"
rc=0
echo "$out" | jq -e '.strata == "ok" and .t3 == "ok" and .model == "qwen4-35b-a3b-heretic-v2"' >/dev/null || rc=$?
assert_eq "0" "$rc" "test_health_ok"

# 2. test_health_strata_down
setup_env
cat > "$TMP_DIR/bin/curl" <<'EOF'
#!/usr/bin/env bash
exit 7
EOF
chmod +x "$TMP_DIR/bin/curl"
rc=0
err="$(run_target health 2>&1 >/dev/null)" || rc=$?
assert_eq "1" "$rc" "test_health_strata_down_rc"
assert_contains "strata" "${err,,}" "test_health_strata_down_msg"

# 3. test_health_strata_unloaded
setup_env
cat > "$TMP_DIR/bin/curl" <<'EOF'
#!/usr/bin/env bash
printf '{"status":"ok","loaded":false,"model":"qwen4-35b-a3b-heretic-v2"}\n'
EOF
chmod +x "$TMP_DIR/bin/curl"
rc=0
err="$(run_target health 2>&1 >/dev/null)" || rc=$?
assert_eq "1" "$rc" "test_health_strata_unloaded_rc"
assert_contains "loaded" "${err,,}" "test_health_strata_unloaded_msg"

# 4. test_health_t3_dead_pid
setup_env
printf '{"pid":999999,"origin":"http://127.0.0.1:3773"}\n' > "$TMP_DIR/t3home/userdata/server-runtime.json"
rc=0
err="$(run_target health 2>&1 >/dev/null)" || rc=$?
assert_eq "1" "$rc" "test_health_t3_dead_pid_rc"
assert_contains "t3" "${err,,}" "test_health_t3_dead_pid_msg"

# 5. test_run_preserves_exit_2_and_stdin
setup_env
PROMPT=$'Line 1 with '\''single'\'' and "double"\nLine 2 with `backticks` and $HOME'
rc=0
out="$(printf '%s' "$PROMPT" | STUB_T3_EXIT=2 run_target run --project /tmp/proj --title "[Qwen 1/2] Test" -)" || rc=$?
assert_eq "2" "$rc" "test_run_exit_2"
assert_contains "t-1" "$out" "test_run_stdout"
logged_args="$(cat "$TMP_DIR/logs/t3_args.txt")"
assert_contains "--provider" "$logged_args" "test_run_provider_flag"
assert_contains "opencode" "$logged_args" "test_run_provider_val"
assert_contains "strata/qwen4-35b-a3b-heretic-v2" "$logged_args" "test_run_model_val"
assert_contains "--wait" "$logged_args" "test_run_wait_flag"
assert_contains "--json" "$logged_args" "test_run_json_flag"
logged_stdin="$(cat "$TMP_DIR/logs/t3_stdin.txt")"
assert_eq "$PROMPT" "$logged_stdin" "test_run_stdin_verbatim"

# 6. test_reply_preserves_exit_code
setup_env
REPLY_MSG=$'Use option 1.\nCheck `git status`.'
rc=0
out="$(printf '%s' "$REPLY_MSG" | STUB_T3_EXIT=0 run_target reply t-1 -)" || rc=$?
assert_eq "0" "$rc" "test_reply_rc"
logged_stdin="$(cat "$TMP_DIR/logs/t3_stdin.txt")"
assert_eq "$REPLY_MSG" "$logged_stdin" "test_reply_stdin_verbatim"

echo "PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ]
