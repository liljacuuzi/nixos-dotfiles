#!/usr/bin/env bash
set -euo pipefail

APPLET_DIR="$HOME/nixos-dotfiles/scripts/rofi-applets"
THEME_GRID="$HOME/.config/rofi/applets/themes/wallpaper-grid.rasi"
THEME_LIST="$HOME/.config/rofi/applets/themes/popover-list.rasi"
WALL_DIR="$HOME/nixos-dotfiles/walls"
THUMB_DIR="$HOME/.cache/rofi-wall-thumbs"
THEME_SWITCH="$HOME/nixos-dotfiles/scripts/theme-switch.sh"
SCHEME_STATE="$HOME/.cache/matugen/scheme"
MODE_STATE="$HOME/.cache/matugen/mode"
FROM_HUB=0
[ "${1:-}" = "--from-hub" ] && FROM_HUB=1

mkdir -p "$THUMB_DIR"

current_wall="$(cat "$HOME/.cache/matugen/wallpaper" 2>/dev/null || echo "")"
current_wall_name="$(basename "${current_wall:-none}")"
current_scheme="$(cat "$SCHEME_STATE" 2>/dev/null || true)"
[ -n "$current_scheme" ] || current_scheme="faithful"
current_mode="$(cat "$MODE_STATE" 2>/dev/null || true)"
[ -n "$current_mode" ] || current_mode="dark"
if [ "$current_mode" = "dark" ]; then
    next_mode="light"
else
    next_mode="dark"
fi

get_thumb() {
    local img="$1"
    local hash thumb
    hash="$(printf '%s' "$img" | sha256sum | awk '{print $1}')"
    thumb="$THUMB_DIR/${hash}.png"
    if [ ! -f "$thumb" ] || [ "$img" -nt "$thumb" ]; then
        if command -v magick >/dev/null 2>&1; then
            magick "$img" -thumbnail 320x200^ -gravity center -extent 320x200 "$thumb" 2>/dev/null || cp "$img" "$thumb"
        elif command -v convert >/dev/null 2>&1; then
            convert "$img" -thumbnail 320x200^ -gravity center -extent 320x200 "$thumb" 2>/dev/null || cp "$img" "$thumb"
        else
            echo "$img"
            return
        fi
    fi
    echo "$thumb"
}

pick_scheme() {
    local schemes=(
        "faithful"
        "m3-content"
        "m3-tonal-spot"
        "m3-fruit-salad"
        "m3-rainbow"
        "m3-monochrome"
        "vibrant"
        "soft"
        "dysfunctional"
        "muted"
    )
    local sel
    sel="$(printf '%s\n' "${schemes[@]}" | rofi -dmenu -i -no-custom -p "󰏘 Scheme" -mesg "Current: ${current_scheme}  ·  Re-applies active wallpaper" -theme "$THEME_LIST" || true)"
    [ -n "$sel" ] || exit 0
    mkdir -p "$HOME/.cache/matugen"
    printf '%s\n' "$sel" > "$SCHEME_STATE"
    notify-send -u low "Noctalia Scheme" "Applying ${sel}..."
    if [ -n "$current_wall" ] && [ -f "$current_wall" ]; then
        "$THEME_SWITCH" "$current_wall" -t "$sel" </dev/null >/dev/null 2>&1 &
    else
        "$THEME_SWITCH" --restore -t "$sel" </dev/null >/dev/null 2>&1 &
    fi
    exit 0
}

toggle_mode() {
    notify-send -u low "Theme Mode" "Switching to ${next_mode} mode..."
    "$THEME_SWITCH" "--$next_mode" </dev/null >/dev/null 2>&1 &
    exit 0
}

declare -A WALL_MAP=()
rofi_input=""
rofi_input+="󰏘  Matugen Scheme (${current_scheme})\0icon\x1fpreferences-desktop-theme\n"
rofi_input+="󰔅  Toggle Dark / Light Mode (current: ${current_mode})\0icon\x1fweather-clear-night\n"
if [ "$FROM_HUB" -eq 1 ]; then
    rofi_input+="←  Back to Control Center\0icon\x1fgo-previous\n"
fi

while IFS= read -r -d '' img; do
    rel="${img#"$WALL_DIR/"}"
    label="${rel%.*}"
    thumb="$(get_thumb "$img")"
    WALL_MAP["$label"]="$img"
    rofi_input+="${label}\0icon\x1f${thumb}\n"
done < <(find "$WALL_DIR" -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \) -print0 2>/dev/null | sort -z)

header="󰸉 Active: ${current_wall_name}  ·  Scheme: ${current_scheme}  ·  Mode: ${current_mode}"

choice="$(printf '%b' "$rofi_input" | rofi -dmenu -i -show-icons -no-custom -p "󰸉 Wallpapers" -mesg "$header" -theme "$THEME_GRID" || true)"
[ -n "$choice" ] || exit 0

case "$choice" in
    "󰏘  Matugen Scheme"*)
        pick_scheme
        ;;
    "󰔅  Toggle Dark / Light Mode"*)
        toggle_mode
        ;;
    "←  Back to Control Center")
        exec "$APPLET_DIR/rofi-control-center.sh"
        ;;
    *)
        target="${WALL_MAP[$choice]:-}"
        [ -n "$target" ] || exit 0
        notify-send -u low "Theme Switch" "Applying $(basename "$target") (${current_scheme})..."
        "$THEME_SWITCH" "$target" -t "$current_scheme" </dev/null >/dev/null 2>&1 &
        ;;
esac
