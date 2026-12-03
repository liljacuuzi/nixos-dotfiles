#!/usr/bin/env bash
set -euo pipefail

CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/oxwm-weather"
LOC_CACHE="$CACHE_DIR/location.json"
STATUS_CACHE="$CACHE_DIR/status.txt"
TTL_SECONDS=900 # 15 minutes

mkdir -p "$CACHE_DIR"

is_fresh() {
    local file="$1"
    [ -s "$file" ] || return 1
    local mtime now
    mtime="$(stat -c %Y "$file" 2>/dev/null || echo 0)"
    now="$(date +%s)"
    (( now - mtime < TTL_SECONDS ))
}

fetch_location() {
    local json
    json="$(curl -fsS --connect-timeout 4 --max-time 6 https://ipinfo.io/json 2>/dev/null || true)"
    if [ -n "$json" ] && jq -e '.loc | type == "string" and test("^-?[0-9.]+,-?[0-9.]+$")' >/dev/null 2>&1 <<< "$json"; then
        printf '%s\n' "$json" > "$LOC_CACHE.tmp" && mv -f "$LOC_CACHE.tmp" "$LOC_CACHE"
        return 0
    fi

    # Lightweight fallback using ipinfo.io/loc directly
    local loc
    loc="$(curl -fsS --connect-timeout 4 --max-time 6 https://ipinfo.io/loc 2>/dev/null | tr -d '[:space:]' || true)"
    if [[ "$loc" =~ ^-?[0-9.]+,-?[0-9.]+$ ]]; then
        jq -cn --arg loc "$loc" '{loc: $loc}' > "$LOC_CACHE.tmp" && mv -f "$LOC_CACHE.tmp" "$LOC_CACHE"
        return 0
    fi

    return 1
}

ensure_location() {
    if ! is_fresh "$LOC_CACHE"; then
        fetch_location || [ -s "$LOC_CACHE" ]
    fi
}

open_accuweather() {
    local url="https://www.accuweather.com/"
    if ensure_location && [ -s "$LOC_CACHE" ]; then
        local query encoded
        query="$(jq -r '
            ([.city, .region, .country] | map(select(. != null and . != "")) | join(", ")) as $place
            | if ($place | length) > 0 then $place else (.loc // "") end
        ' "$LOC_CACHE" 2>/dev/null || true)"
        if [ -n "$query" ]; then
            encoded="$(jq -rn --arg q "$query" '$q | @uri')"
            url="https://www.accuweather.com/en/search-locations?query=${encoded}"
        fi
    fi

    if command -v firefox >/dev/null 2>&1; then
        nohup firefox --new-tab "$url" >/dev/null 2>&1 &
    else
        nohup xdg-open "$url" >/dev/null 2>&1 &
    fi

    if command -v oxwm-focus-firefox >/dev/null 2>&1; then
        nohup oxwm-focus-firefox >/dev/null 2>&1 &
    fi
}

print_weather() {
    if is_fresh "$STATUS_CACHE"; then
        cat "$STATUS_CACHE"
        return 0
    fi

    if ensure_location && [ -s "$LOC_CACHE" ]; then
        local loc lat lon out
        loc="$(jq -r '.loc // empty' "$LOC_CACHE" 2>/dev/null || true)"
        lat="${loc%%,*}"
        lon="${loc##*,}"

        if [ -n "$lat" ] && [ -n "$lon" ] && [ "$lat" != "$loc" ]; then
            local gem_weather uv_weather
            # Pin ECCC's Canadian GEM model (HRDPS/RDPS/GDPS) for temperature, feels-like & sun times;
            # GEM does not publish UV index, so fetch current UV from Open-Meteo's default model.
            gem_weather="$(curl -fsS --connect-timeout 4 --max-time 8 \
                "https://api.open-meteo.com/v1/forecast?latitude=${lat}&longitude=${lon}&models=gem_seamless&current=temperature_2m,apparent_temperature&daily=sunrise,sunset&timezone=auto&forecast_days=1" \
                2>/dev/null || true)"
            uv_weather="$(curl -fsS --connect-timeout 4 --max-time 8 \
                "https://api.open-meteo.com/v1/forecast?latitude=${lat}&longitude=${lon}&current=uv_index&timezone=auto&forecast_days=1" \
                2>/dev/null || true)"

            if [ -n "$gem_weather" ] && [ -n "$uv_weather" ]; then
                out="$(jq -rn --argjson gem "$gem_weather" --argjson uv "$uv_weather" '
                    select(
                        $gem.current.temperature_2m != null and
                        $gem.current.apparent_temperature != null and
                        $uv.current.uv_index != null and
                        $gem.daily.sunrise[0] != null and
                        $gem.daily.sunset[0] != null
                    )
                    | "\($gem.current.apparent_temperature | round)° \($uv.current.uv_index | round) \($gem.daily.sunrise[0] | split("T")[1]) \($gem.daily.sunset[0] | split("T")[1])"
                ' 2>/dev/null || true)"

                if [ -n "$out" ]; then
                    printf '%s\n' "$out" > "$STATUS_CACHE.tmp" && mv -f "$STATUS_CACHE.tmp" "$STATUS_CACHE"
                    printf '%s\n' "$out"
                    return 0
                fi
            fi
        fi
    fi

    # Fallback to last known reading if available, otherwise placeholder
    if [ -s "$STATUS_CACHE" ]; then
        cat "$STATUS_CACHE"
    else
        printf -- '--(--)° -- --:-- --:--\n'
    fi
}

case "${1:-}" in
    --open|open)
        open_accuweather
        ;;
    *)
        print_weather
        ;;
esac
