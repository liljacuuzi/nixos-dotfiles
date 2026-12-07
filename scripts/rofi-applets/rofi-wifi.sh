#!/usr/bin/env bash
set -euo pipefail

APPLET_DIR="$HOME/nixos-dotfiles/scripts/rofi-applets"
THEME="$HOME/.config/rofi/applets/themes/popover-list.rasi"
FROM_HUB=0
[ "${1:-}" = "--from-hub" ] && FROM_HUB=1

wifi_radio="$(nmcli radio wifi 2>/dev/null || echo "disabled")"
active_ssid="$(nmcli -t -f NAME,TYPE connection show --active 2>/dev/null | awk -F: '$2=="802-11-wireless"{print $1; exit}' || true)"
ip_addr="$(nmcli -t -f IP4.ADDRESS dev show 2>/dev/null | head -n 1 | cut -d: -f2 | cut -d/ -f1 || true)"

ts_active="OFF"
systemctl is-active --quiet tailscaled.service 2>/dev/null && ts_active="ON"
rd_active="OFF"
systemctl is-active --quiet rustdesk.service 2>/dev/null && rd_active="ON"
t3_active="OFF"
systemctl --user is-active --quiet t3code.service 2>/dev/null && t3_active="ON"
acp_active="OFF"
systemctl --user is-active --quiet agy-acp.service 2>/dev/null && acp_active="ON"

header="󰤨 ${active_ssid:-Disconnected}${ip_addr:+ ($ip_addr)}  ·  TS: ${ts_active}  ·  RD: ${rd_active}  ·  T3: ${t3_active}  ·  ACP: ${acp_active}"

menu=()
if [ "$wifi_radio" = "enabled" ]; then
    menu+=("󰤭  Turn Off Wi-Fi")
    menu+=("󰑐  Rescan Networks")
else
    menu+=("󰤨  Turn On Wi-Fi")
fi

if [ "$ts_active" = "ON" ]; then
    menu+=("󰖂  Stop Tailscale [ON]")
else
    menu+=("󰖂  Start Tailscale [OFF]")
fi

if [ "$rd_active" = "ON" ]; then
    menu+=("󰢹  Stop RustDesk [ON]")
else
    menu+=("󰢹  Start RustDesk [OFF]")
fi

if [ "$t3_active" = "ON" ]; then
    menu+=("󰘦  Stop T3 Code [ON]")
else
    menu+=("󰘦  Start T3 Code [OFF]")
fi

if [ "$acp_active" = "ON" ]; then
    menu+=("󰚩  Stop AGY ACP [ON]")
else
    menu+=("󰚩  Start AGY ACP [OFF]")
fi

declare -A SSID_SEC=()
declare -A SSID_NAME=()

if [ "$wifi_radio" = "enabled" ]; then
    while IFS=: read -r in_use ssid signal security; do
        [ -n "$ssid" ] || continue
        # Deduplicate SSIDs (nmcli lists multiple APs per SSID)
        [ -z "${SSID_SEC[$ssid]+x}" ] || continue
        SSID_SEC["$ssid"]="$security"

        if [ "$signal" -ge 75 ] 2>/dev/null; then
            sig_icon="󰤨"
        elif [ "$signal" -ge 50 ] 2>/dev/null; then
            sig_icon="󰤥"
        elif [ "$signal" -ge 25 ] 2>/dev/null; then
            sig_icon="󰤢"
        else
            sig_icon="󰤟"
        fi

        lock_icon=""
        [ -n "$security" ] && [ "$security" != "--" ] && lock_icon=" 󰌾"

        if [ "$ssid" = "$active_ssid" ]; then
            label="●  ${sig_icon}  ${ssid} (${signal}%)${lock_icon}"
        else
            label="${sig_icon}  ${ssid} (${signal}%)${lock_icon}"
        fi
        SSID_NAME["$label"]="$ssid"
        menu+=("$label")
    done < <(nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list --rescan no 2>/dev/null | sort -t: -k3 -nr || true)
fi

[ "$FROM_HUB" -eq 1 ] && menu+=("←  Back to Control Center")

choice="$(printf '%s\n' "${menu[@]}" | rofi -dmenu -i -no-custom -p "󰤨 Network" -mesg "$header" -theme "$THEME" || true)"
[ -n "$choice" ] || exit 0

case "$choice" in
    "󰤭  Turn Off Wi-Fi")
        nmcli radio wifi off
        notify-send -u low "Wi-Fi" "Wi-Fi disabled"
        ;;
    "󰤨  Turn On Wi-Fi")
        nmcli radio wifi on
        notify-send -u low "Wi-Fi" "Wi-Fi enabled"
        sleep 1
        exec "$0" "${@}"
        ;;
    "󰑐  Rescan Networks")
        notify-send -u low "Wi-Fi" "Scanning for networks..."
        nmcli dev wifi rescan 2>/dev/null || true
        sleep 1
        exec "$0" "${@}"
        ;;
    "󰖂  Start Tailscale [OFF]")
        if sudo /run/current-system/sw/bin/systemctl start tailscaled.service; then
            notify-send -u low "Tailscale" "Tailscale started"
        else
            notify-send -u critical "Tailscale" "Failed to start tailscaled.service"
        fi
        ;;
    "󰖂  Stop Tailscale [ON]")
        sudo /run/current-system/sw/bin/systemctl stop tailscaled.service
        notify-send -u low "Tailscale" "Tailscale stopped"
        ;;
    "󰢹  Start RustDesk [OFF]")
        if sudo /run/current-system/sw/bin/systemctl start rustdesk.service; then
            notify-send -u low "RustDesk" "RustDesk service started"
        else
            notify-send -u critical "RustDesk" "Failed to start rustdesk.service"
        fi
        ;;
    "󰢹  Stop RustDesk [ON]")
        sudo /run/current-system/sw/bin/systemctl stop rustdesk.service
        notify-send -u low "RustDesk" "RustDesk service stopped"
        ;;
    "󰘦  Start T3 Code [OFF]")
        if systemctl --user start t3code.service; then
            notify-send -u low "T3 Code" "Server started (:3773)"
        else
            notify-send -u critical "T3 Code" "Failed to start t3code.service"
        fi
        ;;
    "󰘦  Stop T3 Code [ON]")
        systemctl --user stop t3code.service
        notify-send -u low "T3 Code" "Server stopped"
        ;;
    "󰚩  Start AGY ACP [OFF]")
        if systemctl --user start agy-acp.service; then
            notify-send -u low "AGY ACP" "WebSocket bridge started (:8765)"
        else
            notify-send -u critical "AGY ACP" "Failed to start agy-acp.service"
        fi
        ;;
    "󰚩  Stop AGY ACP [ON]")
        systemctl --user stop agy-acp.service
        notify-send -u low "AGY ACP" "WebSocket bridge stopped"
        ;;
    "←  Back to Control Center")
        exec "$APPLET_DIR/rofi-control-center.sh"
        ;;
    *)
        ssid="${SSID_NAME[$choice]:-}"
        [ -n "$ssid" ] || exit 0

        if [ "$ssid" = "$active_ssid" ]; then
            nmcli connection down id "$ssid" 2>/dev/null || true
            notify-send -u low "Wi-Fi" "Disconnected from ${ssid}"
            exit 0
        fi

        # Try saved connection first
        if nmcli -t -f NAME connection show 2>/dev/null | grep -Fxq "$ssid"; then
            notify-send -u low "Wi-Fi" "Connecting to ${ssid}..."
            if err="$(nmcli connection up id "$ssid" 2>&1)"; then
                notify-send -u low "Wi-Fi" "Connected to ${ssid}"
                exit 0
            else
                notify-send -u critical "Wi-Fi" "Failed to connect to ${ssid}: ${err}"
                exit 1
            fi
        fi

        # Prompt for password if secured
        sec="${SSID_SEC[$ssid]:-}"
        if [[ "$sec" == *"802.1X"* ]]; then
            notify-send -u low "Wi-Fi (Enterprise)" "Opening nmtui for ${ssid} (802.1X requires username/EAP)"
            exec st -e nmtui
        elif [ -n "$sec" ] && [ "$sec" != "--" ]; then
            # Brief delay so the previous Rofi instance releases its X11 keyboard grab
            sleep 0.15
            pass="$(printf '' | rofi -dmenu -password \
                -me-accept-entry "" -me-select-entry "" \
                -p "󰌾 Password" \
                -mesg "Enter password for ${ssid} and press Enter" \
                -theme "$THEME" \
                -theme-str 'listview { enabled: false; } entry { placeholder: "Type password..."; }' || true)"
            [ -n "$pass" ] || exit 0
            notify-send -u low "Wi-Fi" "Connecting to ${ssid}..."
            if err="$(nmcli dev wifi connect "$ssid" password "$pass" 2>&1)"; then
                notify-send -u low "Wi-Fi" "Connected to ${ssid}"
            else
                notify-send -u critical "Wi-Fi" "Failed to connect to ${ssid}: ${err}"
            fi
        else
            notify-send -u low "Wi-Fi" "Connecting to ${ssid}..."
            if err="$(nmcli dev wifi connect "$ssid" 2>&1)"; then
                notify-send -u low "Wi-Fi" "Connected to ${ssid}"
            else
                notify-send -u critical "Wi-Fi" "Failed to connect to ${ssid}: ${err}"
            fi
        fi
        ;;
esac
