#!/usr/bin/env python3
"""Test für Issue #358 (Spec docs/specs/ci/xcode-27-umstellung.md): feste Xcode- und Simulator-Wahl, SDK-Prüfung am Archiv.

Führt scripts/ci-select-xcode.sh, scripts/ci-pick-simulator.sh und scripts/check_archive_sdk.py gegen nachgebaute
Ordner, Gerätelisten und Archive aus (auch auf Linux) und prüft den Einbau in ci.yml und testflight.yml."""
import json
import os
import plistlib
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
import yaml

R = Path(__file__).resolve().parent.parent
CI, TF = R / ".github/workflows/ci.yml", R / ".github/workflows/testflight.yml"
SELECT, PICK, CHECK = (R / "scripts" / n for n in ("ci-select-xcode.sh", "ci-pick-simulator.sh", "check_archive_sdk.py"))
GATE = "env.RUN_MACOS != 'false'"
RT = "com.apple.CoreSimulator.SimRuntime."


def run(cmd, out_var, **env):
    """Führt ein Skript aus; liefert (Exit, gesamte Ausgabe, Inhalt der GitHub-Datei)."""
    with tempfile.TemporaryDirectory() as t:
        out = Path(t, "out")
        out.touch()
        p = subprocess.run([str(c) for c in cmd], capture_output=True, text=True,
                           env={**os.environ, out_var: str(out), **{k: str(v) for k, v in env.items()}})
        return p.returncode, p.stdout + p.stderr, out.read_text()


class SelectXcode(unittest.TestCase):
    OTHERS = ("Xcode.app", "Xcode_26.5.app", "Xcode_27.1.app", "Xcode_27.3.app", "Xcode_27.20.app", "Xcode_27.2_beta.app",
              "Xcode_27.2_RC.app", "Xcode_27.2.1_beta.app", "Xcode_27.2.1.4.app", "Xcode_27.2..app", "Xcode_127.2.app")

    def select(self, *folders, links=()):
        with tempfile.TemporaryDirectory(prefix="Meine Apps ") as t:
            for f in folders:
                Path(t, f, "Contents/Developer").mkdir(parents=True)
            for name, target in links:
                Path(t, name).symlink_to(Path(t, target))
            rc, log, env = run(["bash", SELECT], "GITHUB_ENV", XCODE_APPS_DIR=t)
            return rc, log, env.replace(t + "/", "")

    def assert_selected(self, result, folder):
        rc, log, env = result
        self.assertEqual(rc, 0, log)
        self.assertEqual(env, f"DEVELOPER_DIR={folder}/Contents/Developer\n")
        self.assertIn(folder, log)

    def assert_refused(self, result, *present):
        rc, log, env = result
        self.assertEqual(rc, 1, log)
        self.assertEqual(env, "", "GITHUB_ENV muss unberührt bleiben")
        error = next((l for l in log.splitlines() if l.startswith("::error::")), "")
        self.assertIn("27.2", error)
        for folder in present:
            self.assertIn(folder, log)

    def test_highest_patch_wins_numerically(self):  # AC-4
        patches = ("Xcode_27.2.app", "Xcode_27.2.0.app", "Xcode_27.2.1.app", "Xcode_27.2.10.app", "Xcode_27.2.9.app")
        self.assert_selected(self.select(*patches, *self.OTHERS), "Xcode_27.2.10.app")
        self.assert_selected(self.select("Xcode_27.2.app", "Xcode_27.2.9.app"), "Xcode_27.2.9.app")

    def test_plain_folder_and_image_symlink(self):  # AC-4, AC-5
        self.assert_selected(self.select("Xcode_27.2.app", *self.OTHERS), "Xcode_27.2.app")
        self.assert_selected(self.select("Xcode_27.2.app", links=[("Xcode_27.2.0.app", "Xcode_27.2.app")]), "Xcode_27.2.0.app")

    def test_dangling_symlink_is_no_xcode(self):
        self.assert_selected(self.select("Xcode_27.2.app", links=[("Xcode_27.2.5.app", "weg.app")]), "Xcode_27.2.app")

    def test_no_match_fails_without_fallback(self):  # AC-5, AC-6
        self.assert_refused(self.select(*self.OTHERS), *self.OTHERS)
        self.assert_refused(self.select("Xcode.app"), "Xcode.app")
        self.assert_refused(self.select())

    def test_missing_apps_dir_fails(self):  # AC-6
        self.assert_refused(run(["bash", SELECT], "GITHUB_ENV", XCODE_APPS_DIR="/gibt/es/nicht"))


def device(name, udid, available=True):
    return {"name": name, "udid": udid, "isAvailable": available}


DUO = {RT + "iOS-27-2-iPhone19-4": [device("iPhone Duo", "DUO")]}
OLD = {RT + "iOS-26-5": [device("iPhone 17", "OLD"), device("iPhone 17 Pro", "OLDPRO")]}
NEAR = {RT + "iOS-27-20": [device("iPhone 17", "RT2720")], RT + "iOS-27-1": [device("iPhone 17", "RT271")],
        RT + "watchOS-27-2": [device("iPhone 17", "WATCH")]}
SIBLINGS = [device("iPhone 17 Pro", "PRO"), device("iPhone 17e", "E"), device("iPhone 17", "AUS", available=False)]


class PickSimulator(unittest.TestCase):
    def pick(self, devices):
        with tempfile.TemporaryDirectory() as t:
            f = Path(t, "devices.json")
            f.write_text(json.dumps({"devices": devices}))
            return run(["bash", PICK], "GITHUB_OUTPUT", SIMCTL_JSON=f)

    def assert_refused(self, devices, *listed):
        rc, log, out = self.pick(devices)
        self.assertEqual(rc, 1, log)
        self.assertEqual(out, "", "GITHUB_OUTPUT muss leer bleiben")
        self.assertIn("::error::", log)
        for word in listed:
            self.assertIn(word, log)

    def test_picks_iphone_17_on_ios_27_2(self):  # AC-7, AC-8
        rc, log, out = self.pick({**DUO, **OLD, **NEAR, RT + "iOS-27-2": SIBLINGS + [device("iPhone 17", "RICHTIG")]})
        self.assertEqual((rc, out), (0, "udid=RICHTIG\n"), log)
        self.assertIn("iPhone 17", log)
        self.assertIn("iOS-27-2", log)

    def test_accepts_runtime_with_suffix(self):  # AC-7
        rc, log, out = self.pick({**DUO, **OLD, RT + "iOS-27-2-iPhone17-3": [device("iPhone 17", "ZUSATZ")]})
        self.assertEqual((rc, out), (0, "udid=ZUSATZ\n"), log)

    def test_exactly_one_line_with_several_matches(self):  # AC-7
        rc, log, out = self.pick({RT + "iOS-27-2": [device("iPhone 17", "EINS"), device("iPhone 17", "ZWEI")],
                                  RT + "iOS-27-2-x": [device("iPhone 17", "DREI")]})
        self.assertEqual((rc, out), (0, "udid=EINS\n"), log)

    def test_no_match_fails_with_list(self):  # AC-8, AC-9
        self.assert_refused(DUO, "iOS-27-2-iPhone19-4", "iPhone Duo")
        self.assert_refused(OLD, "iOS-26-5", "iPhone 17 Pro")
        self.assert_refused({**NEAR, RT + "iOS-27-2": SIBLINGS}, "iOS-27-20", "iOS-27-2", "iPhone 17e")
        self.assert_refused({})


APP, WIDGET, SHARE = "Restock.app", "SmartCartWidgets.appex", "RestockShareExtension.appex"
GOOD = {"DTSDKName": "iphoneos27.2", "MinimumOSVersion": "18.0"}


class ArchiveSdk(unittest.TestCase):
    def check(self, changes=None, drop=(), extra=None):
        """changes: {Paket: {Schlüssel: Wert, None = Schlüssel weg}}; drop: fehlende Pakete."""
        with tempfile.TemporaryDirectory() as t:
            archive = Path(t, "Restock.xcarchive")
            apps = archive / "Products/Applications"
            apps.mkdir(parents=True)
            for bundle in (APP, WIDGET, SHARE, *(extra or ())):
                if bundle in drop or APP in drop:
                    continue
                folder = apps / APP if bundle == APP else apps / APP / "PlugIns" / bundle
                folder.mkdir(parents=True, exist_ok=True)
                info = {**GOOD, **(changes or {}).get(bundle, {})}
                (folder / "Info.plist").write_bytes(plistlib.dumps({k: v for k, v in info.items() if v is not None}))
            return run([sys.executable, "-I", CHECK, archive], "GITHUB_STEP_SUMMARY")

    def row(self, summary, bundle):
        return next((l for l in summary.splitlines() if l.startswith("|") and bundle in l), "")

    def test_valid_archive(self):  # AC-11
        rc, log, summary = self.check()
        self.assertEqual(rc, 0, log)
        for bundle in (APP, WIDGET, SHARE):
            row = self.row(summary, bundle)
            for word in ("iphoneos27.2", "18.0", "OK"):
                self.assertIn(word, row)
        self.assertNotIn("ABWEICHUNG", summary)

    def test_deviations_in_every_bundle(self):  # AC-12, AC-13
        bad = [("DTSDKName", v) for v in ("iphonesimulator27.2", "iphoneos26.5", "iphoneos9.0", "iphoneos", "", 27, None)]
        bad += [("MinimumOSVersion", v) for v in ("17.0", "18.1", "18", "", None)]
        for bundle in (APP, WIDGET, SHARE):
            for key, value in bad:
                with self.subTest(bundle=bundle, key=key, value=value):
                    rc, log, summary = self.check({bundle: {key: value}})
                    self.assertEqual(rc, 1, log)
                    error = next((l for l in log.splitlines() if l.startswith("::error::")), "")
                    self.assertIn(bundle, error)
                    self.assertIn(key, error)
                    self.assertIn("ABWEICHUNG", self.row(summary, bundle))

    def test_sdk_is_compared_as_number(self):  # AC-13
        for sdk in ("iphoneos27.0", "iphoneos28.1", "iphoneos100.0"):
            rc, log, _ = self.check({b: {"DTSDKName": sdk} for b in (APP, WIDGET, SHARE)})
            self.assertEqual(rc, 0, sdk + log)

    def test_missing_bundles(self):  # AC-13
        for drop in ((APP,), (WIDGET, SHARE), (WIDGET,), (SHARE,)):
            with self.subTest(drop=drop):
                rc, log, _ = self.check(drop=drop)
                self.assertEqual(rc, 1, log)
                self.assertIn("::error::", log)
                self.assertNotIn("Traceback", log)
                if APP not in drop:
                    for bundle in drop:
                        self.assertIn(bundle, log)

    def test_further_extension_is_checked_too(self):  # alle PlugIns, nicht nur die bekannten
        rc, log, _ = self.check({"Neu.appex": {"DTSDKName": "iphoneos26.5"}}, extra=("Neu.appex",))
        self.assertEqual(rc, 1, log)
        self.assertIn("Neu.appex", log)


class Workflows(unittest.TestCase):
    def setUp(self):
        self.jobs = yaml.safe_load(CI.read_text())["jobs"]

    def test_no_old_runner_or_newest_choice(self):  # AC-2, AC-3, AC-10
        for wf in (CI, TF):
            text = wf.read_text()
            for old in ("macos-26", "sort -V | tail", "/Applications/Xcode.app", "sort | last"):
                self.assertNotIn(old, text, wf.name)

    def test_select_step_in_every_macos_job(self):  # AC-3
        for name in ("test", "release-build", "ui-test", "share-extension"):
            found = [s for s in self.jobs[name]["steps"] if s.get("name") == "Select Xcode"]
            self.assertEqual([(s["run"], s["if"]) for s in found], [("bash scripts/ci-select-xcode.sh", GATE)], name)

    def test_pick_step_in_every_simulator_job(self):  # AC-10
        for name in ("test", "ui-test", "share-extension"):
            found = [s for s in self.jobs[name]["steps"] if s.get("name") == "Pick iPhone simulator"]
            self.assertEqual([(s["run"], s["if"], s["id"]) for s in found],
                             [("bash scripts/ci-pick-simulator.sh", GATE, "sim")], name)

    def test_minimum_version_stays_ios_18(self):  # AC-17
        found = re.findall(r"IPHONEOS_DEPLOYMENT_TARGET = ([^;]+);", (R / "Restock.xcodeproj/project.pbxproj").read_text())
        self.assertEqual(found, ["18.0"] * 12)


if __name__ == "__main__":
    unittest.main(verbosity=1)
