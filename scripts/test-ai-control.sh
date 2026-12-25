#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${SCRIPT_DIR}/ai-control.sh"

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
    echo "FAIL [$label]: expected '$needle' in: $haystack" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_not_contains() {
  local needle="$1" haystack="$2" label="$3"
  if [[ "$haystack" != *"$needle"* ]]; then
    PASS=$((PASS + 1))
  else
    echo "FAIL [$label]: expected NOT to contain '$needle' in: $haystack" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_order() {
  local first="$1" second="$2" log_file="$3" label="$4"
  local l1 l2
  l1="$(grep -n -F "$first" "$log_file" 2>/dev/null | head -n 1 | cut -d: -f1 || true)"
  l2="$(grep -n -F "$second" "$log_file" 2>/dev/null | head -n 1 | cut -d: -f1 || true)"
  if [ -n "$l1" ] && [ -n "$l2" ] && [ "$l1" -lt "$l2" ]; then
    PASS=$((PASS + 1))
  else
    echo "FAIL [$label]: expected '$first' (line ${l1:-none}) before '$second' (line ${l2:-none})" >&2
    FAIL=$((FAIL + 1))
  fi
}

setup_env() {
  rm -rf "${TMP_DIR:?}/bin" "${TMP_DIR:?}/run" "${TMP_DIR:?}/pci" "${TMP_DIR:?}/brain" "${TMP_DIR:?}/logs" "${TMP_DIR:?}/state"
  mkdir -p "$TMP_DIR/bin" "$TMP_DIR/run" "$TMP_DIR/pci" "$TMP_DIR/brain" "$TMP_DIR/logs" "$TMP_DIR/state"

  cat > "$TMP_DIR/bin/systemctl" <<EOF
#!/usr/bin/env bash
scope="system"
if [ "\${1:-}" = "--user" ]; then
  scope="user"
  shift
fi
verb="\${1:-}"
unit="\${2:-}"
if [ "\$verb" = "is-active" ]; then
  state_file="$TMP_DIR/state/\${scope}_\${unit}"
  if [ -f "\$state_file" ]; then
    st="\$(cat "\$state_file")"
    printf '%s\n' "\$st"
    [ "\$st" = "active" ] && exit 0 || exit 3
  fi
  printf 'inactive\n'
  exit 3
fi
printf '%s %s %s\n' "\$scope" "\$verb" "\$unit" >> "$TMP_DIR/logs/systemctl.log"
case "\$verb" in
  start|restart) printf 'active\n' > "$TMP_DIR/state/\${scope}_\${unit}" ;;
  stop) printf 'inactive\n' > "$TMP_DIR/state/\${scope}_\${unit}" ;;
esac
exit 0
EOF

  cat > "$TMP_DIR/bin/sudo" <<EOF
#!/usr/bin/env bash
if [ "\${1:-}" = "-n" ]; then
  shift
fi
printf '%s\n' "\$*" >> "$TMP_DIR/logs/sudo.log"
exec "\$@"
EOF

  cat > "$TMP_DIR/bin/nvidia-smi" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$TMP_DIR/logs/nvidia-smi.log"
printf '%s\n' "\${NVIDIA_SMI_STUB_OUT:-NVIDIA GeForce RTX 5060 Laptop GPU, 7270, 8151, 54, 28.4}"
EOF

  cat > "$TMP_DIR/bin/curl" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$TMP_DIR/logs/curl.log"
if [ "\${CURL_STUB_FAIL:-0}" = "1" ]; then
  exit 7
fi
if [ -n "\${CURL_STUB_OUT:-}" ]; then
  printf '%s\n' "\$CURL_STUB_OUT"
else
  printf '{"data":[{"id":"qwen4-35b-a3b-unbound"}]}\n'
fi
EOF

  cat > "$TMP_DIR/bin/tailscale" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$TMP_DIR/logs/tailscale.log"
if [ -n "\${TAILSCALE_STUB_OUT:-}" ]; then
  printf '%s\n' "\$TAILSCALE_STUB_OUT"
else
  printf '{"BackendState":"Running","Self":{"DNSName":"nixos-laptop.tail900a7d.ts.net.","TailscaleIPs":["100.64.0.9"]}}\n'
fi
EOF

  cat > "$TMP_DIR/bin/agy" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$TMP_DIR/logs/agy.log"
case "\${1:-}" in
  usage)
    if [ "\${AGY_USAGE_FAIL:-0}" = "1" ]; then
      echo "network error" >&2
      exit 1
    fi
    if [ -n "\${AGY_USAGE_OUT:-}" ]; then
      printf '%s\n' "\$AGY_USAGE_OUT"
    else
      printf '%s\n' '{"status":"SUCCESS","command":{"name":"usage","data":{"groups":[{"name":"Gemini Models","buckets":[{"id":"gemini-weekly","remaining_fraction":0.8376,"reset_time":"2026-12-29T12:57:16Z"},{"id":"gemini-5h","remaining_fraction":0.8476,"reset_time":"2026-12-25T05:55:00Z"}]},{"name":"Claude and GPT models","buckets":[{"id":"3p-weekly","remaining_fraction":1.0},{"id":"3p-5h","remaining_fraction":1.0}]}]}}}'
    fi
    ;;
  conversations)
    if [ "\${AGY_CONV_FAIL:-0}" = "1" ]; then
      echo "conv error" >&2
      exit 1
    fi
    if [ -n "\${AGY_CONV_OUT:-}" ]; then
      printf '%s\n' "\$AGY_CONV_OUT"
    else
      printf 'Saved conversations: 0 (total 0 B)\n'
    fi
    ;;
esac
EOF

  cat > "$TMP_DIR/bin/xdg-open" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$TMP_DIR/logs/xdg-open.log"
EOF

  chmod +x "$TMP_DIR/bin/systemctl" "$TMP_DIR/bin/sudo" "$TMP_DIR/bin/nvidia-smi" \
    "$TMP_DIR/bin/curl" "$TMP_DIR/bin/tailscale" "$TMP_DIR/bin/agy" "$TMP_DIR/bin/xdg-open"
}

set_unit() {
  local scope="$1" unit="$2" state="$3"
  printf '%s\n' "$state" > "$TMP_DIR/state/${scope}_${unit}"
}

set_pci_gpu() {
  local runtime_status="$1"
  mkdir -p "$TMP_DIR/pci/0000:01:00.0/power"
  printf '0x10de\n' > "$TMP_DIR/pci/0000:01:00.0/vendor"
  printf '0x030000\n' > "$TMP_DIR/pci/0000:01:00.0/class"
  printf '%s\n' "$runtime_status" > "$TMP_DIR/pci/0000:01:00.0/power/runtime_status"
}

run_ai() {
  PATH="$TMP_DIR/bin:$PATH" \
  AI_CONTROL_RUNTIME_DIR="$TMP_DIR/run" \
  AI_CONTROL_PCI_ROOT="$TMP_DIR/pci" \
  AI_CONTROL_BRAIN_DIR="$TMP_DIR/brain" \
  AI_CONTROL_HOST="nixos-laptop" \
  SUDO_BIN="$TMP_DIR/bin/sudo" \
  SYSTEMCTL_BIN="$TMP_DIR/bin/systemctl" \
    bash "$TARGET" "$@"
}

run_status() {
  local rc=0
  out="$(run_ai status 2>/dev/null)" || rc=$?
  assert_eq "0" "$rc" "${1:-status exits 0}"
}

# 1. test_d3cold_never_calls_nvidia_smi
setup_env
set_pci_gpu "suspended"
run_status "d3cold status exits 0"
assert_eq "d3cold" "$(printf '%s' "$out" | jq -r '.gpu.state' 2>/dev/null || true)" "d3cold gpu state"
assert_eq "idle" "$(printf '%s' "$out" | jq -r '.summary_state' 2>/dev/null || true)" "d3cold idle summary"
assert_eq "0" "$([ -s "$TMP_DIR/logs/nvidia-smi.log" ] && echo 1 || echo 0)" "d3cold never invokes nvidia-smi"

# 2. test_active_gpu_parses_csv_and_handles_na_power
setup_env
set_pci_gpu "active"
NVIDIA_SMI_STUB_OUT="NVIDIA GeForce RTX 5060 Laptop GPU, 7270, 8151, 54, [N/A]" run_status "active gpu N/A power exits 0"
assert_eq "active" "$(printf '%s' "$out" | jq -r '.gpu.state' 2>/dev/null || true)" "active gpu state"
assert_eq "RTX 5060 Laptop GPU" "$(printf '%s' "$out" | jq -r '.gpu.name' 2>/dev/null || true)" "stripped gpu name"
assert_eq "7270" "$(printf '%s' "$out" | jq -r '.gpu.vram_used_mib' 2>/dev/null || true)" "vram used"
assert_eq "8151" "$(printf '%s' "$out" | jq -r '.gpu.vram_total_mib' 2>/dev/null || true)" "vram total"
assert_eq "54" "$(printf '%s' "$out" | jq -r '.gpu.temp_c' 2>/dev/null || true)" "gpu temp"
assert_eq "null" "$(printf '%s' "$out" | jq -r '.gpu.power_w' 2>/dev/null || true)" "N/A power becomes null"

NVIDIA_SMI_STUB_OUT="NVIDIA GeForce RTX 5060 Laptop GPU, 7270, 8151, 54, 28.4" run_status "active gpu numeric power exits 0"
assert_eq "28" "$(printf '%s' "$out" | jq -r '.gpu.power_w' 2>/dev/null || true)" "numeric power rounded"

# 3. test_non_nvidia_host_reports_none
setup_env
run_status "non-nvidia status exits 0"
assert_eq "none" "$(printf '%s' "$out" | jq -r '.gpu.state' 2>/dev/null || true)" "non-nvidia host reports none"
assert_eq "0" "$([ -s "$TMP_DIR/logs/nvidia-smi.log" ] && echo 1 || echo 0)" "non-nvidia host never invokes nvidia-smi"

# 4. test_summary_states_web_remote_gpu
setup_env
set_unit system open-webui.service active
run_status "web status exits 0"
assert_eq "web" "$(printf '%s' "$out" | jq -r '.summary_state' 2>/dev/null || true)" "open-webui alone is web state"
assert_eq "1" "$(printf '%s' "$out" | jq -r '.active_count' 2>/dev/null || true)" "active count 1 for web"

setup_env
set_unit user t3code.service active
run_status "remote status exits 0"
assert_eq "remote" "$(printf '%s' "$out" | jq -r '.summary_state' 2>/dev/null || true)" "t3code alone is remote state"

setup_env
set_unit system basalt.service active
run_status "gpu status exits 0"
assert_eq "gpu" "$(printf '%s' "$out" | jq -r '.summary_state' 2>/dev/null || true)" "basalt active is gpu state"
assert_eq "true" "$(printf '%s' "$out" | jq -r '.basalt.ready' 2>/dev/null || true)" "basalt ready true"
assert_eq "qwen4-35b-a3b-unbound" "$(printf '%s' "$out" | jq -r '.basalt.model' 2>/dev/null || true)" "basalt model parsed"

# 5. test_basalt_ollama_mutual_exclusion_and_tailscale_prereq
setup_env
set_unit system ollama.service active
run_ai service start basalt >/dev/null 2>&1 || true
assert_order "system stop ollama.service" "system start basalt.service" "$TMP_DIR/logs/systemctl.log" "start basalt stops ollama first"

setup_env
set_unit system basalt.service active
run_ai service start ollama >/dev/null 2>&1 || true
assert_order "system stop basalt.service" "system start ollama.service" "$TMP_DIR/logs/systemctl.log" "start ollama stops basalt first"

setup_env
run_ai service start t3code >/dev/null 2>&1 || true
assert_order "system start tailscaled.service" "user start t3code.service" "$TMP_DIR/logs/systemctl.log" "start t3code starts tailscaled first"

setup_env
run_ai service start agy_acp >/dev/null 2>&1 || true
assert_order "system start tailscaled.service" "user start agy-acp.service" "$TMP_DIR/logs/systemctl.log" "start agy_acp starts tailscaled first"

# 6. test_presets_chat_remote_stop_all
setup_env
set_unit system ollama.service active
run_ai preset chat >/dev/null 2>&1 || true
assert_order "system stop ollama.service" "system start basalt.service" "$TMP_DIR/logs/systemctl.log" "preset chat stops ollama before basalt"
assert_contains "system start open-webui.service" "$(cat "$TMP_DIR/logs/systemctl.log" 2>/dev/null || true)" "preset chat starts open-webui"

setup_env
run_ai preset remote >/dev/null 2>&1 || true
sc_log="$(cat "$TMP_DIR/logs/systemctl.log" 2>/dev/null || true)"
assert_contains "system start tailscaled.service" "$sc_log" "preset remote starts tailscaled"
assert_contains "user start t3code.service" "$sc_log" "preset remote starts t3code"
assert_contains "user start agy-acp.service" "$sc_log" "preset remote starts agy-acp"
assert_contains "user start antigravity-cli-daemon.service" "$sc_log" "preset remote starts agy-remote"

setup_env
set_unit system basalt.service activating
set_unit system open-webui.service reloading
set_unit system ollama.service active
set_unit system tailscaled.service active
set_unit user t3code.service active
set_unit user agy-acp.service active
set_unit user antigravity-cli-daemon.service active
run_ai preset stop-all >/dev/null 2>&1 || true
sc_log="$(cat "$TMP_DIR/logs/systemctl.log" 2>/dev/null || true)"
assert_contains "system stop basalt.service" "$sc_log" "stop-all stops activating basalt"
assert_contains "system stop open-webui.service" "$sc_log" "stop-all stops reloading open-webui"
assert_contains "user stop t3code.service" "$sc_log" "stop-all stops t3code"
assert_not_contains "stop tailscaled.service" "$sc_log" "stop-all leaves tailscaled untouched"

setup_env
set_unit system basalt.service activating
run_ai service toggle basalt >/dev/null 2>&1 || true
assert_contains "system stop basalt.service" "$(cat "$TMP_DIR/logs/systemctl.log" 2>/dev/null || true)" "toggle stops activating basalt"

# 7. test_refresh_usage_caching_ttl_and_failure_preservation
setup_env
run_status "missing cache status exits 0"
assert_eq "true" "$(printf '%s' "$out" | jq -r '.antigravity.usage_stale' 2>/dev/null || true)" "missing cache is stale"
assert_not_contains "usage" "$(cat "$TMP_DIR/logs/agy.log" 2>/dev/null || true)" "status never invokes agy usage"

rc=0
run_ai refresh-usage >/dev/null 2>&1 || rc=$?
assert_eq "0" "$rc" "refresh-usage succeeds"
run_status "fresh cache status exits 0"
assert_eq "false" "$(printf '%s' "$out" | jq -r '.antigravity.usage_stale' 2>/dev/null || true)" "fresh cache not stale"
assert_eq "85" "$(printf '%s' "$out" | jq -r '.antigravity.gemini_5h_pct' 2>/dev/null || true)" "gemini 5h pct"
assert_eq "84" "$(printf '%s' "$out" | jq -r '.antigravity.gemini_wk_pct' 2>/dev/null || true)" "gemini wk pct"
assert_eq "100" "$(printf '%s' "$out" | jq -r '.antigravity.third_party_5h_pct' 2>/dev/null || true)" "3p 5h pct"
assert_eq "100" "$(printf '%s' "$out" | jq -r '.antigravity.third_party_wk_pct' 2>/dev/null || true)" "3p wk pct"

# Expired TTL marks stale while preserving cached values
AI_CONTROL_USAGE_TTL=0 run_status "expired cache status exits 0"
assert_eq "true" "$(printf '%s' "$out" | jq -r '.antigravity.usage_stale' 2>/dev/null || true)" "expired cache is stale"
assert_eq "85" "$(printf '%s' "$out" | jq -r '.antigravity.gemini_5h_pct' 2>/dev/null || true)" "expired cache keeps cached pct"

# Failed refresh (exit 1 and non-SUCCESS payload) preserves existing valid cache
rc=0
AGY_USAGE_FAIL=1 run_ai refresh-usage >/dev/null 2>&1 || rc=$?
assert_eq "1" "$([ "$rc" -ne 0 ] && echo 1 || echo 0)" "failed refresh exits non-zero"
rc=0
AGY_USAGE_OUT='{"status":"ERROR","message":"offline"}' run_ai refresh-usage >/dev/null 2>&1 || rc=$?
assert_eq "1" "$([ "$rc" -ne 0 ] && echo 1 || echo 0)" "non-SUCCESS refresh exits non-zero"
run_status "preserved cache status exits 0"
assert_eq "85" "$(printf '%s' "$out" | jq -r '.antigravity.gemini_5h_pct' 2>/dev/null || true)" "failed refresh preserves cached value"

# Partially corrupt cache (float updated_at, bad field types) does not crash status
printf '{"updated_at":1700000000.5,"gemini_5h_pct":"bad","gemini_wk_pct":{},"third_party_5h_pct":90,"third_party_wk_pct":null}\n' > "$TMP_DIR/run/usage-cache.json"
run_status "partially corrupt cache status exits 0"
assert_eq "null" "$(printf '%s' "$out" | jq -r '.antigravity.gemini_5h_pct' 2>/dev/null || true)" "bad string pct becomes null"
assert_eq "null" "$(printf '%s' "$out" | jq -r '.antigravity.gemini_wk_pct' 2>/dev/null || true)" "bad object pct becomes null"
assert_eq "90" "$(printf '%s' "$out" | jq -r '.antigravity.third_party_5h_pct' 2>/dev/null || true)" "valid numeric pct preserved"

# Truncated/invalid JSON cache does not crash status
printf '{broken-json' > "$TMP_DIR/run/usage-cache.json"
run_status "corrupt cache status exits 0"
assert_eq "true" "$(printf '%s' "$out" | jq -r '.antigravity.usage_stale' 2>/dev/null || true)" "corrupt cache marked stale cleanly"
assert_eq "null" "$(printf '%s' "$out" | jq -r '.antigravity.gemini_5h_pct' 2>/dev/null || true)" "corrupt cache yields null pct"

# 8. test_antigravity_active_context_and_empty_transcript
setup_env
conv_id="59cdfe19-e31f-4b89-827f-30eee87dd500"
conv_id_old="11111111-2222-3333-4444-555555555555"
conv_id_idle="aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
mkdir -p "$TMP_DIR/brain/$conv_id/.system_generated/logs"
cat > "$TMP_DIR/brain/$conv_id/.system_generated/logs/transcript.jsonl" <<'EOF'
{"type":"USER_INPUT","content":"hello"}
{"type":"PLANNER_RESPONSE","model":"gemini-4-neon-high","input_tokens":2400,"cache_read_tokens":336224,"output_tokens":729}
EOF
conv_out="$(printf 'Saved conversations: 3\n\nID  SIZE  MODIFIED  STATUS  TITLE\n%s  1.2 MB  2026-12-24 10:00  idle    Debug active window focus\n%s  2.1 MB  2026-12-24 12:00  active  Older Active Session\n%s  15.6 MB  2026-12-24 18:37  active  NixOS Project Ideas\n' "$conv_id_idle" "$conv_id_old" "$conv_id")"
AGY_CONV_OUT="$conv_out" run_status "active conv status exits 0"
assert_eq "2" "$(printf '%s' "$out" | jq -r '.antigravity.active_count' 2>/dev/null || true)" "idle title with word active not counted"
assert_eq "NixOS Project Ideas" "$(printf '%s' "$out" | jq -r '.antigravity.active_title' 2>/dev/null || true)" "newest active conv title selected"
assert_eq "Gemini Neon (High)" "$(printf '%s' "$out" | jq -r '.antigravity.active_model' 2>/dev/null || true)" "active conv formatted model"
assert_eq "338624" "$(printf '%s' "$out" | jq -r '.antigravity.active_context_tokens' 2>/dev/null || true)" "active conv context tokens"
assert_contains "conversations list --sort age --limit 0" "$(cat "$TMP_DIR/logs/agy.log" 2>/dev/null || true)" "conversations queried sorted by age"

# Failing agy conversations list preserves existing conv-cache.txt
AI_CONTROL_CONV_TTL=0 AGY_CONV_FAIL=1 run_status "failed conv list preserves cache"
assert_eq "2" "$(printf '%s' "$out" | jq -r '.antigravity.active_count' 2>/dev/null || true)" "failed conv refresh keeps cached active count"
assert_eq "NixOS Project Ideas" "$(printf '%s' "$out" | jq -r '.antigravity.active_title' 2>/dev/null || true)" "failed conv refresh keeps cached title"

# Transcript entry with null model must not shift token count into model field
cat > "$TMP_DIR/brain/$conv_id/.system_generated/logs/transcript.jsonl" <<'EOF'
{"type":"PLANNER_RESPONSE","model":null,"input_tokens":25955}
EOF
AGY_CONV_OUT="$conv_out" run_status "null model transcript exits 0"
assert_eq "null" "$(printf '%s' "$out" | jq -r '.antigravity.active_model' 2>/dev/null || true)" "null model stays null (no IFS shift)"
assert_eq "25955" "$(printf '%s' "$out" | jq -r '.antigravity.active_context_tokens' 2>/dev/null || true)" "tokens preserved when model is null"

# User-messages-only transcript fallback
cat > "$TMP_DIR/brain/$conv_id/.system_generated/logs/transcript.jsonl" <<'EOF'
{"type":"USER_INPUT","content":"only user message"}
EOF
AGY_CONV_OUT="$conv_out" run_status "user-only transcript exits 0"
assert_eq "2" "$(printf '%s' "$out" | jq -r '.antigravity.active_count' 2>/dev/null || true)" "user-only transcript keeps active count"
assert_eq "null" "$(printf '%s' "$out" | jq -r '.antigravity.active_context_tokens' 2>/dev/null || true)" "user-only transcript yields null ctx"

# Empty 0-byte transcript fallback
: > "$TMP_DIR/brain/$conv_id/.system_generated/logs/transcript.jsonl"
AGY_CONV_OUT="$conv_out" run_status "0-byte transcript exits 0"
assert_eq "null" "$(printf '%s' "$out" | jq -r '.antigravity.active_context_tokens' 2>/dev/null || true)" "0-byte transcript yields null ctx"

# Missing transcript fallback
rm -f "$TMP_DIR/brain/$conv_id/.system_generated/logs/transcript.jsonl"
rm -f "$TMP_DIR/run/conv-cache.txt"
AGY_CONV_OUT="$conv_out" run_status "missing transcript exits 0"
assert_eq "2" "$(printf '%s' "$out" | jq -r '.antigravity.active_count' 2>/dev/null || true)" "missing transcript keeps active count"
assert_eq "NixOS Project Ideas" "$(printf '%s' "$out" | jq -r '.antigravity.active_title' 2>/dev/null || true)" "missing transcript keeps title"
assert_eq "null" "$(printf '%s' "$out" | jq -r '.antigravity.active_context_tokens' 2>/dev/null || true)" "missing transcript yields null ctx"

# 9. test_tailscale_urls_open_webui_and_invalid_args
setup_env
set_unit system tailscaled.service active
run_status "tailscale urls status exits 0"
assert_eq "https://nixos-laptop.tail900a7d.ts.net" "$(printf '%s' "$out" | jq -r '.urls.t3code' 2>/dev/null || true)" "t3code tailscale url"
assert_eq "ws://100.64.0.9:8765" "$(printf '%s' "$out" | jq -r '.urls.agy_acp' 2>/dev/null || true)" "agy_acp tailscale url"

setup_env
run_status "tailscale off status exits 0"
assert_eq "null" "$(printf '%s' "$out" | jq -r '.urls.t3code' 2>/dev/null || true)" "t3code url null when tailscaled off"
assert_eq "0" "$([ -s "$TMP_DIR/logs/tailscale.log" ] && echo 1 || echo 0)" "tailscale not called when inactive"

rc=0
run_ai open-webui >/dev/null 2>&1 || rc=$?
sleep 0.1
assert_eq "0" "$rc" "open-webui exits 0"
assert_contains "http://127.0.0.1:8080" "$(cat "$TMP_DIR/logs/xdg-open.log" 2>/dev/null || true)" "open-webui launches browser URL"

rc=0
run_ai service start bogus_unit >/dev/null 2>&1 || rc=$?
assert_eq "1" "$([ "$rc" -ne 0 ] && echo 1 || echo 0)" "rejects bogus unit"
rc=0
run_ai service toggle bogus_unit >/dev/null 2>&1 || rc=$?
assert_eq "1" "$([ "$rc" -ne 0 ] && echo 1 || echo 0)" "toggle rejects bogus unit"
rc=0
run_ai service bogus_verb basalt >/dev/null 2>&1 || rc=$?
assert_eq "1" "$([ "$rc" -ne 0 ] && echo 1 || echo 0)" "rejects bogus verb"
assert_eq "0" "$([ -s "$TMP_DIR/logs/sudo.log" ] && echo 1 || echo 0)" "invalid args never invoke sudo"
assert_eq "0" "$([ -s "$TMP_DIR/logs/systemctl.log" ] && echo 1 || echo 0)" "invalid args never invoke systemctl"

echo "PASS: $PASS, FAIL: $FAIL"
[ "$FAIL" -eq 0 ]
