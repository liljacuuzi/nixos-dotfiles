#!/usr/bin/env bash
set -euo pipefail

UXPLAY_BIN="${UXPLAY_BIN:-uxplay}"
MPV_BIN="${MPV_BIN:-mpv}"
NOTIFY_SEND_BIN="${NOTIFY_SEND_BIN:-notify-send}"
RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}/uxplay"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/uxplay"
STATUS_FILE="${RUNTIME_DIR}/status.json"
SDP_FILE="${RUNTIME_DIR}/stream.sdp"
AUDIO_DISABLED_FLAG="${CONFIG_DIR}/audio-disabled"

AIRPLAY_NAME="${UXPLAY_AIRPLAY_NAME:-$(hostname 2>/dev/null || echo nixos-laptop)}"
TARGET_W="${UXPLAY_TARGET_WIDTH:-2560}"
TARGET_H="${UXPLAY_TARGET_HEIGHT:-1600}"
TARGET_FPS="${UXPLAY_TARGET_FPS:-30}"
RTP_PORT="${UXPLAY_RTP_PORT:-5012}"

STATE="waiting"
CLIENT=""
WIDTH=""
HEIGHT=""
FPS=""
PIN=""
AUDIO_ENABLED="true"
UXPLAY_PID=""
MPV_PID=""
CODEC="H264"
FIFO_PATH=""
STOPPING=0
EXPECT_FPS_XML=0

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

write_sdp() {
  cat > "$SDP_FILE" <<EOF
v=0
o=- 0 0 IN IP4 127.0.0.1
s=UxPlay
c=IN IP4 127.0.0.1
t=0 0
m=video ${RTP_PORT} RTP/AVP 96
a=rtpmap:96 ${CODEC}/90000
EOF
}

start_player() {
  if [ -n "$MPV_PID" ] && kill -0 "$MPV_PID" 2>/dev/null; then
    return 0
  fi
  write_sdp
  "$MPV_BIN" \
    --no-config \
    --vo=gpu-next \
    --gpu-context=wayland \
    --hwdec=vaapi \
    --vaapi-device=/dev/dri/renderD128 \
    --profile=low-latency \
    --untimed \
    --no-cache \
    --ao=null \
    --scale=spline36 \
    --dscale=mitchell \
    --cscale=catmull_rom \
    --correct-downscaling=yes \
    --linear-downscaling=no \
    --sigmoid-upscaling=no \
    --dither-depth=no \
    --keepaspect=yes \
    --no-keepaspect-window \
    --auto-window-resize=no \
    --osc=no \
    --osd-level=0 \
    --wayland-app-id=uxplay-mirror \
    --title="iPad AirPlay" \
    --demuxer=lavf \
    --demuxer-lavf-format=sdp \
    '--demuxer-lavf-o=protocol_whitelist="file,udp,rtp,crypto,data"' \
    --demuxer-lavf-probesize=32768 \
    --demuxer-lavf-analyzeduration=0 \
    "$SDP_FILE" >/dev/null 2>&1 &
  MPV_PID=$!
}

stop_player() {
  if [ -n "$MPV_PID" ] && kill -0 "$MPV_PID" 2>/dev/null; then
    kill -TERM "$MPV_PID" 2>/dev/null || true
    wait "$MPV_PID" 2>/dev/null || true
  fi
  MPV_PID=""
}

cleanup() {
  trap - EXIT TERM INT
  stop_player
  if [ -n "$UXPLAY_PID" ] && kill -0 "$UXPLAY_PID" 2>/dev/null; then
    kill -TERM "$UXPLAY_PID" 2>/dev/null || true
    wait "$UXPLAY_PID" 2>/dev/null || true
  fi
  if [ -n "$FIFO_PATH" ] && [ -p "$FIFO_PATH" ]; then
    rm -f "$FIFO_PATH"
  fi
  rm -f "$SDP_FILE"
  STATE="off"
  CLIENT=""
  WIDTH=""
  HEIGHT=""
  FPS=""
  PIN=""
  write_status
}

on_signal() {
  STOPPING=1
  exit 0
}

trap cleanup EXIT
trap on_signal TERM INT

UXPLAY_ARGS=(
  -n "$AIRPLAY_NAME"
  -nh
  -p
  -s "${TARGET_W}x${TARGET_H}@${TARGET_FPS}"
  -fps "$TARGET_FPS"
  -h265
  -FPSdata
  -nofreeze
  -vrtp "config-interval=1 pt=96 ! udpsink host=127.0.0.1 port=${RTP_PORT}"
)

ALLOWED_LIST="${UXPLAY_ALLOWED_DEVICES:-}"
if [ -f "${CONFIG_DIR}/allowed-devices" ]; then
  while IFS= read -r dev_id; do
    dev_id="${dev_id%%#*}"
    dev_id="${dev_id//[[:space:]]/}"
    if [ -n "$dev_id" ]; then
      ALLOWED_LIST="${ALLOWED_LIST} ${dev_id}"
    fi
  done < "${CONFIG_DIR}/allowed-devices"
fi

if [ -n "${ALLOWED_LIST//[[:space:],]/}" ]; then
  UXPLAY_ARGS+=(-restrict)
  for dev_id in ${ALLOWED_LIST//,/ }; do
    [ -n "$dev_id" ] && UXPLAY_ARGS+=(-allow "$dev_id")
  done
fi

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

  re_conn='connection[[:space:]]request[[:space:]]from[[:space:]]+(.+)[[:space:]]+\([^)]+\)[[:space:]]+with[[:space:]]deviceID'
  if [[ "$line" =~ $re_conn ]]; then
    CLIENT="${BASH_REMATCH[1]}"
    write_status
    continue
  fi

  if [[ "$line" =~ Client[[:space:]]identified[[:space:]]as[[:space:]]User-Agent:[[:space:]]*(.+)$ ]]; then
    if [ -z "$CLIENT" ]; then
      CLIENT="${BASH_REMATCH[1]}"
      write_status
    fi
    continue
  fi

  if [[ "$line" =~ raop_rtp_mirror[[:space:]]starting[[:space:]]mirroring ]]; then
    start_player
    continue
  fi

  re_h265='video[[:space:]]format[[:space:]]is[[:space:]]h265[[:space:]]high[[:space:]]definition[[:space:]]\(HD/4K\)[[:space:]]video[[:space:]]+([0-9]+)x([0-9]+)'
  if [[ "$line" =~ $re_h265 ]]; then
    STATE="mirroring"
    WIDTH="${BASH_REMATCH[1]}"
    HEIGHT="${BASH_REMATCH[2]}"
    FPS="${FPS:-$TARGET_FPS}"
    PIN=""
    EXPECT_FPS_XML=0
    write_status
    if [ "$CODEC" != "H265" ]; then
      CODEC="H265"
      stop_player
      start_player
    fi
    continue
  fi

  if [[ "$line" =~ Begin[[:space:]]streaming[[:space:]]to[[:space:]]GStreamer[[:space:]]video[[:space:]]pipeline ]]; then
    start_player
    STATE="mirroring"
    WIDTH="${WIDTH:-$TARGET_W}"
    HEIGHT="${HEIGHT:-$TARGET_H}"
    FPS="${FPS:-$TARGET_FPS}"
    PIN=""
    EXPECT_FPS_XML=0
    write_status
    continue
  fi

  if [[ "$line" =~ begin[[:space:]]video[[:space:]]stream[[:space:]]wxh[[:space:]]=[[:space:]]*([0-9]+)x([0-9]+) ]]; then
    STATE="mirroring"
    WIDTH="${BASH_REMATCH[1]}"
    HEIGHT="${BASH_REMATCH[2]}"
    FPS="${FPS:-$TARGET_FPS}"
    PIN=""
    EXPECT_FPS_XML=0
    write_status
    continue
  fi

  re_xml_val='<(real|integer)>([0-9]+(\.[0-9]+)?)</(real|integer)>'
  if [ "$EXPECT_FPS_XML" -eq 1 ]; then
    EXPECT_FPS_XML=0
    if [[ "$line" =~ $re_xml_val ]]; then
      if [ "$STATE" = "mirroring" ]; then
        FPS="$(awk -v v="${BASH_REMATCH[2]}" 'BEGIN { printf "%d", int(v + 0.5) }')"
        write_status
      fi
      continue
    fi
  fi

  re_xml_key='<key>(encoderCurrentFPS|fps|frameRate)</key>'
  if [[ "$line" =~ $re_xml_key ]]; then
    EXPECT_FPS_XML=1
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

  re_disconnect='raop_rtp_mirror->running[[:space:]]is[[:space:]]no[[:space:]]longer[[:space:]]true|[Cc]lient[[:space:]]closed[[:space:]]connection[[:space:]]on[[:space:]]socket|[Cc]onnection[[:space:]]closed[[:space:]]on[[:space:]]socket|lost[[:space:]]connection[[:space:]]with[[:space:]]client|raop_rtp_mirror[[:space:]]exiting[[:space:]]TCP[[:space:]]thread|This[[:space:]]packet[[:space:]]indicates[[:space:]]video[[:space:]]stream[[:space:]]is[[:space:]]stopping'
  if [[ "$line" =~ $re_disconnect ]]; then
    stop_player
    CODEC="H264"
    if [ "$STATE" = "mirroring" ] || [ -n "$PIN" ]; then
      STATE="waiting"
      CLIENT=""
      WIDTH=""
      HEIGHT=""
      FPS=""
      PIN=""
      EXPECT_FPS_XML=0
      write_status
    fi
    continue
  fi
done

exec 3<&-
exit_rc=0
wait "$UXPLAY_PID" || exit_rc=$?
UXPLAY_PID=""
if [ "$STOPPING" -eq 1 ]; then
  exit 0
fi
exit "$exit_rc"
