#!/usr/bin/env bash
set -euo pipefail

APPLET_DIR="$HOME/nixos-dotfiles/scripts/rofi-applets"
THEME="$HOME/.config/rofi/applets/themes/popover-grid.rasi"
SAVE_DIR="$HOME/Pictures/Screenshots"
PREVIEW_TMP="/tmp/oxwm-screenshot-preview.png"
FROM_HUB=0
[ "${1:-}" = "--from-hub" ] && FROM_HUB=1

mkdir -p "$SAVE_DIR"
stamp() { date +"%Y-%m-%d_%H-%M-%S"; }

save_and_copy() {
    local out="$1"
    xclip -selection clipboard -t image/png < "$out"
    notify-send -u low -i "$out" "Screenshot Saved & Copied" "$(basename "$out")"
}

# Quick keybind modes (Super+S / Super+Shift+S): copy to clipboard + thumbnail notification
case "${1:-}" in
    --quick-region)
        if maim -s "$PREVIEW_TMP"; then
            xclip -selection clipboard -t image/png < "$PREVIEW_TMP"
            notify-send -u low -i "$PREVIEW_TMP" "Screenshot Copied" "Region copied to clipboard"
        else
            rm -f "$PREVIEW_TMP"
        fi
        exit 0
        ;;
    --quick-screen)
        if maim "$PREVIEW_TMP"; then
            xclip -selection clipboard -t image/png < "$PREVIEW_TMP"
            notify-send -u low -i "$PREVIEW_TMP" "Screenshot Copied" "Full screen copied to clipboard"
        else
            rm -f "$PREVIEW_TMP"
        fi
        exit 0
        ;;
esac

options=(
    "󰩭  Region"
    "󰍹  Full Screen"
    "󰖯  Active Window"
    "󰔛  Screen (5s)"
    "󰉋  Open Folder"
)
if [ "$FROM_HUB" -eq 1 ]; then
    options+=("←  Back")
else
    options+=("󰅌  Clipboard")
fi

header="󰄀 Screenshot  ·  Saves to ~/Pictures/Screenshots &amp; copies to clipboard"

choice="$(printf '%s\n' "${options[@]}" | rofi -dmenu -i -no-custom -p "󰄀 Screenshot" -mesg "$header" -theme "$THEME" -theme-str 'listview { columns: 2; lines: 3; }' || true)"
[ -n "$choice" ] || exit 0

# Let Rofi close cleanly before capturing
sleep 0.25

case "$choice" in
    "󰩭  Region")
        out="$SAVE_DIR/region_$(stamp).png"
        if maim -s "$out"; then
            save_and_copy "$out"
        else
            rm -f "$out"
        fi
        ;;
    "󰍹  Full Screen")
        out="$SAVE_DIR/screen_$(stamp).png"
        if maim "$out"; then
            save_and_copy "$out"
        else
            rm -f "$out"
        fi
        ;;
    "󰖯  Active Window")
        win_id="$(xdotool getactivewindow 2>/dev/null || true)"
        if [ -n "$win_id" ]; then
            out="$SAVE_DIR/window_$(stamp).png"
            if maim -i "$win_id" "$out"; then
                save_and_copy "$out"
            else
                rm -f "$out"
            fi
        fi
        ;;
    "󰔛  Screen (5s)")
        notify-send -u low "Screenshot" "Capturing full screen in 5 seconds..."
        sleep 5
        out="$SAVE_DIR/screen_$(stamp).png"
        if maim "$out"; then
            save_and_copy "$out"
        else
            rm -f "$out"
        fi
        ;;
    "󰉋  Open Folder")
        pcmanfm-qt "$SAVE_DIR" >/dev/null 2>&1 &
        ;;
    "󰅌  Clipboard")
        sleep 0.15
        exec "$APPLET_DIR/rofi-clipboard.sh"
        ;;
    "←  Back")
        sleep 0.15
        exec "$APPLET_DIR/rofi-control-center.sh"
        ;;
esac
