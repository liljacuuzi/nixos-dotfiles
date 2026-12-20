#!/usr/bin/env bash
set -e

# ==============================================================================
# Shared session-aware live reload & Umbriel -> oxwm state sync.
#
# Invoked by Noctalia hooks (wallpaper_changed / colors_changed /
# theme_mode_changed) inside Umbriel and by scripts/theme-switch.sh outside
# Umbriel (oxwm / X11 / headless).
#
# Resolution order:
#   WALLPAPER: --wallpaper -> $NOCTALIA_WALLPAPER_PATH -> $CACHE_DIR/wallpaper
#   MODE:      --mode      -> $NOCTALIA_THEME_MODE      -> $CACHE_DIR/mode -> dark
#   SCHEME:    --scheme    -> `noctalia msg color-scheme-get` (wallpaper source,
#                             only when Wayland + noctalia running)
#                             -> $CACHE_DIR/scheme -> faithful
#
# THEME_RELOAD_DRY_SYSTEM=1 skips the /var/cache system updates, pkill signals,
# and oxwm-rgb-sync (used by the isolated test suite).
# ==============================================================================

usage() {
    echo "Usage: $(basename "$0") [--mode <dark|light>] [--wallpaper <path>] [--scheme <name>]"
    echo ""
    echo "Persists the active theme state to ~/.cache/matugen and runs all live"
    echo "reload sequences across Wayland & X11 sessions."
}

MODE_OPT=""
WALLPAPER_OPT=""
SCHEME_OPT=""

while [ "$#" -gt 0 ]; do
    case "$1" in
        --mode)
            if [ -z "${2:-}" ]; then
                echo "Error: --mode requires a mode argument (dark|light)." >&2
                exit 1
            fi
            MODE_OPT="$2"
            shift 2
            ;;
        --wallpaper)
            if [ -z "${2:-}" ]; then
                echo "Error: --wallpaper requires a path argument." >&2
                exit 1
            fi
            WALLPAPER_OPT="$2"
            shift 2
            ;;
        --scheme)
            if [ -z "${2:-}" ]; then
                echo "Error: --scheme requires a scheme name argument." >&2
                exit 1
            fi
            SCHEME_OPT="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Error: Unknown argument '$1'." >&2
            usage >&2
            exit 1
            ;;
    esac
done

CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/matugen"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
DRY_SYSTEM="${THEME_RELOAD_DRY_SYSTEM:-0}"

mkdir -p "$CACHE_DIR"

trim() {
    printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

# ------------------------------------------------------------------------------
# Resolve WALLPAPER / MODE / SCHEME
# ------------------------------------------------------------------------------
WALLPAPER="$WALLPAPER_OPT"
[ -n "$WALLPAPER" ] || WALLPAPER="${NOCTALIA_WALLPAPER_PATH:-}"
WALLPAPER="${WALLPAPER/#\~/$HOME}"
WALLPAPER="$(trim "$WALLPAPER")"
if [ -z "$WALLPAPER" ] && [ -f "$CACHE_DIR/wallpaper" ]; then
    WALLPAPER="$(trim "$(cat "$CACHE_DIR/wallpaper")")"
fi

MODE="$(trim "$MODE_OPT")"
[ -n "$MODE" ] || MODE="$(trim "${NOCTALIA_THEME_MODE:-}")"
MODE="$(printf '%s' "$MODE" | tr '[:upper:]' '[:lower:]')"
if [ -z "$MODE" ] && [ -f "$CACHE_DIR/mode" ]; then
    MODE="$(trim "$(cat "$CACHE_DIR/mode")")"
    MODE="$(printf '%s' "$MODE" | tr '[:upper:]' '[:lower:]')"
fi
[ -n "$MODE" ] || MODE="dark"
if [ "$MODE" != "dark" ] && [ "$MODE" != "light" ]; then
    echo "Error: Invalid mode '$MODE' (expected dark|light)." >&2
    exit 1
fi

SCHEME="$SCHEME_OPT"
if [ -z "$SCHEME" ] && [ -n "${WAYLAND_DISPLAY:-}" ] && pgrep -x noctalia >/dev/null 2>&1; then
    # `noctalia msg color-scheme-get` prints "<source> <name>" (builtin,
    # wallpaper, community, or custom). Only the wallpaper generator scheme
    # maps to a Noctalia scheme name we persist.
    cs="$(noctalia msg color-scheme-get 2>/dev/null || true)"
    cs_source="$(printf '%s' "$cs" | awk '{print $1}')"
    cs_name="$(printf '%s' "$cs" | awk '{print $2}')"
    if [ "$cs_source" = "wallpaper" ] && [ -n "$cs_name" ]; then
        SCHEME="$cs_name"
    fi
fi
if [ -z "$SCHEME" ] && [ -f "$CACHE_DIR/scheme" ]; then
    SCHEME="$(trim "$(cat "$CACHE_DIR/scheme")")"
fi
[ -n "$SCHEME" ] || SCHEME="faithful"

# ------------------------------------------------------------------------------
# Persist state files (Umbriel -> oxwm sync)
# ------------------------------------------------------------------------------
if [ -n "$WALLPAPER" ]; then
    printf '%s' "$WALLPAPER" > "$CACHE_DIR/wallpaper"
    if [ -f "$WALLPAPER" ]; then
        tmp_home_wall="$CACHE_DIR/.homepage-wallpaper.tmp.$$"
        if cp -f "$WALLPAPER" "$tmp_home_wall" 2>/dev/null; then
            mv -f "$tmp_home_wall" "$CACHE_DIR/homepage-wallpaper" 2>/dev/null || rm -f "$tmp_home_wall"
        fi
    fi
fi
printf '%s' "$MODE" > "$CACHE_DIR/mode"
printf '%s' "$SCHEME" > "$CACHE_DIR/scheme"

# ------------------------------------------------------------------------------
# GTK base CSS: Adwaita contained base per mode
# ------------------------------------------------------------------------------
if [ "$MODE" = "dark" ]; then
    cat > "$CACHE_DIR/gtk-base.css" <<'EOF'
@import url("resource:///org/gtk/libgtk/theme/Adwaita/gtk-contained-dark.css");
EOF
else
    cat > "$CACHE_DIR/gtk-base.css" <<'EOF'
@import url("resource:///org/gtk/libgtk/theme/Adwaita/gtk-contained.css");
EOF
fi

PREFER_DARK=0
[ "$MODE" = "dark" ] && PREFER_DARK=1

for ver in gtk-3.0 gtk-4.0; do
    ini="$CONFIG_DIR/$ver/settings.ini"
    mkdir -p "$CONFIG_DIR/$ver"
    if [ ! -f "$ini" ]; then
        printf '[Settings]\n' > "$ini"
    fi
    if grep -q '^[[:space:]]*gtk-application-prefer-dark-theme[[:space:]]*=' "$ini"; then
        sed -i "s/^[[:space:]]*gtk-application-prefer-dark-theme[[:space:]]*=.*/gtk-application-prefer-dark-theme = $PREFER_DARK/" "$ini"
    else
        printf 'gtk-application-prefer-dark-theme = %s\n' "$PREFER_DARK" >> "$ini"
    fi
done

# ------------------------------------------------------------------------------
# System-level updates (SilentSDDM, Chrome policy, terminals, RGB)
# ------------------------------------------------------------------------------
if [ "$DRY_SYSTEM" != "1" ]; then
    echo "==> Updating SilentSDDM theme..."
    SDDM_MATUGEN_DIR="/var/cache/matugen-sddm"
    if [ -d "$SDDM_MATUGEN_DIR" ] && [ -w "$SDDM_MATUGEN_DIR" ]; then
        if [ -f "$CACHE_DIR/silent.conf" ]; then
            tmp_sddm="$SDDM_MATUGEN_DIR/.silent.conf.tmp.$$"
            if cp -f "$CACHE_DIR/silent.conf" "$tmp_sddm" 2>/dev/null; then
                chmod 644 "$tmp_sddm" 2>/dev/null || true
                mv -f "$tmp_sddm" "$SDDM_MATUGEN_DIR/silent.conf" 2>/dev/null || rm -f "$tmp_sddm"
            fi
        fi
        if [ -n "$WALLPAPER" ] && [ -f "$WALLPAPER" ]; then
            tmp_sddm_wall="$SDDM_MATUGEN_DIR/.wallpaper.png.tmp.$$"
            if cp -f "$WALLPAPER" "$tmp_sddm_wall" 2>/dev/null; then
                chmod 644 "$tmp_sddm_wall" 2>/dev/null || true
                mv -f "$tmp_sddm_wall" "$SDDM_MATUGEN_DIR/wallpaper.png" 2>/dev/null || rm -f "$tmp_sddm_wall"
            fi
        fi
    fi

    echo "==> Updating Google Chrome..."
    CHROME_POLICY_DIR="/var/cache/matugen-chrome"
    if [ -d "$CHROME_POLICY_DIR" ] && [ -w "$CHROME_POLICY_DIR" ] && [ -f "$CACHE_DIR/chrome-policy.json" ]; then
        tmp_policy="$CHROME_POLICY_DIR/.matugen.json.tmp.$$"
        if cp -f "$CACHE_DIR/chrome-policy.json" "$tmp_policy" 2>/dev/null; then
            chmod 644 "$tmp_policy" 2>/dev/null || true
            mv -f "$tmp_policy" "$CHROME_POLICY_DIR/matugen.json" 2>/dev/null || rm -f "$tmp_policy"
        fi
    fi

    echo "==> Updating st terminals..."
    if [ -f "$CACHE_DIR/sequences" ]; then
        for tty in /dev/pts/[0-9]*; do
            if [ -w "$tty" ]; then
                cat "$CACHE_DIR/sequences" > "$tty" 2>/dev/null || true
            fi
        done
    fi
    pkill -USR1 -x st 2>/dev/null || true

    echo "==> Updating keyboard RGB..."
    if command -v oxwm-rgb-sync >/dev/null 2>&1; then
        oxwm-rgb-sync sync >/dev/null 2>&1 || true
    fi
fi

echo "==> Updating tmux..."
if command -v tmux >/dev/null 2>&1 && [ -f "$CACHE_DIR/tmux-colors.conf" ] && tmux list-sessions >/dev/null 2>&1; then
    tmux source-file "$CACHE_DIR/tmux-colors.conf" 2>/dev/null || true
fi

echo "==> Updating btop..."
if [ "$DRY_SYSTEM" != "1" ]; then
    pkill -USR2 -x btop 2>/dev/null || pkill -USR2 -x ".btop-wrapped" 2>/dev/null || true
fi

echo "==> Updating bat..."
if command -v bat >/dev/null 2>&1; then
    bat cache --build >/dev/null 2>&1 || true
fi

echo "==> Updating running Neovim instances..."
if [ "$DRY_SYSTEM" != "1" ]; then
    pkill -USR1 -x nvim 2>/dev/null || pkill -USR1 -x ".nvim-wrapped" 2>/dev/null || true
fi

echo "==> Updating running Yazi instances..."
YAZI_PID_DIR="${XDG_RUNTIME_DIR:-/tmp}/yazi-matugen"
if [ -d "$YAZI_PID_DIR" ]; then
    for pidfile in "$YAZI_PID_DIR"/*; do
        [ -e "$pidfile" ] || continue
        ypid="$(basename "$pidfile")"
        if kill -0 "$ypid" 2>/dev/null; then
            kill -USR1 "$ypid" 2>/dev/null || true
        else
            rm -f "$pidfile"
        fi
    done
fi

echo "==> Updating Anki..."
touch "$CACHE_DIR/anki-reload" 2>/dev/null || true

# ------------------------------------------------------------------------------
# X11-only reloads (STRICTLY guarded: never run when Wayland is active)
# ------------------------------------------------------------------------------
if [ -z "${WAYLAND_DISPLAY:-}" ] && [ -n "${DISPLAY:-}" ]; then
    echo "==> Updating Xresources database..."
    if command -v xrdb >/dev/null 2>&1 && [ -f "$CACHE_DIR/colors.Xresources" ]; then
        xrdb -merge "$CACHE_DIR/colors.Xresources" 2>/dev/null || true
    fi

    echo "==> Updating dunst..."
    if pgrep -x dunst >/dev/null 2>&1 || pgrep -x .dunst-wrapped >/dev/null 2>&1; then
        if command -v dunstctl >/dev/null 2>&1; then
            dunstctl reload 2>/dev/null || true
        fi
    elif command -v dunst >/dev/null 2>&1; then
        if [ -f "$CACHE_DIR/dunstrc" ]; then
            dunst -config "$CACHE_DIR/dunstrc" >/dev/null 2>&1 &
        else
            dunst >/dev/null 2>&1 &
        fi
    fi

    echo "==> Hot-reloading oxwm..."
    if command -v xdotool >/dev/null 2>&1; then
        xdotool key super+shift+r 2>/dev/null || true
    fi

    echo "==> Updating PCManFM-Qt..."
    pcmanfm_running() {
        pgrep -x "pcmanfm-qt" >/dev/null 2>&1 || pgrep -x ".pcmanfm-qt-wra" >/dev/null 2>&1
    }
    PCMANFM_BIN="/etc/profiles/per-user/${USER:-$(id -un)}/bin/pcmanfm-qt"
    [ -x "$PCMANFM_BIN" ] || PCMANFM_BIN="$(command -v pcmanfm-qt 2>/dev/null || true)"

    if [ -n "$PCMANFM_BIN" ] && [ -x "$PCMANFM_BIN" ] && pcmanfm_running; then
        PCMANFM_MODE=""
        PCMANFM_ARGS="$(ps -eo comm=,args= 2>/dev/null | awk '$1 == "pcmanfm-qt" || $1 == ".pcmanfm-qt-wra" { $1=""; print }')"
        case "$PCMANFM_ARGS" in
            *--desktop*) PCMANFM_MODE="--desktop" ;;
            *--daemon-mode*|*" -d"*) PCMANFM_MODE="-d" ;;
        esac

        "$PCMANFM_BIN" -q 2>/dev/null || true
        for _ in $(seq 1 20); do
            if ! pcmanfm_running; then
                break
            fi
            sleep 0.05
        done
        if pcmanfm_running; then
            pkill -TERM -x "pcmanfm-qt" 2>/dev/null || true
            pkill -TERM -x ".pcmanfm-qt-wra" 2>/dev/null || true
            sleep 0.1
        fi

        if [ -n "$PCMANFM_MODE" ]; then
            setsid "$PCMANFM_BIN" "$PCMANFM_MODE" >/dev/null 2>&1 &
        else
            setsid "$PCMANFM_BIN" >/dev/null 2>&1 &
        fi
    fi

    echo "==> Updating GTK apps..."
    XSETTINGS_CONF="$CONFIG_DIR/xsettingsd/xsettingsd.conf"
    # Toggle between matugen-a and matugen-b so GTK detects a theme change and reloads CSS live
    if [ -f "$XSETTINGS_CONF" ] && grep -q 'Net/ThemeName "matugen-a"' "$XSETTINGS_CONF"; then
        NEXT_THEME="matugen-b"
    else
        NEXT_THEME="matugen-a"
    fi

    mkdir -p "$CONFIG_DIR/xsettingsd"
    cat << EOF > "$XSETTINGS_CONF"
Net/ThemeName "$NEXT_THEME"
Net/IconThemeName "Papirus-Dark"
Gtk/FontName "Inter 10"
Gtk/CursorThemeName "Bibata-Modern-Classic"
Gtk/CursorThemeSize 24
Xft/DPI 147456
EOF

    if [ "$DRY_SYSTEM" != "1" ]; then
        pkill -HUP -x xsettingsd 2>/dev/null || true
    fi

    if command -v gsettings >/dev/null 2>&1; then
        gsettings set org.gnome.desktop.interface gtk-theme "$NEXT_THEME" 2>/dev/null || true
        gsettings set org.gnome.desktop.interface color-scheme "prefer-$MODE" 2>/dev/null || true
    fi

    for ver in gtk-3.0 gtk-4.0; do
        if [ -f "$CONFIG_DIR/$ver/settings.ini" ]; then
            sed -i "s/^[[:space:]]*gtk-theme-name[[:space:]]*=.*/gtk-theme-name = $NEXT_THEME/" "$CONFIG_DIR/$ver/settings.ini" 2>/dev/null || true
        fi
    done
fi

echo "==> Theme reload complete! (mode=$MODE, scheme=$SCHEME)"
