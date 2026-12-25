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
printf '{"status":"ok","loaded":true,"model":"qwen4-35b-a3b-unbound","images":true,"service":"basalt"}\n200'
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
if [ "\${1:-}" = "session" ]; then
  exit 1
fi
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
echo "$out" | jq -e '.basalt == "ok" and .backend == "t3" and .t3 == "ok" and .model == "qwen4-35b-a3b-unbound"' >/dev/null || rc=$?
assert_eq "0" "$rc" "test_health_ok_t3"

# 2. test_health_basalt_down
setup_env
cat > "$TMP_DIR/bin/curl" <<'EOF'
#!/usr/bin/env bash
exit 7
EOF
chmod +x "$TMP_DIR/bin/curl"
rc=0
err="$(run_target health 2>&1 >/dev/null)" || rc=$?
assert_eq "1" "$rc" "test_health_basalt_down_rc"
assert_contains "basalt" "${err,,}" "test_health_basalt_down_msg"

# 3. test_health_basalt_unloaded
setup_env
cat > "$TMP_DIR/bin/curl" <<'EOF'
#!/usr/bin/env bash
printf '{"status":"ok","loaded":false,"model":"qwen4-35b-a3b-unbound","service":"basalt"}\n200'
EOF
chmod +x "$TMP_DIR/bin/curl"
rc=0
err="$(run_target health 2>&1 >/dev/null)" || rc=$?
assert_eq "1" "$rc" "test_health_basalt_unloaded_rc"
assert_contains "loaded" "${err,,}" "test_health_basalt_unloaded_msg"

# 4. test_health_t3_dead_falls_back_to_opencode
setup_env
printf '{"pid":999999,"origin":"http://127.0.0.1:3773"}\n' > "$TMP_DIR/t3home/userdata/server-runtime.json"
out="$(run_target health)"
rc=0
echo "$out" | jq -e '.basalt == "ok" and .backend == "opencode" and .t3 == "stopped"' >/dev/null || rc=$?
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
assert_contains "basalt/qwen4-35b-a3b-unbound" "$logged_args" "test_run_model_val"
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
assert_contains "basalt/qwen4-35b-a3b-unbound" "$oc_args" "test_run_opencode_model"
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

# 9. test_restart_basalt_ok_after_poll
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
  printf '{"status":"starting","service":"basalt"}\n503'
elif [ "\$n" -eq 2 ]; then
  printf '{"status":"ok","loaded":false,"model":"qwen4-35b-a3b-unbound","service":"basalt"}\n200'
else
  printf '{"status":"ok","loaded":true,"model":"qwen4-35b-a3b-unbound","service":"basalt"}\n200'
fi
EOF
chmod +x "$TMP_DIR/bin/sudo" "$TMP_DIR/bin/curl"
rc=0
out="$(SUDO_BIN="$TMP_DIR/bin/sudo" SYSTEMCTL_BIN="/run/current-system/sw/bin/systemctl" BASALT_WAIT_TIMEOUT_S=5 BASALT_POLL_INTERVAL_S=0 run_target restart-basalt)" || rc=$?
assert_eq "0" "$rc" "test_restart_basalt_ok_after_poll_rc"
jq_rc=0
echo "$out" | jq -e '.basalt == "ok" and .restarted == true and .model == "qwen4-35b-a3b-unbound"' >/dev/null 2>&1 || jq_rc=$?
assert_eq "0" "$jq_rc" "test_restart_basalt_ok_after_poll_json"
sudo_args="$(tr '\n' ' ' < "$TMP_DIR/logs/sudo_args.txt" 2>/dev/null || true)"
assert_contains "-n /run/current-system/sw/bin/systemctl restart basalt.service" "$sudo_args" "test_restart_basalt_sudo_args"

# 10. test_restart_basalt_sudo_denied
setup_env
cat > "$TMP_DIR/bin/sudo" <<'EOF'
#!/usr/bin/env bash
echo "sudo: a password is required" >&2
exit 1
EOF
chmod +x "$TMP_DIR/bin/sudo"
rc=0
err="$(SUDO_BIN="$TMP_DIR/bin/sudo" SYSTEMCTL_BIN="/run/current-system/sw/bin/systemctl" BASALT_WAIT_TIMEOUT_S=2 BASALT_POLL_INTERVAL_S=0 run_target restart-basalt 2>&1 >/dev/null)" || rc=$?
assert_eq "1" "$rc" "test_restart_basalt_sudo_denied_rc"
assert_contains "restart" "${err,,}" "test_restart_basalt_sudo_denied_msg"

# 11. test_restart_basalt_timeout
setup_env
cat > "$TMP_DIR/bin/sudo" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
cat > "$TMP_DIR/bin/curl" <<'EOF'
#!/usr/bin/env bash
printf '{"status":"ok","loaded":false,"model":"qwen4-35b-a3b-unbound","service":"basalt"}\n200'
EOF
chmod +x "$TMP_DIR/bin/sudo" "$TMP_DIR/bin/curl"
rc=0
err="$(SUDO_BIN="$TMP_DIR/bin/sudo" SYSTEMCTL_BIN="/run/current-system/sw/bin/systemctl" BASALT_WAIT_TIMEOUT_S=1 BASALT_POLL_INTERVAL_S=0 run_target restart-basalt 2>&1 >/dev/null)" || rc=$?
assert_eq "1" "$rc" "test_restart_basalt_timeout_rc"
assert_contains "timed out" "${err,,}" "test_restart_basalt_timeout_msg"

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

# 16. test_run_opencode_jsonl_need_help_context_limit_even_rc0
setup_env
printf '{"pid":999999,"origin":"http://127.0.0.1:3773"}\n' > "$TMP_DIR/t3home/userdata/server-runtime.json"
cat > "$TMP_DIR/bin/opencode" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = "session" ] && [ "${2:-}" = "export" ]; then
  printf '{"info":{"id":"ses_abc123","outcome":"succeeded","tokens":{"input":120000,"output":2000,"reasoning":1000}},"messages":[]}\n'
  exit 0
fi
printf '{"type":"step_start","sessionID":"ses_abc123"}\n'
printf '{"type":"tool_use","sessionID":"ses_abc123","part":{"tool":"read","text":"file content"}}\n'
printf '{"type":"tool_use","sessionID":"ses_abc123","part":{"tool":"bash","text":"test output"}}\n'
printf '{"type":"text","sessionID":"ses_abc123","part":{"type":"text","text":"Working through it..."}}\n'
printf '{"type":"text","sessionID":"ses_abc123","part":{"type":"text","text":"Hit context limit.\\nSTATUS: NEED_HELP\\nREASON: CONTEXT_LIMIT\\nTRIED: read big file\\nERROR: context near full\\nQUESTION: narrow scope"}}\n'
exit 0
EOF
chmod +x "$TMP_DIR/bin/opencode"
rc=0
out="$(printf 'do task' | run_target run --project "$TMP_DIR/proj" --title "T16" -)" || rc=$?
assert_eq "0" "$rc" "test_run_oc_need_help_rc0"
jq_rc=0
echo "$out" | jq -e '.backend == "opencode" and .id == "ses_abc123" and .exit_code == 0 and .status == "NEED_HELP" and .reason == "CONTEXT_LIMIT" and (.signals | index("need_help") != null) and (.signals | index("context_limit") != null)' >/dev/null 2>&1 || jq_rc=$?
assert_eq "0" "$jq_rc" "test_run_oc_need_help_json"

# 17. test_run_t3_need_help_too_hard
setup_env
cat > "$TMP_DIR/bin/t3" <<'EOF'
#!/usr/bin/env bash
cat >/dev/null
printf '{"threadId":"t-2","status":"waiting","reply":"Attempted refactor.\\nSTATUS: NEED_HELP\\nREASON: TOO_HARD\\nTRIED: two approaches\\nERROR: circular deps\\nQUESTION: Gemini please take over"}\n'
exit 2
EOF
chmod +x "$TMP_DIR/bin/t3"
rc=0
out="$(printf 'hard task' | run_target run --project "$TMP_DIR/proj" --title "T17" -)" || rc=$?
assert_eq "2" "$rc" "test_run_t3_too_hard_rc"
jq_rc=0
echo "$out" | jq -e '.backend == "t3" and .id == "t-2" and .exit_code == 2 and .status == "NEED_HELP" and .reason == "TOO_HARD" and (.signals | index("need_help") != null) and (.signals | index("too_hard") != null)' >/dev/null 2>&1 || jq_rc=$?
assert_eq "0" "$jq_rc" "test_run_t3_too_hard_json"

# 18. test_run_opencode_basalt_400_context_overflow
setup_env
printf '{"pid":999999,"origin":"http://127.0.0.1:3773"}\n' > "$TMP_DIR/t3home/userdata/server-runtime.json"
cat > "$TMP_DIR/bin/opencode" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = "session" ]; then exit 1; fi
printf '{"type":"step_start","sessionID":"ses_400"}\n'
echo "HTTP 400: prompt exceeds engine context length" >&2
exit 1
EOF
chmod +x "$TMP_DIR/bin/opencode"
rc=0
out="$(printf 'huge task' | run_target run --project "$TMP_DIR/proj" -)" || rc=$?
assert_eq "1" "$rc" "test_run_basalt_400_rc"
jq_rc=0
echo "$out" | jq -e '.id == "ses_400" and .status == "ERROR" and .reason == "BASALT_CONTEXT_400" and (.signals | index("context_limit") != null) and (.signals | index("basalt_context_400") != null)' >/dev/null 2>&1 || jq_rc=$?
assert_eq "0" "$jq_rc" "test_run_basalt_400_json"

# 19. test_run_basalt_503_cooldown
setup_env
printf '{"pid":999999,"origin":"http://127.0.0.1:3773"}\n' > "$TMP_DIR/t3home/userdata/server-runtime.json"
cat > "$TMP_DIR/bin/opencode" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = "session" ]; then exit 1; fi
echo "503: the GPU reported a fatal error 3 times in 10 minutes" >&2
exit 1
EOF
chmod +x "$TMP_DIR/bin/opencode"
rc=0
out="$(printf 'retry task' | run_target run --project "$TMP_DIR/proj" -)" || rc=$?
assert_eq "1" "$rc" "test_run_basalt_503_rc"
jq_rc=0
echo "$out" | jq -e '.status == "ERROR" and .reason == "BASALT_COOLDOWN" and (.signals | index("basalt_cooldown") != null)' >/dev/null 2>&1 || jq_rc=$?
assert_eq "0" "$jq_rc" "test_run_basalt_503_json"

# 20. test_run_non_json_crash_parse_fallback
setup_env
cat > "$TMP_DIR/bin/t3" <<'EOF'
#!/usr/bin/env bash
cat >/dev/null
echo "fatal: segmentation fault" >&2
exit 139
EOF
chmod +x "$TMP_DIR/bin/t3"
rc=0
out="$(printf 'crash task' | run_target run --project "$TMP_DIR/proj" -)" || rc=$?
assert_eq "139" "$rc" "test_run_non_json_crash_rc"
jq_rc=0
echo "$out" | jq -e '.backend == "t3" and .exit_code == 139 and .status == "ERROR" and (.signals | index("parse_fallback") != null) and (.signals | index("nonzero_exit") != null) and (.error | contains("segmentation fault"))' >/dev/null 2>&1 || jq_rc=$?
assert_eq "0" "$jq_rc" "test_run_non_json_crash_json"

# 21. test_run_opencode_high_context_usage_signal
setup_env
printf '{"pid":999999,"origin":"http://127.0.0.1:3773"}\n' > "$TMP_DIR/t3home/userdata/server-runtime.json"
cat > "$TMP_DIR/bin/opencode" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = "session" ] && [ "${2:-}" = "export" ] && [ "${3:-}" = "ses_hi" ]; then
  printf '{"info":{"id":"ses_hi","outcome":"succeeded","tokens":{"input":180000,"output":2000,"reasoning":1000}},"messages":[]}\n'
  exit 0
fi
printf '{"type":"text","sessionID":"ses_hi","part":{"type":"text","text":"All good.\\nSTATUS: DONE\\nFILES: a.nix\\nVERIFICATION: ok"}}\n'
exit 0
EOF
chmod +x "$TMP_DIR/bin/opencode"
rc=0
out="$(printf 'near limit task' | run_target run --project "$TMP_DIR/proj" -)" || rc=$?
assert_eq "0" "$rc" "test_run_high_ctx_rc"
jq_rc=0
echo "$out" | jq -e '.id == "ses_hi" and .status == "DONE" and (.context_limit_ratio > 0.85) and (.signals | index("high_context_usage") != null)' >/dev/null 2>&1 || jq_rc=$?
assert_eq "0" "$jq_rc" "test_run_high_ctx_json"

# 22. test_reply_emits_structured_summary
setup_env
cat > "$TMP_DIR/bin/t3" <<'EOF'
#!/usr/bin/env bash
cat >/dev/null
printf '{"threadId":"t-9","status":"done","reply":"Fixed.\\nSTATUS: DONE\\nFILES: b.nix\\nVERIFICATION: pass"}\n'
exit 0
EOF
chmod +x "$TMP_DIR/bin/t3"
rc=0
out="$(printf 'use fix' | run_target reply t-9 -)" || rc=$?
assert_eq "0" "$rc" "test_reply_t3_summary_rc"
jq_rc=0
echo "$out" | jq -e '.backend == "t3" and .id == "t-9" and .status == "DONE" and (.reply | contains("Fixed."))' >/dev/null 2>&1 || jq_rc=$?
assert_eq "0" "$jq_rc" "test_reply_t3_summary_json"

printf '{"pid":999999,"origin":"http://127.0.0.1:3773"}\n' > "$TMP_DIR/t3home/userdata/server-runtime.json"
cat > "$TMP_DIR/bin/opencode" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = "session" ]; then exit 1; fi
printf '{"type":"text","sessionID":"ses_rep","part":{"type":"text","text":"Done.\\nSTATUS: DONE\\nFILES: c.nix\\nVERIFICATION: pass"}}\n'
exit 0
EOF
chmod +x "$TMP_DIR/bin/opencode"
rc=0
out="$(printf 'finish it' | run_target reply ses_rep -)" || rc=$?
assert_eq "0" "$rc" "test_reply_oc_summary_rc"
jq_rc=0
echo "$out" | jq -e '.backend == "opencode" and .id == "ses_rep" and .status == "DONE" and (.reply | contains("Done."))' >/dev/null 2>&1 || jq_rc=$?
assert_eq "0" "$jq_rc" "test_reply_oc_summary_json"

# 23. test_run_done_mentioning_503_400_reason_no_false_positive
setup_env
cat > "$TMP_DIR/bin/t3" <<'EOF'
#!/usr/bin/env bash
cat >/dev/null
printf '{"threadId":"t-fp","status":"done","reply":"Handled HTTP 503 retries and fixed prompt parsing on line 400. Contract example:\\nREASON: TOO_HARD\\nSTATUS: DONE\\nFILES: a.sh\\nVERIFICATION: pass"}\n'
exit 0
EOF
chmod +x "$TMP_DIR/bin/t3"
rc=0
out="$(printf 'doc fix' | run_target run --project "$TMP_DIR/proj" -)" || rc=$?
assert_eq "0" "$rc" "test_run_done_no_fp_rc"
jq_rc=0
echo "$out" | jq -e '.status == "DONE" and .reason == null and (.signals | length == 0)' >/dev/null 2>&1 || jq_rc=$?
assert_eq "0" "$jq_rc" "test_run_done_no_fp_json"

# 24. test_run_large_error_gt_128kb_no_arg_max_crash
setup_env
printf '{"pid":999999,"origin":"http://127.0.0.1:3773"}\n' > "$TMP_DIR/t3home/userdata/server-runtime.json"
cat > "$TMP_DIR/bin/opencode" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = "session" ]; then exit 1; fi
big="$(head -c 145000 /dev/zero | tr '\0' 'x')"
printf '{"type":"error","sessionID":"ses_big","error":"%s"}\n' "$big"
exit 1
EOF
chmod +x "$TMP_DIR/bin/opencode"
rc=0
out="$(printf 'big err' | run_target run --project "$TMP_DIR/proj" -)" || rc=$?
assert_eq "1" "$rc" "test_run_large_error_rc"
jq_rc=0
echo "$out" | jq -e '.id == "ses_big" and .status == "ERROR" and ((.error | length) <= 1200) and (.signals | index("nonzero_exit") != null)' >/dev/null 2>&1 || jq_rc=$?
assert_eq "0" "$jq_rc" "test_run_large_error_json"

# 25. test_run_non_object_json_stdout_triggers_parse_fallback
setup_env
cat > "$TMP_DIR/bin/t3" <<'EOF'
#!/usr/bin/env bash
cat >/dev/null
printf '123\n'
exit 1
EOF
chmod +x "$TMP_DIR/bin/t3"
rc=0
out="$(printf 'scalar json' | run_target run --project "$TMP_DIR/proj" -)" || rc=$?
assert_eq "1" "$rc" "test_run_non_object_json_rc"
jq_rc=0
echo "$out" | jq -e '.status == "ERROR" and (.signals | index("parse_fallback") != null) and (.signals | index("nonzero_exit") != null)' >/dev/null 2>&1 || jq_rc=$?
assert_eq "0" "$jq_rc" "test_run_non_object_json_valid"

# 26. test_run_trailing_step_finish_does_not_shadow_need_help
setup_env
printf '{"pid":999999,"origin":"http://127.0.0.1:3773"}\n' > "$TMP_DIR/t3home/userdata/server-runtime.json"
cat > "$TMP_DIR/bin/opencode" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = "session" ]; then exit 1; fi
printf '{"type":"text","sessionID":"ses_sf","part":{"type":"text","text":"Working...\\nSTATUS: NEED_HELP\\nREASON: CONTEXT_LIMIT\\nTRIED: x"}}\n'
printf '{"type":"step_finish","sessionID":"ses_sf","message":"step completed"}\n'
exit 0
EOF
chmod +x "$TMP_DIR/bin/opencode"
rc=0
out="$(printf 'trailing event' | run_target run --project "$TMP_DIR/proj" -)" || rc=$?
assert_eq "0" "$rc" "test_run_step_finish_shadow_rc"
jq_rc=0
echo "$out" | jq -e '.id == "ses_sf" and .status == "NEED_HELP" and .reason == "CONTEXT_LIMIT" and (.signals | index("need_help") != null) and (.signals | index("context_limit") != null)' >/dev/null 2>&1 || jq_rc=$?
assert_eq "0" "$jq_rc" "test_run_step_finish_shadow_json"

# 27. test_health_basalt_starting_503
setup_env
cat > "$TMP_DIR/bin/curl" <<'EOF'
#!/usr/bin/env bash
for arg in "$@"; do
  if [[ "$arg" == -*f* && "$arg" != --* ]]; then
    exit 22
  fi
done
printf '{"status":"starting","service":"basalt"}\n503'
EOF
chmod +x "$TMP_DIR/bin/curl"
rc=0
err="$(run_target health 2>&1 >/dev/null)" || rc=$?
assert_eq "1" "$rc" "test_health_basalt_starting_503_rc"
assert_contains "starting" "${err,,}" "test_health_basalt_starting_503_msg"

echo "PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ]
