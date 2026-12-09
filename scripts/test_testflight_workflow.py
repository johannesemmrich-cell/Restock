#!/usr/bin/env python3
"""Strukturtest für testflight.yml (Issue #109, Stufe A der Spec docs/specs/ci/testflight-upload-workflow.md).
Prüft nur den Aufbau ohne Zugangsdaten; ob Signieren/Hochladen klappt, zeigt erst der Probelauf (Stufe B).
Die einmaligen Bereichswächter von #109 (AC-12 ci.yml unverändert, AC-14 Umfang gegen origin/main) sind mit #296 entfallen."""
import os, plistlib, shutil, subprocess, tempfile, unittest
from pathlib import Path
import yaml

R = Path(__file__).resolve().parent.parent
WF, CI = R / ".github/workflows/testflight.yml", R / ".github/workflows/ci.yml"
PLIST, DOC = R / "scripts/ExportOptions-testflight.plist", R / "docs/testflight-setup.md"
load = lambda p: yaml.safe_load(p.read_text()) or {}
steps = lambda wf: [s for j in (wf.get("jobs") or {}).values() for s in j.get("steps", [])]


class Workflow(unittest.TestCase):
    def setUp(self):
        self.wf = load(WF)
        self.assertTrue(self.wf, "testflight.yml ist leer")
        self.on = self.wf.get("on", self.wf.get(True)) or {}

    def test_trigger_and_inputs(self):  # AC-2, AC-3
        self.assertEqual(set(self.on), {"workflow_dispatch"})
        i = self.on["workflow_dispatch"]["inputs"]
        self.assertEqual(i["dry_run"]["type"], "boolean")
        self.assertIn(i["dry_run"]["default"], (True, "true"))
        self.assertFalse(i["build_number"].get("required", False))

    def test_protection(self):  # AC-4
        for j in self.wf["jobs"].values():
            e = j["environment"]
            self.assertEqual(e.get("name") if isinstance(e, dict) else e, "testflight")
            self.assertEqual((j["timeout-minutes"], j["runs-on"]), (30, "macos-26"))
        self.assertEqual(self.wf["permissions"], {"contents": "read"})
        self.assertIs(self.wf["concurrency"]["cancel-in-progress"], False)

    def test_upload_guard(self):  # AC-5
        ex = [s for s in steps(self.wf) if "-exportArchive" in s.get("run", "")]
        self.assertEqual(len(ex), 1)
        self.assertTrue("refs/heads/main" in ex[0].get("if", "") and "dry_run" in ex[0]["if"])
        self.assertTrue([s for s in steps(self.wf) if s not in ex and "dry_run" in s.get("if", "")])

    def test_actions_and_secrets(self):  # AC-6, AC-7
        uses = [s["uses"] for s in steps(self.wf) if "uses" in s]
        self.assertTrue(uses and all(u.startswith("actions/") for u in uses), uses)
        for n in ("ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_P8"):
            self.assertIn(f"secrets.{n}", WF.read_text())
        self.assertFalse([s for s in steps(self.wf) if "secrets." in s.get("run", "")])

    def test_cleanup_always(self):  # AC-8
        self.assertTrue([s for s in steps(self.wf) if "always()" in s.get("if", "")
                         and "rm" in s.get("run", "") and ".p8" in s["run"]])

    def test_xcode_like_ci(self):  # AC-9
        sel = lambda w: [[l.strip() for l in s["run"].splitlines() if l.strip()] for s in steps(w)
                         if s.get("name") == "Select latest available Xcode"][:1]
        self.assertTrue(sel(self.wf))
        self.assertEqual(sel(self.wf), sel(load(CI)))
        runs = " ".join(s.get("run", "") for s in steps(self.wf))
        self.assertTrue("xcodebuild -version" in runs and "-showsdks" in runs)

    def test_signing_check_shows_sign_in_with_apple(self):  # #296 T3 (Spec claude-dienst-inbetriebnahme, AC-11)
        step = next((s for s in steps(self.wf) if s.get("name") == "Check signing (dry run)"), None)
        self.assertIsNotNone(step, "Schritt „Check signing (dry run)“ fehlt")
        grep = next((l for l in step["run"].splitlines() if "codesign -d --entitlements" in l), "")
        for word in ("aps-environment", "application-groups", "applesignin"):
            self.assertIn(word, grep, f"Prüfschritt sucht {word} nicht")
        # stderr ("Executable=…") darf nicht in die plutil-Pipe, sonst bricht plutil ab (#296, Lauf 48015346994)
        self.assertNotIn("2>&1", grep, "codesign --entitlements leitet stderr in die plutil-Pipe")

    def test_archive_and_export(self):  # AC-10
        ar = [s["run"] for s in steps(self.wf) if "xcodebuild" in s.get("run", "") and " archive" in s["run"]]
        self.assertEqual(len(ar), 1)
        for f in ("-allowProvisioningUpdates", "-authenticationKeyPath", "-authenticationKeyID",
                  "-authenticationKeyIssuerID", "-skipMacroValidation", "generic/platform=iOS", "-configuration Release"):
            self.assertIn(f, ar[0])
        ex = [s["run"] for s in steps(self.wf) if "-exportArchive" in s.get("run", "")]
        self.assertIn("scripts/ExportOptions-testflight.plist", ex[0])


SERVICE_URL = "https://restock.henemm.com"
SET_STEP, CHECK_STEP = "Set Claude switch", "Check Claude switch in archive"
SWIFT_T13 = R / "RestockTests/ClaudeServiceTests.swift"


def names(wf):
    return [s.get("name", s.get("uses", "")) for s in steps(wf)]


def step(wf, name):
    return next((s for s in steps(wf) if s.get("name") == name), None)


class ClaudeBuild(unittest.TestCase):
    """#344, Spec docs/specs/ci/testflight-claude-bau.md: Claude-Bau nur im TestFlight-Lauf mit Eingabe claude."""

    def setUp(self):
        self.wf = load(WF)
        self.on = self.wf.get("on", self.wf.get(True)) or {}

    def test_input_and_env(self):  # AC-2
        i = self.on["workflow_dispatch"]["inputs"].get("claude")
        self.assertIsNotNone(i, "Eingabe claude fehlt")
        self.assertEqual(i["type"], "boolean")
        self.assertIn(i["default"], (False, "false"))
        self.assertRegex(i.get("description", ""), r"[äöüÄÖÜß]|einschalten|Tester", "Beschreibung nicht deutsch")
        envs = [j.get("env", {}) for j in self.wf["jobs"].values()]
        self.assertTrue(any(str(e.get("CLAUDE_BUILD", "")).replace(" ", "") == "${{inputs.claude}}" for e in envs),
                        "Job-Env CLAUDE_BUILD aus inputs.claude fehlt")

    def test_set_step(self):  # AC-3
        s = step(self.wf, SET_STEP)
        self.assertIsNotNone(s, f"Schritt „{SET_STEP}“ fehlt")
        self.assertEqual(str(s.get("if", "")).strip(), "inputs.claude")
        n = names(self.wf)
        self.assertLess(n.index("Write API key"), n.index(SET_STEP))
        self.assertLess(n.index(SET_STEP), n.index("Archive"))
        run = s["run"]
        self.assertIn("plutil -replace RSClaudeEnabled -bool YES SmartCart/Generated-Info.plist", run)
        self.assertIn(f"plutil -insert RSServiceURL -string {SERVICE_URL} SmartCart/Generated-Info.plist", run)

    def test_check_step_position_and_content(self):  # AC-4, AC-7
        s = step(self.wf, CHECK_STEP)
        self.assertIsNotNone(s, f"Schritt „{CHECK_STEP}“ fehlt")
        self.assertNotIn("if", s, "Archivprüfung muss in jedem Lauf laufen")
        n = names(self.wf)
        ex = next(x.get("name") for x in steps(self.wf) if "-exportArchive" in x.get("run", ""))
        up = next(x.get("name") for x in steps(self.wf) if "upload-artifact" in x.get("uses", ""))
        self.assertLess(n.index("Archive"), n.index(CHECK_STEP))
        for later in ("Check signing (dry run)", up, ex):
            self.assertLess(n.index(CHECK_STEP), n.index(later), later)
        run = s["run"]
        for w in ("bool", SERVICE_URL, "CLAUDE_BUILD", "GITHUB_STEP_SUMMARY", "Products/Applications"):
            self.assertIn(w, run)
        self.assertRegex(run, r"#.*(Widget|Erweiterung)", "Kommentar zu nicht geprüften Erweiterungen fehlt")

    def test_t13_unchanged_and_named(self):  # AC-9
        src = SWIFT_T13.read_text()
        for f in ("testT13_", "RSClaudeEnabled", "CFBooleanGetTypeID", "XCTAssertFalse(value.boolValue)",
                  'XCTAssertNil(Bundle.main.object(forInfoDictionaryKey: "RSServiceURL"))',
                  "Generated-Info.plist", "project.yml"):
            self.assertIn(f, src)
        self.assertEqual(src.count("func testT13_"), 2)
        block = src[src.index("MARK: T13"):src.index("MARK: T14")]
        self.assertRegex(block, r"Claude-Bau.*nur im TestFlight-Lauf.*Eingabe\W*claude",
                         "T13 nennt den Claude-Bau im TestFlight-Lauf nicht")


@unittest.skipUnless(shutil.which("plutil"), "plutil fehlt (nur macOS); Prüflogik nur strukturell geprüft")
class ClaudeArchiveCheck(unittest.TestCase):
    """AC-5, AC-6, AC-8: run-Text des Prüfschritts gegen nachgebaute Archive ausführen."""

    def run_check(self, claude, info):
        s = step(load(WF), CHECK_STEP)
        self.assertIsNotNone(s, f"Schritt „{CHECK_STEP}“ fehlt")
        with tempfile.TemporaryDirectory() as t:
            app = Path(t, "Restock.xcarchive/Products/Applications/Restock.app")
            (app / "PlugIns/W.appex").mkdir(parents=True)
            (app / "Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": "x", **info}))
            (app / "PlugIns/W.appex/Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": "w"}))
            summary = Path(t, "summary.md")
            env = {**os.environ, "RUNNER_TEMP": t, "CLAUDE_BUILD": claude, "GITHUB_STEP_SUMMARY": str(summary)}
            p = subprocess.run(["bash", "-e", "-o", "pipefail", "-c", s["run"]], env=env, capture_output=True, text=True)
            return p.returncode, summary.read_text() if summary.exists() else ""

    def test_valid_on(self):
        rc, out = self.run_check("true", {"RSClaudeEnabled": True, "RSServiceURL": SERVICE_URL})
        self.assertEqual(rc, 0, out)
        self.assertRegex(out, r"\|.*true.*\|.*OK")

    def test_valid_off(self):
        rc, out = self.run_check("false", {"RSClaudeEnabled": False})
        self.assertEqual(rc, 0, out)
        self.assertRegex(out, r"\|.*false.*\|.*OK")

    def test_bad_cases(self):
        bad = {
            "String statt Bool": ("true", {"RSClaudeEnabled": "true", "RSServiceURL": SERVICE_URL}),
            "falsche Adresse": ("true", {"RSClaudeEnabled": True, "RSServiceURL": "https://example.com"}),
            "Adresse fehlt bei an": ("true", {"RSClaudeEnabled": True}),
            "Schalter aus bei an": ("true", {"RSClaudeEnabled": False, "RSServiceURL": SERVICE_URL}),
            "Adresse bei aus": ("false", {"RSClaudeEnabled": False, "RSServiceURL": SERVICE_URL}),
            "Schalter an bei aus": ("false", {"RSClaudeEnabled": True}),
            "Schalter fehlt": ("false", {}),
        }
        for label, (claude, info) in bad.items():
            with self.subTest(label):
                rc, out = self.run_check(claude, info)
                self.assertNotEqual(rc, 0, label)
                self.assertIn("ABWEICHUNG", out, label)


class ExportOptions(unittest.TestCase):
    def test_plist(self):  # AC-11
        o = plistlib.loads(PLIST.read_bytes())
        for k, v in (("method", "app-store-connect"), ("destination", "upload"), ("teamID", "XK87E2B3VR"),
                     ("signingStyle", "automatic"), ("uploadSymbols", True)):
            self.assertEqual(o.get(k), v, k)
        self.assertIsNot(o.get("manageAppVersionAndBuildNumber"), False)
        if shutil.which("plutil"):
            self.assertEqual(subprocess.run(["plutil", "-lint", str(PLIST)], capture_output=True).returncode, 0)


class Repository(unittest.TestCase):
    def test_documentation(self):  # AC-13
        for w in ("Admin", "Secrets", "Environment", "Rotation", "Rückfall", "nie dieselbe Build-Nummer"):
            self.assertIn(w, DOC.read_text())
        self.assertIn("docs/testflight-setup.md", (R / "CLAUDE.md").read_text())


if __name__ == "__main__":
    res = unittest.main(verbosity=2, exit=False).result
    print(f"Executed {res.testsRun} tests, with {len(res.failures) + len(res.errors)} failures")
    raise SystemExit(0 if res.wasSuccessful() else 1)
