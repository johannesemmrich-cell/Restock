#!/usr/bin/env python3
"""Strukturtest für Issue #114: Pfadprüfung der macOS-Jobs in ci.yml.

Prüft (1) die reine Regel scripts/ci_changed_paths.py und (2) den Aufbau in ci.yml:
jeder macOS-Job startet immer (gleicher Check-Name, auch je Matrix-Hälfte), hängt nur an
`changes`, läuft ohne app-relevante Änderung auf Linux und überspringt dann jeden Schritt
außer Checkout, Pfadprüfung, Hinweis und den Python-Strukturtests."""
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
RUNNER = "${{ needs.changes.outputs.macos == 'false' && 'ubuntu-latest' || 'macos-26' }}"
GATE = "env.RUN_MACOS != 'false'"
UNGATED = {"Regression-Testhinweis", "actions/checkout@v4", "Pfadprüfung", "Strukturtests (Python)"}


class Rule(unittest.TestCase):
    def test_doc_and_workflow_only_skips_macos(self):
        for paths in (["docs/specs/ci/x.md"], ["CLAUDE.md", "BACKLOG.md"], ["server/app.py", "contracts/a.json"],
                      ["docs/vertrag/v1.md"], [".github/workflows/testflight.yml"], [".github/crash-recipient.asc"],
                      ["scripts/test_asc_texts.py", "scripts/asc_check.py"], ["docs/testflight-setup.md"]):
            self.assertFalse(ccp.needs_macos(paths), paths)

    def test_app_relevant_paths_need_macos(self):
        for path in ("SmartCart/Views/HomeView.swift", "RestockTests/X.swift", "RestockUITests/Y.swift",
                     "Restock.xcodeproj/project.pbxproj", ".github/workflows/ci.yml", "docs/appstore/de.md",
                     "docs/cloudkit/private-schema-aktuell.ckdb", "data/price-catalog/catalog.json",
                     "scripts/ci_failed_ui_tests.py", "scripts/run-share-extension-uitest.sh",
                     "scripts/make-test-receipt-image.swift", "scripts/ci_changed_paths.py", "project.yml",
                     "SmartCart/README.md", "RestockShareExtension/Info.plist", "Restock.storekit"):
            self.assertTrue(ccp.needs_macos([path]), path)
            self.assertTrue(ccp.needs_macos(["docs/specs/a.md", path]), "gemischt: " + path)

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
                  "test_ci_ui_retry.py"):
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
        self.assertEqual(self.jobs["ui-test"]["strategy"]["matrix"]["half"], ["A", "B", "C", "D"])
        self.assertEqual(self.jobs["ui-test"]["name"], "ui-test (${{ matrix.half }})")


if __name__ == "__main__":
    unittest.main(verbosity=1)
