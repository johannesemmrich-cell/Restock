#!/usr/bin/env python3
"""Strukturtest für das Prüfskript des ersten echten ChatGPT-Laufs (Issue #376, Spec
docs/specs/services/chatgpt-lauf-pruefen.md).

Das Skript liest nur: Abfragen ausschließlich SELECT, keine Geheimnisdateien, keine Ausgabe von Token, Kontokennungen oder
ganzen Datensätzen. Geprüft wird der Text des Skripts; ausgeführt wird es nur für Aufruffehler (Exit 2) und mit einem
gefälschten `ssh`, das scheitert (Exit 3), nie gegen den Server. Die Verbotswörter werden aus Teilen zusammengesetzt, damit
diese Datei selbst keinen Treffer liefert."""
import os
import re
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path

R = Path(__file__).resolve().parent.parent
SCRIPT = R / "scripts" / "check-chatgpt-lauf.sh"
CI = R / ".github" / "workflows" / "ci.yml"

WRITE_WORDS = ["INS" + "ERT", "UPD" + "ATE", "DEL" + "ETE", "DR" + "OP", "ALT" + "ER", "TRUN" + "CATE"]
COPY_FROM = re.compile(r"\bCO" + r"PY\b[^\n]*\bFROM\b", re.IGNORECASE)
SECRET_FILES = ["server" + ".env", "secrets" + ".env"]
FORBIDDEN_OUTPUT = ["access" + "_token", "account" + "_id"]
SUB = re.compile(r"\b" + "s" + "ub" + r"\b")
PAYLOAD = re.compile(r"payload")
PAYLOAD_ALLOWED = re.compile(r"payload->>'clientId'")


def code_lines(text):
    """Zeilen ohne reine Kommentarzeilen (Kopfkommentare dürfen Verbotenes erklären)."""
    return [line for line in text.splitlines() if not line.lstrip().startswith("#")]


def write_sql_hits(text):
    """Jedes Schreibwort als ganzes Wort (ohne Beachtung der Schreibweise) und COPY … FROM in Codezeilen."""
    hits = []
    for line in code_lines(text):
        for word in WRITE_WORDS:
            if re.search(r"\b" + word + r"\b", line, re.IGNORECASE):
                hits.append(word)
        if COPY_FROM.search(line):
            hits.append("COPY FROM")
    return hits


def bare_payload_uses(text):
    """Jede Verwendung von payload, die nicht genau payload->>'clientId' ist."""
    hits = []
    for line in code_lines(text):
        allowed = {m.start() for m in PAYLOAD_ALLOWED.finditer(line)}
        hits += [line for m in PAYLOAD.finditer(line) if m.start() not in allowed]
    return hits


def read_script():
    return SCRIPT.read_text(encoding="utf-8")


class DetectorTests(unittest.TestCase):
    """Die Prüfer selbst: erkennen Verbotenes an einem Beispiel und lassen Erlaubtes durch."""

    def test_write_sql_detector(self):
        bad = 'psql -Atc "' + "del" + "ete from orders" + '"\n'
        self.assertEqual(write_sql_hits(bad), ["DEL" + "ETE"])
        self.assertEqual(write_sql_hits('psql -Atc "' + "CO" + "PY t FROM '/tmp/x'" + '"\n'), ["COPY FROM"])
        self.assertEqual(write_sql_hits('psql -Atc "SELECT count(*) FROM orders"\n'), [])
        self.assertEqual(write_sql_hits("# hier steht nie " + "UPD" + "ATE\n"), [])

    def test_payload_detector(self):
        self.assertEqual(bare_payload_uses("WHERE payload->>'clientId' = 'x'\n"), [])
        self.assertEqual(len(bare_payload_uses("SELECT payload FROM oauth_records\n")), 1)


class ScriptTextTests(unittest.TestCase):
    """AC-1 bis AC-6 am Text des Skripts."""

    def test_exists_and_executable(self):  # Test 1, AC-1
        self.assertTrue(SCRIPT.is_file(), f"{SCRIPT} fehlt")
        self.assertTrue(os.access(SCRIPT, os.X_OK), f"{SCRIPT} ist nicht ausführbar")

    def test_header(self):  # AC-1
        lines = read_script().splitlines()
        self.assertEqual(lines[0], "#!/usr/bin/env bash")
        self.assertIn("set -euo pipefail", lines[:15])

    def test_only_select(self):  # Test 2, AC-1
        text = read_script()
        self.assertEqual(write_sql_hits(text), [])
        self.assertIn("SELECT", text)

    def test_no_secrets_and_no_forbidden_output(self):  # Test 3, AC-2
        text = read_script()
        for name in SECRET_FILES:
            self.assertNotIn(name, text)
        self.assertNotRegex("\n".join(code_lines(text)), r"[\s/'\"]\.env\b")
        for word in FORBIDDEN_OUTPUT:
            self.assertNotIn(word, "\n".join(code_lines(text)))
        self.assertEqual([l for l in code_lines(text) if SUB.search(l)], [])
        self.assertEqual(bare_payload_uses(text), [])

    def test_access_and_parameters(self):  # Test 4, AC-3
        text = read_script()
        self.assertIn("ssh rennwienix", text)
        self.assertRegex(text, r"\$\{2:-ChatGPT-Test 376\}")
        self.assertIn("exit 2", text)
        self.assertIn("https://chatgpt.com/oauth/client.json", text)

    def test_exit_codes_and_messages(self):  # AC-5, AC-6
        text = read_script()
        for needle in ["exit 1", "exit 3", "FEHLER (nicht nein)", "Erster fehlender Schritt:",
                       "Werkzeugname wird nicht protokolliert", "nicht zugelassene Anmeldeart",
                       "Client-Authentisierung"]:
            self.assertIn(needle, text)

    def test_six_steps_named(self):  # AC-4
        text = read_script()
        for name in ["Dienststand", "Angemeldet", "Zugriffsprotokoll", "Gelesen", "Eingetragen", "In der App angekommen"]:
            self.assertIn(name, text)


class ScriptRunTests(unittest.TestCase):
    """Aufruffehler und SSH-Fehler, lokal ohne Server (AC-3, AC-5)."""

    def run_script(self, *args, path=None):
        env = dict(os.environ)
        if path:
            env["PATH"] = f"{path}:{env['PATH']}"
        return subprocess.run(["bash", str(SCRIPT), *args], capture_output=True, text=True, env=env, timeout=60)

    def test_missing_since_exits_2(self):
        self.assertTrue(SCRIPT.is_file(), f"{SCRIPT} fehlt")
        self.assertEqual(self.run_script().returncode, 2)

    def test_invalid_name_exits_2(self):
        self.assertTrue(SCRIPT.is_file(), f"{SCRIPT} fehlt")
        self.assertEqual(self.run_script("2026-12-13T07:00:00Z", "x'; SELECT 1; --").returncode, 2)

    def test_invalid_since_exits_2(self):
        self.assertTrue(SCRIPT.is_file(), f"{SCRIPT} fehlt")
        self.assertEqual(self.run_script("gestern").returncode, 2)

    def test_ssh_failure_exits_3_not_1(self):  # Test 7
        self.assertTrue(SCRIPT.is_file(), f"{SCRIPT} fehlt")
        with tempfile.TemporaryDirectory() as d:
            fake = Path(d) / "ssh"
            fake.write_text("#!/bin/sh\necho 'ssh: connect to host rennwienix: Connection refused' >&2\nexit 255\n")
            fake.chmod(fake.stat().st_mode | stat.S_IXUSR)
            res = self.run_script("2026-12-13T07:00:00Z", path=d)
        self.assertEqual(res.returncode, 3, res.stdout + res.stderr)
        self.assertIn("FEHLER (nicht nein)", res.stdout + res.stderr)


class CiEntryTests(unittest.TestCase):
    def test_listed_in_structure_tests(self):  # Test 5, AC-7
        text = CI.read_text(encoding="utf-8")
        start = text.index("name: Strukturtests (Python)")
        end = text.find("- name:", start + 1)
        self.assertIn("scripts/test_check_chatgpt_lauf.py", text[start:end if end != -1 else None])


if __name__ == "__main__":
    unittest.main()
