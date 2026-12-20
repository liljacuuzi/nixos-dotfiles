#!/usr/bin/env bash
# ==============================================================================
# Isolated red-green test suite for the Noctalia-based theming pipeline:
#   scripts/theme-switch.sh  (Noctalia IPC in Umbriel / `noctalia theme` CLI in oxwm)
#   scripts/theme-reload.sh  (shared session-aware live reload & state sync)
#
# Runs against a fully isolated TMP_HOME so it never touches the live
# ~/.cache/matugen, ~/.config/noctalia/settings.toml, Obsidian vault, or any
# running X11/Wayland daemons. X11-only commands are stubbed and logged so we
# can assert they are (not) invoked per session type.
# ==============================================================================
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
THEME_SWITCH="$SCRIPT_DIR/theme-switch.sh"
THEME_RELOAD="$SCRIPT_DIR/theme-reload.sh"

TMP_HOME="$(mktemp -d)"
trap 'rm -rf "$TMP_HOME"' EXIT

export HOME="$TMP_HOME"
export XDG_CONFIG_HOME="$TMP_HOME/.config"
export XDG_CACHE_HOME="$TMP_HOME/.cache"
export THEME_RELOAD_DRY_SYSTEM=1

PASS=0
FAIL=0

assert_eq() {
    local expected="$1" actual="$2" label="$3"
    if [ "$expected" = "$actual" ]; then
        PASS=$((PASS + 1))
    else
        echo "FAIL [$label]: expected '$expected', got '$actual'" >&2
        FAIL=$((FAIL + 1))
    fi
}

assert_contains() {
    local needle="$1" haystack="$2" label="$3"
    if [[ "$haystack" == *"$needle"* ]]; then
        PASS=$((PASS + 1))
    else
        echo "FAIL [$label]: expected output to contain '$needle', got: $haystack" >&2
        FAIL=$((FAIL + 1))
    fi
}

assert_file() {
    local f="$1" label="$2"
    if [ -s "$f" ]; then
        PASS=$((PASS + 1))
    else
        echo "FAIL [$label]: '$f' missing or empty" >&2
        FAIL=$((FAIL + 1))
    fi
}

# ------------------------------------------------------------------------------
# Isolated environment setup
# ------------------------------------------------------------------------------
mkdir -p "$XDG_CONFIG_HOME/noctalia" "$XDG_CACHE_HOME/matugen" "$TMP_HOME/bin"

# Standalone CLI template config with hardcoded /home/smalldog paths rewritten
# into the isolated TMP_HOME (production default stays clean).
sed "s|/home/smalldog|$TMP_HOME|g" \
    "$REPO_DIR/config/noctalia/cli-templates.toml" > "$TMP_HOME/cli-templates.toml"
# Relative input_path values resolve from the config file's directory.
ln -sfn "$REPO_DIR/config/noctalia/templates" "$TMP_HOME/templates"
export CLI_TEMPLATES_TOML="$TMP_HOME/cli-templates.toml"

# Stubs for X11-only commands: log every invocation so tests can assert
# whether the X11-only reload path ran (WAYLAND_DISPLAY empty + DISPLAY set).
X11_LOG="$TMP_HOME/x11-calls.log"
: > "$X11_LOG"
for cmd in xrdb dunstctl xdotool gsettings dunst; do
    cat > "$TMP_HOME/bin/$cmd" <<EOF
#!/usr/bin/env bash
echo "$cmd \$@" >> "$X11_LOG"
exit 0
EOF
    chmod +x "$TMP_HOME/bin/$cmd"
done
export PATH="$TMP_HOME/bin:$PATH"

WALLPAPER_A="$REPO_DIR/walls/favs/grey-sky-grass-field.png"
WALLPAPER_B="$REPO_DIR/walls/tokyo-text.png"
SETTINGS="$XDG_CONFIG_HOME/noctalia/settings.toml"
CACHE="$XDG_CACHE_HOME/matugen"

# Pre-existing settings.toml with unrelated keys/sections that MUST survive
# every patch (Review Focus #3).
cat > "$SETTINGS" <<'EOF'
# Noctalia settings (test fixture)
[shell]
font_family = "JetBrainsMono Nerd Font"

[bar.status]
show = true
padding = 4
EOF

# ==============================================================================
# Scenario 1: theme-switch.sh in X11/offline mode (WAYLAND_DISPLAY="" DISPLAY="")
# with --light and -t m3-content: renders templates, writes cache state files,
# and creates/patches settings.toml while preserving unrelated keys.
# ==============================================================================
rc=0
out="$(WAYLAND_DISPLAY="" DISPLAY="" bash "$THEME_SWITCH" "$WALLPAPER_A" --light -t m3-content 2>&1)" || rc=$?
assert_eq "0" "$rc" "s1_switch_rc"

# Cache state persisted (Umbriel -> oxwm sync files)
assert_eq "$WALLPAPER_A" "$(cat "$CACHE/wallpaper" 2>/dev/null)" "s1_cache_wallpaper"
assert_eq "m3-content" "$(cat "$CACHE/scheme" 2>/dev/null)" "s1_cache_scheme"
assert_eq "light" "$(cat "$CACHE/mode" 2>/dev/null)" "s1_cache_mode"

# Templates rendered by `noctalia theme -c`
assert_file "$CACHE/colors.Xresources" "s1_rendered_xresources"
assert_file "$CACHE/sequences" "s1_rendered_sequences"
assert_file "$CACHE/firefox-homepage.html" "s1_rendered_firefox_homepage"
assert_file "$CACHE/homepage-wallpaper" "s1_homepage_wallpaper"
if grep -q '{{' "$CACHE/firefox-homepage.html" 2>/dev/null; then
    echo "FAIL [s1_firefox_homepage_no_unrendered_tokens]: found '{{' in rendered HTML" >&2
    FAIL=$((FAIL + 1))
else
    PASS=$((PASS + 1))
fi
if cmp -s "$WALLPAPER_A" "$CACHE/homepage-wallpaper"; then
    PASS=$((PASS + 1))
else
    echo "FAIL [s1_homepage_wallpaper_matches]: homepage-wallpaper does not match WALLPAPER_A" >&2
    FAIL=$((FAIL + 1))
fi
if grep -q 'firefox-homepage.html' "$REPO_DIR/modules/features/noctalia.nix" && grep -q 'firefox-homepage.html' "$REPO_DIR/config/noctalia/cli-templates.toml"; then
    PASS=$((PASS + 1))
else
    echo "FAIL [s1_firefox_homepage_parity]: template missing in noctalia.nix or cli-templates.toml" >&2
    FAIL=$((FAIL + 1))
fi
assert_file "$CACHE/tmux-colors.conf" "s1_rendered_tmux"
assert_file "$XDG_CONFIG_HOME/matugen/generated/firefox_websites.css" "s1_rendered_firefox"
assert_file "$TMP_HOME/Documents/2026-2027 Term 1/.obsidian/snippets/matugen-colors.css" "s1_rendered_obsidian"
assert_file "$TMP_HOME/.local/share/Steam/millennium/themes/Material-Theme/css/main/colors/matugen.css" "s1_rendered_steam"

# No unresolved Noctalia template tokens left behind (Review Focus #4)
leftover="$(grep -rlI '{{' "$CACHE" "$XDG_CONFIG_HOME/matugen" 2>/dev/null || true)"
assert_eq "" "$leftover" "s1_no_unresolved_tokens"

# settings.toml patched with wallpaper.default + theme keys
s="$(cat "$SETTINGS")"
assert_contains "[wallpaper.default]" "$s" "s1_settings_wp_section"
assert_contains "path = \"$WALLPAPER_A\"" "$s" "s1_settings_wp_path"
assert_contains "[theme]" "$s" "s1_settings_theme_section"
assert_contains "source = \"wallpaper\"" "$s" "s1_settings_theme_source"
assert_contains "mode = \"light\"" "$s" "s1_settings_theme_mode"
assert_contains "wallpaper_scheme = \"m3-content\"" "$s" "s1_settings_theme_scheme"

# Pre-existing unrelated keys/sections preserved verbatim
assert_contains "# Noctalia settings (test fixture)" "$s" "s1_preserved_comment"
assert_contains "[shell]" "$s" "s1_preserved_shell_section"
assert_contains "font_family = \"JetBrainsMono Nerd Font\"" "$s" "s1_preserved_font"
assert_contains "[bar.status]" "$s" "s1_preserved_bar_section"
assert_contains "show = true" "$s" "s1_preserved_bar_show"
assert_contains "padding = 4" "$s" "s1_preserved_bar_padding"

# theme-reload.sh side effects (invoked by theme-switch.sh), light mode
assert_contains "gtk-contained.css" "$(cat "$CACHE/gtk-base.css" 2>/dev/null)" "s1_gtk_base_light"
assert_contains "gtk-application-prefer-dark-theme = 0" "$(cat "$XDG_CONFIG_HOME/gtk-3.0/settings.ini" 2>/dev/null)" "s1_gtk3_prefer_dark_0"
assert_contains "gtk-application-prefer-dark-theme = 0" "$(cat "$XDG_CONFIG_HOME/gtk-4.0/settings.ini" 2>/dev/null)" "s1_gtk4_prefer_dark_0"

# ==============================================================================
# Scenario 2: theme-switch.sh with --dark (no wallpaper arg -> cached wallpaper):
# settings.toml mode flips to dark, cache mode updates, gtk-base.css switches to
# the dark Adwaita base, and gtk prefer-dark-theme becomes 1.
# ==============================================================================
rc=0
out="$(WAYLAND_DISPLAY="" DISPLAY="" bash "$THEME_SWITCH" --dark < /dev/null 2>&1)" || rc=$?
assert_eq "0" "$rc" "s2_switch_rc"

assert_eq "dark" "$(cat "$CACHE/mode" 2>/dev/null)" "s2_cache_mode_dark"
assert_eq "$WALLPAPER_A" "$(cat "$CACHE/wallpaper" 2>/dev/null)" "s2_cache_wallpaper_unchanged"

s="$(cat "$SETTINGS")"
assert_contains "mode = \"dark\"" "$s" "s2_settings_mode_dark"
assert_contains "wallpaper_scheme = \"m3-content\"" "$s" "s2_settings_scheme_persisted"
assert_contains "font_family = \"JetBrainsMono Nerd Font\"" "$s" "s2_preserved_font"
assert_contains "padding = 4" "$s" "s2_preserved_padding"

assert_contains "gtk-contained-dark.css" "$(cat "$CACHE/gtk-base.css" 2>/dev/null)" "s2_gtk_base_dark"
assert_contains "gtk-application-prefer-dark-theme = 1" "$(cat "$XDG_CONFIG_HOME/gtk-3.0/settings.ini" 2>/dev/null)" "s2_gtk3_prefer_dark_1"
assert_contains "gtk-application-prefer-dark-theme = 1" "$(cat "$XDG_CONFIG_HOME/gtk-4.0/settings.ini" 2>/dev/null)" "s2_gtk4_prefer_dark_1"

# Dark render pass leaves no unresolved tokens either
leftover="$(grep -rlI '{{' "$CACHE" 2>/dev/null || true)"
assert_eq "" "$leftover" "s2_no_unresolved_tokens"

# ==============================================================================
# Scenario 3: theme-reload.sh invoked Wayland-style with NOCTALIA_* env vars:
# persists wallpaper/mode into the cache, writes the light gtk base, sets
# prefer-dark-theme = 0, exits 0, and invokes no X11-only commands.
# ==============================================================================
# Snapshot the cumulative stub log: scenarios 1-2 legitimately log the
# `noctalia theme` CLI's gtk-template gsettings probe (adw-gtk3 ships with the
# host profile), so only entries appended BY scenario 3 prove the X11-only
# reload path ran under Wayland.
X11_LOG_PRE="$(cat "$X11_LOG")"

rc=0
out="$(WAYLAND_DISPLAY=wayland-0 NOCTALIA_THEME_MODE=light NOCTALIA_WALLPAPER_PATH="$WALLPAPER_B" bash "$THEME_RELOAD" 2>&1)" || rc=$?
assert_eq "0" "$rc" "s3_reload_rc"

assert_eq "$WALLPAPER_B" "$(cat "$CACHE/wallpaper" 2>/dev/null)" "s3_cache_wallpaper_from_env"
assert_eq "light" "$(cat "$CACHE/mode" 2>/dev/null)" "s3_cache_mode_light"

assert_contains "gtk-contained.css" "$(cat "$CACHE/gtk-base.css" 2>/dev/null)" "s3_gtk_base_light"
assert_contains "gtk-application-prefer-dark-theme = 0" "$(cat "$XDG_CONFIG_HOME/gtk-3.0/settings.ini" 2>/dev/null)" "s3_gtk3_prefer_dark_0"
assert_contains "gtk-application-prefer-dark-theme = 0" "$(cat "$XDG_CONFIG_HOME/gtk-4.0/settings.ini" 2>/dev/null)" "s3_gtk4_prefer_dark_0"

# X11-only reloads must NOT run when WAYLAND_DISPLAY is set: scenario 3 must
# append zero new stub invocations on top of the scenarios 1-2 baseline.
assert_eq "$X11_LOG_PRE" "$(cat "$X11_LOG")" "s3_no_x11_calls"

# ==============================================================================
# Scenario 3b: theme-reload.sh with explicit flags (--mode/--wallpaper/--scheme)
# in headless mode: flags win over cache state; X11 path skipped (DISPLAY empty).
# ==============================================================================
rc=0
out="$(WAYLAND_DISPLAY="" DISPLAY="" bash "$THEME_RELOAD" --mode dark --wallpaper "$WALLPAPER_A" --scheme vibrant < /dev/null 2>&1)" || rc=$?
assert_eq "0" "$rc" "s3b_reload_rc"

assert_eq "$WALLPAPER_A" "$(cat "$CACHE/wallpaper" 2>/dev/null)" "s3b_cache_wallpaper_flag"
assert_eq "dark" "$(cat "$CACHE/mode" 2>/dev/null)" "s3b_cache_mode_flag"
assert_eq "vibrant" "$(cat "$CACHE/scheme" 2>/dev/null)" "s3b_cache_scheme_flag"
assert_contains "gtk-contained-dark.css" "$(cat "$CACHE/gtk-base.css" 2>/dev/null)" "s3b_gtk_base_dark"
assert_contains "gtk-application-prefer-dark-theme = 1" "$(cat "$XDG_CONFIG_HOME/gtk-3.0/settings.ini" 2>/dev/null)" "s3b_gtk3_prefer_dark_1"
assert_contains "gtk-application-prefer-dark-theme = 1" "$(cat "$XDG_CONFIG_HOME/gtk-4.0/settings.ini" 2>/dev/null)" "s3b_gtk4_prefer_dark_1"

echo "PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ]
