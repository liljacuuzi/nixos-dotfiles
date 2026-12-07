#!/usr/bin/env python3
"""Matugen Chrome Native Messaging Host.

Watches ~/.config/matugen/generated/firefox_websites.css and ~/.config/dusky_sites/*.css,
strips Firefox @-moz-document wrappers, and pushes live theme updates to the
matugen-chrome MV3 extension over Chrome native messaging stdio.
"""

import hashlib
import json
import os
import re
import struct
import sys
import threading
import time
from typing import Dict, Optional, Tuple


DEFAULT_COLORS_FILE = os.path.expanduser("~/.config/matugen/generated/firefox_websites.css")
DEFAULT_WEBSITES_DIR = os.path.expanduser("~/.config/dusky_sites")
POLL_INTERVAL_SECONDS = 1.0
HEARTBEAT_INTERVAL_SECONDS = 20.0

_DOMAIN_RE = re.compile(r'domain\(\s*(?:"([^"]+)"|\'([^\']+)\'|([^)\s]+))\s*\)')


def _find_matching_brace(text: str, open_idx: int) -> int:
    """Return index of '}' matching '{' at open_idx, ignoring strings and comments."""
    depth = 0
    i = open_idx
    n = len(text)
    in_str: Optional[str] = None
    in_comment = False

    while i < n:
        ch = text[i]
        if in_comment:
            if ch == "*" and i + 1 < n and text[i + 1] == "/":
                in_comment = False
                i += 2
                continue
            i += 1
            continue

        if in_str is not None:
            if ch == "\\" and i + 1 < n:
                i += 2
                continue
            if ch == in_str:
                in_str = None
            i += 1
            continue

        if ch == "/" and i + 1 < n and text[i + 1] == "*":
            in_comment = True
            i += 2
            continue
        if ch in ('"', "'"):
            in_str = ch
            i += 1
            continue
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return i
        i += 1

    return -1


def parse_moz_document_css(css_text: str) -> Dict[str, str]:
    """Extract {domain: css_body} from @-moz-document domain(...) blocks."""
    result: Dict[str, str] = {}
    idx = 0
    n = len(css_text)

    while idx < n:
        pos = css_text.find("@-moz-document", idx)
        if pos == -1:
            break
        brace_open = css_text.find("{", pos)
        if brace_open == -1:
            break
        brace_close = _find_matching_brace(css_text, brace_open)
        if brace_close == -1:
            break

        header = css_text[pos:brace_open]
        body = css_text[brace_open + 1 : brace_close].strip()
        domains = [
            (m.group(1) or m.group(2) or m.group(3)).strip().lower()
            for m in _DOMAIN_RE.finditer(header)
        ]
        for domain in domains:
            if not domain:
                continue
            if domain in result:
                result[domain] = f"{result[domain]}\n{body}"
            else:
                result[domain] = body

        idx = brace_close + 1

    return result


def build_theme_payload(
    colors_file: str = DEFAULT_COLORS_FILE,
    websites_dir: str = DEFAULT_WEBSITES_DIR,
) -> Dict[str, object]:
    """Build the native messaging theme payload from matugen palette and dusky_sites CSS."""
    palette = ""
    if colors_file and os.path.isfile(colors_file):
        with open(colors_file, "r", encoding="utf-8") as f:
            palette = f.read()

    sites: Dict[str, str] = {}
    if websites_dir and os.path.isdir(websites_dir):
        for filename in sorted(os.listdir(websites_dir)):
            if not filename.endswith(".css"):
                continue
            filepath = os.path.join(websites_dir, filename)
            if not os.path.isfile(filepath):
                continue
            with open(filepath, "r", encoding="utf-8") as f:
                raw_css = f.read()

            parsed = parse_moz_document_css(raw_css)
            if parsed:
                for domain, body in parsed.items():
                    if domain in sites:
                        sites[domain] = f"{sites[domain]}\n{body}"
                    else:
                        sites[domain] = body
            else:
                stem = filename[:-4].lower()
                domain = stem if "." in stem else f"{stem}.com"
                sites[domain] = raw_css.strip()

    hasher = hashlib.sha256()
    hasher.update(palette.encode("utf-8"))
    for domain in sorted(sites.keys()):
        hasher.update(domain.encode("utf-8"))
        hasher.update(b"\0")
        hasher.update(sites[domain].encode("utf-8"))
        hasher.update(b"\0")

    return {
        "type": "theme_update",
        "palette": palette,
        "sites": sites,
        "version": hasher.hexdigest()[:16],
    }


def _compute_watch_state(colors_file: str, websites_dir: str) -> Tuple[object, ...]:
    state = []
    try:
        st = os.stat(colors_file)
        state.append((colors_file, st.st_mtime_ns, st.st_size))
    except OSError:
        state.append((colors_file, None, None))

    if os.path.isdir(websites_dir):
        for filename in sorted(os.listdir(websites_dir)):
            if not filename.endswith(".css"):
                continue
            path = os.path.join(websites_dir, filename)
            try:
                st = os.stat(path)
                state.append((path, st.st_mtime_ns, st.st_size))
            except OSError:
                continue
    return tuple(state)


def _send_message(payload: Dict[str, object], lock: threading.Lock) -> None:
    encoded = json.dumps(payload, separators=(",", ":")).encode("utf-8")
    header = struct.pack("<I", len(encoded))
    with lock:
        sys.stdout.buffer.write(header)
        sys.stdout.buffer.write(encoded)
        sys.stdout.buffer.flush()


def _read_message() -> Optional[Dict[str, object]]:
    raw_len = sys.stdin.buffer.read(4)
    if len(raw_len) < 4:
        return None
    msg_len = struct.unpack("<I", raw_len)[0]
    if msg_len == 0 or msg_len > 16 * 1024 * 1024:
        return None
    raw_msg = sys.stdin.buffer.read(msg_len)
    if len(raw_msg) < msg_len:
        return None
    return json.loads(raw_msg.decode("utf-8"))


def main() -> None:
    colors_file = os.environ.get("MATUGEN_CHROME_COLORS_FILE", DEFAULT_COLORS_FILE)
    websites_dir = os.environ.get("MATUGEN_CHROME_WEBSITES_DIR", DEFAULT_WEBSITES_DIR)

    stdout_lock = threading.Lock()
    stop_event = threading.Event()
    last_state = _compute_watch_state(colors_file, websites_dir)
    last_version = [None]

    def push_if_changed(force: bool = False) -> None:
        payload = build_theme_payload(colors_file, websites_dir)
        if force or payload["version"] != last_version[0]:
            last_version[0] = payload["version"]
            _send_message(payload, stdout_lock)

    def watcher() -> None:
        nonlocal last_state
        last_heartbeat = time.monotonic()
        while not stop_event.wait(POLL_INTERVAL_SECONDS):
            try:
                state = _compute_watch_state(colors_file, websites_dir)
                if state != last_state:
                    last_state = state
                    push_if_changed(force=False)
                    last_heartbeat = time.monotonic()
                elif time.monotonic() - last_heartbeat >= HEARTBEAT_INTERVAL_SECONDS:
                    # Keep Chrome MV3 service worker & native port alive across idle periods
                    _send_message({"type": "ping"}, stdout_lock)
                    last_heartbeat = time.monotonic()
            except Exception:
                pass

    push_if_changed(force=True)
    thread = threading.Thread(target=watcher, daemon=True)
    thread.start()

    try:
        while True:
            msg = _read_message()
            if msg is None:
                break
            if msg.get("type") == "get_theme":
                push_if_changed(force=True)
    finally:
        stop_event.set()


if __name__ == "__main__":
    main()
