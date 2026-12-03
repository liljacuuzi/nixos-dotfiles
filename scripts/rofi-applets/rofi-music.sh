#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.nix-profile/bin:/etc/profiles/per-user/$USER/bin:/run/current-system/sw/bin:$PATH"
APPLET_DIR="$HOME/nixos-dotfiles/scripts/rofi-applets"
THEME="$HOME/.config/rofi/applets/themes/popover-list.rasi"
FROM_HUB=0
[ "${1:-}" = "--from-hub" ] && FROM_HUB=1

truncate_str() {
    local s="$1" max="$2"
    if [ "${#s}" -gt "$max" ]; then
        printf '%s…' "${s:0:$((max - 1))}"
    else
        printf '%s' "$s"
    fi
}

find_wnp_ytm_player() {
    local idx plat name
    for idx in 0 1 2 3 4 5 6 7; do
        plat="$(wnpcli -p "$idx" metadata platform 2>/dev/null || true)"
        if [ "$plat" = "web" ]; then
            name="$(wnpcli -p "$idx" metadata name 2>/dev/null || true)"
            if [ "$name" = "YouTube Music" ]; then
                printf '%s\n' "$idx"
                return 0
            fi
        fi
    done
    return 1
}

wnp_ytm_id=""
if command -v wnpcli >/dev/null 2>&1; then
    wnp_ytm_id="$(find_wnp_ytm_player || true)"
fi

status=""
title=""
artist=""
player=""
loop_state=""
shuffle_state=""

if [ -n "$wnp_ytm_id" ]; then
    raw_state="$(wnpcli -p "$wnp_ytm_id" metadata state 2>/dev/null || true)"
    case "${raw_state,,}" in
        playing) status="Playing" ;;
        paused)  status="Paused" ;;
        *)       status="Stopped" ;;
    esac
    title="$(wnpcli -p "$wnp_ytm_id" metadata title 2>/dev/null || true)"
    artist="$(wnpcli -p "$wnp_ytm_id" metadata artist 2>/dev/null || true)"
    player="YouTube Music"

    wnp_rep="$(wnpcli -p "$wnp_ytm_id" metadata repeat 2>/dev/null || true)"
    case "${wnp_rep,,}" in
        none) loop_state="Off" ;;
        all)  loop_state="All" ;;
        one)  loop_state="One" ;;
    esac

    wnp_shuf="$(wnpcli -p "$wnp_ytm_id" metadata shuffle 2>/dev/null || true)"
    case "${wnp_shuf,,}" in
        1|true)  shuffle_state="On" ;;
        0|false) shuffle_state="Off" ;;
    esac
else
    p_name="$(playerctl metadata --format '{{playerName}}' 2>/dev/null || true)"
    p_url="$(playerctl metadata --format '{{xesam:url}}' 2>/dev/null || true)"
    # Ignore regular youtube.com / non-YTM Firefox tabs
    if [[ "$p_name" != firefox* || "$p_url" == https://music.youtube.com/* ]]; then
        status="$(playerctl status 2>/dev/null || true)"
        title="$(playerctl metadata title 2>/dev/null || true)"
        artist="$(playerctl metadata artist 2>/dev/null || true)"
        player="$p_name"
        loop_state="$(playerctl loop 2>/dev/null || true)"
        shuffle_state="$(playerctl shuffle 2>/dev/null || true)"
    fi
fi

if [ -n "$status" ] && [ -n "$title" ]; then
    short_title="$(truncate_str "$title" 32)"
    short_artist="$(truncate_str "$artist" 22)"
    case "$status" in
        Playing) state_icon="󰐊" ;;
        Paused)  state_icon="󰏤" ;;
        *)       state_icon="󰓛" ;;
    esac
    if [ -n "$short_artist" ]; then
        header="${state_icon} ${short_title} — ${short_artist}"
    else
        header="${state_icon} ${short_title}"
    fi
    [ -n "$player" ] && header="${header}  ·  ${player}"
else
    header="󰎈 No active media"
fi

menu=()
if [ "$status" = "Playing" ]; then
    menu+=("󰏤  Pause")
else
    menu+=("󰐊  Play")
fi
menu+=("󰒭  Next Track")
menu+=("󰒮  Previous Track")
if [ -n "$loop_state" ]; then
    menu+=("󰑖  Loop (${loop_state})")
else
    menu+=("󰑖  Loop (N/A on ${player:-player})")
fi
if [ -n "$shuffle_state" ]; then
    menu+=("󰒟  Shuffle (${shuffle_state})")
else
    menu+=("󰒟  Shuffle (N/A on ${player:-player})")
fi
menu+=("󰓛  Stop")
menu+=("󰖟  Focus Firefox")
menu+=("󰕾  Audio & Volume")
[ "$FROM_HUB" -eq 1 ] && menu+=("←  Back to Control Center")

choice="$(printf '%s\n' "${menu[@]}" | rofi -dmenu -i -no-custom -p "󰎈 Media" -mesg "$header" -theme "$THEME" || true)"
[ -n "$choice" ] || exit 0

case "$choice" in
    "󰏤  Pause"|"󰐊  Play")
        media-notify play-pause 2>/dev/null || true
        sleep 0.25
        exec "$0" "${@}"
        ;;
    "󰒭  Next Track")
        media-notify next 2>/dev/null || true
        sleep 0.35
        exec "$0" "${@}"
        ;;
    "󰒮  Previous Track")
        media-notify prev 2>/dev/null || true
        sleep 0.35
        exec "$0" "${@}"
        ;;
    "󰑖  Loop"*)
        media-notify loop 2>/dev/null || true
        sleep 0.15
        exec "$0" "${@}"
        ;;
    "󰒟  Shuffle"*)
        media-notify shuffle 2>/dev/null || true
        sleep 0.25
        exec "$0" "${@}"
        ;;
    "󰓛  Stop")
        media-notify stop 2>/dev/null || true
        ;;
    "󰖟  Focus Firefox")
        if [ -x /run/current-system/sw/bin/oxwm-focus-firefox ]; then
            /run/current-system/sw/bin/oxwm-focus-firefox
        fi
        ;;
    "󰕾  Audio & Volume")
        if [ "$FROM_HUB" -eq 1 ]; then
            exec "$APPLET_DIR/rofi-audio.sh" --from-hub
        else
            exec "$APPLET_DIR/rofi-audio.sh"
        fi
        ;;
    "←  Back to Control Center")
        exec "$APPLET_DIR/rofi-control-center.sh"
        ;;
esac
