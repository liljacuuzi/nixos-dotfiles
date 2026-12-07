#!/usr/bin/env bash
set -euo pipefail

APPLET_DIR="$HOME/nixos-dotfiles/scripts/rofi-applets"
THEME="$HOME/.config/rofi/applets/themes/popover-list.rasi"
FROM_HUB=0
[ "${1:-}" = "--from-hub" ] && FROM_HUB=1

bat_cap="$(cat /sys/class/power_supply/BAT1/capacity 2>/dev/null || echo "--")"
bat_stat="$(cat /sys/class/power_supply/BAT1/status 2>/dev/null || echo "Unknown")"
bat_w=""
if [ -r /sys/class/power_supply/BAT1/power_now ]; then
    bat_w="$(awk '{printf " · %.1fW", $1 / 1000000}' /sys/class/power_supply/BAT1/power_now 2>/dev/null || true)"
fi

profile="$(powerprofilesctl get 2>/dev/null || echo "balanced")"

svc_badge() {
    if [ "$1" = "user" ]; then
        systemctl --user is-active --quiet "$2" 2>/dev/null && echo "ON" || echo "OFF"
    else
        systemctl is-active --quiet "$2" 2>/dev/null && echo "ON" || echo "OFF"
    fi
}

ts_s="$(svc_badge sys tailscaled.service)"
rd_s="$(svc_badge sys rustdesk.service)"
st_s="$(svc_badge sys syncthing.service)"
t3_s="$(svc_badge user t3code.service)"
acp_s="$(svc_badge user agy-acp.service)"
ag_s="$(svc_badge user antigravity-cli-daemon.service)"
cu_s="$(svc_badge sys cups.service)"

cons_status="$(sudo /run/current-system/sw/bin/legion_cli --donotexpecthwmon batteryconservation-status 2>/dev/null | grep -qi "enabled\|true\|1" && echo "ON" || echo "OFF")"

header="󰁹 ${bat_cap}% (${bat_stat}${bat_w})  ·  Profile: ${profile}"

p_perf="○  Profile: Performance"
p_bal="○  Profile: Balanced"
p_save="○  Profile: Power Saver"
case "$profile" in
    performance) p_perf="●  Profile: Performance" ;;
    balanced)    p_bal="●  Profile: Balanced" ;;
    power-saver) p_save="●  Profile: Power Saver" ;;
esac

menu=(
    "$p_perf"
    "$p_bal"
    "$p_save"
    "󰂄  Legion Battery Conservation [${cons_status}]"
    "󰍹  Display: 60 Hz (Power Save)"
    "󰍹  Display: 165 Hz (Performance)"
    "󰖂  Tailscale [${ts_s}]"
    "󰢹  RustDesk [${rd_s}]"
    "󰓦  Syncthing [${st_s}]"
    "󰘦  T3 Code (:3773) [${t3_s}]"
    "󰚩  AGY ACP (WS :8765) [${acp_s}]"
    "󰚩  Antigravity Daemon [${ag_s}]"
    "󰐪  CUPS Printing [${cu_s}]"
)
[ "$FROM_HUB" -eq 1 ] && menu+=("←  Back to Control Center")

choice="$(printf '%s\n' "${menu[@]}" | rofi -dmenu -i -no-custom -p "󰁹 Power" -mesg "$header" -theme "$THEME" || true)"
[ -n "$choice" ] || exit 0

case "$choice" in
    *"Profile: Performance")
        powerprofilesctl set performance
        notify-send -u low "Power Profile" "Switched to Performance"
        ;;
    *"Profile: Balanced")
        powerprofilesctl set balanced
        notify-send -u low "Power Profile" "Switched to Balanced"
        ;;
    *"Profile: Power Saver")
        powerprofilesctl set power-saver
        notify-send -u low "Power Profile" "Switched to Power Saver"
        ;;
    *"Legion Battery Conservation [ON]")
        sudo /run/current-system/sw/bin/legion_cli --donotexpecthwmon batteryconservation-disable
        notify-send -u low "Battery Conservation" "Disabled (charges to 100%)"
        ;;
    *"Legion Battery Conservation [OFF]")
        sudo /run/current-system/sw/bin/legion_cli --donotexpecthwmon batteryconservation-enable
        notify-send -u low "Battery Conservation" "Enabled (caps charge for battery longevity)"
        ;;
    *"Display: 60 Hz"*)
        oxwm-battery-rate 60
        notify-send -u low "Display" "Refresh rate set to 60 Hz"
        ;;
    *"Display: 165 Hz"*)
        oxwm-battery-rate 165
        notify-send -u low "Display" "Refresh rate set to 165 Hz"
        ;;
    *"Tailscale [ON]")
        sudo /run/current-system/sw/bin/systemctl stop tailscaled.service
        notify-send -u low "Tailscale" "Stopped"
        ;;
    *"Tailscale [OFF]")
        sudo /run/current-system/sw/bin/systemctl start tailscaled.service
        notify-send -u low "Tailscale" "Started"
        ;;
    *"RustDesk [ON]")
        sudo /run/current-system/sw/bin/systemctl stop rustdesk.service
        notify-send -u low "RustDesk" "Stopped"
        ;;
    *"RustDesk [OFF]")
        sudo /run/current-system/sw/bin/systemctl start rustdesk.service
        notify-send -u low "RustDesk" "Started"
        ;;
    *"Syncthing [ON]")
        sudo /run/current-system/sw/bin/systemctl stop syncthing.service
        notify-send -u low "Syncthing" "Stopped"
        ;;
    *"Syncthing [OFF]")
        sudo /run/current-system/sw/bin/systemctl start syncthing.service
        notify-send -u low "Syncthing" "Started"
        ;;
    *"T3 Code (:3773) [ON]")
        systemctl --user stop t3code.service
        notify-send -u low "T3 Code" "Server stopped"
        ;;
    *"T3 Code (:3773) [OFF]")
        if systemctl --user start t3code.service; then
            notify-send -u low "T3 Code" "Server started (:3773)"
        else
            notify-send -u critical "T3 Code" "Failed to start t3code.service"
        fi
        ;;
    *"AGY ACP (WS :8765) [ON]")
        systemctl --user stop agy-acp.service
        notify-send -u low "AGY ACP" "WebSocket bridge stopped"
        ;;
    *"AGY ACP (WS :8765) [OFF]")
        if systemctl --user start agy-acp.service; then
            notify-send -u low "AGY ACP" "WebSocket bridge started (:8765)"
        else
            notify-send -u critical "AGY ACP" "Failed to start agy-acp.service"
        fi
        ;;
    *"Antigravity Daemon [ON]")
        systemctl --user stop antigravity-cli-daemon.service
        notify-send -u low "Antigravity" "Remote-control daemon stopped"
        ;;
    *"Antigravity Daemon [OFF]")
        systemctl --user start antigravity-cli-daemon.service
        notify-send -u low "Antigravity" "Remote-control daemon started"
        ;;
    *"CUPS Printing [ON]")
        sudo /run/current-system/sw/bin/systemctl stop cups.service cups.socket
        notify-send -u low "CUPS" "Printing service stopped"
        ;;
    *"CUPS Printing [OFF]")
        sudo /run/current-system/sw/bin/systemctl start cups.service cups.socket
        notify-send -u low "CUPS" "Printing service started"
        ;;
    "←  Back to Control Center")
        exec "$APPLET_DIR/rofi-control-center.sh"
        ;;
esac
