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
            self.assertEqual((j["timeout-minutes"], j["runs-on"]), (30, "xcode-27"))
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
        # #358: ein Skript statt fünf Kopien, zeichengleich in allen fünf Jobs
        sel = lambda w: [s["run"] for s in steps(w) if s.get("name") == "Select Xcode"]
        self.assertEqual(len(sel(self.wf)), 1, "Schritt „Select Xcode“ fehlt in testflight.yml")
        self.assertEqual(len(sel(load(CI))), 4, "Schritt „Select Xcode“ in allen vier macOS-Jobs")
        self.assertEqual(set(sel(self.wf) + sel(load(CI))), {"bash scripts/ci-select-xcode.sh"})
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
    """#344, Spec docs/specs/ci/testflight-claude-bau.md: Quelle an, kein Schalter im Ablauf, Prüfung am Archiv."""

    def setUp(self):
        self.wf = load(WF)
        self.on = self.wf.get("on", self.wf.get(True)) or {}

    def test_no_input_no_env_no_set_step(self):  # AC-3
        self.assertNotIn("claude", self.on["workflow_dispatch"]["inputs"], "Eingabe claude muss entfallen")
        self.assertNotIn("CLAUDE_BUILD", WF.read_text(), "CLAUDE_BUILD muss entfallen")
        self.assertIsNone(step(self.wf, SET_STEP), f"Schritt „{SET_STEP}“ muss entfallen")

    def test_check_step_position_and_content(self):  # AC-4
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
        for w in ("bool", SERVICE_URL, "GITHUB_STEP_SUMMARY", "Products/Applications"):
            self.assertIn(w, run)
        self.assertRegex(run, r"#.*(Widget|Erweiterung)", "Kommentar zu nicht geprüften Erweiterungen fehlt")

    def test_source_switch_on(self):  # AC-1
        info = plistlib.loads((R / "SmartCart/Generated-Info.plist").read_bytes())
        self.assertIs(info.get("RSClaudeEnabled"), True, "Generated-Info.plist: RSClaudeEnabled nicht Bool true")
        self.assertEqual(info.get("RSServiceURL"), SERVICE_URL)
        props = load(R / "project.yml")["targets"]["Restock"]["info"]["properties"]
        self.assertIs(props.get("RSClaudeEnabled"), True, "project.yml: RSClaudeEnabled nicht true")
        self.assertEqual(props.get("RSServiceURL"), SERVICE_URL)

    def test_t13_requires_on(self):  # AC-2
        src = SWIFT_T13.read_text()
        block = src[src.index("MARK: T13"):src.index("MARK: T14")]
        for f in ("testT13_BundleHasSwitchOnAndServiceURL", "CFBooleanGetTypeID", "XCTAssertTrue(value.boolValue)",
                  "XCTAssertNotNil(ClaudeService.client", SERVICE_URL, "Generated-Info.plist", "project.yml"):
            self.assertIn(f, block)
        self.assertNotIn("XCTAssertFalse(value.boolValue)", block)

    def test_claude_md_rule(self):  # AC-9
        line = next(l for l in (R / "CLAUDE.md").read_text().splitlines() if "In 1.0 abgeschaltet" in l)
        self.assertNotIn("Claude-Verbindung", line, "CLAUDE.md führt Claude noch als abgeschaltet")
        self.assertRegex((R / "CLAUDE.md").read_text(), r"Claude-Verbindung[^\n]*eingeschaltet[^\n]*#344")


@unittest.skipUnless(shutil.which("plutil"), "plutil fehlt (nur macOS); Prüflogik nur strukturell geprüft")
class ClaudeArchiveCheck(unittest.TestCase):
    """AC-5, AC-6: run-Text des Prüfschritts gegen nachgebaute Archive ausführen."""

    def run_check(self, info):
        s = step(load(WF), CHECK_STEP)
        self.assertIsNotNone(s, f"Schritt „{CHECK_STEP}“ fehlt")
        with tempfile.TemporaryDirectory() as t:
            app = Path(t, "Restock.xcarchive/Products/Applications/Restock.app")
            (app / "PlugIns/W.appex").mkdir(parents=True)
            (app / "Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": "x", **info}))
            (app / "PlugIns/W.appex/Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": "w"}))
            summary = Path(t, "summary.md")
            env = {k: v for k, v in os.environ.items() if k != "CLAUDE_BUILD"}
            env.update(RUNNER_TEMP=t, GITHUB_STEP_SUMMARY=str(summary))
            p = subprocess.run(["bash", "-e", "-o", "pipefail", "-c", s["run"]], env=env, capture_output=True, text=True)
            return p.returncode, summary.read_text() if summary.exists() else ""

    def test_valid_on(self):
        rc, out = self.run_check({"RSClaudeEnabled": True, "RSServiceURL": SERVICE_URL})
        self.assertEqual(rc, 0, out)
        self.assertRegex(out, r"\|.*true.*\|.*OK")

    def test_bad_cases(self):
        bad = {
            "Schalter false": {"RSClaudeEnabled": False, "RSServiceURL": SERVICE_URL},
            "String statt Bool": {"RSClaudeEnabled": "true", "RSServiceURL": SERVICE_URL},
            "Adresse fehlt": {"RSClaudeEnabled": True},
            "falsche Adresse": {"RSClaudeEnabled": True, "RSServiceURL": "https://example.com"},
            "Schalter fehlt": {"RSServiceURL": SERVICE_URL},
        }
        for label, info in bad.items():
            with self.subTest(label):
                rc, out = self.run_check(info)
                self.assertNotEqual(rc, 0, label)
                self.assertIn("ABWEICHUNG", out, label)


SDK_STEP = "Check SDK in archive"


class SdkArchiveStep(unittest.TestCase):
    """#358, Spec docs/specs/ci/xcode-27-umstellung.md, AC-14: SDK und Mindestversion am Archiv belegen."""

    def test_position_and_call(self):
        wf = load(WF)
        s = step(wf, SDK_STEP)
        self.assertIsNotNone(s, f"Schritt „{SDK_STEP}“ fehlt")
        self.assertNotIn("if", s, "SDK-Prüfung muss in jedem Lauf laufen")
        self.assertNotIn("continue-on-error", s)
        self.assertEqual(s["run"].strip(), 'python3 -I scripts/check_archive_sdk.py "$RUNNER_TEMP/Restock.xcarchive"')
        n = names(wf)
        ex = next(x.get("name") for x in steps(wf) if "-exportArchive" in x.get("run", ""))
        up = next(x.get("name") for x in steps(wf) if "upload-artifact" in x.get("uses", ""))
        self.assertLess(n.index("Archive"), n.index(SDK_STEP))
        for later in ("Check signing (dry run)", up, ex):
            self.assertLess(n.index(SDK_STEP), n.index(later), later)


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
