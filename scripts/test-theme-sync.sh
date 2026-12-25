#!/usr/bin/env bash
# ==============================================================================
# Isolated red-green test suite for the Noctalia-based theming pipeline:
#   scripts/theme-switch.sh  (Noctalia IPC in Umbriel / `noctalia theme` CLI in oxwm)
#   scripts/theme-reload.sh  (shared session-aware live reload & state sync)
#
# Runs against a fully isolated TMP_HOME so it never touches the live
# ~/.cache/matugen, ~/.local/state/noctalia/settings.toml (Noctalia's real
# runtime sidecar), Obsidian vault, or any running X11/Wayland daemons.
# X11-only commands are stubbed and logged so we can assert they are (not)
# invoked per session type.
# ==============================================================================
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
THEME_SWITCH="$SCRIPT_DIR/theme-switch.sh"
THEME_RELOAD="$SCRIPT_DIR/theme-reload.sh"

# The Nix-generated cli-templates.toml (single source: modules/features/noctalia.nix)
# must be resolved against the real user environment before HOME is isolated.
REAL_HOME="$HOME"
REAL_XDG_DATA_HOME="${XDG_DATA_HOME:-$REAL_HOME/.local/share}"

CLI_TOML_ATTR='nixosConfigurations.nixos-laptop.config.home-manager.users.smalldog.xdg.dataFile."noctalia/cli-templates.toml".source'
SOURCE_CLI_TOML=""
# Realize the derivation first so the store path actually exists on disk.
if built_out="$(nix build --no-link --print-out-paths "$REPO_DIR#$CLI_TOML_ATTR" 2>/dev/null)" && [ -n "$built_out" ]; then
    if [ -d "$built_out" ]; then
        SOURCE_CLI_TOML="$built_out/cli-templates.toml"
    else
        SOURCE_CLI_TOML="$built_out"
    fi
fi
# Fallback: already built/switched generation on the real profile.
if [ -z "$SOURCE_CLI_TOML" ] || [ ! -f "$SOURCE_CLI_TOML" ]; then
    SOURCE_CLI_TOML="$REAL_XDG_DATA_HOME/noctalia/cli-templates.toml"
fi
if [ ! -f "$SOURCE_CLI_TOML" ]; then
    echo "Error: Nix-generated cli-templates.toml not found; build or switch the flake first." >&2
    exit 1
fi

TMP_HOME="$(mktemp -d)"
trap 'rm -rf "$TMP_HOME"' EXIT

export HOME="$TMP_HOME"
export XDG_CONFIG_HOME="$TMP_HOME/.config"
export XDG_STATE_HOME="$TMP_HOME/.local/state"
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
mkdir -p "$XDG_STATE_HOME/noctalia" "$XDG_CACHE_HOME/matugen" "$TMP_HOME/bin" \
    "$XDG_CONFIG_HOME/obsidian" "$TMP_HOME/Documents/2026-2027_Term_1/.obsidian"
cat > "$XDG_CONFIG_HOME/obsidian/obsidian.json" <<EOF
{
  "vaults": {
    "live": {"path": "$TMP_HOME/Documents/2026-2027_Term_1", "ts": 1, "open": true},
    "ghost": {"path": "$TMP_HOME/Documents/NonExistent_Vault", "ts": 2, "open": false}
  }
}
EOF

# Nix-generated CLI template config with /home/smalldog paths rewritten into
# the isolated TMP_HOME (production default stays clean).
sed "s|/home/smalldog|$TMP_HOME|g" "$SOURCE_CLI_TOML" > "$TMP_HOME/cli-templates.toml"
# Absolute input_path values point at <home>/nixos-dotfiles/config/noctalia/templates/...
ln -sfn "$REPO_DIR" "$TMP_HOME/nixos-dotfiles"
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
SETTINGS="$XDG_STATE_HOME/noctalia/settings.toml"
CACHE="$XDG_CACHE_HOME/matugen"

# Print a table's header line plus every body line verbatim, up to (not
# including) the next table header.
toml_section() {
    awk -v want="$1" '
        /^[[:space:]]*\[[^]]+\][[:space:]]*$/ {
            h = $0
            sub(/^[[:space:]]*\[/, "", h)
            sub(/\].*$/, "", h)
            gsub(/[[:space:]]/, "", h)
            inf = (h == want)
            if (inf) print
            next
        }
        inf { print }
    ' "$SETTINGS"
}

# Pre-existing runtime settings.toml (Noctalia's real sidecar lives under
# XDG_STATE_HOME) with unrelated keys/sections that MUST survive every patch
# verbatim (Review Focus #3), plus wallpaper.default/last/monitors paths that
# MUST be repointed at the active wallpaper. Note: the noctalia CLI itself
# re-serializes this file on its first run (adds config_version, normalizes
# arrays, strips comments); theme-switch.sh patches it afterwards.
cat > "$SETTINGS" <<'EOF'
# Noctalia settings (test fixture)
[shell]
font_family = "JetBrainsMono Nerd Font"

[bar.default]
position = "top"
thickness = 32
transparent = true

[bar.status]
show = true
padding = 4

[plugins]
enabled = [
    "ashmitw/wallpaper-station",
]

[wallpaper]
directory = "/fixture/walls"

    [wallpaper.default]
    path = "/fixture/old-default.png"

    [wallpaper.last]
    path = "/fixture/old-last.png"

    [wallpaper.monitors.eDP-1]
    path = "/fixture/old-edp1.png"

[theme]
source = "wallpaper"
mode = "dark"
wallpaper_scheme = "faithful"
EOF

# ==============================================================================
# Scenario 0: theme-switch.sh with NO -t flag and no cached scheme: the default
# fallback scheme is m3-tonal-spot, persisted to the cache and patched into the
# XDG_STATE_HOME settings.toml.
# ==============================================================================
rc=0
WAYLAND_DISPLAY="" DISPLAY="" bash "$THEME_SWITCH" "$WALLPAPER_A" < /dev/null 2>&1 || rc=$?
assert_eq "0" "$rc" "s0_switch_rc"
assert_eq "m3-tonal-spot" "$(cat "$CACHE/scheme" 2>/dev/null)" "s0_default_scheme_cache"

s="$(cat "$SETTINGS")"
assert_contains "wallpaper_scheme = \"m3-tonal-spot\"" "$s" "s0_settings_scheme_default"
assert_contains "path = \"$WALLPAPER_A\"" "$s" "s0_settings_wp_path"

# Snapshot the CLI-normalized [bar.default] / [plugins] blocks (the noctalia
# CLI re-serializes settings.toml on its first run) so scenario 1 can prove
# the patcher leaves them byte-for-byte intact across a later patch cycle.
BAR_DEFAULT_BEFORE="$(toml_section "bar.default")"
PLUGINS_BEFORE="$(toml_section "plugins")"

# ==============================================================================
# Scenario 1: theme-switch.sh in X11/offline mode (WAYLAND_DISPLAY="" DISPLAY="")
# with --light and -t m3-content: renders templates, writes cache state files,
# and patches the XDG_STATE_HOME settings.toml while preserving unrelated keys.
# ==============================================================================
rc=0
WAYLAND_DISPLAY="" DISPLAY="" bash "$THEME_SWITCH" "$WALLPAPER_A" --light -t m3-content 2>&1 || rc=$?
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
# foot-noctalia.ini is rendered and agrees with colors.Xresources on the
# surface background and primary cursor hue (light pass: .default == .light).
assert_file "$CACHE/foot-noctalia.ini" "s1_rendered_foot"
xr_bg="$(sed -n 's/^\*\.background:[[:space:]]*#//p' "$CACHE/colors.Xresources" | head -n1)"
foot_bg="$(awk '/^\[colors-light\]/{f=1;next} /^\[/{f=0} f && /^background=/{sub(/^background=/,"");print;exit}' "$CACHE/foot-noctalia.ini")"
assert_eq "$xr_bg" "$foot_bg" "s1_foot_bg_matches_xresources"
xr_primary="$(sed -n 's/^st\.cursorColor:[[:space:]]*#//p' "$CACHE/colors.Xresources" | head -n1)"
foot_primary="$(awk '/^\[colors-light\]/{f=1;next} /^\[/{f=0} f && /^cursor=/{sub(/^cursor=[^ ]+ +/,"");print;exit}' "$CACHE/foot-noctalia.ini")"
assert_eq "$xr_primary" "$foot_primary" "s1_foot_primary_matches_xresources"

# Light-mode Firefox renders carry the light theme marker end to end.
assert_contains 'data-theme="light"' "$(cat "$CACHE/firefox-homepage.html" 2>/dev/null)" "s1_firefox_homepage_light"
assert_contains "--matugen-color-scheme: light;" "$(cat "$XDG_CONFIG_HOME/matugen/generated/firefox_websites.css" 2>/dev/null)" "s1_firefox_css_light"
assert_file "$CACHE/tmux-colors.conf" "s1_rendered_tmux"
assert_file "$XDG_CONFIG_HOME/matugen/generated/firefox_websites.css" "s1_rendered_firefox"
OBSIDIAN_CACHE="$CACHE/obsidian-matugen-colors.css"
OBSIDIAN_SNIPPET="$TMP_HOME/Documents/2026-2027_Term_1/.obsidian/snippets/matugen-colors.css"
OBSIDIAN_APPEARANCE="$TMP_HOME/Documents/2026-2027_Term_1/.obsidian/appearance.json"
assert_file "$OBSIDIAN_CACHE" "s1_rendered_obsidian_cache"
assert_file "$OBSIDIAN_SNIPPET" "s1_rendered_obsidian"
if cmp -s "$OBSIDIAN_CACHE" "$OBSIDIAN_SNIPPET"; then
    PASS=$((PASS + 1))
else
    echo "FAIL [s1_obsidian_vault_matches_cache]: vault snippet differs from rendered cache" >&2
    FAIL=$((FAIL + 1))
fi
assert_contains '"matugen-colors"' "$(cat "$OBSIDIAN_APPEARANCE" 2>/dev/null)" "s1_obsidian_snippet_enabled"
if [ -e "$TMP_HOME/Documents/NonExistent_Vault" ]; then
    echo "FAIL [s1_no_ghost_obsidian_vault]: non-existent vault dir was created" >&2
    FAIL=$((FAIL + 1))
else
    PASS=$((PASS + 1))
fi
assert_file "$TMP_HOME/.local/share/Steam/millennium/themes/Material-Theme/css/main/colors/matugen.css" "s1_rendered_steam"

# Material You (M3) templates all render non-empty in the light pass.
assert_file "$CACHE/gtk3-m3.css" "s1_rendered_gtk3_m3"
assert_file "$CACHE/gtk4-m3.css" "s1_rendered_gtk4_m3"
assert_file "$CACHE/qt-m3.qss" "s1_rendered_qt_m3"
assert_file "$CACHE/pcmanfm-qt.qss" "s1_rendered_pcmanfm_qt"
assert_file "$CACHE/anki-qt.qss" "s1_rendered_anki_qt"
assert_file "$CACHE/anki-webview.css" "s1_rendered_anki_webview"
assert_file "$CACHE/dunstrc" "s1_rendered_dunstrc"

# M3 shape markers: pill radii for GTK/Anki-web/Obsidian, 16px Qt radii,
# and dunstrc's rounded notifications.
assert_contains "9999px" "$(cat "$CACHE/gtk3-m3.css" 2>/dev/null)" "s1_m3_pill_radius_gtk3"
assert_contains "9999px" "$(cat "$CACHE/gtk4-m3.css" 2>/dev/null)" "s1_m3_pill_radius_gtk4"
assert_contains "9999px" "$(cat "$CACHE/anki-webview.css" 2>/dev/null)" "s1_m3_pill_radius_anki_webview"
assert_contains "9999px" "$(cat "$OBSIDIAN_SNIPPET" 2>/dev/null)" "s1_m3_pill_radius_obsidian"
assert_contains "border-radius: 16px" "$(cat "$CACHE/qt-m3.qss" 2>/dev/null)" "s1_m3_radius_16px_qt"
assert_contains "border-radius: 16px" "$(cat "$CACHE/pcmanfm-qt.qss" 2>/dev/null)" "s1_m3_radius_16px_pcmanfm"
assert_contains "border-radius: 16px" "$(cat "$CACHE/anki-qt.qss" 2>/dev/null)" "s1_m3_radius_16px_anki_qt"
assert_contains "corner_radius = 20" "$(cat "$CACHE/dunstrc" 2>/dev/null)" "s1_m3_dunstrc_corner_radius"

# No unresolved Noctalia template tokens left behind (Review Focus #4)
leftover="$(grep -rlI '{{' "$CACHE" "$XDG_CONFIG_HOME/matugen" "$OBSIDIAN_SNIPPET" 2>/dev/null || true)"
assert_eq "" "$leftover" "s1_no_unresolved_tokens"

# settings.toml patched with wallpaper.default/last/monitors + theme keys
s="$(cat "$SETTINGS")"
assert_contains "[wallpaper.default]" "$s" "s1_settings_wp_section"
assert_contains "[wallpaper.last]" "$s" "s1_settings_wp_last_section"
assert_contains "[wallpaper.monitors.eDP-1]" "$s" "s1_settings_wp_monitors_section"
assert_eq "3" "$(grep -cF "path = \"$WALLPAPER_A\"" "$SETTINGS")" "s1_settings_all_wp_paths_updated"
if grep -q "/fixture/old-" "$SETTINGS"; then
    echo "FAIL [s1_no_stale_wp_paths]: stale fixture wallpaper paths remain in $SETTINGS" >&2
    FAIL=$((FAIL + 1))
else
    PASS=$((PASS + 1))
fi
assert_contains "[theme]" "$s" "s1_settings_theme_section"
assert_contains "source = \"wallpaper\"" "$s" "s1_settings_theme_source"
assert_contains "mode = \"light\"" "$s" "s1_settings_theme_mode"
assert_contains "wallpaper_scheme = \"m3-content\"" "$s" "s1_settings_theme_scheme"

# Pre-existing unrelated keys/sections preserved verbatim (comments are
# normalized away by the noctalia CLI's first-run re-serialization, so only
# sections/keys are asserted here)
assert_contains "[shell]" "$s" "s1_preserved_shell_section"
assert_contains "font_family = \"JetBrainsMono Nerd Font\"" "$s" "s1_preserved_font"
assert_contains "[bar.status]" "$s" "s1_preserved_bar_section"
assert_contains "show = true" "$s" "s1_preserved_bar_show"
assert_contains "padding = 4" "$s" "s1_preserved_bar_padding"
assert_contains "[wallpaper]" "$s" "s1_preserved_wallpaper_section"
assert_contains "directory = \"/fixture/walls\"" "$s" "s1_preserved_wallpaper_directory"

# [bar.default] and [plugins] survive completely intact (byte-for-byte)
assert_eq "$BAR_DEFAULT_BEFORE" "$(toml_section "bar.default")" "s1_bar_default_verbatim"
assert_eq "$PLUGINS_BEFORE" "$(toml_section "plugins")" "s1_plugins_verbatim"

# Noctalia's runtime settings.toml lives under XDG_STATE_HOME; the stale
# ~/.config/noctalia/settings.toml orphan must NOT be recreated there.
if [ -e "$XDG_CONFIG_HOME/noctalia/settings.toml" ]; then
    echo "FAIL [s1_no_config_home_orphan]: $XDG_CONFIG_HOME/noctalia/settings.toml was created" >&2
    FAIL=$((FAIL + 1))
else
    PASS=$((PASS + 1))
fi

# theme-reload.sh side effects (invoked by theme-switch.sh), light mode
if [ -e "$CACHE/gtk-base.css" ]; then
    echo "FAIL [s1_no_legacy_gtk_base]: legacy $CACHE/gtk-base.css was created" >&2
    FAIL=$((FAIL + 1))
else
    PASS=$((PASS + 1))
fi
assert_contains "gtk-application-prefer-dark-theme = 0" "$(cat "$XDG_CONFIG_HOME/gtk-3.0/settings.ini" 2>/dev/null)" "s1_gtk3_prefer_dark_0"
assert_contains "gtk-application-prefer-dark-theme = 0" "$(cat "$XDG_CONFIG_HOME/gtk-4.0/settings.ini" 2>/dev/null)" "s1_gtk4_prefer_dark_0"

# Snapshot the light-mode M3 renders so Scenario 2 can prove the dark pass
# actually re-rendered different output (dynamic matugen colors).
cp "$CACHE/gtk3-m3.css" "$TMP_HOME/gtk3-m3.light.css"
cp "$CACHE/qt-m3.qss" "$TMP_HOME/qt-m3.light.qss"

# ==============================================================================
# Scenario 2: theme-switch.sh with --dark (no wallpaper arg -> cached wallpaper):
# settings.toml mode flips to dark, cache mode updates, and gtk prefer-dark-theme becomes 1.
# ==============================================================================
rc=0
WAYLAND_DISPLAY="" DISPLAY="" bash "$THEME_SWITCH" --dark < /dev/null 2>&1 || rc=$?
assert_eq "0" "$rc" "s2_switch_rc"

assert_eq "dark" "$(cat "$CACHE/mode" 2>/dev/null)" "s2_cache_mode_dark"
assert_eq "$WALLPAPER_A" "$(cat "$CACHE/wallpaper" 2>/dev/null)" "s2_cache_wallpaper_unchanged"

s="$(cat "$SETTINGS")"
assert_contains "mode = \"dark\"" "$s" "s2_settings_mode_dark"
assert_contains "wallpaper_scheme = \"m3-content\"" "$s" "s2_settings_scheme_persisted"
assert_contains "font_family = \"JetBrainsMono Nerd Font\"" "$s" "s2_preserved_font"
assert_contains "padding = 4" "$s" "s2_preserved_padding"
# Regression check: top-level config_version must stay at top of file (never
# appended into the last section or duplicated across consecutive switches).
assert_eq "1" "$(grep -c '^config_version =' "$SETTINGS")" "s2_single_config_version"
assert_contains "config_version =" "$(head -n 3 "$SETTINGS")" "s2_config_version_at_top"

if [ -e "$CACHE/gtk-base.css" ]; then
    echo "FAIL [s2_no_legacy_gtk_base]: legacy $CACHE/gtk-base.css was created" >&2
    FAIL=$((FAIL + 1))
else
    PASS=$((PASS + 1))
fi
assert_contains "gtk-application-prefer-dark-theme = 1" "$(cat "$XDG_CONFIG_HOME/gtk-3.0/settings.ini" 2>/dev/null)" "s2_gtk3_prefer_dark_1"
assert_contains "gtk-application-prefer-dark-theme = 1" "$(cat "$XDG_CONFIG_HOME/gtk-4.0/settings.ini" 2>/dev/null)" "s2_gtk4_prefer_dark_1"

# Dark-mode Firefox renders carry the dark theme marker end to end.
assert_contains 'data-theme="dark"' "$(cat "$CACHE/firefox-homepage.html" 2>/dev/null)" "s2_firefox_homepage_dark"
assert_contains "--matugen-color-scheme: dark;" "$(cat "$XDG_CONFIG_HOME/matugen/generated/firefox_websites.css" 2>/dev/null)" "s2_firefox_css_dark"

# M3 templates re-render non-empty in the dark pass.
assert_file "$CACHE/gtk3-m3.css" "s2_rendered_gtk3_m3"
assert_file "$CACHE/gtk4-m3.css" "s2_rendered_gtk4_m3"
assert_file "$CACHE/qt-m3.qss" "s2_rendered_qt_m3"

# Dynamic matugen output: dark renders must differ from the light snapshots.
if cmp -s "$TMP_HOME/gtk3-m3.light.css" "$CACHE/gtk3-m3.css"; then
    echo "FAIL [s2_gtk3_m3_differs_from_light]: gtk3-m3.css identical across light/dark modes" >&2
    FAIL=$((FAIL + 1))
else
    PASS=$((PASS + 1))
fi
if cmp -s "$TMP_HOME/qt-m3.light.qss" "$CACHE/qt-m3.qss"; then
    echo "FAIL [s2_qt_m3_differs_from_light]: qt-m3.qss identical across light/dark modes" >&2
    FAIL=$((FAIL + 1))
else
    PASS=$((PASS + 1))
fi

# Dark render pass leaves no unresolved tokens either
leftover="$(grep -rlI '{{' "$CACHE" "$OBSIDIAN_SNIPPET" 2>/dev/null || true)"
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
WAYLAND_DISPLAY=wayland-0 NOCTALIA_THEME_MODE=light NOCTALIA_WALLPAPER_PATH="$WALLPAPER_B" bash "$THEME_RELOAD" 2>&1 || rc=$?
assert_eq "0" "$rc" "s3_reload_rc"

assert_eq "$WALLPAPER_B" "$(cat "$CACHE/wallpaper" 2>/dev/null)" "s3_cache_wallpaper_from_env"
assert_eq "light" "$(cat "$CACHE/mode" 2>/dev/null)" "s3_cache_mode_light"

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
WAYLAND_DISPLAY="" DISPLAY="" bash "$THEME_RELOAD" --mode dark --wallpaper "$WALLPAPER_A" --scheme vibrant < /dev/null 2>&1 || rc=$?
assert_eq "0" "$rc" "s3b_reload_rc"

assert_eq "$WALLPAPER_A" "$(cat "$CACHE/wallpaper" 2>/dev/null)" "s3b_cache_wallpaper_flag"
assert_eq "dark" "$(cat "$CACHE/mode" 2>/dev/null)" "s3b_cache_mode_flag"
assert_eq "vibrant" "$(cat "$CACHE/scheme" 2>/dev/null)" "s3b_cache_scheme_flag"
assert_contains "gtk-application-prefer-dark-theme = 1" "$(cat "$XDG_CONFIG_HOME/gtk-3.0/settings.ini" 2>/dev/null)" "s3b_gtk3_prefer_dark_1"
assert_contains "gtk-application-prefer-dark-theme = 1" "$(cat "$XDG_CONFIG_HOME/gtk-4.0/settings.ini" 2>/dev/null)" "s3b_gtk4_prefer_dark_1"

echo "PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ]
