#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.nix-profile/bin:/etc/profiles/per-user/$USER/bin:/run/current-system/sw/bin:$PATH"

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

status=""
title=""
artist=""

wnp_ytm_id=""
if command -v wnpcli >/dev/null 2>&1; then
    wnp_ytm_id="$(find_wnp_ytm_player || true)"
fi

if [ -n "$wnp_ytm_id" ]; then
    raw_state="$(wnpcli -p "$wnp_ytm_id" metadata state 2>/dev/null || true)"
    case "${raw_state,,}" in
        playing) status="Playing" ;;
        paused)  status="Paused" ;;
        *)       status="Stopped" ;;
    esac
    title="$(wnpcli -p "$wnp_ytm_id" metadata title 2>/dev/null || true)"
    artist="$(wnpcli -p "$wnp_ytm_id" metadata artist 2>/dev/null || true)"
else
    p_name="$(playerctl metadata --format '{{playerName}}' 2>/dev/null || true)"
    p_url="$(playerctl metadata --format '{{xesam:url}}' 2>/dev/null || true)"
    if [[ "$p_name" != firefox* || "$p_url" == https://music.youtube.com/* ]]; then
        status="$(playerctl status 2>/dev/null || true)"
        title="$(playerctl metadata title 2>/dev/null || true)"
        artist="$(playerctl metadata artist 2>/dev/null || true)"
    fi
fi

if [ -z "$status" ] || [ "$status" = "Stopped" ] || [ -z "$title" ]; then
    printf '󰎈\n'
    exit 0
fi

if [ "$status" = "Paused" ]; then
    icon="󰏤"
    text="$title"
else
    icon="󰎈"
    if [ -n "$artist" ]; then
        text="${title} - ${artist}"
    else
        text="$title"
    fi
fi

max_len=28
if [ "${#text}" -gt "$max_len" ]; then
    text="${text:0:$((max_len - 1))}…"
fi

printf '%s %s\n' "$icon" "$text"
