#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.nix-profile/bin:$PATH"
APPLET_DIR="$HOME/nixos-dotfiles/scripts/rofi-applets"
THEME="$HOME/.config/rofi/applets/themes/popover-list.rasi"
FROM_HUB=0
[ "${1:-}" = "--from-hub" ] && FROM_HUB=1

get_volume_status() {
    local out
    out="$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null || true)"
    if [ -z "$out" ]; then
        echo "No audio sink"
        return
    fi
    awk '{
        pct = int($2 * 100 + 0.5)
        if ($0 ~ /\[MUTED\]/) printf "Muted (%d%%)", pct
        else printf "%d%%", pct
    }' <<< "$out"
}

get_mic_status() {
    local out
    out="$(wpctl get-volume @DEFAULT_AUDIO_SOURCE@ 2>/dev/null || true)"
    if [[ "$out" == *"[MUTED]"* ]]; then
        echo "Muted"
    else
        echo "Live"
    fi
}

vol_str="$(get_volume_status)"
mic_str="$(get_mic_status)"

# Parse Audio Sinks natively from `wpctl status` (no pactl dependency)
declare -A SINK_MAP=()
sink_lines=()
active_desc="Default Sink"

while IFS=$'\t' read -r is_default s_id s_desc; do
    [ -n "$s_id" ] || continue
    if [ "$is_default" = "*" ]; then
        label="●  ${s_desc}"
        active_desc="$s_desc"
    else
        label="○  ${s_desc}"
    fi
    SINK_MAP["$label"]="$s_id"
    sink_lines+=("$label")
done < <(
    wpctl status 2>/dev/null | awk '
        /^Audio$/ { in_audio = 1; next }
        /^(Video|Settings)$/ { in_audio = 0 }
        in_audio && /Sinks:/ { in_sinks = 1; next }
        in_audio && in_sinks && /Sources:|Filters:|Streams:/ { in_sinks = 0 }
        in_audio && in_sinks {
            line = $0
            sub(/^[^0-9*]*/, "", line)
            if (line == "") next
            def = " "
            if (substr(line, 1, 1) == "*") {
                def = "*"
                sub(/^\*[[:space:]]*/, "", line)
            }
            if (match(line, /^([0-9]+)\.[[:space:]]+(.+)[[:space:]]+\[vol:/, m)) {
                desc = m[2]
                sub(/[[:space:]]+$/, "", desc)
                printf "%s\t%s\t%s\n", def, m[1], desc
            }
        }
    ' || true
)

header="󰕾 ${active_desc}  ·  ${vol_str}  ·  󰍬 Mic: ${mic_str}"

menu=()
menu+=("󰝝  Volume +10%")
menu+=("󰝞  Volume -10%")
menu+=("󰝟  Toggle Output Mute")
menu+=("󰍭  Toggle Mic Mute (${mic_str})")
for line in "${sink_lines[@]}"; do
    menu+=("$line")
done
[ "$FROM_HUB" -eq 1 ] && menu+=("←  Back to Control Center")

choice="$(printf '%s\n' "${menu[@]}" | rofi -dmenu -i -no-custom -p "󰕾 Audio" -mesg "$header" -theme "$THEME" || true)"
[ -n "$choice" ] || exit 0

case "$choice" in
    "󰝝  Volume +10%")
        if command -v volume-notify >/dev/null 2>&1; then
            volume-notify up; volume-notify up
        else
            wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 10%+
        fi
        exec "$0" "${@}"
        ;;
    "󰝞  Volume -10%")
        if command -v volume-notify >/dev/null 2>&1; then
            volume-notify down; volume-notify down
        else
            wpctl set-volume @DEFAULT_AUDIO_SINK@ 10%-
        fi
        exec "$0" "${@}"
        ;;
    "󰝟  Toggle Output Mute")
        if command -v volume-notify >/dev/null 2>&1; then
            volume-notify mute
        else
            wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle
        fi
        exec "$0" "${@}"
        ;;
    "󰍭  Toggle Mic Mute"*)
        wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle
        notify-send -u low "Microphone" "Mic is now $(get_mic_status)"
        exec "$0" "${@}"
        ;;
    "←  Back to Control Center")
        exec "$APPLET_DIR/rofi-control-center.sh"
        ;;
    *)
        target_id="${SINK_MAP[$choice]:-}"
        if [ -n "$target_id" ]; then
            wpctl set-default "$target_id"
            notify-send -u low "Audio Output" "Switched to ${choice#?  }"
        fi
        ;;
esac
