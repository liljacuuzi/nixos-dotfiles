import os
import tempfile
import unittest
from pathlib import Path

from matugen_chrome_host import build_theme_payload, parse_moz_document_css


REPO_ROOT = Path(__file__).resolve().parents[3]
DUSKY_SITES_DIR = REPO_ROOT / "config" / "dusky_sites"


class TestMatugenChromeHost(unittest.TestCase):
    def test_parse_simple_moz_document(self):
        css = '@-moz-document domain("github.com") {\n    :root { --a: 1; }\n}\n'
        parsed = parse_moz_document_css(css)
        self.assertEqual(list(parsed.keys()), ["github.com"])
        self.assertIn(":root { --a: 1; }", parsed["github.com"])
        self.assertNotIn("@-moz-document", parsed["github.com"])

    def test_parse_nested_at_rules_and_strings(self):
        css = (
            '@-moz-document domain("example.com"), domain("sub.example.com") {\n'
            '  /* comment with } brace */\n'
            '  @media (prefers-color-scheme: dark) {\n'
            '    body::after { content: "}"; color: var(--primary); }\n'
            '  }\n'
            '  @keyframes pulse { 0% { opacity: 0; } 100% { opacity: 1; } }\n'
            '}\n'
        )
        parsed = parse_moz_document_css(css)
        self.assertIn("example.com", parsed)
        self.assertIn("sub.example.com", parsed)
        body = parsed["example.com"]
        self.assertIn('@media (prefers-color-scheme: dark)', body)
        self.assertIn('content: "}"', body)
        self.assertIn('@keyframes pulse', body)
        self.assertNotIn("@-moz-document", body)

    def test_parse_real_dusky_sites(self):
        with tempfile.TemporaryDirectory() as tmp:
            colors_file = os.path.join(tmp, "firefox_websites.css")
            with open(colors_file, "w", encoding="utf-8") as f:
                f.write(":root { --background: #111111; --primary: #abcdef; }\n")
            payload = build_theme_payload(colors_file, str(DUSKY_SITES_DIR))
            sites = payload["sites"]
            for domain in ("github.com", "youtube.com", "music.youtube.com"):
                self.assertIn(domain, sites)
                self.assertTrue(sites[domain].strip(), f"empty CSS for {domain}")
                self.assertNotIn("@-moz-document", sites[domain])

    def test_build_theme_payload_version_changes_on_palette_update(self):
        with tempfile.TemporaryDirectory() as tmp:
            colors_file = os.path.join(tmp, "firefox_websites.css")
            sites_dir = os.path.join(tmp, "sites")
            os.makedirs(sites_dir)
            with open(os.path.join(sites_dir, "github.css"), "w", encoding="utf-8") as f:
                f.write('@-moz-document domain("github.com") { body { color: var(--primary); } }')

            with open(colors_file, "w", encoding="utf-8") as f:
                f.write(":root { --primary: #112233; }\n")
            p1 = build_theme_payload(colors_file, sites_dir)

            with open(colors_file, "w", encoding="utf-8") as f:
                f.write(":root { --primary: #445566; }\n")
            p2 = build_theme_payload(colors_file, sites_dir)

            self.assertEqual(p1["type"], "theme_update")
            self.assertIn("--primary: #112233;", p1["palette"])
            self.assertIn("--primary: #445566;", p2["palette"])
            self.assertNotEqual(p1["version"], p2["version"])


if __name__ == "__main__":
    unittest.main()
