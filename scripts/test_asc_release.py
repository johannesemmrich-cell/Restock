#!/usr/bin/env python3
"""Zaun und Trockenlauf von asc_release.py (Epic #279, Version 1.3, #400) gegen Schein-Antworten, ohne Netz und Schlüssel."""
import json, sys, unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import asc_lib, asc_release as R


class Fake:
    def __init__(self, with_version):
        self.calls, self.with_version = [], with_version

    def __call__(self, method, url, headers, data):
        path = url[len(asc_lib.HOST):]
        self.calls.append((method, path))
        if method == "PATCH":
            return 200, b"{}"
        if path.startswith("/v1/apps?"):
            return 200, json.dumps({"data": [{"id": "A1"}]}).encode()
        if path == "/v1/apps/A1/appStoreVersions":
            vs = [{"id": "V1", "attributes": {"platform": "IOS", "versionString": R.VERSION,
                                              "appVersionState": "PREPARE_FOR_SUBMISSION"}}] if self.with_version else []
            return 200, json.dumps({"data": vs}).encode()
        if path.startswith("/v1/builds?"):
            return 200, json.dumps({"data": [{"id": "B1", "attributes": {"processingState": "VALID", "expired": False}}]}).encode()
        if path.endswith("/appStoreVersionLocalizations"):
            return 200, json.dumps({"data": [{"id": l, "attributes": {"locale": l, "whatsNew": "alt"}}
                                             for l in ("de-DE", "en-US")]}).encode()
        if path.endswith("/appStoreReviewDetail"):
            return 200, json.dumps({"data": {"id": "D1", "attributes": {"notes": "alt"}}}).encode()
        return 404, b""


class AscRelease(unittest.TestCase):
    def setUp(self):
        self.saved = asc_lib.urllib_send

    def tearDown(self):
        asc_lib.urllib_send = self.saved

    def run_prepare(self, with_version, apply):
        fake = Fake(with_version)
        orig = R.call
        R.call = lambda m, p, t, body=None: orig(m, p, t, body=body, send=fake)
        try:
            R.prepare("t", apply)
        finally:
            R.call = orig
        return fake.calls

    def test_fence_rejects_other_paths_and_methods(self):
        for method, path in (("DELETE", "/v1/appStoreVersions/X"), ("POST", "/v1/apps"), ("PATCH", "/v1/builds/X"),
                             ("GET", "/v1/apps?filter[bundleId]=com.other.App"), ("GET", "/v1/appStoreVersions/X?include=a"),
                             ("POST", "/v1/appStoreVersions/X"), ("PUT", "/v1/appStoreReviewAttachments/X")):
            with self.assertRaises(ValueError, msg=f"{method} {path}"):
                R.check(method, path)

    def test_fence_allows_the_needed_paths(self):
        for method, path in (("POST", "/v1/appStoreVersions"), ("PATCH", "/v1/appStoreReviewDetails/D1"),
                             ("GET", "/v1/builds?filter[app]=A1&filter[version]=46&filter[preReleaseVersion.version]=1.3")):
            R.check(method, path)

    def test_dry_run_writes_nothing(self):
        for with_version in (True, False):
            calls = self.run_prepare(with_version, apply=False)
            self.assertTrue(calls)
            self.assertEqual([c for c in calls if c[0] != "GET"], [], with_version)

    def test_apply_sets_build_texts_and_notes_once(self):
        calls = self.run_prepare(True, apply=True)
        writes = [c for c in calls if c[0] != "GET"]
        self.assertEqual(writes, [("PATCH", "/v1/appStoreVersions/V1"), ("PATCH", "/v1/appStoreVersionLocalizations/de-DE"),
                                  ("PATCH", "/v1/appStoreVersionLocalizations/en-US"), ("PATCH", "/v1/appStoreReviewDetails/D1")])

    def test_texts_come_from_repo_files(self):
        news, notes = R.texts()
        self.assertEqual(sorted(news), ["de-DE", "en-US"])
        self.assertTrue(news["de-DE"].startswith("Das Abmelden von der Verbindung"))
        self.assertTrue(news["en-US"].startswith("Signing out of the connection"))
        self.assertIn("In Claude or ChatGPT", notes)
        self.assertTrue(notes.startswith("1. SCREEN RECORDING"))

    def test_store_texts_cover_description_and_promotional_text(self):
        soll = R.store_texts()
        self.assertEqual(sorted(soll), ["de-DE", "en-US"])
        for loc, want in soll.items():
            self.assertEqual(sorted(want), ["description", "promotionalText", "whatsNew"], loc)
            self.assertIn("ChatGPT", want["description"], loc)
            self.assertIn("ChatGPT", want["promotionalText"], loc)


if __name__ == "__main__":
    unittest.main()
