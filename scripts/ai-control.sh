#!/usr/bin/env bash
set -euo pipefail

RUNTIME_DIR="${AI_CONTROL_RUNTIME_DIR:-${XDG_RUNTIME_DIR:-/tmp}/ai-control}"
PCI_ROOT="${AI_CONTROL_PCI_ROOT:-/sys/bus/pci/devices}"
BRAIN_DIR="${AI_CONTROL_BRAIN_DIR:-$HOME/.gemini/antigravity-cli/brain}"
USAGE_TTL="${AI_CONTROL_USAGE_TTL:-300}"
CONV_TTL="${AI_CONTROL_CONV_TTL:-10}"
BASALT_URL="${AI_CONTROL_BASALT_URL:-http://127.0.0.1:8081}"
SUDO_BIN="${SUDO_BIN:-/run/wrappers/bin/sudo}"
SYSTEMCTL_BIN="${SYSTEMCTL_BIN:-/run/current-system/sw/bin/systemctl}"

if [ ! -x "$SYSTEMCTL_BIN" ]; then
  SYSTEMCTL_BIN="$(command -v systemctl || echo systemctl)"
fi

mkdir -p "$RUNTIME_DIR"

usage() {
  cat <<'EOF'
Usage: ai-control <command> [args]

Commands:
  status                         Emit JSON snapshot of AI services, GPU, Antigravity & URLs
  refresh-usage                  Refresh cached Antigravity quota via `agy usage --json`
  service <verb> <name>          verb: start|stop|restart|toggle
                                 name: basalt|open_webui|ollama|t3code|agy_acp|agy_remote
  preset <name>                  name: chat|remote|stop-all
  open-webui                     Open http://127.0.0.1:8080 in default browser
EOF
}

unit_state() {
  local scope="$1" unit="$2" st=""
  if [ "$scope" = "system" ]; then
    st="$("$SYSTEMCTL_BIN" is-active "$unit" 2>/dev/null || true)"
  else
    st="$("$SYSTEMCTL_BIN" --user is-active "$unit" 2>/dev/null || true)"
  fi
  st="${st%%$'\n'*}"
  printf '%s' "${st:-inactive}"
}

run_unit_cmd() {
  local scope="$1" verb="$2" unit="$3"
  if [ "$scope" = "system" ]; then
    "$SUDO_BIN" -n "$SYSTEMCTL_BIN" "$verb" "$unit"
  else
    "$SYSTEMCTL_BIN" --user "$verb" "$unit"
  fi
}

map_service() {
  local slug="$1"
  case "$slug" in
    basalt)     printf 'system basalt.service' ;;
    open_webui) printf 'system open-webui.service' ;;
    ollama)     printf 'system ollama.service' ;;
    t3code)     printf 'user t3code.service' ;;
    agy_acp)    printf 'user agy-acp.service' ;;
    agy_remote) printf 'user antigravity-cli-daemon.service' ;;
    *)
      echo "ai-control: unknown service '$slug'" >&2
      return 1
      ;;
  esac
}

format_model_name() {
  local raw="${1:-}"
  case "$raw" in
    "") printf '' ;;
    gemini-4-neon-high|gemini-neon-high) printf 'Gemini Neon (High)' ;;
    gemini-4-neon|gemini-neon) printf 'Gemini Neon' ;;
    gemini-4-carbon-high|gemini-carbon-high) printf 'Gemini Carbon (High)' ;;
    gemini-4-carbon|gemini-carbon) printf 'Gemini Carbon' ;;
    gemini-4-helium*) printf 'Gemini Helium' ;;
    gemini-4-hydrogen*) printf 'Gemini Hydrogen' ;;
    claude-opus-5.5*|claude-opus-5-5*) printf 'Claude Opus 5.5' ;;
    claude-sonnet-5.5*|claude-sonnet-5-5*) printf 'Claude Sonnet 5.5' ;;
    *) printf '%s' "$raw" ;;
  esac
}

format_reset_delta() {
  local iso="${1:-}"
  [ -n "$iso" ] && [ "$iso" != "null" ] || { printf ''; return 0; }
  local target_ts now_ts diff days hours mins
  target_ts="$(date -u -d "$iso" +%s 2>/dev/null || true)"
  [ -n "$target_ts" ] || { printf ''; return 0; }
  now_ts="$(date -u +%s)"
  diff=$((target_ts - now_ts))
  if [ "$diff" -le 0 ]; then
    printf 'now'
  elif [ "$diff" -lt 60 ]; then
    printf '<1m'
  elif [ "$diff" -lt 3600 ]; then
    printf '%dm' "$((diff / 60))"
  elif [ "$diff" -lt 86400 ]; then
    hours=$((diff / 3600))
    mins=$(((diff % 3600) / 60))
    printf '%dh %dm' "$hours" "$mins"
  else
    days=$((diff / 86400))
    hours=$(((diff % 86400) / 3600))
    printf '%dd %dh' "$days" "$hours"
  fi
}

parse_int_or_null() {
  local val="${1:-}"
  val="$(printf '%s' "$val" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
  if [[ "$val" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
    awk -v v="$val" 'BEGIN { printf "%d", int(v + 0.5) }'
  else
    printf 'null'
  fi
}

cmd_refresh_usage() {
  local raw tmp_file cache_file
  cache_file="$RUNTIME_DIR/usage-cache.json"
  if ! command -v agy >/dev/null 2>&1; then
    echo "ai-control: agy CLI not found" >&2
    return 1
  fi

  if ! raw="$(timeout 10 agy usage --json 2>/dev/null)"; then
    echo "ai-control: agy usage --json failed" >&2
    return 1
  fi

  if ! printf '%s' "$raw" | jq -e '.status == "SUCCESS" and (.command.data.groups | type == "array")' >/dev/null 2>&1; then
    echo "ai-control: invalid agy usage payload" >&2
    return 1
  fi

  local now_ts g5_pct g5_rst gwk_pct gwk_rst tp5_pct tp5_rst tpwk_pct tpwk_rst
  now_ts="$(date -u +%s)"

  read_bucket() {
    local bid="$1"
    printf '%s' "$raw" | jq -r --arg id "$bid" '
      [ .command.data.groups[].buckets[] | select(.id == $id) ][0]
      | if . == null then "null\t"
        else "\(((.remaining_fraction // 0) * 100 | round))\t\(.reset_time // "")"
        end
    '
  }

  IFS=$'\t' read -r g5_pct g5_rst <<<"$(read_bucket "gemini-5h")"
  IFS=$'\t' read -r gwk_pct gwk_rst <<<"$(read_bucket "gemini-weekly")"
  IFS=$'\t' read -r tp5_pct tp5_rst <<<"$(read_bucket "3p-5h")"
  IFS=$'\t' read -r tpwk_pct tpwk_rst <<<"$(read_bucket "3p-weekly")"

  tmp_file="$(mktemp "$RUNTIME_DIR/usage-cache.XXXXXX")"
  jq -n \
    --argjson updated "$now_ts" \
    --argjson g5 "${g5_pct:-null}" \
    --arg g5r "${g5_rst:-}" \
    --argjson gwk "${gwk_pct:-null}" \
    --arg gwkr "${gwk_rst:-}" \
    --argjson tp5 "${tp5_pct:-null}" \
    --arg tp5r "${tp5_rst:-}" \
    --argjson tpwk "${tpwk_pct:-null}" \
    --arg tpwkr "${tpwk_rst:-}" \
    '{
      updated_at: $updated,
      gemini_5h_pct: $g5,
      gemini_5h_reset_iso: (if $g5r == "" then null else $g5r end),
      gemini_wk_pct: $gwk,
      gemini_wk_reset_iso: (if $gwkr == "" then null else $gwkr end),
      third_party_5h_pct: $tp5,
      third_party_5h_reset_iso: (if $tp5r == "" then null else $tp5r end),
      third_party_wk_pct: $tpwk,
      third_party_wk_reset_iso: (if $tpwkr == "" then null else $tpwkr end)
    }' > "$tmp_file"
  mv -f "$tmp_file" "$cache_file"
}

cmd_status() {
  local st_basalt st_webui st_ollama st_t3 st_acp st_remote st_ts
  st_basalt="$(unit_state system basalt.service)"
  st_webui="$(unit_state system open-webui.service)"
  st_ollama="$(unit_state system ollama.service)"
  st_t3="$(unit_state user t3code.service)"
  st_acp="$(unit_state user agy-acp.service)"
  st_remote="$(unit_state user antigravity-cli-daemon.service)"
  st_ts="$(unit_state system tailscaled.service)"

  local active_count=0
  for s in "$st_basalt" "$st_webui" "$st_ollama" "$st_t3" "$st_acp" "$st_remote"; do
    [ "$s" = "active" ] && active_count=$((active_count + 1))
  done

  local summary_state="idle"
  if [ "$st_basalt" = "active" ] || [ "$st_ollama" = "active" ]; then
    summary_state="gpu"
  elif [ "$st_t3" = "active" ] || [ "$st_acp" = "active" ] || [ "$st_remote" = "active" ]; then
    summary_state="remote"
  elif [ "$st_webui" = "active" ]; then
    summary_state="web"
  fi

  # Basalt readiness
  local basalt_ready="false" basalt_model=""
  if [ "$st_basalt" = "active" ]; then
    local models_json
    if models_json="$(curl -fsS --max-time 1 "$BASALT_URL/v1/models" 2>/dev/null)"; then
      basalt_model="$(printf '%s' "$models_json" | jq -r '.data[0].id // empty' 2>/dev/null || true)"
      if [ -n "$basalt_model" ]; then
        basalt_ready="true"
      fi
    fi
  fi

  # D3cold-safe NVIDIA GPU discovery
  local gpu_state="none" gpu_name="" gpu_vram_used="null" gpu_vram_total="null" gpu_temp="null" gpu_power="null"
  local dev vend cls rstat
  if [ -d "$PCI_ROOT" ]; then
    for dev in "$PCI_ROOT"/*; do
      [ -d "$dev" ] || continue
      vend="$(cat "$dev/vendor" 2>/dev/null || true)"
      cls="$(cat "$dev/class" 2>/dev/null || true)"
      if [ "$vend" = "0x10de" ] && [[ "$cls" == 0x03* ]]; then
        rstat="$(cat "$dev/power/runtime_status" 2>/dev/null || echo "active")"
        if [ "$rstat" = "suspended" ]; then
          gpu_state="d3cold"
        else
          gpu_state="active"
          if command -v nvidia-smi >/dev/null 2>&1; then
            local smi_line raw_name raw_used raw_tot raw_temp raw_pwr
            if smi_line="$(timeout 2 nvidia-smi --query-gpu=name,memory.used,memory.total,temperature.gpu,power.draw --format=csv,noheader,nounits 2>/dev/null | head -n 1)"; then
              if [ -n "$smi_line" ]; then
                IFS=',' read -r raw_name raw_used raw_tot raw_temp raw_pwr <<<"$smi_line"
                gpu_name="$(printf '%s' "$raw_name" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e 's/^NVIDIA GeForce //')"
                gpu_vram_used="$(parse_int_or_null "$raw_used")"
                gpu_vram_total="$(parse_int_or_null "$raw_tot")"
                gpu_temp="$(parse_int_or_null "$raw_temp")"
                gpu_power="$(parse_int_or_null "$raw_pwr")"
              fi
            fi
          fi
        fi
        break
      fi
    done
  fi

  # Cached Antigravity quota (never invokes `agy usage`)
  local cache_file="$RUNTIME_DIR/usage-cache.json"
  local now_ts usage_stale="true" usage_updated="null"
  local g5_pct="null" g5_rst="" gwk_pct="null" gwk_rst="" tp5_pct="null" tp5_rst="" tpwk_pct="null" tpwk_rst=""
  now_ts="$(date -u +%s)"
  local parsed_usage
  if [ -f "$cache_file" ] && parsed_usage="$(jq -r '
    if (type == "object") and (.updated_at | type == "number") then
      [
        (.updated_at | floor | tostring),
        (if (.gemini_5h_pct | type == "number") then (.gemini_5h_pct | round | tostring) else "null" end),
        (if (.gemini_5h_reset_iso | type == "string") and .gemini_5h_reset_iso != "" then .gemini_5h_reset_iso else "-" end),
        (if (.gemini_wk_pct | type == "number") then (.gemini_wk_pct | round | tostring) else "null" end),
        (if (.gemini_wk_reset_iso | type == "string") and .gemini_wk_reset_iso != "" then .gemini_wk_reset_iso else "-" end),
        (if (.third_party_5h_pct | type == "number") then (.third_party_5h_pct | round | tostring) else "null" end),
        (if (.third_party_5h_reset_iso | type == "string") and .third_party_5h_reset_iso != "" then .third_party_5h_reset_iso else "-" end),
        (if (.third_party_wk_pct | type == "number") then (.third_party_wk_pct | round | tostring) else "null" end),
        (if (.third_party_wk_reset_iso | type == "string") and .third_party_wk_reset_iso != "" then .third_party_wk_reset_iso else "-" end)
      ] | @tsv
    else
      error("invalid")
    end
  ' "$cache_file" 2>/dev/null)"; then
    local g5_iso gwk_iso tp5_iso tpwk_iso
    IFS=$'\t' read -r usage_updated g5_pct g5_iso gwk_pct gwk_iso tp5_pct tp5_iso tpwk_pct tpwk_iso <<<"$parsed_usage"
    if [ $((now_ts - usage_updated)) -lt "$USAGE_TTL" ]; then
      usage_stale="false"
    fi
    [ "$g5_iso" = "-" ] && g5_iso=""
    [ "$gwk_iso" = "-" ] && gwk_iso=""
    [ "$tp5_iso" = "-" ] && tp5_iso=""
    [ "$tpwk_iso" = "-" ] && tpwk_iso=""
    g5_rst="$(format_reset_delta "$g5_iso")"
    gwk_rst="$(format_reset_delta "$gwk_iso")"
    tp5_rst="$(format_reset_delta "$tp5_iso")"
    tpwk_rst="$(format_reset_delta "$tpwk_iso")"
  fi

  # Active Antigravity conversation & context tokens (cached list + live transcript tail)
  local conv_cache="$RUNTIME_DIR/conv-cache.txt"
  local conv_raw="" conv_mtime=0
  if [ -f "$conv_cache" ]; then
    conv_mtime="$(stat -c '%Y' "$conv_cache" 2>/dev/null || echo 0)"
  fi
  if [ -f "$conv_cache" ] && [ $((now_ts - conv_mtime)) -lt "$CONV_TTL" ]; then
    conv_raw="$(cat "$conv_cache" 2>/dev/null || true)"
  elif command -v agy >/dev/null 2>&1; then
    local conv_fresh="" conv_tmp=""
    if conv_fresh="$(timeout 3 agy conversations list --sort age --limit 0 2>/dev/null)" && [ -n "$conv_fresh" ]; then
      conv_raw="$conv_fresh"
      if conv_tmp="$(mktemp "$RUNTIME_DIR/conv-cache.XXXXXX" 2>/dev/null)"; then
        if ! (printf '%s\n' "$conv_fresh" > "$conv_tmp" 2>/dev/null && mv -f "$conv_tmp" "$conv_cache" 2>/dev/null); then
          rm -f "$conv_tmp"
        fi
      fi
    elif [ -f "$conv_cache" ]; then
      conv_raw="$(cat "$conv_cache" 2>/dev/null || true)"
    fi
  fi

  local active_conv_count=0 active_id="" active_title="" active_model="" active_ctx="null"
  if [ -n "$conv_raw" ]; then
    local parsed_active
    parsed_active="$(printf '%s\n' "$conv_raw" | awk '
      /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[[:space:]]/ {
        if (match($0, /[0-9]{4}-[0-9]{2}-[0-9]{2}[[:space:]]+[0-9]{2}:[0-9]{2}[[:space:]]+active([[:space:]]+|$)/)) {
          id = $1
          title = substr($0, RSTART + RLENGTH)
          gsub(/^[[:space:]]+|[[:space:]]+$/, "", title)
          print id "\t" title
        }
      }
    ')"
    if [ -n "$parsed_active" ]; then
      active_conv_count="$(printf '%s\n' "$parsed_active" | wc -l | tr -d '[:space:]')"
      IFS=$'\t' read -r active_id active_title <<<"$(printf '%s\n' "$parsed_active" | tail -n 1)"
      local transcript="$BRAIN_DIR/$active_id/.system_generated/logs/transcript.jsonl"
      if [ -f "$transcript" ] && [ -s "$transcript" ]; then
        local last_metrics
        last_metrics="$(tail -n 40 "$transcript" 2>/dev/null | jq -rc 'select((.input_tokens != null) or (.cache_read_tokens != null)) | [((.input_tokens // 0) + (.cache_read_tokens // 0)), (.model // "")] | @tsv' 2>/dev/null | tail -n 1 || true)"
        if [ -n "$last_metrics" ]; then
          local raw_ctx raw_model
          IFS=$'\t' read -r raw_ctx raw_model <<<"$last_metrics"
          active_ctx="$(parse_int_or_null "$raw_ctx")"
          active_model="$(format_model_name "$raw_model")"
        fi
      fi
    fi
  fi

  # Tailscale URLs (only queried when tailscaled is active)
  local url_t3="" url_acp=""
  if [ "$st_ts" = "active" ] && command -v tailscale >/dev/null 2>&1; then
    local ts_json dns_name ts_ip
    if ts_json="$(timeout 2 tailscale status --json 2>/dev/null)"; then
      dns_name="$(printf '%s' "$ts_json" | jq -r '.Self.DNSName // empty' 2>/dev/null | sed 's/\.$//' || true)"
      ts_ip="$(printf '%s' "$ts_json" | jq -r '.Self.TailscaleIPs[0] // empty' 2>/dev/null || true)"
      [ -n "$dns_name" ] && url_t3="https://${dns_name}"
      [ -n "$ts_ip" ] && url_acp="ws://${ts_ip}:8765"
    fi
  fi

  jq -n \
    --arg summary_state "$summary_state" \
    --argjson active_count "$active_count" \
    --arg st_basalt "$st_basalt" \
    --arg st_webui "$st_webui" \
    --arg st_ollama "$st_ollama" \
    --arg st_t3 "$st_t3" \
    --arg st_acp "$st_acp" \
    --arg st_remote "$st_remote" \
    --arg st_ts "$st_ts" \
    --argjson basalt_ready "$basalt_ready" \
    --arg basalt_model "$basalt_model" \
    --arg gpu_state "$gpu_state" \
    --arg gpu_name "$gpu_name" \
    --argjson gpu_vram_used "$gpu_vram_used" \
    --argjson gpu_vram_total "$gpu_vram_total" \
    --argjson gpu_temp "$gpu_temp" \
    --argjson gpu_power "$gpu_power" \
    --argjson usage_stale "$usage_stale" \
    --argjson usage_updated "$usage_updated" \
    --argjson g5_pct "$g5_pct" \
    --arg g5_rst "$g5_rst" \
    --argjson gwk_pct "$gwk_pct" \
    --arg gwk_rst "$gwk_rst" \
    --argjson tp5_pct "$tp5_pct" \
    --arg tp5_rst "$tp5_rst" \
    --argjson tpwk_pct "$tpwk_pct" \
    --arg tpwk_rst "$tpwk_rst" \
    --argjson active_conv_count "$active_conv_count" \
    --arg active_title "$active_title" \
    --arg active_model "$active_model" \
    --argjson active_ctx "$active_ctx" \
    --arg url_t3 "$url_t3" \
    --arg url_acp "$url_acp" \
    '{
      summary_state: $summary_state,
      active_count: $active_count,
      services: {
        basalt: $st_basalt,
        open_webui: $st_webui,
        ollama: $st_ollama,
        t3code: $st_t3,
        agy_acp: $st_acp,
        agy_remote: $st_remote,
        tailscaled: $st_ts
      },
      basalt: {
        ready: $basalt_ready,
        model: (if $basalt_model == "" then null else $basalt_model end)
      },
      gpu: {
        state: $gpu_state,
        name: (if $gpu_name == "" then null else $gpu_name end),
        vram_used_mib: $gpu_vram_used,
        vram_total_mib: $gpu_vram_total,
        temp_c: $gpu_temp,
        power_w: $gpu_power
      },
      antigravity: {
        usage_stale: $usage_stale,
        usage_updated_at: $usage_updated,
        gemini_5h_pct: $g5_pct,
        gemini_5h_reset: (if $g5_rst == "" then null else $g5_rst end),
        gemini_wk_pct: $gwk_pct,
        gemini_wk_reset: (if $gwk_rst == "" then null else $gwk_rst end),
        third_party_5h_pct: $tp5_pct,
        third_party_5h_reset: (if $tp5_rst == "" then null else $tp5_rst end),
        third_party_wk_pct: $tpwk_pct,
        third_party_wk_reset: (if $tpwk_rst == "" then null else $tpwk_rst end),
        active_count: $active_conv_count,
        active_title: (if $active_title == "" then null else $active_title end),
        active_model: (if $active_model == "" then null else $active_model end),
        active_context_tokens: $active_ctx
      },
      urls: {
        open_webui: "http://127.0.0.1:8080",
        t3code: (if $url_t3 == "" then null else $url_t3 end),
        agy_acp: (if $url_acp == "" then null else $url_acp end)
      }
    }'
}

cmd_service() {
  local verb="${1:-}" slug="${2:-}"
  case "$verb" in
    start|stop|restart|toggle) ;;
    *)
      echo "ai-control: unknown service verb '$verb'" >&2
      return 2
      ;;
  esac

  local mapped scope unit
  mapped="$(map_service "$slug")"
  read -r scope unit <<<"$mapped"

  if [ "$verb" = "toggle" ]; then
    case "$(unit_state "$scope" "$unit")" in
      active|activating|reloading) verb="stop" ;;
      *) verb="start" ;;
    esac
  fi

  if [ "$verb" = "start" ] || [ "$verb" = "restart" ]; then
    case "$slug" in
      basalt)
        if [ "$(unit_state system ollama.service)" = "active" ]; then
          run_unit_cmd system stop ollama.service
        fi
        ;;
      ollama)
        if [ "$(unit_state system basalt.service)" = "active" ]; then
          run_unit_cmd system stop basalt.service
        fi
        ;;
      t3code|agy_acp)
        if [ "$(unit_state system tailscaled.service)" != "active" ]; then
          run_unit_cmd system start tailscaled.service
        fi
        ;;
    esac
  fi

  run_unit_cmd "$scope" "$verb" "$unit"
}

cmd_preset() {
  local preset="${1:-}"
  case "$preset" in
    chat)
      cmd_service start basalt
      cmd_service start open_webui
      ;;
    remote)
      if [ "$(unit_state system tailscaled.service)" != "active" ]; then
        run_unit_cmd system start tailscaled.service
      fi
      run_unit_cmd user start t3code.service
      run_unit_cmd user start agy-acp.service
      run_unit_cmd user start antigravity-cli-daemon.service
      ;;
    stop-all)
      for slug in basalt open_webui ollama t3code agy_acp agy_remote; do
        local mapped scope unit st
        mapped="$(map_service "$slug")"
        read -r scope unit <<<"$mapped"
        st="$(unit_state "$scope" "$unit")"
        case "$st" in
          active|activating|reloading|deactivating)
            run_unit_cmd "$scope" stop "$unit" || true
            ;;
        esac
      done
      ;;
    *)
      echo "ai-control: unknown preset '$preset'" >&2
      return 2
      ;;
  esac
}

cmd_open_webui() {
  xdg-open "http://127.0.0.1:8080" >/dev/null 2>&1 &
}

sub="${1:-}"
shift || true

case "$sub" in
  status)        cmd_status ;;
  refresh-usage) cmd_refresh_usage ;;
  service)       cmd_service "$@" ;;
  preset)        cmd_preset "$@" ;;
  open-webui)    cmd_open_webui ;;
  -h|--help|"")  usage; [ -n "$sub" ] || exit 2 ;;
  *)
    echo "ai-control: unknown command '$sub'" >&2
    usage >&2
    exit 2
    ;;
esac
