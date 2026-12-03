#!/usr/bin/env bash
set -euo pipefail

APPLET_DIR="$HOME/nixos-dotfiles/scripts/rofi-applets"
THEME="$HOME/.config/rofi/applets/themes/popover-grid.rasi"

# Live status summary for the M3 header pill (instant, no Wi-Fi rescan)
wifi_ssid="$(nmcli -t -f NAME,TYPE connection show --active 2>/dev/null | awk -F: '$2=="802-11-wireless"{print $1; exit}' || true)"
[ -n "$wifi_ssid" ] || wifi_ssid="Offline"

vol_raw="$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null || true)"
if [ -n "$vol_raw" ]; then
    vol_pct="$(awk '{printf "%d%%", int($2 * 100 + 0.5)}' <<< "$vol_raw")"
    [[ "$vol_raw" == *"[MUTED]"* ]] && vol_str="Muted ($vol_pct)" || vol_str="$vol_pct"
else
    vol_str="--"
fi

bat_cap="$(cat /sys/class/power_supply/BAT1/capacity 2>/dev/null || echo "--")"
bat_stat="$(cat /sys/class/power_supply/BAT1/status 2>/dev/null || echo "")"
[ "$bat_stat" = "Charging" ] && bat_icon="⚡" || bat_icon="󰁹"

profile="$(powerprofilesctl get 2>/dev/null || echo "balanced")"

bt_state="Off"
if systemctl is-active --quiet bluetooth.service 2>/dev/null && ! rfkill list bluetooth 2>/dev/null | grep -q "Soft blocked: yes"; then
    bt_state="On"
fi

ts_state=""
systemctl is-active --quiet tailscaled.service 2>/dev/null && ts_state=" · TS"

media_state=""
if command -v wnpcli >/dev/null 2>&1; then
    for idx in 0 1 2 3 4 5 6 7; do
        if [ "$(wnpcli -p "$idx" metadata platform 2>/dev/null || true)" = "web" ] && \
           [ "$(wnpcli -p "$idx" metadata name 2>/dev/null || true)" = "YouTube Music" ]; then
            raw_m="$(wnpcli -p "$idx" metadata state 2>/dev/null || true)"
            case "${raw_m,,}" in
                playing) media_state="Playing" ;;
                paused)  media_state="Paused" ;;
                *)       media_state="Stopped" ;;
            esac
            break
        fi
    done
fi
if [ -z "$media_state" ]; then
    p_name="$(playerctl metadata --format '{{playerName}}' 2>/dev/null || true)"
    p_url="$(playerctl metadata --format '{{xesam:url}}' 2>/dev/null || true)"
    if [[ "$p_name" != firefox* || "$p_url" == https://music.youtube.com/* ]]; then
        media_state="$(playerctl status 2>/dev/null || true)"
    fi
fi
case "$media_state" in
    Playing) media_label="󰎈  Media (Playing)" ;;
    Paused)  media_label="󰏤  Media (Paused)" ;;
    *)       media_label="󰎈  Media" ;;
esac

header="󰤨 ${wifi_ssid}${ts_state}  ·  󰕾 ${vol_str}  ·  ${bat_icon} ${bat_cap}% (${profile})"

options=(
    "󰤨  Wi-Fi & VPN"
    "󰂯  Bluetooth (${bt_state})"
    "󰕾  Audio (${vol_str})"
    "${media_label}"
    "󰁹  Power & Svcs"
    "󰸉  Wallpapers"
    "󰄀  Screenshot"
    "󰅌  Clipboard"
    "⏻  Power Menu"
)

choice="$(printf '%s\n' "${options[@]}" | rofi -dmenu -i -no-custom -p "Control Center" -mesg "$header" -theme "$THEME" || true)"
[ -n "$choice" ] || exit 0

case "$choice" in
    *"Wi-Fi"*)      exec "$APPLET_DIR/rofi-wifi.sh" --from-hub ;;
    *"Bluetooth"*)  exec "$APPLET_DIR/rofi-bluetooth.sh" --from-hub ;;
    *"Audio"*)      exec "$APPLET_DIR/rofi-audio.sh" --from-hub ;;
    *"Media"*)      exec "$APPLET_DIR/rofi-music.sh" --from-hub ;;
    *"Power &"*)    exec "$APPLET_DIR/rofi-power.sh" --from-hub ;;
    *"Wallpapers"*) exec "$APPLET_DIR/rofi-wallpaper.sh" --from-hub ;;
    *"Screenshot"*) exec "$APPLET_DIR/rofi-screenshot.sh" --from-hub ;;
    *"Clipboard"*)  exec "$APPLET_DIR/rofi-clipboard.sh" --from-hub ;;
    *"Power Menu"*) exec rofi -show power-menu ;;
esac
