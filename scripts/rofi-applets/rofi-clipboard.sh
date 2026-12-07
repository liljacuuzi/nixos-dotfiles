#!/usr/bin/env bash
set -euo pipefail

APPLET_DIR="$HOME/nixos-dotfiles/scripts/rofi-applets"
THEME_LIST="$HOME/.config/rofi/applets/themes/popover-list.rasi"
THEME_GRID="$HOME/.config/rofi/applets/themes/wallpaper-grid.rasi"
IMG_DIR="/tmp/greenclip"
FROM_HUB=0
[ "${1:-}" = "--from-hub" ] && FROM_HUB=1

clear_history() {
    # 1. Stop greenclip daemon so it drops stale in-memory history & lastSel
    if systemctl --user is-active --quiet greenclip.service 2>/dev/null; then
        systemctl --user stop greenclip.service
    else
        pkill -x greenclip 2>/dev/null || true
    fi

    # 2. Wipe binary history file and all cached image files (.png/.jpeg/.bmp)
    greenclip clear >/dev/null 2>&1 || true
    rm -f "$HOME/.cache/greenclip.history"
    if [ -d "$IMG_DIR" ]; then
        find "$IMG_DIR" -maxdepth 1 -type f \( -name '*.png' -o -name '*.jpeg' -o -name '*.jpg' -o -name '*.bmp' \) -delete 2>/dev/null || true
    fi

    # 3. Clear active X11 CLIPBOARD and PRIMARY selections so the last copied item
    #    doesn't immediately boomerang back when greenclip daemon starts
    if command -v xclip >/dev/null 2>&1; then
        xclip -selection clipboard -i </dev/null >/dev/null 2>&1 || true
        xclip -selection primary -i </dev/null >/dev/null 2>&1 || true
    fi

    # 4. Restart greenclip daemon with a clean state so the very next copy is captured
    if systemctl --user list-unit-files greenclip.service >/dev/null 2>&1; then
        systemctl --user start greenclip.service
    else
        nohup greenclip daemon >/dev/null 2>&1 &
    fi
}

img_mime() {
    case "${1,,}" in
        *.jpeg|*.jpg) echo "image/jpeg" ;;
        *.bmp)        echo "image/bmp" ;;
        *)            echo "image/png" ;;
    esac
}

if [ "${1:-}" = "--clear" ]; then
    clear_history
    notify-send -u low "Clipboard" "Clipboard history cleared"
    exit 0
fi

if ! command -v greenclip >/dev/null 2>&1; then
    notify-send -u critical "Clipboard" "greenclip is not installed yet — run nrs first"
    exit 1
fi

preview_in_feh() {
    local img="$1"
    [ -f "$img" ] || return 0
    # Run synchronously so closing feh (q / Esc) returns straight back to the clipboard applet
    feh --class "feh-preview" \
        --scale-down \
        --auto-zoom \
        --geometry "1100x720" \
        --title "Clipboard Preview (q/Esc to return) — $(basename "$img")" \
        "$img" >/dev/null 2>&1 || true
    sleep 0.1
}

img_dims() {
    local img="$1"
    magick identify -format '%wx%h' "$img" 2>/dev/null || true
}

show_image_grid() {
    # Ensure any previous Rofi instance has fully released its X11 pointer/keyboard grab
    sleep 0.15

    while true; do
        local -a imgs=()
        if [ -d "$IMG_DIR" ]; then
            while IFS= read -r img; do
                [ -f "$img" ] && imgs+=("$img")
            done < <(find "$IMG_DIR" -maxdepth 1 -type f \( -name '*.png' -o -name '*.jpeg' -o -name '*.jpg' -o -name '*.bmp' \) -printf '%T@ %p\n' 2>/dev/null | sort -rn | cut -d' ' -f2- || true)
        fi

        if [ "${#imgs[@]}" -eq 0 ]; then
            notify-send -u low "Clipboard" "No copied images in cache"
            return 0
        fi

        local rofi_input=""
        local -a grid_paths=()

        rofi_input+="←  Back to Clipboard\0icon\x1fgo-previous\n"
        grid_paths+=("__BACK__")

        local img dims label
        for img in "${imgs[@]}"; do
            dims="$(img_dims "$img")"
            label="Image${dims:+ (${dims})}"
            rofi_input+="${label}\0icon\x1f${img}\n"
            grid_paths+=("$img")
        done

        local rc=0 idx=""
        idx="$(printf '%b' "$rofi_input" | rofi -dmenu -i -show-icons -format i \
            -pid "/tmp/rofi-clip-grid-$$.pid" \
            -kb-custom-1 "Alt+p" \
            -p "󰋩 Copied Images" \
            -mesg "Click/Enter: copy  ·  Alt+P: full-res feh preview  ·  ${#imgs[@]} cached" \
            -theme "$THEME_GRID" \
            -theme-str 'entry { placeholder: "Filter copied images..."; }')" || rc=$?

        [ -n "$idx" ] || exit 0
        local target="${grid_paths[$idx]:-}"
        [ -n "$target" ] || exit 0

        if [ "$target" = "__BACK__" ]; then
            sleep 0.15
            if [ "$FROM_HUB" -eq 1 ]; then
                exec "$0" --from-hub
            else
                exec "$0"
            fi
        fi

        if [ "$rc" -eq 10 ]; then
            preview_in_feh "$target"
            continue
        elif [ "$rc" -eq 0 ]; then
            xclip -selection clipboard -t "$(img_mime "$target")" < "$target"
            notify-send -u low -i "$target" "Clipboard" "Image copied to clipboard"
            exit 0
        fi
        exit 0
    done
}

[ "${1:-}" = "--images" ] && show_image_grid

while true; do
    img_count=0
    if [ -d "$IMG_DIR" ]; then
        img_count="$(find "$IMG_DIR" -maxdepth 1 -type f \( -name '*.png' -o -name '*.jpeg' -o -name '*.jpg' -o -name '*.bmp' \) 2>/dev/null | wc -l | tr -d ' ')"
    fi

    ROW_KIND=()
    ROW_DATA=()
    rofi_input=""

    if [ "$img_count" -gt 0 ]; then
        rofi_input+="󰋩  Copied Images Grid (${img_count})\0icon\x1fimage-x-generic\n"
        ROW_KIND+=("grid")
        ROW_DATA+=("")
    fi

    while IFS= read -r line; do
        [ -n "$line" ] || continue
        if [[ "$line" =~ ^image/(png|jpeg|bmp)[[:space:]].*[[:space:]](-?[0-9]+)$ ]]; then
            ext="${BASH_REMATCH[1]}"
            id="${BASH_REMATCH[2]}"
            img="${IMG_DIR}/${id}.${ext}"
            if [ -f "$img" ]; then
                dims="$(img_dims "$img")"
                rofi_input+="󰋩  Image${dims:+ (${dims})}\0icon\x1f${img}\n"
                ROW_KIND+=("image")
                ROW_DATA+=("$img")
                continue
            fi
        fi
        ROW_KIND+=("text")
        ROW_DATA+=("$line")
        safe_line="${line//\\/\\\\}"
        rofi_input+="${safe_line}\n"
    done < <(greenclip print 2>/dev/null || true)

    rofi_input+="󰃢  Clear Clipboard History\0icon\x1fedit-clear\n"
    ROW_KIND+=("clear")
    ROW_DATA+=("")

    if [ "$FROM_HUB" -eq 1 ]; then
        rofi_input+="←  Back to Control Center\0icon\x1fgo-previous\n"
        ROW_KIND+=("back")
        ROW_DATA+=("")
    fi

    rc=0
    idx="$(printf '%b' "$rofi_input" | rofi -dmenu -i -show-icons -format i \
        -kb-custom-1 "Alt+p" \
        -p "󰅌 Clipboard" \
        -mesg "Click/Enter: copy  ·  Alt+P: full-res feh preview on images" \
        -theme "$THEME_LIST" \
        -theme-str 'element-icon { size: 52px; border-radius: 10px; }')" || rc=$?

    [ -n "$idx" ] || exit 0
    kind="${ROW_KIND[$idx]:-}"
    data="${ROW_DATA[$idx]:-}"

    case "$kind" in
        grid)
            show_image_grid
            ;;
        image)
            if [ "$rc" -eq 10 ]; then
                preview_in_feh "$data"
                continue
            elif [ "$rc" -eq 0 ]; then
                xclip -selection clipboard -t "$(img_mime "$data")" < "$data"
                notify-send -u low -i "$data" "Clipboard" "Image copied to clipboard"
                exit 0
            fi
            ;;
        text)
            if [ "$rc" -eq 0 ]; then
                greenclip print "$data" >/dev/null 2>&1 || printf '%s' "$data" | xclip -selection clipboard
                exit 0
            fi
            ;;
        clear)
            clear_history
            notify-send -u low "Clipboard" "Clipboard history cleared"
            exit 0
            ;;
        back)
            sleep 0.15
            exec "$APPLET_DIR/rofi-control-center.sh"
            ;;
    esac
done
