#!/usr/bin/env python3
"""Strukturtest (Issue #288, Epic #279 A1, T15/AC-9; erweitert mit Issue #289, A2, T21–T25).

Der Ordner `SmartCart/Claude/` gehört nur zum App-Ziel: Die sechs Claude-Dateien stehen in den Sources von `Restock`
und in keinem anderen Ziel (Widget, Teilen-Erweiterung, Tests); die sieben Testdateien nur in `RestockTests`. Gelesen
wird `project.pbxproj`, weil das Bündel die Zielzugehörigkeit nicht kennt. Dazu: der Test steht in der CI-Liste
„Strukturtests (Python)“. Seit A2 außerdem: Herkunftszeile der übernommenen Dateien (T22), keine Fähigkeit
„Mit Apple anmelden“ (T23), Zeilengrenze (T24), keine Oberfläche (T25). Seit A3 (Issue #290, T17–T20):
Einstellungsabschnitt `ClaudeAccountSection.swift` nur im App-Ziel und einziger Ort von `import AuthenticationServices`,
genau ein `.environment(account)` in `SmartCartApp.swift`, Abschnitt vor „Entwickler“ und ohne Entwicklermodus, höchstens
150 Zeilen. Seit A5 (Issue #292, A5-T30 bis A5-T32): Sender und Auslöser der Abschrift, `withSession` ist erlaubt, kein
UI-Test außer dem Einstellungsabschnitt (#290, nur Loopback-Adressen) nutzt den Debug-Weg, Vertrag und Doku nennen die Regeln.
Seit B2 (Issue #296, T1/T2, T4/T5): das Recht „Mit Apple anmelden“ steht nur im App-Ziel, die B2-Zeilen der Prüfliste
tragen Belege, und die Specs von A2/A3 vermerken das alte Verbot als aufgehoben."""
import plistlib
import re
import subprocess
import unittest
from pathlib import Path

R = Path(__file__).resolve().parent.parent
PBX = R / "Restock.xcodeproj" / "project.pbxproj"
CI = R / ".github" / "workflows" / "ci.yml"
CLAUDE = R / "SmartCart" / "Claude"
APP = R / "SmartCart" / "SmartCartApp.swift"
A1_APP_FILES = {"ServiceClient.swift", "SessionStore.swift", "KeychainSessionStore.swift"}
A2_APP_FILES = {"Nonce.swift", "AccountState.swift", "AccountWiring.swift"}
A5_APP_FILES = {"TranscriptSender.swift", "TranscriptTrigger.swift"}
A6_APP_FILES = {"OrderExecutor.swift", "OrderPuller.swift"}
A7_APP_FILES = {"OrderExecutor+Items.swift", "ShoppingItem+Move.swift"}
APP_FILES = A1_APP_FILES | A2_APP_FILES | A5_APP_FILES | A6_APP_FILES | A7_APP_FILES
# Weitere Dateien der Gruppe aus späteren Schritten (A4, #291: Abschrift); ihre Zielzugehörigkeit prüft RestockTests/ClaudeTranscriptTests.
# #353: PendingLogout.swift (offene Abmeldungen), nur App-Ziel wie die übrigen Dateien der Gruppe.
GROUP_OTHERS = {"ClaudeTranscript.swift", "PendingLogout.swift"}
TEST_FILES = {
    "ServiceClientTests.swift", "KeychainSessionStoreTests.swift", "ClaudeServiceTests.swift",
    "NonceTests.swift", "AccountStateTests.swift", "AccountWiringTests.swift", "AccountLiveServiceTests.swift",
    "TranscriptSenderTests.swift", "TranscriptTriggerTests.swift",
    "OrderExecutorTests.swift", "OrderPullerTests.swift", "OrderExecutorItemsTests.swift",
}
TARGETS = {"Restock", "SmartCartWidgets", "RestockShareExtension", "RestockTests", "RestockUITests"}
# 240 bis A2; A5 (#292) ergänzt in AccountState.swift `withSession` und `AccountError.sessionUnreadable` (255), A3 (#290) `lastSync` (260), #342: sessionEpoch (+3).
# #347: einsetzbares Ledger mit zwei Aufrufen (+8, Stand 271), dazu 3 Zeilen für #299 (PR #360): `connectorAddress`, gehört hierher, weil nur AccountState den Client mit der Dienstadresse hält.
# #353: signOut hält den Logout als offenen Eintrag, flushPendingLogouts holt ihn nach (+83 in AccountState, +7 in AccountWiring).
# #388: Abmelden und Löschen trennen „kein Token“ von „nicht lesbar“ (+39 in AccountState), DEBUG-Speicherfehler für den UI-Test (+48 in AccountWiring).
# #397: Das Kontomerkmal wird erst nach geglücktem Speichern der Sitzung gesetzt (+1 in AccountState).
MAX_A2_LINES = 452
UI_TESTS = R / "RestockUITests"
CONTRACT = R / "docs" / "vertrag" / "claude-verbindung.md"
KNOWLEDGE = R / "docs" / "context" / "projektwissen.md"
PROJECT_RULES = R / "CLAUDE.md"
SPEC_A5 = "docs/specs/services/claude-abschrift-senden.md"
# A3 (#290): Einstellungsabschnitt und seine Tests.
SETTINGS = R / "SmartCart" / "Views" / "Settings"
SECTION = SETTINGS / "ClaudeAccountSection.swift"
SETTINGS_VIEW = SETTINGS / "SettingsView.swift"
A3_FILES = {"Restock": "ClaudeAccountSection.swift", "RestockTests": "ClaudeAccountSectionTests.swift",
            "RestockUITests": "ClaudeSettingsUITests.swift"}
MAX_SECTION_LINES = 150
SPEC_A6 = "docs/specs/services/claude-auftraege-abholen.md"
MAX_A6_APP_LINES = 250
SPEC_A7 = "docs/specs/services/claude-auftraege-ausfuehren.md"
MAX_A7_APP_LINES = 250
# A8 (#295): Gerät registrieren und Weckruf.
A8_APP_FILES = {"DeviceRegistration.swift", "PushWakeUp.swift"}
A8_FIRST_LINE_FILES = {R / "SmartCart" / "AppDelegate.swift", CLAUDE / "TranscriptTrigger.swift",
                       CLAUDE / "ServiceClient.swift", CLAUDE / "AccountState.swift"}
PROJECT_YML = R / "project.yml"
GENERATED_INFO = R / "SmartCart" / "Generated-Info.plist"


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


def _read(path):
    return path.read_text(encoding="utf-8")


class ClaudeFolderTargetsTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = PBX.read_text(encoding="utf-8")
        cls.sources = sources_by_target(cls.text)

    def test_all_targets_found(self):
        self.assertTrue(TARGETS <= set(self.sources), f"Ziele gefunden: {sorted(self.sources)}")

    # T21 (AC-10)
    def test_app_files_only_in_restock(self):
        for target in TARGETS:
            hits = APP_FILES & self.sources.get(target, set())
            if target == "Restock":
                self.assertEqual(hits, APP_FILES, f"fehlt in Restock: {sorted(APP_FILES - hits)}")
            else:
                self.assertEqual(hits, set(), f"{target} kompiliert {sorted(hits)}")

    # T21 (AC-10)
    def test_test_files_only_in_restock_tests(self):
        for target in TARGETS:
            hits = TEST_FILES & self.sources.get(target, set())
            if target == "RestockTests":
                self.assertEqual(hits, TEST_FILES, f"fehlt in RestockTests: {sorted(TEST_FILES - hits)}")
            else:
                self.assertEqual(hits, set(), f"{target} kompiliert {sorted(hits)}")

    def test_claude_group_holds_the_app_files(self):
        # A8 (#295) fügt zwei Dateien hinzu; ihre Gruppen- und Zielzugehörigkeit prüft ClaudeDeviceWakeStructureTests.
        self.assertEqual(claude_group_children(self.text) - A8_APP_FILES, APP_FILES | GROUP_OTHERS)
        for name in APP_FILES:
            self.assertTrue((CLAUDE / name).is_file(), name)

    def test_listed_in_ci_structural_tests(self):
        ci = CI.read_text(encoding="utf-8")
        block = ci.split("name: Strukturtests (Python)", 1)[1].split("- name:", 1)[0]
        self.assertIn("scripts/test_claude_folder_targets.py", block)


class ClaudeAccountStructureTests(unittest.TestCase):
    """Issue #289 (A2): was an den drei neuen Dateien ohne Kompilieren prüfbar ist."""

    def _a2(self, name):
        path = CLAUDE / name
        self.assertTrue(path.is_file(), f"{name} fehlt in SmartCart/Claude/")
        return _read(path)

    # T22 (AC-11)
    def test_first_line_names_origin_and_adaptation(self):
        for name in sorted(A2_APP_FILES):
            first = self._a2(name).split("\n", 1)[0]
            self.assertTrue(first.startswith("//"), f"{name}: Zeile 1 ist kein Kommentar")
            for needle in ("henemm/loose-ends", "df675ef", "angepasst"):
                self.assertIn(needle, first, f"{name}: Zeile 1 nennt „{needle}“ nicht")
            adaptation = first.split("angepasst", 1)[1].strip(" :.")
            self.assertGreater(len(adaptation), 20, f"{name}: Zeile 1 nennt die Anpassung nicht")
        first = self._a2("AccountState.swift").split("\n", 1)[0]
        for needle in ("5xx", "withSession", "#292"):
            self.assertIn(needle, first, f"AccountState.swift: Zeile 1 nennt „{needle}“ nicht")
        self.assertNotIn("erst A5", first, "AccountState.swift: Zeile 1 nennt withSession noch als Entfallenes")

    # T23 (AC-12) aus A2, seit B2 (#296, T1) umgedreht: das Recht steht im App-Ziel.
    def test_sign_in_with_apple_in_app_target(self):
        app = R / "SmartCart" / "SmartCart.entitlements"
        with app.open("rb") as fh:
            rights = plistlib.load(fh)
        self.assertEqual(rights.get("com.apple.developer.applesignin"), ["Default"],
                         "SmartCart.entitlements: com.apple.developer.applesignin = [Default] fehlt")

    # T2 (#296): Wächter, schon vor der Umsetzung grün; Widget, Teilen-Erweiterung und Projektdateien bleiben ohne das Recht.
    def test_no_sign_in_with_apple_outside_app_target(self):
        app = R / "SmartCart" / "SmartCart.entitlements"
        files = sorted(p for p in R.rglob("*.entitlements") if "build" not in p.parts and ".git" not in p.parts)
        others = [p for p in files if p != app]
        self.assertTrue(others, "keine Entitlements-Datei der Erweiterungen gefunden")
        for path in others + [R / "project.yml", PBX]:
            self.assertNotIn("applesignin", _read(path).lower(), str(path.relative_to(R)))

    # T24 (AC-13)
    def test_new_files_stay_within_line_budget(self):
        counts = {name: len(self._a2(name).splitlines()) for name in sorted(A2_APP_FILES)}
        self.assertLessEqual(sum(counts.values()), MAX_A2_LINES, f"Zeilen je Datei: {counts}")

    # T25 (AC-14). Seit A5 (#292) ist `withSession` erlaubt; Oberfläche und `.environment(` bleiben verboten.
    def test_no_ui_no_environment(self):
        for name in sorted(A2_APP_FILES):
            self._a2(name)
        for path in sorted(CLAUDE.glob("*.swift")) + [APP]:
            body = "\n".join(_read(path).split("\n")[1:])
            self.assertNotIn("AuthenticationServices", body, f"{path.name} enthält AuthenticationServices")
        app = _read(APP)
        self.assertEqual(app.count("ClaudeService.account("), 1, "SmartCartApp ruft ClaudeService.account nicht genau einmal")
        # Seit A3 (#290, T18) wird der Kontozustand genau einmal in die Umgebung gelegt.
        self.assertEqual(app.count(".environment(account)"), 1, "SmartCartApp legt account nicht genau einmal in die Umgebung")
        self.assertNotIn(".environment(", "".join(_read(p) for p in CLAUDE.glob("*.swift")))


class ClaudeSettingsSectionTests(unittest.TestCase):
    """Issue #290 (A3, T17–T20): der Einstellungsabschnitt „Claude“."""

    @classmethod
    def setUpClass(cls):
        cls.sources = sources_by_target(PBX.read_text(encoding="utf-8"))

    def _section(self):
        self.assertTrue(SECTION.is_file(), "SmartCart/Views/Settings/ClaudeAccountSection.swift fehlt")
        return _read(SECTION)

    # T17 (AC-12)
    def test_new_files_only_in_their_target(self):
        for owner, name in A3_FILES.items():
            for target in TARGETS:
                inside = name in self.sources.get(target, set())
                if target == owner:
                    self.assertTrue(inside, f"{name} fehlt in {target}")
                else:
                    self.assertFalse(inside, f"{target} kompiliert {name}")

    # #299: der Adressblock liegt in einer eigenen Ansicht, nur im App-Ziel.
    def test_connector_block_only_in_app_target(self):
        owners = [t for t in TARGETS if "ClaudeConnectorBlock.swift" in self.sources.get(t, set())]
        self.assertEqual(owners, ["Restock"])

    # T18 (AC-10, AC-12)
    def test_authentication_services_only_in_section(self):
        self._section()
        hits = sorted(
            str(p.relative_to(R)) for p in (R / "SmartCart").rglob("*.swift")
            if re.search(r"^\s*import AuthenticationServices\b", _read(p), re.M)
        )
        self.assertEqual(hits, ["SmartCart/Views/Settings/ClaudeAccountSection.swift"])

    # T19 (AC-6, AC-12)
    def test_section_budget_and_place(self):
        section = self._section()
        self.assertLessEqual(len(section.splitlines()), MAX_SECTION_LINES, "ClaudeAccountSection.swift zu lang")
        self.assertNotIn("developerMode", section, "Abschnitt hängt am Entwicklermodus")
        first = section.split("\n", 1)[0]
        for needle in ("henemm/loose-ends", "df675ef", "angepasst"):
            self.assertIn(needle, first, f"Zeile 1 nennt „{needle}“ nicht")
        view = _read(SETTINGS_VIEW)
        self.assertIn("ClaudeAccountSection", view, "SettingsView bindet den Abschnitt nicht ein")
        self.assertIn("if developerMode", view)
        self.assertLess(view.index("ClaudeAccountSection"), view.index("if developerMode"),
                        "Abschnitt „Claude“ steht nicht vor „Entwickler“")
        self.assertIn("@Environment(AccountState.self)", view, "SettingsView liest den Kontozustand nicht aus der Umgebung")


class ClaudeTranscriptSendingStructureTests(unittest.TestCase):
    """Issue #292 (A5): Herkunftszeilen, kein Debug-Weg in UI-Tests, Regeln in Vertrag und Doku."""

    # A5-T30 (AC-14)
    def test_first_line_of_sender_and_trigger_names_origin_and_adaptation(self):
        for name in sorted(A5_APP_FILES):
            path = CLAUDE / name
            self.assertTrue(path.is_file(), f"{name} fehlt in SmartCart/Claude/")
            first = _read(path).split("\n", 1)[0]
            self.assertTrue(first.startswith("//"), f"{name}: Zeile 1 ist kein Kommentar")
            for needle in ("loose-ends", "df675ef", "angepasst"):
                self.assertIn(needle, first, f"{name}: Zeile 1 nennt „{needle}“ nicht")

    # A5-T31 (AC-4): Wächter, schon vor der Umsetzung grün.
    def test_no_ui_test_uses_the_debug_service(self):
        files = sorted(UI_TESTS.rglob("*.swift"))
        self.assertTrue(files, "keine UI-Testdateien gefunden")
        for path in files:
            text = _read(path)
            if path.name == A3_FILES["RestockUITests"]:
                # #290: Der Einstellungsabschnitt braucht einen Kontozustand und damit den Debug-Weg. Fest steht nur die
                # tote Loopback-Adresse; der Durchlauf T16 nimmt die Adresse von server/scripts/dev-up.sh (Wegwerf-Dienst).
                # #333 U1: dazu genau der Stummel im Testprozess (freier Port), der nur auf 127.0.0.1 lauscht.
                addresses = set(re.findall(r'"(https?://[^"]*)"', text))
                self.assertEqual(addresses, {"http://127.0.0.1:9", "http://127.0.0.1:\\(port)"},
                                 f"{path.name} nennt eine Adresse außer der toten Loopback und dem Stummel")
                self.assertIn('requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)', text,
                              f"{path.name}: der Stummel lauscht nicht nur auf 127.0.0.1")
                continue
            for needle in ("claudeDebugServiceForUITests", "claudeDebugSessionForUITests"):
                self.assertNotIn(needle, text, f"{path.name} schaltet den Debug-Weg ein ({needle})")

    # A5-T32 (AC-13)
    def test_contract_and_docs_name_the_rules(self):
        contract = _read(CONTRACT)
        self.assertIn("Verhalten der App beim Senden der Abschrift", contract)
        self.assertIn("rund 1000 bis 1400", contract)
        self.assertNotIn("etwa 1400", contract)
        self.assertIn(SPEC_A5, _read(KNOWLEDGE), "projektwissen.md verweist nicht auf die Spec zu A5")
        rules = _read(PROJECT_RULES)
        self.assertEqual(rules.count("AccountState.withSession"), 1, "CLAUDE.md: genau ein Satz mit AccountState.withSession")
        sentence = next(line for line in rules.split("\n") if "AccountState.withSession" in line)
        self.assertIn(SPEC_A5, sentence, "CLAUDE.md: der Satz verweist nicht auf die Spec")


def _git(*args):
    """Ausgabe eines git-Befehls im Repo, oder None, wenn git fehlt oder der Befehl scheitert."""
    try:
        done = subprocess.run(["git", *args], cwd=R, capture_output=True, text=True, timeout=30)
    except (OSError, subprocess.SubprocessError):
        return None
    return done.stdout if done.returncode == 0 else None


def _base():
    """Gemeinsamer Vorfahre mit main (origin/main, sonst main); None, wenn git oder der Zweig fehlt."""
    for ref in ("origin/main", "main"):
        out = _git("merge-base", "HEAD", ref)
        if out and out.strip():
            return out.strip()
    return None


class ClaudeOrderPullingStructureTests(unittest.TestCase):
    """Issue #293 (A6, A6-T39 und A6-T40): Ziele, Herkunftszeilen, Umfang, Vertrag und Doku."""

    # A6-T39 (AC-18, AC-20): Zeile 1 und Oberfläche; die Ziele prüfen die Tests der A1-Klasse über APP_FILES und TEST_FILES.
    def test_a6_first_lines_and_no_ui(self):
        for name in sorted(A6_APP_FILES):
            path = CLAUDE / name
            self.assertTrue(path.is_file(), f"{name} fehlt in SmartCart/Claude/")
            text = _read(path)
            first = text.split("\n", 1)[0]
            self.assertTrue(first.startswith("//"), f"{name}: Zeile 1 ist kein Kommentar")
            for needle in ("loose-ends", "df675ef", "angepasst"):
                self.assertIn(needle, first, f"{name}: Zeile 1 nennt „{needle}“ nicht")
            self.assertGreater(len(first.split("angepasst", 1)[1].strip(" :.")), 20, f"{name}: Zeile 1 nennt die Anpassung nicht")
            self.assertNotIn("import SwiftUI", text, f"{name} enthält Oberfläche")
        for name in ("ServiceClient.swift", "TranscriptTrigger.swift", "TranscriptSender.swift"):
            first = _read(CLAUDE / name).split("\n", 1)[0]
            self.assertIn("#293", first, f"{name}: Zeile 1 nennt #293 nicht")
        self.assertNotIn("kein pull", _read(CLAUDE / "TranscriptTrigger.swift").split("\n", 1)[0])

    # A6-T39 (AC-17, AC-19): Diff gegen main; übersprungen, wenn git fehlt.
    def test_a6_diff_scope(self):
        base = _base()
        if base is None:
            self.skipTest("git oder main nicht verfügbar")
        # AccountWiring.swift ist seit #347 erlaubt: dort wird das Ledger in den Kontozustand eingesetzt. SmartCartApp.swift
        # ist seit #353 erlaubt: dort lösen Start und Vordergrund das Nachholen offener Abmeldungen aus.
        changed = (_git("diff", "--name-only", base, "--", "SmartCart/Models/") or "").split()
        self.assertEqual(changed, [], f"unveränderte Dateien sind im Diff: {changed}")
        numstat = _git("diff", "--numstat", base, "--", "SmartCart/") or ""
        total = 0
        for line in numstat.splitlines():
            added, removed, _name = line.split("\t", 2)
            total += (int(added) if added.isdigit() else 0) + (int(removed) if removed.isdigit() else 0)
        self.assertLessEqual(total, MAX_A6_APP_LINES, f"App-Code im Diff: {total} Zeilen (Grenze {MAX_A6_APP_LINES})")

    # A6-T40 (AC-21)
    def test_a6_contract_and_docs(self):
        contract = _read(CONTRACT)
        self.assertIn("Verhalten der App beim Abholen", contract)
        self.assertIn(
            "Eine App-Version, die eine Art noch nicht ausführt, meldet kein Ergebnis für sie; der Auftrag bleibt offen.", contract
        )
        self.assertIn("Aufgabe für A7 (#294)", contract)
        self.assertNotIn("Aufgabe für A6", contract)
        self.assertIn(SPEC_A6, _read(KNOWLEDGE), "projektwissen.md verweist nicht auf die Spec zu A6")
        self.assertIn("claude-auftraege-abholen.md", _read(PROJECT_RULES), "CLAUDE.md verweist nicht auf die Spec zu A6")


class ClaudeItemOrdersStructureTests(unittest.TestCase):
    """Issue #294 (A7, A7-T37 und A7-T38): Ziele, Herkunftszeilen, Umfang, Vertrag und Doku."""

    # A7-T37: Zeile 1 der übernommenen Datei nennt die Herkunft, die Zeile 1 aller geänderten und der Fassade nennt #294.
    def test_a7_first_lines(self):
        path = CLAUDE / "OrderExecutor+Items.swift"
        self.assertTrue(path.is_file(), "OrderExecutor+Items.swift fehlt in SmartCart/Claude/")
        first = _read(path).split("\n", 1)[0]
        self.assertTrue(first.startswith("//"), "Zeile 1 ist kein Kommentar")
        for needle in ("loose-ends", "df675ef", "angepasst"):
            self.assertIn(needle, first, f"OrderExecutor+Items.swift: Zeile 1 nennt „{needle}“ nicht")
        self.assertGreater(len(first.split("angepasst", 1)[1].strip(" :.")), 20, "Zeile 1 nennt die Anpassung nicht")
        changed = [
            CLAUDE / "ShoppingItem+Move.swift", CLAUDE / "OrderExecutor.swift", CLAUDE / "OrderPuller.swift",
            R / "SmartCart" / "Services" / "QuickAddParser.swift", R / "SmartCart" / "Services" / "CommunityPriceService.swift",
            R / "SmartCart" / "Services" / "SharedStoreService.swift", R / "SmartCart" / "Views" / "Home" / "QuickAddTargetViews.swift",
            R / "SmartCart" / "Views" / "Home" / "HomeView.swift", R / "SmartCart" / "Views" / "Prices" / "ReceiptScannerView.swift",
        ]
        for file in changed:
            self.assertTrue(file.is_file(), f"{file.name} fehlt")
            self.assertIn("#294", _read(file).split("\n", 1)[0], f"{file.name}: Zeile 1 nennt #294 nicht")

    # A7-T37: keine Oberfläche in den zwei neuen Dateien.
    def test_a7_new_files_have_no_ui(self):
        for name in sorted(A7_APP_FILES):
            path = CLAUDE / name
            self.assertTrue(path.is_file(), f"{name} fehlt in SmartCart/Claude/")
            self.assertNotIn("import SwiftUI", _read(path), f"{name} enthält Oberfläche")

    # A7-T37: Vertrag und Doku führen den Stand nach; kein `.skip` mehr im Quelltext (A7-T26).
    def test_a7_contract_docs_and_no_skip(self):
        contract = _read(CONTRACT)
        self.assertNotIn("Ausgeführt wird in dieser Version nur `add_items`", contract)
        self.assertNotIn("Art, die diese App-Version noch nicht ausführt", contract)
        self.assertIn("Ausgeführt werden alle sechs Arten", contract)
        self.assertIn(SPEC_A7, _read(KNOWLEDGE), "projektwissen.md verweist nicht auf die Spec zu A7")
        source = _read(CLAUDE / "OrderExecutor.swift")
        for needle in ("case skip", ".skip", "otherKinds"):
            self.assertNotIn(needle, source, f"OrderExecutor.swift enthält {needle}")

    # A7-T37 / A7-T38: Diff gegen main; übersprungen, wenn git fehlt.
    def test_a7_diff_scope(self):
        base = _base()
        if base is None:
            self.skipTest("git oder main nicht verfügbar")
        # AccountWiring.swift ist seit #347 erlaubt: dort wird das Ledger in den Kontozustand eingesetzt. SmartCartApp.swift
        # ist seit #353 erlaubt: dort lösen Start und Vordergrund das Nachholen offener Abmeldungen aus.
        changed = (_git("diff", "--name-only", base, "--", "SmartCart/Models/") or "").split()
        self.assertEqual(changed, [], f"unveränderte Dateien sind im Diff: {changed}")
        numstat = _git("diff", "--numstat", base, "--", "SmartCart/") or ""
        total = 0
        for line in numstat.splitlines():
            added, removed, _name = line.split("\t", 2)
            total += (int(added) if added.isdigit() else 0) + (int(removed) if removed.isdigit() else 0)
        self.assertLessEqual(total, MAX_A7_APP_LINES, f"App-Code im Diff: {total} Zeilen (Grenze {MAX_A7_APP_LINES})")



PRUEFLISTE = R / "docs" / "claude-anmeldung-pruefliste.md"
B2_ROWS = {5, 8, 10, 11, 14, 15, 16, 17, 18, 19, 27, 29}
BELEG = re.compile(r"Beleg \(B2, \d{4}-\d{2}-\d{2}\): \S")
SPECS_WITH_BAN = [R / "docs/specs/services/claude-kontozustand.md", R / "docs/specs/views/claude-einstellungen.md"]


class ClaudeCommissioningTests(unittest.TestCase):
    """Issue #296 (B2): Belege der Prüfliste und aufgehobenes Verbot in den Specs (nur Form, nie Werte)."""

    def _rows(self):
        rows = {}
        for line in _read(PRUEFLISTE).splitlines():
            m = re.match(r"^\| (\d+) \|", line)
            if m:
                rows[int(m.group(1))] = line
        return rows

    # T4 (AC-7)
    def test_b2_rows_carry_dated_evidence(self):
        rows = self._rows()
        self.assertTrue(B2_ROWS <= set(rows), f"Zeilen fehlen: {sorted(B2_ROWS - set(rows))}")
        for nr in sorted(B2_ROWS):
            self.assertRegex(rows[nr], BELEG, f"Zeile {nr}: kein „Beleg (B2, JJJJ-MM-TT): …“")
        for nr, line in rows.items():
            if "Betrieb (B2)" in line:
                self.assertRegex(line, BELEG, f"Zeile {nr}: „Betrieb (B2)“ ohne Beleg")
            self.assertNotIn("-----BEGIN", line, f"Zeile {nr} enthält einen Schlüssel")

    # T5 (AC-10)
    def test_specs_mark_ban_as_lifted(self):
        for path in SPECS_WITH_BAN:
            lines = [l for l in _read(path).splitlines() if "aufgehoben" in l and "#296" in l and "applesignin" in l]
            self.assertTrue(lines, f"{path.relative_to(R)}: kein Vermerk „applesignin … aufgehoben … #296“")


def _log_calls(text):
    """Alle Aufrufe `logger.<stufe>(…)` samt Klammerinhalt (Zeichenketten und Klammern darin werden mitgezählt)."""
    calls = []
    for m in re.finditer(r"\blogger\.\w+\(", text):
        depth, i, in_str = 1, m.end(), False
        while i < len(text) and depth:
            c = text[i]
            if in_str:
                if c == "\\":
                    i += 1
                elif c == '"':
                    in_str = False
            elif c == '"':
                in_str = True
            elif c == "(":
                depth += 1
            elif c == ")":
                depth -= 1
            i += 1
        calls.append(text[m.start():i])
    return calls


def _interpolations(call):
    """Inhalte aller `\( … )` in einem Aufruf (Klammern ausgeglichen, auch mehrzeilig)."""
    out = []
    for m in re.finditer(r"\\\(", call):
        depth, i = 1, m.end()
        while i < len(call) and depth:
            depth += {"(": 1, ")": -1}.get(call[i], 0)
            i += 1
        out.append(call[m.end():i - 1])
    return out


def _strip_type_names(expr):
    """Entfernt `type(of: …)` und `caseName(…)`: nur Typ- und Fallnamen sind erlaubt."""
    for head in (r"type\(of:", r"(?:Self\.)?caseName\("):
        while True:
            m = re.search(head, expr)
            if not m:
                break
            depth, i = 1, m.end()
            while i < len(expr) and depth:
                depth += {"(": 1, ")": -1}.get(expr[i], 0)
                i += 1
            expr = expr[:m.start()] + "NAME" + expr[i:]
    return expr


FORBIDDEN_IN_LOG = re.compile(r"token|hex|device|userinfo|url|localizeddescription|payload|\berror\b", re.I)


class ClaudeDeviceWakeStructureTests(unittest.TestCase):
    """Issue #295 (A8): Dateien, Herkunftszeilen, Protokollregel, Hintergrund-Erlaubnis und Umgebung."""

    @classmethod
    def setUpClass(cls):
        cls.text = PBX.read_text(encoding="utf-8")
        cls.sources = sources_by_target(cls.text)

    # A8-T12 / AC-10 (Teil Dateien): die neuen Dateien gibt es und sie liegen nur im App-Ziel.
    def test_a8_t12_new_files_exist_and_only_in_app_target(self):
        for name in sorted(A8_APP_FILES):
            self.assertTrue((CLAUDE / name).is_file(), f"{name} fehlt in SmartCart/Claude/")
            for target in TARGETS:
                inside = name in self.sources.get(target, set())
                if target == "Restock":
                    self.assertTrue(inside, f"{name} fehlt in den Sources von Restock")
                else:
                    self.assertFalse(inside, f"{target} kompiliert {name}")
        self.assertTrue(A8_APP_FILES <= (claude_group_children(self.text) or set()), "Gruppe Claude enthält die A8-Dateien nicht")

    # A8-T12 / AC-10 (Teil Herkunft)
    def test_a8_t12_first_lines(self):
        for name in sorted(A8_APP_FILES):
            path = CLAUDE / name
            self.assertTrue(path.is_file(), f"{name} fehlt")
            first = _read(path).split("\n", 1)[0]
            self.assertTrue(first.startswith("//"), f"{name}: Zeile 1 ist kein Kommentar")
            for needle in ("henemm/loose-ends", "df675ef", "#295"):
                self.assertIn(needle, first, f"{name}: Zeile 1 nennt „{needle}“ nicht")
        for path in sorted(A8_FIRST_LINE_FILES):
            first = _read(path).split("\n", 1)[0]
            self.assertIn("#295", first, f"{path.name}: Zeile 1 nennt #295 nicht")

    # A8-T12 / AC-10: Protokollzeilen nennen nur Fall- und Typnamen.
    def test_a8_t12_log_lines_carry_only_case_names(self):
        seen = 0
        for name in sorted(A8_APP_FILES):
            path = CLAUDE / name
            self.assertTrue(path.is_file(), f"{name} fehlt")
            text = _read(path)
            for forbidden in ("print(", "NSLog(", "os_log(", "debugPrint(", "dump("):
                self.assertNotIn(forbidden, text, f"{name}: {forbidden} umgeht die Protokollregel")
            for call in _log_calls(text):
                seen += 1
                for expr in _interpolations(call):
                    bare = _strip_type_names(expr)
                    self.assertIsNone(FORBIDDEN_IN_LOG.search(bare), f"{name}: Protokoll nennt „{expr}“ in {call[:80]!r}")
        self.assertGreater(seen, 0, "keine einzige Protokollzeile gefunden: die Regel prüfte nichts")

    # A8-T27 / AC-7: kein ungültiger Schlüssel mehr, echte Liste in der erzeugten Info.plist.
    def test_a8_t27_background_modes_is_a_real_list(self):
        for path in (PROJECT_YML, PBX):
            self.assertNotIn("INFOPLIST_KEY_UIBackgroundModes", _read(path), f"{path.name} trägt den ungültigen Schlüssel noch")
        info = plistlib.loads(GENERATED_INFO.read_bytes())
        modes = info.get("UIBackgroundModes")
        self.assertIsInstance(modes, list, "UIBackgroundModes ist keine Liste in SmartCart/Generated-Info.plist")
        self.assertIn("remote-notification", modes)

    # A8-T28 / AC-8: Umgebungsmarke aus dem Build-Setting.
    def test_a8_t28_aps_environment_marker(self):
        info = plistlib.loads(GENERATED_INFO.read_bytes())
        self.assertEqual(info.get("RSApsEnvironment"), "$(RS_APS_ENVIRONMENT)")
        yml = _read(PROJECT_YML)
        for config, value in (("Debug", "sandbox"), ("Release", "production")):
            self.assertRegex(yml, rf"{config}:\s*\n\s*RS_APS_ENVIRONMENT:\s*\"?{value}\"?\s*\n",
                             f"project.yml: RS_APS_ENVIRONMENT für {config} ist nicht {value}")
        found = {}
        for body in _objects(self.text).values():
            if "isa = XCBuildConfiguration;" in body and 'INFOPLIST_FILE = "SmartCart/Generated-Info.plist";' in body:
                name = re.search(r"^\t\t\tname = (\w+);", body, re.M).group(1)
                m = re.search(r"RS_APS_ENVIRONMENT = (\"?)(\w+)\1;", body)
                found[name] = m.group(2) if m else None
        self.assertEqual(found, {"Debug": "sandbox", "Release": "production"}, "project.pbxproj: App-Ziel ohne RS_APS_ENVIRONMENT je Konfiguration")

    # A8-T28 / AC-8: Auslieferungsablauf unberührt.
    def test_a8_t28_testflight_workflow_unchanged(self):
        if _git("rev-parse", "--verify", "origin/main") is None:
            self.skipTest("origin/main nicht verfügbar")
        done = subprocess.run(["git", "diff", "--quiet", "origin/main", "--", ".github/workflows/testflight.yml"], cwd=R)
        self.assertEqual(done.returncode, 0, "testflight.yml weicht von origin/main ab")



def _flat(path):
    """Text mit zusammengefasstem Leerraum, damit Zeilenumbrüche im Markdown nicht zählen."""
    return " ".join(path.read_text(encoding="utf-8").split())


class ResultLedgerStructureTests(unittest.TestCase):
    """Issue #343-T17: Vertrag nur ergänzt (Halbsatz und Absatz zum Ergebnis-Ledger), Spec A7 ohne „kein Ledger für die
    fünf Arten“, `contracts/claude/` und `server/` nicht Teil des Diffs gegen `main`."""

    VERTRAG = R / "docs" / "vertrag" / "claude-verbindung.md"
    A7 = R / "docs" / "specs" / "services" / "claude-auftraege-ausfuehren.md"
    HALBSATZ = ("(Zeilen-Ledger bei `add_items`, erwarteter Stand bei allen anderen, zusätzlich ein Ergebnis-Ledger je "
                "Auftragskennung bei allen sechs Arten)")
    ABSATZ = ("Jeder ausgeführte Auftrag wirkt höchstens einmal, auch für die fünf Arten auf Artikeln: Die App merkt sich je "
              "Auftragskennung das gemeldete Ergebnis samt Datum in einem Ergebnis-Ledger (App-Gruppe, in der App 60 Tage, der "
              "Vertrag verlangt mindestens 30), nach dem Speichern und vor dem Melden. Gemerkt werden `done` und jede Ablehnung "
              "aus der Prüfung des Zustands (`stale`, `missing`, `invalid`), nicht eine verletzte Form und nicht ein Lese- oder "
              "Speicherfehler. Kommt der Auftrag noch einmal (die Rückmeldung ging verloren), liefert die App nach der "
              "Formprüfung das gemerkte Ergebnis, ohne erneut zu prüfen, zu speichern oder abzugleichen. Restrisiken: Ein "
              "anderes Gerät hat das Ledger nicht und prüft neu (dort bleibt es bei `stale` bzw. `missing`); stürzt die App "
              "zwischen dem Speichern und dem Schreiben des Ledgers ab, ergibt die Wiederholung `stale` (bei `add_items` greift "
              "das Zeilen-Ledger wie beschrieben).")
    ZEILE = ("Jede Zeile von `add_items` wirkt höchstens einmal: Die App schreibt erst nach dem erfolgreichen Speichern, zuerst "
             "die Liste der von Claude angelegten Artikel, dann je Zeilenkennung das Ergebnis samt Datum in das Ledger")

    def test_343_t17_contract_carries_half_sentence_and_paragraph(self):
        text = _flat(self.VERTRAG)
        self.assertTrue(self.HALBSATZ in text, "Halbsatz in „Zustellung“ fehlt")
        self.assertTrue(self.ABSATZ in text, "neuer Absatz zum Ergebnis-Ledger fehlt oder weicht ab")
        self.assertTrue(self.ZEILE in text, "der Absatz „Jede Zeile von add_items …“ wurde verändert")
        self.assertTrue("| 429, 5xx, Netzfehler, Zeitüberschreitung |" in text, "Tabellenzeile „429, 5xx …“ fehlt")
        start = text.index(self.ZEILE)
        self.assertGreater(text.index(self.ABSATZ), start, "der neue Absatz steht nicht nach „Jede Zeile …“")
        end = text.index("keiner hält die App auf.", start)
        self.assertGreater(text.index(self.ABSATZ), end, "der neue Absatz steht vor dem Ende des Absatzes „Jede Zeile …“")

    def test_343_t17_spec_a7_no_longer_forbids_a_ledger(self):
        text = _flat(self.A7)
        self.assertFalse("Ein Ledger für die fünf Arten (der erwartete Stand ersetzt es)" in text, "Ein Ledger für die fünf Arten (der erwartete Stand ersetzt es)")
        self.assertFalse("schreiben **weder Ledger noch Kennungsliste**" in text, "schreiben **weder Ledger noch Kennungsliste**")



class AccountOwnerStructureTests(unittest.TestCase):
    """Issue #347, F347-T12: der Vertrag sagt unter „Absender“, zu welchem Konto die Liste gehört."""

    ABSATZ = ("Die Liste gehört zu dem Konto, über das die Artikel kamen. Wird das Konto gelöscht, leert die App die Liste samt "
              "Zeilen- und Ergebnis-Ledger. Abmelden und eine abgelaufene Sitzung ändern nichts. Meldet sich danach eine andere "
              "Apple-ID an, leert die App die Liste, bevor die neue Sitzung gilt; die Artikel bleiben, gelten aber als Einträge "
              "des Nutzers, und Claude kann sie nicht mehr zurückziehen. Ist das vorige Konto nicht bekannt, gilt es als ein "
              "anderes.")

    def test_f347_t12_contract_names_the_owner_of_the_list(self):
        text = _flat(CONTRACT)
        section = text[text.index("### Absender"):text.index("### Geteilte Läden")]
        self.assertTrue(self.ABSATZ in section, "Absatz zum Konto der Liste fehlt unter „Absender“")


if __name__ == "__main__":
    unittest.main()
