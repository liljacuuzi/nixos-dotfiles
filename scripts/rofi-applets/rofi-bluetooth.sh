#!/usr/bin/env bash
set -euo pipefail

APPLET_DIR="$HOME/nixos-dotfiles/scripts/rofi-applets"
THEME="$HOME/.config/rofi/applets/themes/popover-list.rasi"
FROM_HUB=0
[ "${1:-}" = "--from-hub" ] && FROM_HUB=1

bt_blocked=0
rfkill list bluetooth 2>/dev/null | grep -q "Soft blocked: yes" && bt_blocked=1

bt_service=0
systemctl is-active --quiet bluetooth.service 2>/dev/null && bt_service=1

bt_powered=0
if [ "$bt_blocked" -eq 0 ] && [ "$bt_service" -eq 1 ]; then
    bluetoothctl show 2>/dev/null | grep -q "Powered: yes" && bt_powered=1
fi

menu=()
declare -A DEV_MAC=()

if [ "$bt_blocked" -eq 1 ] || [ "$bt_service" -eq 0 ] || [ "$bt_powered" -eq 0 ]; then
    header="󰂲 Bluetooth is OFF (battery-mode or blocked)"
    menu+=("󰂯  Enable Bluetooth (Unblock & Start)")
else
    header="󰂯 Bluetooth is ON"
    menu+=("󰂲  Turn Off Bluetooth (Stop & Block)")
    menu+=("󰑐  Scan for Devices (5s)")

    while read -r _ mac name; do
        [ -n "$mac" ] || continue
        [ -n "$name" ] || name="$mac"
        if bluetoothctl info "$mac" 2>/dev/null | grep -q "Connected: yes"; then
            label="●  ${name}  [Connected]"
        else
            label="○  ${name}"
        fi
        DEV_MAC["$label"]="$mac"
        menu+=("$label")
    done < <(bluetoothctl devices 2>/dev/null || true)
fi

[ "$FROM_HUB" -eq 1 ] && menu+=("←  Back to Control Center")

choice="$(printf '%s\n' "${menu[@]}" | rofi -dmenu -i -no-custom -p "󰂯 Bluetooth" -mesg "$header" -theme "$THEME" || true)"
[ -n "$choice" ] || exit 0

case "$choice" in
    "󰂯  Enable Bluetooth (Unblock & Start)")
        sudo /run/current-system/sw/bin/rfkill unblock bluetooth
        sudo /run/current-system/sw/bin/systemctl start bluetooth.service
        sleep 1
        bluetoothctl power on >/dev/null 2>&1 || true
        notify-send -u low "Bluetooth" "Bluetooth enabled"
        exec "$0" "${@}"
        ;;
    "󰂲  Turn Off Bluetooth (Stop & Block)")
        bluetoothctl power off >/dev/null 2>&1 || true
        sudo /run/current-system/sw/bin/systemctl stop bluetooth.service
        sudo /run/current-system/sw/bin/rfkill block bluetooth
        notify-send -u low "Bluetooth" "Bluetooth disabled & blocked"
        ;;
    "󰑐  Scan for Devices (5s)")
        notify-send -u low "Bluetooth" "Scanning for 5 seconds..."
        bluetoothctl --timeout 5 scan on >/dev/null 2>&1 || true
        exec "$0" "${@}"
        ;;
    "←  Back to Control Center")
        exec "$APPLET_DIR/rofi-control-center.sh"
        ;;
    *)
        mac="${DEV_MAC[$choice]:-}"
        [ -n "$mac" ] || exit 0
        if [[ "$choice" == ●* ]]; then
            bluetoothctl disconnect "$mac" >/dev/null 2>&1 || true
            notify-send -u low "Bluetooth" "Disconnected ${mac}"
        else
            notify-send -u low "Bluetooth" "Connecting to ${choice#?  }..."
            if bluetoothctl connect "$mac" >/dev/null 2>&1; then
                notify-send -u low "Bluetooth" "Connected to ${choice#?  }"
            else
                notify-send -u critical "Bluetooth" "Failed to connect to ${choice#?  }"
            fi
        fi
        ;;
esac
