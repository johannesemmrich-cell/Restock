---
entity_id: testflight-claude-bau
type: feature
created: 2026-12-09
updated: 2026-12-09
status: draft
workflow: feat-344-claude-testflight
tags: [ci, github-actions, testflight, claude-verbindung, epic-279]
---

# Claude-Verbindung eingeschaltet, Beleg am fertigen Paket (Issue #344)

## Approval

- [ ] Approved

## Purpose

Für die iPhone-Abnahme (#297) braucht Henning eine Version **mit** Claude-Verbindung. PO-Entscheidung 2026-12-09, ca. 18:05
MEZ (wörtlich, Kommentar an #344): „warum Claude aus? Warum Schalter? Dein Auftrag ist es, die Version mit Claude zu bauen.
Punkt.“ Daher: kein Schalter und keine Eingabe im TestFlight-Ablauf. Die Verbindung wird **in der Quelle** eingeschaltet
(`RSClaudeEnabled` = true, `RSServiceURL` = `https://restock.henemm.com`), jeder Build trägt sie. Der TestFlight-Ablauf belegt
in jedem Lauf am fertigen Archiv, dass die App „an mit Adresse“ ist, sonst endet er rot vor dem Export.

## Source

- **Files:** `SmartCart/Generated-Info.plist`, `project.yml`, `.github/workflows/testflight.yml`
- **Identifier:** Schlüssel `RSClaudeEnabled`, `RSServiceURL`; Schritt „Check Claude switch in archive“

## Dependencies

| Entity | Type | Purpose |
|--------|------|---------|
| `ClaudeService.client(info:transport:)` (`SmartCart/Claude/ServiceClient.swift`) | code (unverändert) | Nur Bool `true` plus `https`-Adresse ergeben einen Client |
| `AccountWiring.account(info:arguments:…)` (`SmartCart/Claude/AccountWiring.swift`) | code (unverändert) | Mit Schalter entsteht ein `AccountState`; „Erzeugen sendet nichts“, Verkehr erst mit Sitzung |
| Dienst `https://restock.henemm.com` | extern | läuft seit #296; Tür `ALLOWED_APPLE_SUBS` |
| testflight-upload-workflow (`docs/specs/ci/testflight-upload-workflow.md`) | spec | ACs bleiben gültig |
| Epic #279, Issue #297 | issue | #344 ist Voraussetzung für #297 |

## Scope

### Affected Files

| File | Change Type | Description |
|------|-------------|-------------|
| `SmartCart/Generated-Info.plist` | MODIFY | `RSClaudeEnabled` `<true/>`, neu `RSServiceURL` `https://restock.henemm.com` |
| `project.yml` | MODIFY | Spiegel: `RSClaudeEnabled: true`, `RSServiceURL: https://restock.henemm.com` |
| `.github/workflows/testflight.yml` | MODIFY | Eingabe `claude`, `CLAUDE_BUILD` und „Set Claude switch“ entfernen; Prüfschritt verlangt immer „an mit Adresse“ |
| `scripts/test_testflight_workflow.py` | MODIFY | Strukturtests auf den neuen Stand |
| `RestockTests/ClaudeServiceTests.swift` | MODIFY | T13 auf „an mit Adresse“ |
| `RestockUITests/ClaudeSettingsUITests.swift` | MODIFY | `testNoClaudeRowsWithoutAccountState` wird zu „Abschnitt Claude ohne Debug-Argumente sichtbar“ |
| `CLAUDE.md` | MODIFY | Zeile „In 1.0 abgeschaltet“: Claude-Verbindung herausnehmen, Satz „eingeschaltet (PO 2026-12-09, #344)“ |
| `docs/testflight-setup.md`, `docs/context/projektwissen.md` | MODIFY | Abschnitt/Absatz auf den neuen Stand |

Kein Swift-Code der App ändert sich. Keine neue Berechtigung, kein neuer AppStorage-Schlüssel.

### Estimated Changes

- Files: 9 (App-Konfiguration 2, Ablauf 1, Tests 3, Doku 3)
- LoC: etwa +80/-90

## Implementation Details

### Quelle einschalten

`Generated-Info.plist`: `<key>RSClaudeEnabled</key><true/>` und `<key>RSServiceURL</key><string>https://restock.henemm.com</string>`.
`project.yml` (Ziel `SmartCart`, `info.properties`) spiegelt beides. Damit hat jeder Build (Simulator, UI-Tests, Archiv) einen
`AccountState`; ohne Anmeldung entsteht kein Verkehr zum Dienst.

### TestFlight-Ablauf

Eingabe `claude`, Env `CLAUDE_BUILD` und Schritt „Set Claude switch“ entfallen. Der Schritt „Check Claude switch in archive“
bleibt (ohne `if:`, nach „Archive“, vor „Check signing (dry run)“, Artefakt-Upload und Export) und verlangt in der Info.plist
der App immer: `RSClaudeEnabled` Typ `bool` Wert `true`, `RSServiceURL` genau `https://restock.henemm.com`. Abweichung:
`::error::` und `exit 1`. In jedem Fall eine Tabellenzeile (Schalter, Adresse, Ergebnis) nach `$GITHUB_STEP_SUMMARY`.
Widget und Teilen-Erweiterung werden nicht geprüft (Kommentar). Der Ablauf läuft nur von `main` (Umgebung `testflight`).

### Tests

- Python: kein Eingabefeld `claude`, kein „Set Claude switch“; Prüfschritt ohne `if`, Position wie bisher; mit `plutil`
  gültiger Fall Exit 0 und Fehlfälle (Schalter `false`, Schalter als String, Adresse fehlt, falsche Adresse, Schalter fehlt)
  Exit ≠ 0; ohne `plutil` `skipTest` mit Begründung.
- T13: `Bundle.main` hat `RSClaudeEnabled` als Bool `true` und `RSServiceURL` `https://restock.henemm.com`,
  `ClaudeService.client(info: Bundle.main.infoDictionary)` ist nicht `nil`; Quelltext von `Generated-Info.plist` und
  `project.yml` spiegeln beides.
- UI: Ohne `-claudeDebugService…`-Argumente zeigt die Einstellungsseite den Abschnitt „Claude“ (abgemeldet, Kennung
  aus dem bestehenden Abschnitt), mit Entwicklermodus an und aus. Der bisherige Test „keine Claude-Zeilen ohne
  Kontozustand“ entfällt, weil dieser Zustand in keinem Build mehr vorkommt; die Fabrik-Fälle „aus“ bleiben in
  `AccountWiringTests` und `ClaudeServiceTests` abgedeckt.

### Nachweis

Lokal: Simulator-Build und die betroffenen Unit- und UI-Tests; App im Simulator starten, Einstellungen öffnen, Abschnitt
„Claude“ sichtbar (abgemeldet). Nach dem Merge ein `dry_run`-Lauf von `main`: grün, Archiv heruntergeladen, `plutil` zeigt
Schalter `true` und Adresse; kein Upload (Export nur bei `!inputs.dry_run`).

### Verworfen

- Eingabe `claude` und Schalt-Schritt im Runner (Stand vor 18:05 MEZ): vom PO verworfen.
- Store-Sperre, Kennzeichnung im „Was testen?“-Text, `asc_check`-Erweiterung, Versionsschiene, Testergruppen
  (PO 2026-12-09, „Nebenkriegsschauplätze“).

## Test Plan

- [ ] Test 1: GIVEN `testflight.yml` WHEN `python3 scripts/test_testflight_workflow.py` läuft THEN Exit 0, kein Eingabefeld `claude`, kein Schalt-Schritt.
- [ ] Test 2: GIVEN Beispiel-Archiv „an mit Adresse“ WHEN der Prüfschritt läuft THEN Exit 0 und OK-Zeile; GIVEN die fünf Fehlfälle THEN je Exit ≠ 0 (nur mit `plutil`).
- [ ] Test 3: GIVEN der Testhost WHEN T13 läuft THEN Schalter Bool `true`, Adresse gesetzt, Client nicht `nil`, Quelle und `project.yml` spiegeln das.
- [ ] Test 4: GIVEN die App ohne Debug-Argumente WHEN die Einstellungen geöffnet werden THEN der Abschnitt „Claude“ ist sichtbar (Entwicklermodus an und aus).

## Acceptance Criteria

- **AC-1:** GIVEN die Quelle WHEN `Generated-Info.plist` und `project.yml` gelesen werden THEN `RSClaudeEnabled` ist `true` (Bool) und `RSServiceURL` ist `https://restock.henemm.com`.
- **AC-2:** GIVEN der Testhost WHEN T13 läuft THEN er verlangt Schalter Bool `true`, die Adresse und einen Client ungleich `nil`, und besteht.
- **AC-3:** GIVEN `testflight.yml` WHEN gelesen THEN es gibt keine Eingabe `claude`, kein `CLAUDE_BUILD` und keinen Schritt „Set Claude switch“; die übrigen Eingaben und die Strukturtests von #109 bleiben unverändert grün.
- **AC-4:** GIVEN der Schritt „Check Claude switch in archive“ WHEN die Schrittliste gelesen wird THEN er hat kein `if:`, steht nach „Archive“ und vor „Check signing (dry run)“, Artefakt-Upload und Export.
- **AC-5:** GIVEN ein Archiv WHEN der Prüfschritt läuft THEN nur `RSClaudeEnabled` Bool `true` plus Adresse genau `https://restock.henemm.com` ergibt Exit 0; Schalter `false`, Schalter als String, Schalter fehlt, Adresse fehlt und falsche Adresse ergeben Exit 1; in jedem Fall steht eine Tabellenzeile in `$GITHUB_STEP_SUMMARY`.
- **AC-6:** GIVEN `plutil` vorhanden WHEN der Strukturtest den `run:`-Text gegen Beispiel-Plists ausführt THEN AC-5 ist belegt; ohne `plutil` wird mit Begründung übersprungen.
- **AC-7:** GIVEN die App ohne Debug-Argumente im Simulator WHEN die Einstellungen geöffnet werden THEN der Abschnitt „Claude“ ist sichtbar (abgemeldet), mit Entwicklermodus an und aus (UI-Test grün).
- **AC-8:** GIVEN die bestehenden Claude-Unit-Tests (`AccountWiringTests`, `ClaudeServiceTests` außer T13) WHEN sie laufen THEN sie bestehen unverändert (Fabrik-Fälle „aus“ bleiben abgedeckt).
- **AC-9:** GIVEN `CLAUDE.md` WHEN die Zeile „In 1.0 abgeschaltet“ gelesen wird THEN die Claude-Verbindung steht dort nicht mehr; ein Satz nennt sie eingeschaltet (PO 2026-12-09, #344).
- **AC-10:** GIVEN `docs/testflight-setup.md` und `docs/context/projektwissen.md` WHEN gelesen THEN sie beschreiben „Quelle an, Prüfung am Archiv in jedem Lauf“, ohne Eingabe `claude`.
- **AC-11 (nachgelagert):** GIVEN die CI auf dem PR WHEN sie läuft THEN Unit-Job, Release-Build und UI-Teile A–E sind grün.
- **AC-12 (nachgelagert):** GIVEN nach dem Merge ein `dry_run`-Lauf von `main` WHEN das Archiv heruntergeladen und mit `plutil` gelesen wird THEN Schalter `true` und Adresse, Lauf grün, kein Upload, nichts in App Store Connect.
- **AC-13 (nachgelagert):** GIVEN Issue #297 WHEN gelesen THEN er nennt Anmeldung ohne Entwicklermodus und die Version mit Claude über TestFlight mit #344 als Voraussetzung (Text auf „ohne Schalter“ nachziehen).

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine
- **Rationale:** Konfigurationswert in der Quelle, kein neuer Mechanismus. Alternative wäre der verworfene Schalter im Runner;
  er würde wieder interessant, wenn eine Store-Fassung ohne Claude gebraucht würde.

## Definition of Done

- Jeder Build trägt die Claude-Verbindung (Schalter an, Adresse gesetzt); jeder TestFlight-Lauf belegt das am Archiv.
- Unit-, UI- und Strukturtests grün, App im Simulator durchgespielt, CI grün, `dry_run` von `main` belegt; kein Upload ohne Wort des PO.

## Changelog

- 2026-12-09: Initial spec created (Eingabe `claude` im TestFlight-Ablauf, Quelle aus; ohne Store-Sperre)
- 2026-12-09: Testweg zweigeteilt, weil die Umgebung `testflight` nur `main` zulässt
- 2026-12-09 (ca. 18:05 MEZ): PO-Entscheidung „Version mit Claude bauen, kein Schalter“: Quelle an, Eingabe und Schalt-Schritt entfallen, Prüfschritt verlangt immer „an mit Adresse“, T13 und UI-Test umgedreht, CLAUDE.md-Regel angepasst
