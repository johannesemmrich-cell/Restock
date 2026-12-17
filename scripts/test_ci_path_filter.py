#!/usr/bin/env python3
"""Strukturtest für Issue #114: Pfadprüfung der macOS-Jobs in ci.yml.

Prüft (1) die reine Regel scripts/ci_changed_paths.py und (2) den Aufbau in ci.yml:
jeder macOS-Job startet immer (gleicher Check-Name, auch je Matrix-Hälfte), hängt nur an
`changes`, läuft ohne app-relevante Änderung auf Linux und überspringt dann jeden Schritt
außer Checkout, Pfadprüfung, Hinweis und den Python-Strukturtests."""
import re
import subprocess
import sys
import unittest
from pathlib import Path
import yaml

R = Path(__file__).resolve().parent.parent
CI = R / ".github/workflows/ci.yml"
SCRIPT = R / "scripts/ci_changed_paths.py"
sys.path.insert(0, str(R / "scripts"))
import ci_changed_paths as ccp  # noqa: E402

MACOS_JOBS = ("test", "release-build", "ui-test", "share-extension")
RUNNER = "${{ needs.changes.outputs.macos == 'false' && 'ubuntu-latest' || 'xcode-27' }}"  # Issue #358
TIMEOUTS = {"test": 30, "release-build": 30, "ui-test": 60, "share-extension": 45}
GATE = "env.RUN_MACOS != 'false'"
UNGATED = {"Regression-Testhinweis", "actions/checkout@v4", "Pfadprüfung", "Strukturtests (Python)"}


class Rule(unittest.TestCase):
    def test_doc_and_workflow_only_skips_macos(self):
        for paths in (["docs/specs/ci/x.md"], ["CLAUDE.md", "BACKLOG.md"], ["server/app.py"],
                      ["docs/vertrag/v1.md"], [".github/workflows/testflight.yml"], [".github/crash-recipient.asc"],
                      ["scripts/test_asc_texts.py", "scripts/asc_check.py"], ["scripts/test_ci_xcode_select.py"], ["docs/testflight-setup.md"],
                      # #318 F004 Gegenprobe: .stringsdict ist keine .strings-Endung
                      ["docs/a.stringsdict"]):
            self.assertFalse(ccp.needs_macos(paths), paths)

    def test_app_relevant_paths_need_macos(self):
        for path in ("SmartCart/Views/HomeView.swift", "RestockTests/X.swift", "RestockUITests/Y.swift",
                     "Restock.xcodeproj/project.pbxproj", ".github/workflows/ci.yml", "docs/appstore/de.md",
                     "docs/cloudkit/private-schema-aktuell.ckdb", "data/price-catalog/catalog.json",
                     "scripts/ci_failed_ui_tests.py",
                     # #358: Auswahl- und Prüfskripte der macOS-Jobs und des TestFlight-Ablaufs
                     "scripts/ci-select-xcode.sh", "scripts/ci-pick-simulator.sh", "scripts/check_archive_sdk.py",
                     "scripts/run-share-extension-uitest.sh",
                     "scripts/make-test-receipt-image.swift", "scripts/ci_changed_paths.py", "project.yml",
                     "SmartCart/README.md", "RestockShareExtension/Info.plist", "Restock.storekit",
                     # #318: die App liest den Vertrag (ClaudeTranscriptTests); ähnlich klingende Pfade bleiben macOS.
                     "contracts/claude/valid/a.json", "contracts/a.json", ".dockerignore.bak", "server.dockerignore",
                     "x/.dockerignore", ".claudex/a", ".claude", ".gitignore",
                     # #318 F001: PrivacyManifestTests durchsucht das ganze Repo nach *.strings.
                     ".claude/x/Localizable.strings", "docs/artifacts/x/Localizable.strings", "server/a.strings",
                     "docs/x/Foo.xcstrings", ".claude/A.STRINGS",
                     # #318 F004: auch Ordner mit dieser Endung (PrivacyManifestTests nimmt sie auf)
                     "docs/x.strings/readme.md", ".claude/a.strings/b.json", "server/l.XCSTRINGS/x.txt"):
            self.assertTrue(ccp.needs_macos([path]), path)
            self.assertTrue(ccp.needs_macos(["docs/specs/a.md", path]), "gemischt: " + path)

    def test_service_pr_patterns_skip_macos(self):
        # AC-6 (#318): Muster der Dienst-PRs #316 und #317.
        pr316 = [".dockerignore", ".github/workflows/server.yml", "CLAUDE.md", "docs/specs/services/x.md",
                 "docs/vertrag/claude-verbindung.md", "server/Dockerfile", "server/src/main.ts"]
        pr317 = [".claude/gate-events.jsonl", "CLAUDE.md", "docs/briefings/x.md", "server/src/apns.ts"]
        for paths in (pr316, pr317, [".claude/commands/00-intake.md", ".claude/openspec.yaml",
                                     ".claude/settings.json"], [".dockerignore"]):
            self.assertFalse(ccp.needs_macos(paths), paths)

    def test_contract_change_needs_macos(self):
        # AC-7 (#318): RestockTests/ClaudeTranscriptTests liest contracts/claude/**.
        self.assertTrue(ccp.needs_macos(["server/src/main.ts", "contracts/claude/schema/x.json"]))

    def test_empty_or_odd_input_falls_back_to_macos(self):
        self.assertTrue(ccp.needs_macos([]))
        self.assertTrue(ccp.needs_macos(["", "  "]))
        self.assertTrue(ccp.needs_macos(["docs/../SmartCart/x.swift"]))
        self.assertTrue(ccp.needs_macos(["/docs/x.md"]))

    def test_rename_out_of_appstore_needs_macos(self):
        # Mit --no-renames meldet git eine Umbenennung als Löschung + Neuanlage: beide Pfade zählen.
        self.assertTrue(ccp.needs_macos(["docs/appstore/de.md", "docs/x/de.md"]))

    def test_cli_prints_true_or_false(self):
        run = lambda text: subprocess.run([sys.executable, "-I", str(SCRIPT)], input=text, capture_output=True,
                                          text=True, check=True).stdout.strip()
        self.assertEqual(run("docs/specs/a.md\nCLAUDE.md\n"), "false")
        self.assertEqual(run("docs/specs/a.md\nSmartCart/A.swift\n"), "true")
        self.assertEqual(run(""), "true")


class Workflow(unittest.TestCase):
    def setUp(self):
        self.jobs = yaml.safe_load(CI.read_text())["jobs"]

    def test_changes_job_is_linux_and_exports_macos(self):
        job = self.jobs["changes"]
        self.assertEqual(job["runs-on"], "ubuntu-latest")
        self.assertEqual(job["outputs"]["macos"], "${{ steps.filter.outputs.macos }}")
        run = next(s for s in job["steps"] if s.get("id") == "filter")["run"]
        self.assertIn("python3 -I scripts/ci_changed_paths.py", run)
        self.assertIn('MACOS=true', run, "im Zweifel macOS")
        self.assertIn('"$PR_BASE...$PR_HEAD"', run)
        self.assertIn('"$PUSH_BEFORE..$PUSH_SHA"', run)
        # Umbenennung = alter und neuer Pfad; Pfade unquotiert (Adversary F001).
        self.assertEqual(run.count("git -c core.quotePath=false diff --no-renames --name-only"), 2)
        self.assertEqual(run.count("--no-renames"), 2)
        self.assertEqual(run.count("core.quotePath=false"), 2)
        checkout = job["steps"][0]
        self.assertEqual(checkout.get("with", {}).get("fetch-depth"), 0)

    def test_macos_jobs_always_start_and_switch_runner(self):
        for name in MACOS_JOBS:
            job = self.jobs[name]
            self.assertEqual(job["needs"], "changes", name)
            self.assertEqual(job["if"], "${{ !cancelled() }}", name)
            self.assertEqual(job["runs-on"], RUNNER, name)
            self.assertEqual(job["timeout-minutes"], TIMEOUTS[name], name)
            self.assertEqual(job["env"]["RUN_MACOS"], "${{ needs.changes.outputs.macos }}", name)

    def test_every_macos_step_is_gated(self):
        for name in MACOS_JOBS:
            steps = self.jobs[name]["steps"]
            names = [s.get("name") or s.get("uses") for s in steps]
            self.assertIn("Pfadprüfung", names, name)
            for step, label in zip(steps, names):
                if label in UNGATED:
                    self.assertNotIn("if", step, f"{name}: {label} muss immer laufen")
                else:
                    self.assertIn(GATE, step.get("if", ""), f"{name}: {label} ohne Pfadprüfung")

    def test_python_structure_tests_run_every_time_and_include_this_test(self):
        step = next(s for s in self.jobs["test"]["steps"] if s.get("name") == "Strukturtests (Python)")
        self.assertNotIn("if", step)
        for t in ("test_ci_path_filter.py", "test_ci_release_build.py", "test_ci_share_extension.py",
                  "test_ci_ui_retry.py", "test_ci_xcode_select.py"):
            self.assertIn("scripts/" + t, step["run"])
        # Auf Linux liest `python3 -I` keine Nutzerinstallation von pip: PyYAML aus dem Systempaket.
        self.assertIn("sudo apt-get update -q\n", step["run"])
        self.assertLess(step["run"].index("sudo apt-get update -q"),
                        step["run"].index("sudo apt-get install -y -q python3-yaml"))
        self.assertIn('python3 -I -c "import yaml"', step["run"])

    def test_changes_job_falls_back_to_macos_on_unknown_diff(self):
        run = next(s for s in self.jobs["changes"]["steps"] if s.get("id") == "filter")["run"]
        self.assertIn("|| MACOS=true", run, "Skriptfehler = macOS")
        self.assertIn('[ "$MACOS" = "false" ] || MACOS=true', run, "nur ein klares false überspringt")
        self.assertIn("0000000000000000000000000000000000000000", run, "erster Push eines Zweigs = macOS")

    def test_ui_matrix_unchanged(self):
        self.assertEqual(self.jobs["ui-test"]["strategy"]["matrix"]["half"], ["A", "B", "C", "D", "E"])
        self.assertEqual(self.jobs["ui-test"]["name"], "ui-test (${{ matrix.half }})")


SWIFT_DIRS = ("RestockTests", "RestockUITests", "SmartCart", "SmartCartWidgets", "RestockShareExtension")
# Reine Schreibziele lokaler UI-Aufnahmen (in der CI wird dort nichts gelesen).
WRITE_ONLY_PREFIXES = ("docs/artifacts/",)
LITERAL = re.compile(r'"((?:[^"\\\n]|\\.)*)"')


def swift_repo_paths():
    """(Datei, Pfad) je Swift-Zeichenkette, die mit einem Eintrag der Repo-Wurzel beginnt.
    Eine Interpolation `\\(…)` schneidet ab; das Anfangsstück zählt."""
    roots = {p.name for p in R.iterdir() if p.name != ".git"}
    out = []
    for d in SWIFT_DIRS:
        for f in sorted((R / d).rglob("*.swift")):
            for m in LITERAL.finditer(f.read_text(encoding="utf-8")):
                text = m.group(1).split("\\(")[0]
                if text.split("/")[0] in roots:
                    out.append((f.relative_to(R).as_posix(), text))
    return out


def ci_scripts():
    """Skripte, die die macOS-Jobs aufrufen (Python-Strukturtests ausgenommen, sie laufen immer; der Job
    `changes` mit der Regel selbst läuft auf Linux und ist kein Eingang der macOS-Jobs)."""
    jobs = yaml.safe_load(CI.read_text(encoding="utf-8"))["jobs"]
    text = yaml.safe_dump({name: jobs[name] for name in MACOS_JOBS}, allow_unicode=True)
    return sorted({m for m in re.findall(r"scripts/[\w.-]+", text) if not Path(m).name.startswith("test_")})


def repo_claude_refs(text):
    """`.claude`-Treffer, die kein Pfad unter dem Nutzerverzeichnis sind."""
    bad = []
    for m in re.finditer(r"\.claude\b", text):
        if not text[max(0, m.start() - 7):m.start()].endswith(("$HOME/", "{HOME}/", "~/")):
            bad.append(text[max(0, m.start() - 20):m.end() + 20])
    return bad


KNOWN_DIRECTORY_SCANS = {
    "RestockTests/PrivacyManifestTests.swift": "ganzes Repo, nur *.strings; Regel: .strings/.xcstrings nie übersprungbar",
    "RestockTests/ClaudeServiceTests.swift": "nur SmartCart/Claude, nicht übersprungbar",
}
SCAN_CALL = re.compile(r"\b(enumerator|contentsOfDirectory|subpaths|subpathsOfDirectory)\s*\(")


def directory_scans():
    """Swift-Testdateien, die Ordner durchsuchen (sehen Pfade, die swift_repo_paths nicht findet)."""
    found = set()
    for folder in ("RestockTests", "RestockUITests"):
        for f in sorted((R / folder).rglob("*.swift")):
            # ganzer Dateitext: auch umbrochene Aufrufe (#318 F005)
            if SCAN_CALL.search(f.read_text(encoding="utf-8")):
                found.add(f.relative_to(R).as_posix())
    return found


class Watchdog(unittest.TestCase):
    """AC-8 (#318): Was ein macOS-Job liest, darf die Regel nie übersprungbar nennen."""

    def test_finds_known_reads(self):
        paths = {p for _, p in swift_repo_paths()}
        self.assertIn("contracts/claude", paths)
        self.assertIn("docs/cloudkit/private-schema-aktuell.ckdb", paths)
        self.assertIn("docs/appstore/", paths)

    def test_swift_repo_paths_are_never_skippable(self):
        bad = [(f, p) for f, p in swift_repo_paths()
               if ccp.is_skippable(p) and not p.startswith(WRITE_ONLY_PREFIXES)]
        self.assertEqual(bad, [], "Swift liest Pfade, die die Pfadprüfung überspringt")

    def test_macos_job_inputs_do_not_mention_new_skips(self):
        scripts = ci_scripts()
        self.assertIn("scripts/run-share-extension-uitest.sh", scripts)
        for path in [".github/workflows/ci.yml"] + scripts:
            text = (R / path).read_text(encoding="utf-8")
            self.assertNotIn(".dockerignore", text, path)
            self.assertEqual(repo_claude_refs(text), [], path)

    def test_directory_scans_are_known(self):
        # #318 F001: jede neue Ordner-Durchsuchung braucht eine Begründung in KNOWN_DIRECTORY_SCANS
        # und, falls sie übersprungbare Pfade sieht, eine Regel in ci_changed_paths.py.
        self.assertEqual(directory_scans(), set(KNOWN_DIRECTORY_SCANS))

    def test_scan_call_matches_all_spellings(self):
        # #318 F003: alle Ordner-Durchsuchungen von FileManager, keine harmlose Zeile
        for line in ("enumerator(at: u, includingPropertiesForKeys: nil)", "enumerator(atPath: p)",
                     "contentsOfDirectory(atPath: p)", "subpaths(atPath: p)", "subpathsOfDirectory(atPath: p)",
                     # #318 F005: Zeilenumbruch nach der Klammer, Leerzeichen vor der Klammer
                     "FileManager.default.enumerator(\n    at: root, includingPropertiesForKeys: nil)",
                     "subpaths (atPath: p)", "enumerator (atPath: p)"):
            self.assertIsNotNone(SCAN_CALL.search(line), line)
        self.assertIsNone(SCAN_CALL.search("let enumerator = 1"))

    def test_strings_files_are_never_skippable(self):
        for path in (".claude/a.strings", "docs/a.xcstrings"):
            self.assertFalse(ccp.is_skippable(path), path)

    def test_helper_ignores_home_claude_only(self):
        self.assertEqual(repo_claude_refs('X="$HOME/.claude/uploads/a.png"'), [])
        self.assertNotEqual(repo_claude_refs("cat .claude/openspec.yaml"), [])
        self.assertNotEqual(repo_claude_refs('cat "$ROOT/.claude/x"'), [])

    def test_xcode_project_runs_no_scripts_and_syncs_no_folders(self):
        text = (R / "Restock.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
        self.assertNotIn("shellScript", text)
        self.assertNotIn("PBXFileSystemSynchronizedRootGroup", text)


if __name__ == "__main__":
    unittest.main(verbosity=1)
