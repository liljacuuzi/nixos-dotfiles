#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${SCRIPT_DIR}/uxplay-daemon.sh"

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

assert_not_contains() {
  local needle="$1" haystack="$2" label="$3"
  if [[ "$haystack" != *"$needle"* ]]; then
    PASS=$((PASS + 1))
  else
    echo "FAIL [$label]: expected output NOT to contain '$needle', got: $haystack" >&2
    FAIL=$((FAIL + 1))
  fi
}

wait_for_jq() {
  local file="$1" expr="$2" tries=50
  while [ "$tries" -gt 0 ]; do
    if [ -f "$file" ] && jq -e "$expr" "$file" >/dev/null 2>&1; then
      return 0
    fi
    sleep 0.05
    tries=$((tries - 1))
  done
  return 1
}

setup_env() {
  rm -rf "${TMP_DIR:?}/bin" "${TMP_DIR:?}/run" "${TMP_DIR:?}/cfg" "${TMP_DIR:?}/logs"
  mkdir -p "$TMP_DIR/bin" "$TMP_DIR/run" "$TMP_DIR/cfg" "$TMP_DIR/logs"
  cat > "$TMP_DIR/bin/notify-send" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$TMP_DIR/logs/notify.txt"
EOF
  cat > "$TMP_DIR/bin/mpv" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" > "$TMP_DIR/logs/mpv_args.txt"
printf '%s\n' "\$\$" > "$TMP_DIR/logs/mpv.pid"
exec sleep 5
EOF
  chmod +x "$TMP_DIR/bin/notify-send" "$TMP_DIR/bin/mpv"
}

start_daemon() {
  local stub_script="$1"
  cat > "$TMP_DIR/bin/uxplay" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" > "$TMP_DIR/logs/uxplay_args.txt"
$stub_script
EOF
  chmod +x "$TMP_DIR/bin/uxplay"

  UXPLAY_BIN="$TMP_DIR/bin/uxplay" \
  MPV_BIN="$TMP_DIR/bin/mpv" \
  NOTIFY_SEND_BIN="$TMP_DIR/bin/notify-send" \
  XDG_RUNTIME_DIR="$TMP_DIR/run" \
  XDG_CONFIG_HOME="$TMP_DIR/cfg" \
  UXPLAY_AIRPLAY_NAME="nixos-laptop" \
  UXPLAY_ALLOWED_DEVICES="16:61:6F:57:D5:6B" \
    bash "$TARGET" >/dev/null 2>&1 &
  DAEMON_PID=$!
}

stop_daemon() {
  if [ -n "${DAEMON_PID:-}" ] && kill -0 "$DAEMON_PID" 2>/dev/null; then
    kill -TERM "$DAEMON_PID" 2>/dev/null || true
    wait "$DAEMON_PID" 2>/dev/null || true
  fi
  DAEMON_PID=""
}

# 1. test_waiting_state_and_args
setup_env
start_daemon 'exec sleep 5'
STATUS_FILE="$TMP_DIR/run/uxplay/status.json"
rc=0
wait_for_jq "$STATUS_FILE" '.state == "waiting" and .target_width == 2560 and .target_height == 1600 and .target_fps == 30 and .audio_enabled == true and .pin == null and .airplay_name == "nixos-laptop"' || rc=1
assert_eq "0" "$rc" "test_waiting_state_and_args: status.json waiting"
args="$(cat "$TMP_DIR/logs/uxplay_args.txt" 2>/dev/null || true)"
assert_contains "-p" "$args" "test_waiting_state_and_args: -p"
assert_contains "-s 2560x1600@30" "$args" "test_waiting_state_and_args: -s 2560x1600@30"
assert_contains "-fps 30" "$args" "test_waiting_state_and_args: -fps 30"
assert_contains "-h265" "$args" "test_waiting_state_and_args: -h265"
assert_contains "-FPSdata" "$args" "test_waiting_state_and_args: -FPSdata"
assert_contains "-restrict" "$args" "test_waiting_state_and_args: -restrict"
assert_contains "-allow 16:61:6F:57:D5:6B" "$args" "test_waiting_state_and_args: -allow device id"
assert_not_contains "-pin" "$args" "test_waiting_state_and_args: no broken -pin"
assert_contains "-nofreeze" "$args" "test_waiting_state_and_args: -nofreeze"
assert_contains "-vrtp config-interval=1 pt=96 ! udpsink host=127.0.0.1 port=5012" "$args" "test_waiting_state_and_args: -vrtp localhost RTP"
assert_not_contains "-vs waylandsink" "$args" "test_waiting_state_and_args: no waylandsink"
assert_not_contains "gtkglsink" "$args" "test_waiting_state_and_args: no gtkglsink"
assert_not_contains "-vs glimagesink" "$args" "test_waiting_state_and_args: no glimagesink"
assert_not_contains "-as 0" "$args" "test_waiting_state_and_args: audio enabled"
stop_daemon

# 2. test_pin_notification_and_clear_on_stream
setup_env
GATE="$TMP_DIR/logs/gate_pin"
start_daemon "
echo '*** CLIENT MUST NOW ENTER PIN = \"4821\" AS AIRPLAY PASSWORD'
while [ ! -f '$GATE' ]; do sleep 0.05; done
echo 'Client identified as User-Agent: AirPlay/740.1'
echo 'begin video stream wxh = 1920x1080; source 2388x1668'
exec sleep 5
"
rc=0
wait_for_jq "$STATUS_FILE" '.pin == "4821"' || rc=1
assert_eq "0" "$rc" "test_pin_notification_and_clear_on_stream: pin recorded"
notify_out="$(cat "$TMP_DIR/logs/notify.txt" 2>/dev/null || true)"
assert_contains "4821" "$notify_out" "test_pin_notification_and_clear_on_stream: notify-send fired"
touch "$GATE"
rc=0
wait_for_jq "$STATUS_FILE" '.state == "mirroring" and .width == 1920 and .height == 1080 and .fps == 30 and .pin == null' || rc=1
assert_eq "0" "$rc" "test_pin_notification_and_clear_on_stream: mirroring clears pin"
stop_daemon

# 3. test_live_rotation_and_fps_update
setup_env
GATE="$TMP_DIR/logs/gate_stop"
start_daemon "
echo 'connection request from Gurjots iPad (iPad16,10) with deviceID = 16:61:6F:57:D5:6B'
echo 'raop_rtp_mirror starting mirroring'
echo 'Begin streaming to GStreamer video pipeline'
echo 'begin video stream wxh = 1920x1080; source 2388x1668'
echo 'begin video stream wxh = 1080x1920; source 1668x2388'
echo '        <key>encoderCurrentFPS</key>'
echo '        <integer>58</integer>'
echo '        <key>idleEncoderFPS</key>'
echo '        <integer>0</integer>'
while [ ! -f '$GATE' ]; do sleep 0.05; done
echo 'client closed connection on socket 12'
exec sleep 5
"
rc=0
wait_for_jq "$STATUS_FILE" '.state == "mirroring" and .client == "Gurjots iPad" and .width == 1080 and .height == 1920 and .fps == 58' || rc=1
assert_eq "0" "$rc" "test_live_rotation_and_fps_update: client name, rotated dimensions, and encoderCurrentFPS"
mpv_args="$(cat "$TMP_DIR/logs/mpv_args.txt" 2>/dev/null || true)"
assert_contains "--vo=gpu-next" "$mpv_args" "test_live_rotation_and_fps_update: mpv gpu-next"
assert_contains "--hwdec=vaapi" "$mpv_args" "test_live_rotation_and_fps_update: mpv vaapi hwdec"
assert_contains "--wayland-app-id=uxplay-mirror" "$mpv_args" "test_live_rotation_and_fps_update: mpv wayland app-id"
assert_contains "--scale=spline36" "$mpv_args" "test_live_rotation_and_fps_update: mpv sharp spline36 upscale"
assert_contains "--dscale=mitchell" "$mpv_args" "test_live_rotation_and_fps_update: mpv sharp mitchell downscale"
assert_contains "--correct-downscaling=yes" "$mpv_args" "test_live_rotation_and_fps_update: mpv correct-downscaling"
assert_not_contains "--scale=bilinear" "$mpv_args" "test_live_rotation_and_fps_update: no blurry bilinear scale"
mpv_pid="$(cat "$TMP_DIR/logs/mpv.pid" 2>/dev/null || true)"
touch "$GATE"
rc=0
wait_for_jq "$STATUS_FILE" '.state == "waiting" and .width == null and .height == null and .fps == null' || rc=1
assert_eq "0" "$rc" "test_live_rotation_and_fps_update: returns to waiting on client closed connection"
sleep 0.1
mpv_alive=0
if [ -n "$mpv_pid" ] && kill -0 "$mpv_pid" 2>/dev/null; then mpv_alive=1; fi
assert_eq "0" "$mpv_alive" "test_live_rotation_and_fps_update: mpv stopped on disconnect"
stop_daemon

# 3b. test_lost_connection_clears_pin_and_mirroring
setup_env
GATE="$TMP_DIR/logs/gate_lost"
start_daemon "
echo '*** CLIENT MUST NOW ENTER PIN = \"9134\" AS AIRPLAY PASSWORD'
while [ ! -f '$GATE' ]; do sleep 0.05; done
echo '*** ERROR lost connection with client (network problem?)'
exec sleep 5
"
rc=0
wait_for_jq "$STATUS_FILE" '.pin == "9134"' || rc=1
assert_eq "0" "$rc" "test_lost_connection_clears_pin_and_mirroring: pin set"
touch "$GATE"
rc=0
wait_for_jq "$STATUS_FILE" '.state == "waiting" and .pin == null' || rc=1
assert_eq "0" "$rc" "test_lost_connection_clears_pin_and_mirroring: lost connection clears pin"
stop_daemon

# 4. test_clean_exit_sets_off_state
setup_env
start_daemon "
echo 'begin video stream wxh = 1920x1080; source 2388x1668'
exec sleep 5
"
wait_for_jq "$STATUS_FILE" '.state == "mirroring"' || true
stop_daemon
rc=0
jq -e '.state == "off" and .pin == null and .width == null and .height == null and .fps == null' "$STATUS_FILE" >/dev/null 2>&1 || rc=1
assert_eq "0" "$rc" "test_clean_exit_sets_off_state: SIGTERM sets off state"

# 5. test_audio_disabled_flag
setup_env
mkdir -p "$TMP_DIR/cfg/uxplay"
touch "$TMP_DIR/cfg/uxplay/audio-disabled"
start_daemon 'exec sleep 5'
rc=0
wait_for_jq "$STATUS_FILE" '.state == "waiting" and .audio_enabled == false' || rc=1
assert_eq "0" "$rc" "test_audio_disabled_flag: status audio_enabled false"
args="$(cat "$TMP_DIR/logs/uxplay_args.txt" 2>/dev/null || true)"
assert_contains "-as 0" "$args" "test_audio_disabled_flag: -as 0 passed"
stop_daemon

# 6. test_abnormal_exit_propagates_code
setup_env
start_daemon 'exit 42'
exit_rc=0
wait "$DAEMON_PID" || exit_rc=$?
DAEMON_PID=""
assert_eq "42" "$exit_rc" "test_abnormal_exit_propagates_code: propagates uxplay exit code"
rc=0
jq -e '.state == "off" and .pin == null and .width == null' "$STATUS_FILE" >/dev/null 2>&1 || rc=1
assert_eq "0" "$rc" "test_abnormal_exit_propagates_code: sets off state on crash"

# 7. test_h265_switches_sdp_and_updates_dimensions
setup_env
GATE="$TMP_DIR/logs/gate_h265"
start_daemon "
echo 'raop_rtp_mirror starting mirroring'
echo '*** video format is h265 high definition (HD/4K) video 2388x1668'
while [ ! -f '$GATE' ]; do sleep 0.05; done
echo 'client closed connection on socket 12'
exec sleep 5
"
rc=0
wait_for_jq "$STATUS_FILE" '.state == "mirroring" and .width == 2388 and .height == 1668' || rc=1
assert_eq "0" "$rc" "test_h265_switches_sdp_and_updates_dimensions: updates state and dimensions"
sdp_content="$(cat "$TMP_DIR/run/uxplay/stream.sdp" 2>/dev/null || true)"
assert_contains "a=rtpmap:96 H265/90000" "$sdp_content" "test_h265_switches_sdp_and_updates_dimensions: SDP switched to H265"
touch "$GATE"
rc=0
wait_for_jq "$STATUS_FILE" '.state == "waiting"' || rc=1
assert_eq "0" "$rc" "test_h265_switches_sdp_and_updates_dimensions: returns to waiting on disconnect"
stop_daemon

echo "Passed: $PASS, Failed: $FAIL"
[ "$FAIL" -eq 0 ]
