#!/usr/bin/env python3
"""Wächter gegen Geheimnisse im Repo (Issue #296, B2, T6; Spec docs/specs/services/claude-dienst-inbetriebnahme.md).

Kein versioniertes `.p8` und kein Schlüsselblock: eine BEGIN-Zeile eines privaten Schlüssels, auf die unmittelbar eine
Base64-Zeile mit mindestens 40 Zeichen folgt, dieselbe Kopfzeile einzeilig mit maskiertem Umbruch (wörtlich Backslash-n)
und mindestens 40 Base64-Zeichen (so stehen Apple-/APNs-Schlüssel in Umgebungsdateien), oder ein privater JWK
(JSON-Objekt mit `"kty"` und einem `"d"` aus mindestens 40 Base64url-Zeichen). Erwähnungen wie `AuthKey_*.p8` in Doku
und Workflows sind erlaubt.
Gelesen wird `git ls-files`, also genau das, was im Repo steht. Die Marke wird zusammengesetzt, damit diese Datei
selbst keinen Treffer für Geheimnis-Wächter liefert."""
import re
import subprocess
import unittest
from pathlib import Path

R = Path(__file__).resolve().parent.parent
CI = R / ".github" / "workflows" / "ci.yml"
MARK = "PRIVATE" + " " + "KEY"
BEGIN = re.compile(r"-----BEGIN [A-Z ]*" + MARK + r"-----")
BASE64 = re.compile(r"^[A-Za-z0-9+/=]{40,}$")
ESCAPED = re.compile(BEGIN.pattern + r"(?:\\n)+[A-Za-z0-9+/=]{40,}")
JSON_OBJECT = re.compile(r"\{[^{}]*\}")
JWK_KTY = re.compile(r'\\?"kty\\?"\s*:')
JWK_D = re.compile(r'\\?"d\\?"\s*:\s*\\?"[A-Za-z0-9_-]{40,}')


def tracked_files(root):
    out = subprocess.run(["git", "ls-files", "-z"], cwd=root, capture_output=True, check=True).stdout
    return [p for p in out.decode("utf-8").split("\0") if p]


def key_blocks(text):
    """Zeilennummern (ab 1) jeder BEGIN-Zeile, auf die eine Base64-Zeile folgt, jeder einzeiligen Form mit maskiertem
    Umbruch und jedes privaten JWK (Zeile, in der das Objekt beginnt)."""
    lines = text.splitlines()
    hits = {i + 1 for i, line in enumerate(lines[:-1]) if BEGIN.search(line) and BASE64.match(lines[i + 1].strip())}
    hits |= {i + 1 for i, line in enumerate(lines) if ESCAPED.search(line)}
    for m in JSON_OBJECT.finditer(text):
        if JWK_KTY.search(m.group()) and JWK_D.search(m.group()):
            hits.add(text.count("\n", 0, m.start()) + 1)
    return sorted(hits)


class KeyBlockDetectorTests(unittest.TestCase):
    """Der Prüfer selbst: erkennt einen Block, lässt Erwähnungen durch (Beispiel ohne echten Schlüssel)."""

    def test_detects_block_and_ignores_mentions(self):
        begin, end = f"-----BEGIN {MARK}-----", f"-----END {MARK}-----"
        fake = f"{begin}\n" + "QUJD" * 16 + f"\n{end}\n"
        self.assertEqual(key_blocks(fake), [1])
        self.assertEqual(key_blocks(f"APPLE_PRIVATE_KEY steht in AuthKey_*.p8\n{begin}\n…\n"), [])

    def test_detects_escaped_single_line_form(self):
        begin, end = f"-----BEGIN {MARK}-----", f"-----END {MARK}-----"
        nl, var = "\\" + "n", "APNS_" + MARK.replace(" ", "_")  # wörtlich Backslash-n, wie in Umgebungsdateien
        fake = "# Kommentar\n" + f'{var}="{begin}{nl}' + "QUJD" * 16 + f'{nl}{end}"\n'
        self.assertEqual(key_blocks(fake), [2])
        # Kopfzeile ohne Nutzlast, zu kurze Nutzlast oder Platzhalter: kein Treffer
        self.assertEqual(key_blocks(f"Format: {begin}{nl}…{nl}{end}\n"), [])
        self.assertEqual(key_blocks(f'{var}="{begin}{nl}' + "QUJD" * 4 + f'{nl}{end}"\n'), [])
        self.assertEqual(key_blocks(f'{var}="{begin}{nl}<platzhalter>{nl}{end}"\n'), [])

    def test_detects_private_jwk(self):
        d, q = "QUJD_-" * 8, '"'
        bq = "\\" + q  # maskiertes Anführungszeichen, wie in einer Umgebungsdatei
        self.assertEqual(key_blocks("x\n{" + f"{q}kty{q}: {q}EC{q}, {q}d{q}: {q}{d}{q}, {q}x{q}: {q}abc{q}" + "}\n"), [2])
        self.assertEqual(key_blocks("JWK={" + f"{bq}kty{bq}:{bq}EC{bq},{bq}d{bq}:{bq}{d}{bq}" + "}\n"), [1])
        # öffentlicher JWK, kurzer Platzhalter, "d" ohne "kty": kein Treffer
        self.assertEqual(key_blocks("{" + f"{q}kty{q}: {q}EC{q}, {q}x{q}: {q}{d}{q}, {q}y{q}: {q}{d}{q}" + "}"), [])
        self.assertEqual(key_blocks("{" + f"{q}kty{q}: {q}EC{q}, {q}d{q}: {q}test-d{q}" + "}"), [])
        self.assertEqual(key_blocks("{" + f"{q}d{q}: {q}{d}{q}" + "}"), [])


class NoKeysInRepoTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.files = tracked_files(R)

    def test_no_p8_files(self):
        self.assertTrue(self.files, "git ls-files liefert nichts")
        self.assertEqual([p for p in self.files if p.lower().endswith(".p8")], [])

    def test_no_private_key_blocks(self):
        hits = []
        for rel in self.files:
            path = R / rel
            if not path.is_file() or path.stat().st_size > 5_000_000:
                continue
            try:
                text = path.read_text(encoding="utf-8")
            except UnicodeDecodeError:
                continue
            hits += [f"{rel}:{n}" for n in key_blocks(text)]
        self.assertEqual(hits, [], "Schlüsselblock im Repo")

    def test_listed_in_ci_structural_tests(self):
        ci = CI.read_text(encoding="utf-8")
        block = ci.split("name: Strukturtests (Python)", 1)[1].split("- name:", 1)[0]
        self.assertIn("scripts/test_keine_schluessel_im_repo.py", block)


if __name__ == "__main__":
    unittest.main()
