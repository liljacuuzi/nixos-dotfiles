"""
Anki Matugen Integration Addon (Material You)
Loads Noctalia/Matugen-generated Material You colors into:
  - Anki's internal _aqt.colors palette (Browse Switch, QPalette, SidebarTreeView)
  - Anki's Qt widgets stylesheet (including Browse SidebarTreeView inline override)
  - All AnkiWebView instances across all top-level windows
  - Third-party plugin UIs: Remaining Time Shadow DOM bar (872689792) and
    Review Timer floating pill (1473497346)
And watches ~/.cache/matugen for live hot-reloads on theme-switch.
"""

import json
import os
import re
import sys
from aqt import mw, gui_hooks
from aqt.qt import QFileSystemWatcher, QTimer

CACHE_DIR = os.path.expanduser("~/.cache/matugen")
WEBVIEW_CSS = os.path.join(CACHE_DIR, "anki-webview.css")
QT_QSS = os.path.join(CACHE_DIR, "anki-qt.qss")
TRIGGER_FILE = os.path.join(CACHE_DIR, "anki-reload")

_VAR_RE = re.compile(r"(--[a-z0-9-]+)\s*:\s*(#[0-9a-fA-F]{3,8})")

# Shadow DOM stylesheet injected into the Remaining Time addon (#rtContainer)
_RT_SHADOW_CSS = """
:host, #rtContainer, .rt-container, .rt-container.nightMode {
    background: var(--m3-surface-container, var(--canvas-elevated)) !important;
    color: var(--m3-on-surface-variant, var(--fg-subtle)) !important;
    border: none !important;
    box-shadow: none !important;
    font-family: "Inter", sans-serif !important;
}
.rt-container a, .rt-container .rt-reset {
    color: var(--m3-primary, var(--fg-link)) !important;
}
.rt-container .rt-log-good, .rt-container .rt-log-rev-good {
    fill: var(--state-review) !important;
}
.rt-container .rt-log-again, .rt-container .rt-log-rev-again {
    fill: var(--state-learn) !important;
}
.rt-container .rt-log-new {
    fill: var(--state-new) !important;
}
.rt-container .rt-log-unknown {
    fill: var(--m3-outline-variant, var(--border)) !important;
}
"""

_RT_INJECT_JS = f"""
(() => {{
    const RT_CSS = {json.dumps(_RT_SHADOW_CSS)};
    function patchRt() {{
        const host = document.getElementById('rtContainer');
        if (!host || !host.shadowRoot) return;
        let el = host.shadowRoot.getElementById('matugen-rt-theme');
        if (!el) {{
            el = document.createElement('style');
            el.id = 'matugen-rt-theme';
            host.shadowRoot.appendChild(el);
        }}
        if (el.textContent !== RT_CSS) el.textContent = RT_CSS;
    }}
    patchRt();
    if (!window.__matugenRtObserver) {{
        const obs = new MutationObserver(() => patchRt());
        obs.observe(document.documentElement, {{ childList: true, subtree: true }});
        window.__matugenRtObserver = obs;
    }}
    setTimeout(patchRt, 150);
    setTimeout(patchRt, 600);
}})();
"""


def read_cache(path: str) -> str:
    if os.path.exists(path):
        try:
            with open(path, "r", encoding="utf-8") as f:
                return f.read()
        except Exception:
            pass
    return ""


def parse_m3_colors() -> dict[str, str]:
    css = read_cache(WEBVIEW_CSS)
    return dict(_VAR_RE.findall(css)) if css else {}


def sync_aqt_colors() -> dict[str, str]:
    """Sync Anki's mutable _aqt.colors dicts and QPalette to current M3 tokens."""
    palette = parse_m3_colors()
    if not palette:
        return palette

    try:
        from aqt import colors as aqt_colors
        from aqt.theme import theme_manager

        mapping = {
            "CANVAS": palette.get("--m3-surface", palette.get("--canvas")),
            "CANVAS_ELEVATED": palette.get("--m3-surface-container", palette.get("--canvas-elevated")),
            "CANVAS_INSET": palette.get("--m3-surface-container-low", palette.get("--canvas-inset")),
            "CANVAS_OVERLAY": palette.get("--m3-surface-container-high", palette.get("--canvas-overlay")),
            "CANVAS_CODE": palette.get("--m3-surface-container-low", palette.get("--canvas-code")),
            "FG": palette.get("--m3-on-surface", palette.get("--fg")),
            "FG_SUBTLE": palette.get("--m3-on-surface-variant", palette.get("--fg-subtle")),
            "FG_LINK": palette.get("--m3-primary", palette.get("--fg-link")),
            "BORDER": palette.get("--m3-outline-variant", palette.get("--border")),
            "BORDER_SUBTLE": palette.get("--m3-outline-variant", palette.get("--border-subtle")),
            "BORDER_FOCUS": palette.get("--m3-primary", palette.get("--border-focus")),
            "BUTTON_BG": palette.get("--m3-surface-container-high", palette.get("--button-bg")),
            "BUTTON_GRADIENT_START": palette.get("--m3-on-primary", palette.get("--button-gradient-start")),
            "BUTTON_GRADIENT_END": palette.get("--m3-surface-container-high", palette.get("--button-gradient-end")),
            "BUTTON_PRIMARY_BG": palette.get("--m3-primary", palette.get("--button-primary-bg")),
            "ACCENT_CARD": palette.get("--m3-primary", palette.get("--accent-card")),
            "ACCENT_NOTE": palette.get("--m3-tertiary", palette.get("--accent-note")),
            "ACCENT_DANGER": palette.get("--m3-error", palette.get("--accent-danger")),
            "HIGHLIGHT_BG": palette.get("--m3-primary-container", palette.get("--highlight-bg")),
            "HIGHLIGHT_FG": palette.get("--m3-on-primary-container", palette.get("--highlight-fg")),
            "SELECTED_BG": palette.get("--m3-primary-container", palette.get("--selected-bg")),
            "SELECTED_FG": palette.get("--m3-on-primary-container", palette.get("--selected-fg")),
        }

        for attr, val in mapping.items():
            if val and hasattr(aqt_colors, attr):
                entry = getattr(aqt_colors, attr)
                if isinstance(entry, dict):
                    entry["dark"] = val
                    entry["light"] = val

        if mw and hasattr(mw, "app") and mw.app:
            theme_manager._apply_palette(mw.app)
    except Exception:
        pass

    return palette


def style_sidebar_widget(sidebar, palette: dict[str, str] | None = None) -> None:
    """Override SidebarTreeView's hardcoded per-widget stylesheet with M3 tonal colors."""
    if not sidebar:
        return
    if palette is None:
        palette = parse_m3_colors()
    bg = palette.get("--m3-surface-container-low", palette.get("--canvas-inset"))
    fg = palette.get("--m3-on-surface", palette.get("--fg"))
    hover_bg = palette.get("--m3-surface-container-high", palette.get("--canvas-overlay"))
    sel_bg = palette.get("--m3-primary-container", palette.get("--selected-bg"))
    sel_fg = palette.get("--m3-on-primary-container", palette.get("--selected-fg"))
    if not bg:
        return
    try:
        sidebar.setStyleSheet(
            f"QTreeView {{ padding: 4px; padding-right: 0px; border: 0; "
            f"background-color: {bg}; color: {fg or ''}; }}"
            f"QTreeView::item {{ border-radius: 10px; padding: 3px 6px; }}"
            f"QTreeView::item:hover {{ background-color: {hover_bg or bg}; }}"
            f"QTreeView::item:selected {{ background-color: {sel_bg or bg}; color: {sel_fg or fg or ''}; }}"
        )
    except Exception:
        pass


def style_browser(browser) -> None:
    palette = sync_aqt_colors()
    if hasattr(browser, "sidebar"):
        style_sidebar_widget(browser.sidebar, palette)
    if hasattr(browser, "_switch") and browser._switch:
        try:
            browser._switch.update()
        except Exception:
            pass


def patch_review_timer_addon() -> None:
    """Wrap Review Timer (1473497346) style_label so its floating pill uses M3 tokens."""
    mod = sys.modules.get("1473497346")
    if not mod or getattr(mod, "_matugen_patched", False):
        return

    def _m3_style_label(secs: int) -> None:
        lbl = getattr(mod, "timer_label", None)
        if not lbl:
            return
        palette = parse_m3_colors()
        bg = palette.get("--m3-surface-container-high", palette.get("--canvas-overlay", "#1c1b1f"))
        if getattr(mod, "paused", False):
            fg = palette.get("--m3-on-surface-variant", "#95a5a6")
        elif secs >= 25:
            fg = palette.get("--m3-error", "#e74c3c")
        elif secs >= 15:
            fg = palette.get("--m3-primary", "#f39c12")
        else:
            fg = palette.get("--m3-tertiary", "#2ecc71")

        prefix = "|| " if getattr(mod, "paused", False) and getattr(mod, "SHOW_PAUSE_INDICATOR", True) else ""
        lbl.setText(prefix + mod.format_time(secs))
        lbl.setStyleSheet(
            f"color: {fg}; background-color: {bg}; "
            f"border-radius: 14px; padding: 4px 12px;"
        )

    mod.style_label = _m3_style_label
    mod._matugen_patched = True
    if getattr(mod, "timer_label", None):
        try:
            _m3_style_label(getattr(mod, "seconds_elapsed", 0))
        except Exception:
            pass


def on_webview_will_set_content(web_content, context) -> None:
    css = read_cache(WEBVIEW_CSS)
    if css:
        web_content.head += f"<style id='matugen-theme'>{css}</style>"
        web_content.head += f"<script>{_RT_INJECT_JS}</script>"


def on_style_did_init(buf: str) -> str:
    sync_aqt_colors()
    qss = read_cache(QT_QSS)
    if qss:
        return buf + "\n" + qss
    return buf


# Register initial hooks
gui_hooks.webview_will_set_content.append(on_webview_will_set_content)
gui_hooks.style_did_init.append(on_style_did_init)
gui_hooks.browser_will_show.append(style_browser)

# Live reload logic
_watcher = None
_timer = None


def apply_theme_now() -> None:
    if not mw:
        return

    # 1. Sync internal _aqt.colors + QPalette & reapply Qt stylesheet
    palette = sync_aqt_colors()
    qss = read_cache(QT_QSS)
    if qss and hasattr(mw, "app") and mw.app:
        mw.app.setStyleSheet(qss)

    # 2. Restyle any open Browser sidebars, Switches, and Review Timer pill
    patch_review_timer_addon()
    if hasattr(mw, "app") and mw.app:
        try:
            from aqt.browser.sidebar.tree import SidebarTreeView
            from aqt.switch import Switch

            for top in mw.app.topLevelWidgets():
                for sb in top.findChildren(SidebarTreeView):
                    style_sidebar_widget(sb, palette)
                for sw in top.findChildren(Switch):
                    sw.update()
        except Exception:
            pass

    # 3. Inject updated webview CSS + Remaining Time Shadow DOM theme into ALL windows
    css = read_cache(WEBVIEW_CSS)
    if css:
        from aqt.webview import AnkiWebView

        try:
            views = []
            if hasattr(mw, "app") and mw.app:
                for top in mw.app.topLevelWidgets():
                    views.extend(top.findChildren(AnkiWebView))
            else:
                views = mw.findChildren(AnkiWebView)

            js = f"""
            (() => {{
                let el = document.getElementById('matugen-theme');
                if (!el) {{
                    el = document.createElement('style');
                    el.id = 'matugen-theme';
                    document.head.appendChild(el);
                }}
                el.textContent = {json.dumps(css)};
            }})();
            {_RT_INJECT_JS}
            """
            for view in views:
                try:
                    view.eval(js)
                except Exception:
                    pass
        except Exception:
            pass

    # 4. Redraw top toolbar (Decks, Add, Browse, Stats, Sync)
    if hasattr(mw, "toolbar") and mw.toolbar:
        try:
            mw.toolbar.draw()
        except Exception:
            pass

    # 5. Refresh active main view (deck browser, reviewer, or overview)
    if hasattr(mw, "state"):
        if mw.state == "deckBrowser" and hasattr(mw, "deckBrowser") and mw.deckBrowser:
            mw.deckBrowser.refresh()
        elif mw.state == "review" and hasattr(mw, "reviewer") and mw.reviewer:
            mw.reviewer.refresh()
        elif mw.state == "overview" and hasattr(mw, "overview") and mw.overview:
            mw.overview.refresh()
        else:
            if hasattr(mw, "reset"):
                mw.reset()


def setup_live_reload() -> None:
    global _watcher, _timer
    sync_aqt_colors()
    patch_review_timer_addon()

    if not os.path.exists(CACHE_DIR):
        return

    _timer = QTimer()
    _timer.setSingleShot(True)
    _timer.setInterval(50)  # 50ms debounce for batch writes
    _timer.timeout.connect(apply_theme_now)

    _watcher = QFileSystemWatcher()
    _watcher.addPath(CACHE_DIR)
    for p in (WEBVIEW_CSS, QT_QSS, TRIGGER_FILE):
        if os.path.exists(p):
            _watcher.addPath(p)

    def on_change(_path: str) -> None:
        if _watcher:
            for p in (WEBVIEW_CSS, QT_QSS, TRIGGER_FILE):
                if os.path.exists(p) and p not in _watcher.files():
                    _watcher.addPath(p)
        if _timer:
            _timer.start()

    _watcher.directoryChanged.connect(on_change)
    _watcher.fileChanged.connect(on_change)


gui_hooks.main_window_did_init.append(setup_live_reload)
