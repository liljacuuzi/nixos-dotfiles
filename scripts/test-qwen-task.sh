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
  rm -rf "${TMP_DIR:?}/bin" "${TMP_DIR:?}/t3home" "${TMP_DIR:?}/logs" "${TMP_DIR:?}/proj"
  mkdir -p "$TMP_DIR/bin" "$TMP_DIR/t3home/userdata" "$TMP_DIR/logs" "$TMP_DIR/proj"
  printf '{"pid":%d,"origin":"http://127.0.0.1:3773"}\n' "$$" > "$TMP_DIR/t3home/userdata/server-runtime.json"
  cat > "$TMP_DIR/bin/curl" <<'EOF'
#!/usr/bin/env bash
printf '{"status":"ok","loaded":true,"model":"qwen4-35b-a3b-heretic-v3"}\n'
EOF
  cat > "$TMP_DIR/bin/t3" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$@" > "$TMP_DIR/logs/t3_args.txt"
cat > "$TMP_DIR/logs/t3_stdin.txt"
printf '{"threadId":"t-1","status":"done"}\n'
exit "\${STUB_T3_EXIT:-0}"
EOF
  cat > "$TMP_DIR/bin/opencode" <<EOF
#!/usr/bin/env bash
pwd > "$TMP_DIR/logs/opencode_cwd.txt"
printf '%s\n' "\$@" > "$TMP_DIR/logs/opencode_args.txt"
printf '{"sessionID":"ses_abc123","status":"done"}\n'
exit "\${STUB_OC_EXIT:-0}"
EOF
  chmod +x "$TMP_DIR/bin/curl" "$TMP_DIR/bin/t3" "$TMP_DIR/bin/opencode"
}

run_target() {
  PATH="$TMP_DIR/bin:$PATH" T3CODE_HOME="$TMP_DIR/t3home" bash "$TARGET" "$@"
}

# 1. test_health_ok_t3
setup_env
out="$(run_target health)"
rc=0
echo "$out" | jq -e '.strata == "ok" and .backend == "t3" and .t3 == "ok" and .model == "qwen4-35b-a3b-heretic-v3"' >/dev/null || rc=$?
assert_eq "0" "$rc" "test_health_ok_t3"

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
printf '{"status":"ok","loaded":false,"model":"qwen4-35b-a3b-heretic-v3"}\n'
EOF
chmod +x "$TMP_DIR/bin/curl"
rc=0
err="$(run_target health 2>&1 >/dev/null)" || rc=$?
assert_eq "1" "$rc" "test_health_strata_unloaded_rc"
assert_contains "loaded" "${err,,}" "test_health_strata_unloaded_msg"

# 4. test_health_t3_dead_falls_back_to_opencode
setup_env
printf '{"pid":999999,"origin":"http://127.0.0.1:3773"}\n' > "$TMP_DIR/t3home/userdata/server-runtime.json"
out="$(run_target health)"
rc=0
echo "$out" | jq -e '.strata == "ok" and .backend == "opencode" and .t3 == "stopped"' >/dev/null || rc=$?
assert_eq "0" "$rc" "test_health_t3_dead_opencode_fallback"

# 5. test_run_t3_preserves_exit_2_and_stdin
setup_env
PROMPT=$'Line 1 with '\''single'\'' and "double"\nLine 2 with `backticks` and $HOME'
rc=0
out="$(printf '%s' "$PROMPT" | STUB_T3_EXIT=2 run_target run --project "$TMP_DIR/proj" --title "[Qwen 1/2] Test" -)" || rc=$?
assert_eq "2" "$rc" "test_run_t3_exit_2"
assert_contains "t-1" "$out" "test_run_t3_stdout"
logged_args="$(cat "$TMP_DIR/logs/t3_args.txt")"
assert_contains "--provider" "$logged_args" "test_run_provider_flag"
assert_contains "opencode" "$logged_args" "test_run_provider_val"
assert_contains "strata/qwen4-35b-a3b-heretic-v3" "$logged_args" "test_run_model_val"
assert_contains "--wait" "$logged_args" "test_run_wait_flag"
assert_contains "--json" "$logged_args" "test_run_json_flag"
logged_stdin="$(cat "$TMP_DIR/logs/t3_stdin.txt")"
assert_eq "$PROMPT" "$logged_stdin" "test_run_stdin_verbatim"

# 6. test_run_opencode_fallback_when_t3_stopped
setup_env
printf '{"pid":999999,"origin":"http://127.0.0.1:3773"}\n' > "$TMP_DIR/t3home/userdata/server-runtime.json"
rc=0
out="$(printf '%s' "$PROMPT" | STUB_OC_EXIT=0 run_target run --project "$TMP_DIR/proj" --title "[Qwen 1/2] Headless" -)" || rc=$?
assert_eq "0" "$rc" "test_run_opencode_rc"
assert_contains "ses_abc123" "$out" "test_run_opencode_stdout"
assert_eq "$TMP_DIR/proj" "$(cat "$TMP_DIR/logs/opencode_cwd.txt")" "test_run_opencode_cwd"
oc_args="$(cat "$TMP_DIR/logs/opencode_args.txt")"
assert_contains "strata/qwen4-35b-a3b-heretic-v3" "$oc_args" "test_run_opencode_model"
assert_contains "--auto" "$oc_args" "test_run_opencode_auto"
assert_contains "--format" "$oc_args" "test_run_opencode_format"
assert_contains "$PROMPT" "$oc_args" "test_run_opencode_prompt_verbatim"

# 7. test_reply_t3_preserves_exit_code
setup_env
REPLY_MSG=$'Use option 1.\nCheck `git status`.'
rc=0
out="$(printf '%s' "$REPLY_MSG" | STUB_T3_EXIT=0 run_target reply t-1 -)" || rc=$?
assert_eq "0" "$rc" "test_reply_t3_rc"
logged_stdin="$(cat "$TMP_DIR/logs/t3_stdin.txt")"
assert_eq "$REPLY_MSG" "$logged_stdin" "test_reply_t3_stdin_verbatim"

# 8. test_reply_opencode_session
setup_env
printf '{"pid":999999,"origin":"http://127.0.0.1:3773"}\n' > "$TMP_DIR/t3home/userdata/server-runtime.json"
rc=0
out="$(printf '%s' "$REPLY_MSG" | STUB_OC_EXIT=0 run_target reply ses_abc123 -)" || rc=$?
assert_eq "0" "$rc" "test_reply_opencode_rc"
oc_args="$(cat "$TMP_DIR/logs/opencode_args.txt")"
assert_contains "--session" "$oc_args" "test_reply_opencode_session_flag"
assert_contains "ses_abc123" "$oc_args" "test_reply_opencode_session_id"
assert_contains "$REPLY_MSG" "$oc_args" "test_reply_opencode_msg_verbatim"

# 9. test_restart_strata_ok_after_poll
setup_env
cat > "$TMP_DIR/bin/sudo" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$@" > "$TMP_DIR/logs/sudo_args.txt"
exit 0
EOF
cat > "$TMP_DIR/bin/curl" <<EOF
#!/usr/bin/env bash
count_file="$TMP_DIR/logs/curl_count.txt"
n=0
if [ -f "\$count_file" ]; then n="\$(cat "\$count_file")"; fi
n=\$((n + 1))
printf '%s' "\$n" > "\$count_file"
if [ "\$n" -eq 1 ]; then
  printf '{"status":"ok","loaded":false,"model":"qwen4-35b-a3b-heretic-v3"}\n'
else
  printf '{"status":"ok","loaded":true,"model":"qwen4-35b-a3b-heretic-v3"}\n'
fi
EOF
chmod +x "$TMP_DIR/bin/sudo" "$TMP_DIR/bin/curl"
rc=0
out="$(SUDO_BIN="$TMP_DIR/bin/sudo" SYSTEMCTL_BIN="/run/current-system/sw/bin/systemctl" STRATA_WAIT_TIMEOUT_S=5 STRATA_POLL_INTERVAL_S=0 run_target restart-strata)" || rc=$?
assert_eq "0" "$rc" "test_restart_strata_ok_after_poll_rc"
jq_rc=0
echo "$out" | jq -e '.strata == "ok" and .restarted == true and .model == "qwen4-35b-a3b-heretic-v3"' >/dev/null 2>&1 || jq_rc=$?
assert_eq "0" "$jq_rc" "test_restart_strata_ok_after_poll_json"
sudo_args="$(tr '\n' ' ' < "$TMP_DIR/logs/sudo_args.txt" 2>/dev/null || true)"
assert_contains "-n /run/current-system/sw/bin/systemctl restart strata.service" "$sudo_args" "test_restart_strata_sudo_args"

# 10. test_restart_strata_sudo_denied
setup_env
cat > "$TMP_DIR/bin/sudo" <<'EOF'
#!/usr/bin/env bash
echo "sudo: a password is required" >&2
exit 1
EOF
chmod +x "$TMP_DIR/bin/sudo"
rc=0
err="$(SUDO_BIN="$TMP_DIR/bin/sudo" SYSTEMCTL_BIN="/run/current-system/sw/bin/systemctl" STRATA_WAIT_TIMEOUT_S=2 STRATA_POLL_INTERVAL_S=0 run_target restart-strata 2>&1 >/dev/null)" || rc=$?
assert_eq "1" "$rc" "test_restart_strata_sudo_denied_rc"
assert_contains "restart" "${err,,}" "test_restart_strata_sudo_denied_msg"

# 11. test_restart_strata_timeout
setup_env
cat > "$TMP_DIR/bin/sudo" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
cat > "$TMP_DIR/bin/curl" <<'EOF'
#!/usr/bin/env bash
printf '{"status":"ok","loaded":false,"model":"qwen4-35b-a3b-heretic-v3"}\n'
EOF
chmod +x "$TMP_DIR/bin/sudo" "$TMP_DIR/bin/curl"
rc=0
err="$(SUDO_BIN="$TMP_DIR/bin/sudo" SYSTEMCTL_BIN="/run/current-system/sw/bin/systemctl" STRATA_WAIT_TIMEOUT_S=1 STRATA_POLL_INTERVAL_S=0 run_target restart-strata 2>&1 >/dev/null)" || rc=$?
assert_eq "1" "$rc" "test_restart_strata_timeout_rc"
assert_contains "timed out" "${err,,}" "test_restart_strata_timeout_msg"

# 12. test_show_opencode_session_slices_messages_and_tokens
setup_env
cat > "$TMP_DIR/bin/opencode" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = "session" ] && [ "${2:-}" = "export" ] && [ "${3:-}" = "ses_xyz" ]; then
  cat <<'JSON'
{"info":{"id":"ses_xyz","outcome":"failed","tokens":{"input":180000,"output":1200,"reasoning":3000}},"messages":[{"id":"m1","type":"user","text":"first"},{"id":"m2","type":"assistant","content":[{"type":"text","text":"second"}]},{"id":"m3","type":"user","text":"third"},{"id":"m4","type":"assistant","content":[{"type":"reasoning","text":"thinking"},{"type":"text","text":"STATUS: NEED_HELP"},{"type":"error","message":"context exceeded"}]}]}
JSON
  exit 0
fi
exit 1
EOF
chmod +x "$TMP_DIR/bin/opencode"
rc=0
out="$(run_target show ses_xyz 2 </dev/null)" || rc=$?
assert_eq "0" "$rc" "test_show_opencode_rc"
jq_rc=0
echo "$out" | jq -e '.backend == "opencode" and .id == "ses_xyz" and .outcome == "failed" and .context_limit == 204800 and (.context_limit_ratio > 0.85) and (.messages | length == 2) and (.messages[1].text | contains("STATUS: NEED_HELP")) and (.messages[1].text | contains("context exceeded"))' >/dev/null 2>&1 || jq_rc=$?
assert_eq "0" "$jq_rc" "test_show_opencode_json"

# 13. test_show_opencode_missing_tokens_no_jq_error
setup_env
cat > "$TMP_DIR/bin/opencode" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = "session" ] && [ "${2:-}" = "export" ] && [ "${3:-}" = "ses_notok" ]; then
  printf '{"info":{"id":"ses_notok","outcome":"succeeded"},"messages":[]}\n'
  exit 0
fi
exit 1
EOF
chmod +x "$TMP_DIR/bin/opencode"
rc=0
out="$(run_target show ses_notok </dev/null)" || rc=$?
assert_eq "0" "$rc" "test_show_opencode_missing_tokens_rc"
jq_rc=0
echo "$out" | jq -e '.backend == "opencode" and .id == "ses_notok" and .context_limit_ratio == null' >/dev/null 2>&1 || jq_rc=$?
assert_eq "0" "$jq_rc" "test_show_opencode_missing_tokens_json"

# 14. test_show_invalid_messages_arg_rejected
setup_env
rc=0
err="$(run_target show ses_xyz abc </dev/null 2>&1 >/dev/null)" || rc=$?
assert_eq "1" "$rc" "test_show_invalid_messages_abc_rc"
assert_contains "messages" "${err,,}" "test_show_invalid_messages_abc_msg"
rc=0
err="$(run_target show ses_xyz 0 </dev/null 2>&1 >/dev/null)" || rc=$?
assert_eq "1" "$rc" "test_show_invalid_messages_zero_rc"
assert_contains "messages" "${err,,}" "test_show_invalid_messages_zero_msg"

# 15. test_show_t3_thread_when_t3_running
setup_env
rc=0
out="$(run_target show t-1 5 </dev/null)" || rc=$?
assert_eq "0" "$rc" "test_show_t3_rc"
t3_args="$(tr '\n' ' ' < "$TMP_DIR/logs/t3_args.txt")"
assert_contains "thread show --messages 5 --json t-1" "$t3_args" "test_show_t3_args"

echo "PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ]
