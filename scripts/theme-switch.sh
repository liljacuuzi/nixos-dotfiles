#!/usr/bin/env bash
set -e

# ==============================================================================
# Unified theme switch on top of Noctalia's native palette/template engine.
#
# Inside Umbriel (Wayland + noctalia running) it delegates to `noctalia msg`
# (Noctalia hooks then invoke scripts/theme-reload.sh). Outside Umbriel (oxwm /
# X11 / headless) it renders templates via the `noctalia theme` CLI, syncs
# ~/.local/state/noctalia/settings.toml (XDG_STATE_HOME, Noctalia's real
# runtime sidecar) for the reverse Umbriel direction, and runs
# scripts/theme-reload.sh for all live reload sequences.
#
# Usage:
#   themeswitch [/path/to/wallpaper.png] [-t|--type <scheme>]
#               [--dark|--light|--mode <dark|light>] [--restore]
#   echo /path/to/wallpaper.png | themeswitch [-t <scheme>]
#
# Noctalia wallpaper schemes: faithful, m3-content, m3-tonal-spot,
# m3-fruit-salad, m3-rainbow, m3-monochrome, vibrant, soft, dysfunctional, muted
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/matugen"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}"
CLI_TEMPLATES_TOML="${CLI_TEMPLATES_TOML:-${XDG_DATA_HOME:-$HOME/.local/share}/noctalia/cli-templates.toml}"
DEFAULT_WALLPAPER="$REPO_DIR/walls/tokyo-text.png"

trim() {
    printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

usage() {
    echo "Usage: $(basename "$0") [/path/to/wallpaper.png] [-t|--type <scheme>] [--dark|--light|--mode <dark|light>] [--restore]"
    echo "   or: echo /path/to/wallpaper.png | $(basename "$0")"
    echo ""
    echo "  -t, --type <scheme>   Noctalia wallpaper scheme (faithful, m3-content,"
    echo "                        m3-tonal-spot, m3-fruit-salad, m3-rainbow,"
    echo "                        m3-monochrome, vibrant, soft, dysfunctional, muted)"
    echo "  --dark                Force dark mode"
    echo "  --light               Force light mode"
    echo "  --mode <dark|light>   Force theme mode explicitly"
    echo "  --restore             Re-apply the cached/active wallpaper"
}

SCHEME=""
SCHEME_GIVEN=0
MODE=""
MODE_GIVEN=0
RESTORE=0
INPUT=""

while [ "$#" -gt 0 ]; do
    case "$1" in
        -t|--type)
            if [ -z "${2:-}" ]; then
                echo "Error: $1 requires a Noctalia scheme type argument." >&2
                exit 1
            fi
            SCHEME="$2"
            SCHEME_GIVEN=1
            shift 2
            ;;
        --dark)
            MODE="dark"
            MODE_GIVEN=1
            shift
            ;;
        --light)
            MODE="light"
            MODE_GIVEN=1
            shift
            ;;
        --mode)
            if [ -z "${2:-}" ]; then
                echo "Error: --mode requires a mode argument (dark|light)." >&2
                exit 1
            fi
            MODE="$2"
            MODE_GIVEN=1
            shift 2
            ;;
        --restore)
            RESTORE=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            INPUT="$1"
            shift
            ;;
    esac
done

# Stdin pipe support (e.g. `echo /path/to/wall.png | themeswitch`)
if [ -z "$INPUT" ] && [ "$RESTORE" -eq 0 ] && [ ! -t 0 ]; then
    read -r INPUT || true
fi

# Expand tilde ~ and trim whitespace without touching valid paths unnecessarily
INPUT="${INPUT/#\~/$HOME}"
INPUT="$(trim "$INPUT")"

# Default mode: explicit flag -> existing cached mode -> dark
if [ -z "$MODE" ]; then
    if [ -f "$CACHE_DIR/mode" ]; then
        MODE="$(trim "$(cat "$CACHE_DIR/mode")")"
    fi
fi
MODE="$(printf '%s' "$MODE" | tr '[:upper:]' '[:lower:]')"
[ -n "$MODE" ] || MODE="dark"
if [ "$MODE" != "dark" ] && [ "$MODE" != "light" ]; then
    echo "Error: Invalid mode '$MODE' (expected dark|light)." >&2
    exit 1
fi

# Default scheme: -t flag -> existing cached scheme -> m3-tonal-spot
if [ -z "$SCHEME" ] && [ -f "$CACHE_DIR/scheme" ]; then
    SCHEME="$(trim "$(cat "$CACHE_DIR/scheme")")"
fi
[ -n "$SCHEME" ] || SCHEME="m3-tonal-spot"

# Resolve wallpaper: positional/stdin -> cached wallpaper -> repo default
ACTIVE_WALL=""
if [ -f "$CACHE_DIR/wallpaper" ]; then
    ACTIVE_WALL="$(trim "$(cat "$CACHE_DIR/wallpaper")")"
fi
WALLPAPER="${INPUT:-${ACTIVE_WALL:-$DEFAULT_WALLPAPER}}"

# ==============================================================================
# Inside Umbriel: delegate to Noctalia IPC (hooks invoke theme-reload.sh)
# ==============================================================================
if [ -n "${WAYLAND_DISPLAY:-}" ] && pgrep -x noctalia >/dev/null 2>&1; then
    if [ "$SCHEME_GIVEN" -eq 1 ]; then
        noctalia msg color-scheme-set wallpaper "$SCHEME"
    fi
    if [ "$MODE_GIVEN" -eq 1 ]; then
        noctalia msg theme-mode-set "$MODE"
    fi
    if [ -n "$INPUT" ] || [ "$RESTORE" -eq 1 ]; then
        noctalia msg wallpaper-set "$WALLPAPER"
    fi
    exit 0
fi

# ==============================================================================
# Outside Umbriel (oxwm / X11 / headless): render via the noctalia theme CLI
# ==============================================================================
if ! command -v noctalia >/dev/null 2>&1; then
    echo "Error: 'noctalia' CLI not found on PATH." >&2
    exit 1
fi

if [ ! -f "$WALLPAPER" ]; then
    echo "Error: File '$WALLPAPER' not found." >&2
    usage >&2
    exit 1
fi

mkdir -p "$CACHE_DIR"

THEME_ARGS=("$WALLPAPER" --scheme "$SCHEME" "--$MODE" --default-mode "$MODE" --terminal-colors standard)
if [ "$MODE" = "dark" ]; then
    THEME_ARGS+=(--pure-black)
fi

echo "==> Rendering Noctalia built-in templates..."
noctalia theme "${THEME_ARGS[@]}" --builtin-config

if [ -f "$CLI_TEMPLATES_TOML" ]; then
    echo "==> Rendering custom templates from $CLI_TEMPLATES_TOML..."
    noctalia theme "${THEME_ARGS[@]}" -c "$CLI_TEMPLATES_TOML"
else
    echo "Warning: CLI template config '$CLI_TEMPLATES_TOML' not found; skipping custom templates." >&2
fi

# Persist cache state (oxwm side; Noctalia reads these in Umbriel)
printf '%s' "$WALLPAPER" > "$CACHE_DIR/wallpaper"
printf '%s' "$SCHEME" > "$CACHE_DIR/scheme"
printf '%s' "$MODE" > "$CACHE_DIR/mode"

# ------------------------------------------------------------------------------
# Safely create or patch ~/.local/state/noctalia/settings.toml (XDG_STATE_HOME;
# oxwm -> Umbriel sync) while preserving every other section, comment, and key
# verbatim. Updates path under [wallpaper.default], [wallpaper.last], and any
# [wallpaper.monitors.*] table, plus mode/wallpaper_scheme under [theme].
# ------------------------------------------------------------------------------
SETTINGS_TOML="$STATE_DIR/noctalia/settings.toml"
mkdir -p "$STATE_DIR/noctalia"
touch "$SETTINGS_TOML"

TS_WALLPAPER="$WALLPAPER" TS_MODE="$MODE" TS_SCHEME="$SCHEME" \
awk '
BEGIN {
    wp = ENVIRON["TS_WALLPAPER"]
    md = ENVIRON["TS_MODE"]
    sc = ENVIRON["TS_SCHEME"]
    # Escape backslashes and quotes for TOML basic strings
    gsub(/\\/, "\\\\", wp)
    gsub(/"/, "\\\"", wp)
    npre = 0
    nsec = 0
    nbody = 0
    curhdr = ""
    curname = ""
}

function indent_of(line,    ind) {
    ind = line
    sub(/[^[:space:]].*$/, "", ind)
    return ind
}

function flush_section(    i, l, ind) {
    printf "%s\n", curhdr
    if (curname == "wallpaper.default" || curname == "wallpaper.last" || curname ~ /^wallpaper\.monitors\./) {
        seenp = 0
        for (i = 0; i < nbody; i++) {
            l = body[i]
            if (l ~ /^[[:space:]]*path[[:space:]]*=/) {
                ind = indent_of(l)
                printf "%spath = \"%s\"\n", ind, wp
                seenp = 1
            } else {
                print l
            }
        }
        if (!seenp) printf "path = \"%s\"\n", wp
    } else if (curname == "theme") {
        sees = 0; seem = 0; seesch = 0
        for (i = 0; i < nbody; i++) {
            l = body[i]
            ind = indent_of(l)
            if (l ~ /^[[:space:]]*source[[:space:]]*=/) {
                printf "%ssource = \"wallpaper\"\n", ind
                sees = 1
            } else if (l ~ /^[[:space:]]*mode[[:space:]]*=/) {
                printf "%smode = \"%s\"\n", ind, md
                seem = 1
            } else if (l ~ /^[[:space:]]*wallpaper_scheme[[:space:]]*=/) {
                printf "%swallpaper_scheme = \"%s\"\n", ind, sc
                seesch = 1
            } else {
                print l
            }
        }
        if (!sees) printf "source = \"wallpaper\"\n"
        if (!seem) printf "mode = \"%s\"\n", md
        if (!seesch) printf "wallpaper_scheme = \"%s\"\n", sc
    } else {
        for (i = 0; i < nbody; i++) print body[i]
    }
}

{
    line = $0
    if (line ~ /^[[:space:]]*\[[^]]+\][[:space:]]*$/) {
        if (curhdr != "") flush_section()
        name = line
        sub(/^[[:space:]]*\[/, "", name)
        sub(/\].*$/, "", name)
        gsub(/[[:space:]]/, "", name)
        seen[name] = 1
        curhdr = line
        curname = name
        nbody = 0
        next
    }
    if (curhdr == "") {
        pre[npre++] = line
        next
    }
    body[nbody++] = line
    next
}

END {
    for (i = 0; i < npre; i++) print pre[i]
    if (curhdr != "") flush_section()
    if (!("wallpaper.default" in seen)) {
        printf "[wallpaper.default]\npath = \"%s\"\n", wp
    }
    if (!("theme" in seen)) {
        printf "[theme]\nsource = \"wallpaper\"\nmode = \"%s\"\nwallpaper_scheme = \"%s\"\n", md, sc
    }
}
' "$SETTINGS_TOML" > "$SETTINGS_TOML.tmp"

mv -f "$SETTINGS_TOML.tmp" "$SETTINGS_TOML"

# ------------------------------------------------------------------------------
# X11 wallpaper (only when not running under Wayland)
# ------------------------------------------------------------------------------
if [ -z "${WAYLAND_DISPLAY:-}" ] && [ -n "${DISPLAY:-}" ] && command -v feh >/dev/null 2>&1; then
    feh --bg-scale "$WALLPAPER" 2>/dev/null || true
fi

# ------------------------------------------------------------------------------
# Shared session-aware live reload & state sync
# ------------------------------------------------------------------------------
"$SCRIPT_DIR/theme-reload.sh" --mode "$MODE" --wallpaper "$WALLPAPER" --scheme "$SCHEME"

echo "==> Theme switch complete!"
