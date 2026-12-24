#!/usr/bin/env bash
set -euo pipefail

UXPLAY_BIN="${UXPLAY_BIN:-uxplay}"
NOTIFY_SEND_BIN="${NOTIFY_SEND_BIN:-notify-send}"
RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}/uxplay"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/uxplay"
STATUS_FILE="${RUNTIME_DIR}/status.json"
AUDIO_DISABLED_FLAG="${CONFIG_DIR}/audio-disabled"

AIRPLAY_NAME="${UXPLAY_AIRPLAY_NAME:-$(hostname 2>/dev/null || echo nixos-laptop)}"
TARGET_W="${UXPLAY_TARGET_WIDTH:-1920}"
TARGET_H="${UXPLAY_TARGET_HEIGHT:-1080}"
TARGET_FPS="${UXPLAY_TARGET_FPS:-60}"

STATE="waiting"
CLIENT=""
WIDTH=""
HEIGHT=""
FPS=""
PIN=""
AUDIO_ENABLED="true"
UXPLAY_PID=""
FIFO_PATH=""

mkdir -p "$RUNTIME_DIR"

if [ -f "$AUDIO_DISABLED_FLAG" ]; then
  AUDIO_ENABLED="false"
fi

write_status() {
  local tmp_file="${STATUS_FILE}.tmp.$$"
  local now
  now="$(date +%s)"

  jq -n \
    --arg state "$STATE" \
    --arg airplay_name "$AIRPLAY_NAME" \
    --arg client "$CLIENT" \
    --arg width "$WIDTH" \
    --arg height "$HEIGHT" \
    --arg fps "$FPS" \
    --argjson target_width "$TARGET_W" \
    --argjson target_height "$TARGET_H" \
    --argjson target_fps "$TARGET_FPS" \
    --argjson audio_enabled "$AUDIO_ENABLED" \
    --arg pin "$PIN" \
    --argjson updated_at "$now" \
    '{
      state: $state,
      airplay_name: $airplay_name,
      client: (if $client == "" then null else $client end),
      width: (if $width == "" then null else ($width | tonumber) end),
      height: (if $height == "" then null else ($height | tonumber) end),
      fps: (if $fps == "" then null else ($fps | tonumber) end),
      target_width: $target_width,
      target_height: $target_height,
      target_fps: $target_fps,
      audio_enabled: $audio_enabled,
      pin: (if $pin == "" then null else $pin end),
      updated_at: $updated_at
    }' > "$tmp_file"
  mv -f "$tmp_file" "$STATUS_FILE"
}

cleanup() {
  trap - EXIT TERM INT
  if [ -n "$UXPLAY_PID" ] && kill -0 "$UXPLAY_PID" 2>/dev/null; then
    kill -TERM "$UXPLAY_PID" 2>/dev/null || true
    wait "$UXPLAY_PID" 2>/dev/null || true
  fi
  if [ -n "$FIFO_PATH" ] && [ -p "$FIFO_PATH" ]; then
    rm -f "$FIFO_PATH"
  fi
  STATE="off"
  CLIENT=""
  WIDTH=""
  HEIGHT=""
  FPS=""
  PIN=""
  write_status
}

trap cleanup EXIT TERM INT

UXPLAY_ARGS=(
  -n "$AIRPLAY_NAME"
  -nh
  -p
  -s "${TARGET_W}x${TARGET_H}@${TARGET_FPS}"
  -fps "$TARGET_FPS"
  -FPSdata
  -pin
  -reg
  -nofreeze
  -vs waylandsink
)

if [ "$AUDIO_ENABLED" = "false" ]; then
  UXPLAY_ARGS+=(-as 0)
fi

FIFO_PATH="${RUNTIME_DIR}/uxplay.fifo.$$"
rm -f "$FIFO_PATH"
mkfifo "$FIFO_PATH"

write_status

if command -v stdbuf >/dev/null 2>&1; then
  stdbuf -oL -eL "$UXPLAY_BIN" "${UXPLAY_ARGS[@]}" >"$FIFO_PATH" 2>&1 &
else
  "$UXPLAY_BIN" "${UXPLAY_ARGS[@]}" >"$FIFO_PATH" 2>&1 &
fi
UXPLAY_PID=$!

exec 3<"$FIFO_PATH"
rm -f "$FIFO_PATH"
FIFO_PATH=""

while IFS= read -r line <&3; do
  printf '%s\n' "$line"

  if [[ "$line" =~ CLIENT[[:space:]]MUST[[:space:]]NOW[[:space:]]ENTER[[:space:]]PIN[[:space:]]=[[:space:]]\"([0-9]+)\" ]]; then
    PIN="${BASH_REMATCH[1]}"
    write_status
    "$NOTIFY_SEND_BIN" -a UxPlay -u normal "AirPlay Pairing PIN" "Enter PIN: ${PIN} on your iPad" >/dev/null 2>&1 || true
    continue
  fi

  if [[ "$line" =~ Client[[:space:]]identified[[:space:]]as[[:space:]]User-Agent:[[:space:]]*(.+)$ ]]; then
    CLIENT="${BASH_REMATCH[1]}"
    write_status
    continue
  fi

  if [[ "$line" =~ begin[[:space:]]video[[:space:]]stream[[:space:]]wxh[[:space:]]=[[:space:]]*([0-9]+)x([0-9]+) ]]; then
    STATE="mirroring"
    WIDTH="${BASH_REMATCH[1]}"
    HEIGHT="${BASH_REMATCH[2]}"
    FPS="${FPS:-$TARGET_FPS}"
    PIN=""
    write_status
    continue
  fi

  if [[ "$line" =~ [Ff][Pp][Ss][[:space:]]*[:=][[:space:]]*([0-9]+(\.[0-9]+)?) ]]; then
    if [ "$STATE" = "mirroring" ]; then
      FPS="$(awk -v v="${BASH_REMATCH[1]}" 'BEGIN { printf "%d", int(v + 0.5) }')"
      write_status
    fi
    continue
  fi

  if [[ "$line" =~ ([0-9]+(\.[0-9]+)?)[[:space:]]*[Ff][Pp][Ss] ]]; then
    if [ "$STATE" = "mirroring" ]; then
      FPS="$(awk -v v="${BASH_REMATCH[1]}" 'BEGIN { printf "%d", int(v + 0.5) }')"
      write_status
    fi
    continue
  fi

  if [[ "$line" =~ raop_rtp_mirror_stop|This[[:space:]]packet[[:space:]]indicates[[:space:]]video[[:space:]]stream[[:space:]]is[[:space:]]stopping|Connection[[:space:]]closed[[:space:]]on[[:space:]]socket ]]; then
    if [ "$STATE" = "mirroring" ] || [ -n "$PIN" ]; then
      STATE="waiting"
      CLIENT=""
      WIDTH=""
      HEIGHT=""
      FPS=""
      PIN=""
      write_status
    fi
    continue
  fi
done

exec 3<&-
wait "$UXPLAY_PID" || true
