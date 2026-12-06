#!/usr/bin/env python3
"""Strukturtest (Issue #288, Epic #279 A1, T15/AC-9): Der Ordner `SmartCart/Claude/` gehört nur zum App-Ziel.

Die drei Claude-Dateien stehen in den Sources von `Restock` und in keinem anderen Ziel (Widget, Teilen-Erweiterung,
Tests); die drei Testdateien nur in `RestockTests`. Gelesen wird `project.pbxproj`, weil das Bündel die
Zielzugehörigkeit nicht kennt. Dazu: der Test steht in der CI-Liste „Strukturtests (Python)“."""
import re
import unittest
from pathlib import Path

R = Path(__file__).resolve().parent.parent
PBX = R / "Restock.xcodeproj" / "project.pbxproj"
CI = R / ".github" / "workflows" / "ci.yml"
APP_FILES = {"ServiceClient.swift", "SessionStore.swift", "KeychainSessionStore.swift"}
# Weitere Dateien der Gruppe aus späteren Schritten (A4, #291: Abschrift); ihre Zielzugehörigkeit prüft RestockTests/ClaudeTranscriptTests.
GROUP_OTHERS = {"ClaudeTranscript.swift"}
TEST_FILES = {"ServiceClientTests.swift", "KeychainSessionStoreTests.swift", "ClaudeServiceTests.swift"}
TARGETS = {"Restock", "SmartCartWidgets", "RestockShareExtension", "RestockTests", "RestockUITests"}


def _objects(text):
    """id → Rumpf jedes Objekts der Form `ID /* … */ = { … };` (eine Ebene, reicht für Ziele und Phasen)."""
    out = {}
    for m in re.finditer(r"^\t\t([0-9A-F]{24}) (?:/\* .*? \*/ )?= \{\n(.*?)^\t\t\};", text, re.M | re.S):
        out[m.group(1)] = m.group(2)
    return out


def sources_by_target(text):
    objs = _objects(text)
    result = {}
    for body in objs.values():
        if "isa = PBXNativeTarget;" not in body:
            continue
        name = re.search(r"^\t\t\tname = (\S+);", body, re.M).group(1)
        phases = re.search(r"buildPhases = \((.*?)\);", body, re.S).group(1)
        files = set()
        for pid in re.findall(r"([0-9A-F]{24}) /\* Sources \*/", phases):
            pbody = objs.get(pid, "")
            files |= set(re.findall(r"/\* (\S+?\.swift) in Sources \*/", pbody))
        result[name] = files
    return result


def claude_group_children(text):
    objs = _objects(text)
    for body in objs.values():
        if "isa = PBXGroup;" in body and re.search(r"^\t\t\tpath = Claude;", body, re.M):
            return set(re.findall(r"/\* (\S+?\.swift) \*/", body))
    return None


class ClaudeFolderTargetsTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = PBX.read_text(encoding="utf-8")
        cls.sources = sources_by_target(cls.text)

    def test_all_targets_found(self):
        self.assertTrue(TARGETS <= set(self.sources), f"Ziele gefunden: {sorted(self.sources)}")

    def test_app_files_only_in_restock(self):
        for target in TARGETS:
            hits = APP_FILES & self.sources.get(target, set())
            if target == "Restock":
                self.assertEqual(hits, APP_FILES, f"fehlt in Restock: {sorted(APP_FILES - hits)}")
            else:
                self.assertEqual(hits, set(), f"{target} kompiliert {sorted(hits)}")

    def test_test_files_only_in_restock_tests(self):
        for target in TARGETS:
            hits = TEST_FILES & self.sources.get(target, set())
            if target == "RestockTests":
                self.assertEqual(hits, TEST_FILES, f"fehlt in RestockTests: {sorted(TEST_FILES - hits)}")
            else:
                self.assertEqual(hits, set(), f"{target} kompiliert {sorted(hits)}")

    def test_claude_group_holds_the_app_files(self):
        self.assertEqual(claude_group_children(self.text), APP_FILES | GROUP_OTHERS)
        for name in APP_FILES:
            self.assertTrue((R / "SmartCart" / "Claude" / name).is_file(), name)

    def test_listed_in_ci_structural_tests(self):
        ci = CI.read_text(encoding="utf-8")
        block = ci.split("name: Strukturtests (Python)", 1)[1].split("- name:", 1)[0]
        self.assertIn("scripts/test_claude_folder_targets.py", block)


if __name__ == "__main__":
    unittest.main()
