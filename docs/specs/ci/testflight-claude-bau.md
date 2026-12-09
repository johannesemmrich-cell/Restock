---
entity_id: testflight-claude-bau
type: feature
created: 2026-12-09
updated: 2026-12-09
status: draft
workflow: feat-344-claude-testflight
tags: [ci, github-actions, testflight, claude-verbindung, epic-279]
---

# TestFlight-Ablauf: Claude-Bau (Issue #344)

## Approval

- [ ] Approved

## Purpose

Die Claude-Verbindung (Epic #279) ist in der Quelle ausgeschaltet (`RSClaudeEnabled: false`, keine `RSServiceURL`). Für die
iPhone-Abnahme (#297) braucht Henning einen TestFlight-Bau, in dem sie an ist. Der bestehende Ablauf
`.github/workflows/testflight.yml` bekommt dafür die Eingabe `claude` (Standard aus): Nur in diesem Lauf werden Schalter und
Dienstadresse im Runner gesetzt. Eine Prüfung am fertigen Archiv belegt in jedem Lauf, dass das Paket den gewählten Zustand trägt.
Die Quelle bleibt aus; die Einreichung in den App Store ist ein bewusster Schritt des PO, kein Teil dieses Ablaufs.

Analyse und PO-Entscheidung: `docs/context/feat-344-claude-testflight.md`. Vorbild ist der Konto-Bau aus Loose Ends
(Eingabe, Schalt-Schritt vor dem Archiv, Archivprüfung in jedem Lauf), ohne dessen Store-Sperre.

## Source

- **File:** `.github/workflows/testflight.yml`
- **Identifier:** Eingabe `claude`, Schritte „Set Claude switch“ und „Check Claude switch in archive“

## Dependencies

| Entity | Type | Purpose |
|--------|------|---------|
| testflight-upload-workflow (`docs/specs/ci/testflight-upload-workflow.md`) | spec | Ablauf, der erweitert wird; seine ACs bleiben gültig |
| `SmartCart/Generated-Info.plist` | file | `INFOPLIST_FILE` des App-Ziels; CI ruft kein `xcodegen` auf, die eingecheckte Plist geht ins Archiv |
| `ClaudeService.client(info:transport:)` in `SmartCart/Claude/ServiceClient.swift` | code (unverändert) | Nur echtes Bool `true` plus `https`-Adresse ergeben einen Client; kein Rückfall-Dienst, daher muss die Adresse mitgesetzt werden |
| Dienst `https://restock.henemm.com` | extern | läuft seit #296; Tür `ALLOWED_APPLE_SUBS` lässt nur zugelassene Apple-Konten herein |
| Epic #279, Issue #297 | issue | #344 blockiert die iPhone-Abnahme #297 |
| `plutil` | Werkzeug | nur auf macOS vorhanden (Runner `macos-26`, lokaler Mac) |

## Scope

### Affected Files

| File | Change Type | Description |
|------|-------------|-------------|
| `.github/workflows/testflight.yml` | MODIFY | Eingabe `claude`, Env `CLAUDE_BUILD`, Schritte „Set Claude switch“ und „Check Claude switch in archive“ |
| `scripts/test_testflight_workflow.py` | MODIFY | Strukturtests zu Eingabe, Reihenfolge und Bedingungen; Prüflogik gegen Beispiel-Plists (nur mit `plutil`) |
| `RestockTests/ClaudeServiceTests.swift` | MODIFY | T13: Namen und Kommentar präzisiert, Prüfungen unverändert |
| `docs/testflight-setup.md` | MODIFY | Abschnitt „Claude-Bau“ |
| `docs/specs/ci/testflight-claude-bau.md` | CREATE | diese Spec |
| `docs/context/projektwissen.md` | MODIFY | ein Absatz zum Claude-Bau (nur falls die Datei einen passenden Abschnitt hat) |

Kein App-Code: nichts unter `SmartCart/`, `SmartCartWidgets/`, `RestockShareExtension/`; `project.yml` und
`SmartCart/Generated-Info.plist` bleiben unverändert.

### Estimated Changes

- Files: 6
- LoC: +190/-10

## Implementation Details

### Eingabe und Env

`workflow_dispatch.inputs.claude`: `type: boolean`, `default: false`, Beschreibung auf Deutsch (etwa „Claude-Verbindung im Bau
einschalten (nur für Tester, nie für den App Store)“). Job-Env: `CLAUDE_BUILD: ${{ inputs.claude }}` (Text `true` oder `false`).

### Schritt „Set Claude switch“

Position: nach „Write API key“, **vor** „Archive“. Bedingung: `if: inputs.claude`. Inhalt:

- `plutil -replace RSClaudeEnabled -bool YES SmartCart/Generated-Info.plist`
- `plutil -insert RSServiceURL -string https://restock.henemm.com SmartCart/Generated-Info.plist`

`-insert` bricht ab, wenn `RSServiceURL` schon in der Quelle steht. Das ist gewollt: Stünde dort schon eine Adresse, wäre die
Quelle nicht mehr „aus ohne Adresse“ (T13 würde ohnehin rot). Die Änderung gilt nur im Runner-Arbeitsbaum, nichts wird
committet.

### Schritt „Check Claude switch in archive“

Position: nach „Archive“, **vor** „Check signing (dry run)“, vor dem dry-run-Artefakt und vor „Export and upload to
TestFlight“. Keine `if:`-Bedingung: läuft in jedem Lauf, auch bei „aus“.

Gelesen wird `$RUNNER_TEMP/Restock.xcarchive/Products/Applications/*.app/Info.plist` (die App, nicht die Erweiterungen; Widget
und Teilen-Erweiterung tragen die Schlüssel nie und werden ausdrücklich nicht geprüft). Soll-Zustand aus `CLAUDE_BUILD`:

| Eingabe | `RSClaudeEnabled` | `RSServiceURL` |
|---------|-------------------|----------------|
| an (`true`) | vorhanden, Typ `bool`, Wert `true` | vorhanden und genau `https://restock.henemm.com` |
| aus (`false`) | vorhanden, Typ `bool`, Wert `false` | fehlt |

Typ wird mit `plutil -type RSClaudeEnabled -o - Info.plist` geprüft (Ausgabe `bool`), Wert mit `plutil -extract … raw`.
Jede Abweichung: Meldung, `exit 1` (Schritt rot, Export und Upload laufen nicht). In jedem Fall schreibt der Schritt eine
Tabellenzeile nach `$GITHUB_STEP_SUMMARY` mit Spalten Eingabe, Schalter, Adresse, Ergebnis (OK oder ABWEICHUNG).

### Testbarkeit der Prüflogik

Die Python-Strukturtests laufen in `ci.yml` auf Linux und macOS; `plutil` gibt es nur auf macOS. Entscheidung: Die Prüflogik
bleibt **im Workflow-Schritt** (kein zusätzliches Skript, kein zweiter Ort, der vom Schritt abweichen könnte). Der Test liest
den `run:`-Text des Schritts aus der YAML und führt ihn mit `bash` aus, mit `RUNNER_TEMP` auf ein temporäres Verzeichnis mit
nachgebauter Archivstruktur (Beispiel-Plists per `plistlib` erzeugt), `CLAUDE_BUILD` und `GITHUB_STEP_SUMMARY` auf Dateien im
Temp-Verzeichnis. Dieser Teil läuft nur, wenn `shutil.which("plutil")` gefunden wird, sonst `skipTest` mit Begründung (Linux).
Die textuellen Strukturprüfungen (Reihenfolge, Bedingungen, Schlüsselwörter) laufen überall. Damit ist die Logik auf dem
macOS-Runner und auf Hennings Mac wirklich ausgeführt, auf Linux wenigstens strukturell geprüft.

### T13 präzisieren

`testT13_BundleHasSwitchOffAndNoServiceURL` und `testT13_PlistAndProjectYmlMirrorTheSwitch` bleiben beide mit allen
Prüfungen (Quelle und Testhost-Bündel aus, ohne Adresse). Namen und Kommentar werden klargestellt: „Quelle aus; Claude-Bau
entsteht nur im TestFlight-Lauf mit Eingabe `claude`“. Es wird nichts gelockert; das Archiv belegt der Ablaufschritt, nicht
T13.

### docs/testflight-setup.md

Neuer Abschnitt „Claude-Bau“: Start (`gh workflow run testflight.yml --ref <Zweig> -f claude=true`, `dry_run` Standard an),
Wirkung (zwei Schlüsselwerte im Runner, Quelle bleibt aus), was geprüft wird (Typ, Wert, Adresse, Tabellenzeile, rot vor dem
Export), und der Satz, dass die Einreichung in den App Store ein bewusster Schritt des PO ist und der Ablauf dafür keine Sperre
kennt.

### Aufgabe: Text von Issue #297 anpassen (kein Code)

Der Text von #297 wird an die PO-Entscheidung vom 2026-12-07 angepasst: Anmeldung ohne Entwicklermodus, Claude-Bau über
TestFlight (Voraussetzung #344). Erledigt per `gh issue edit`, im Issue-Verlauf vermerkt; geändert wird nur der Text.

### Testweg (Nachweis ohne Upload)

`gh workflow run testflight.yml --ref feat/344-claude-testflight -f claude=true` und ein zweiter Lauf mit `-f claude=false`,
beide mit `dry_run` an (Standard). `gh workflow run --ref <Zweig>` nutzt die Workflow-Datei dieses Zweigs; die Datei existiert
auf `main` bereits, daher ist der Auslöser zulässig, auch wenn die Eingabe `claude` auf `main` erst nach dem Merge im Formular
steht. Das Archiv wird als Artefakt heruntergeladen und mit `plutil` geprüft (`plutil -p Products/Applications/*.app/Info.plist`).
Rot-Beleg des Strukturtests: Lauf von `scripts/test_testflight_workflow.py` vor der Änderung an `testflight.yml` (Exit ≠ 0).
Kein Upload, nichts in App Store Connect (nur auf Wort des PO).

**Befund 2026-12-09 (Phase 6):** Die Umgebung `testflight` lässt Läufe nur von `main` zu (Branch-Policy, nur der
Repo-Besitzer kann sie ändern). Beide Läufe vom Zweig wurden vor dem ersten Schritt abgewiesen („not allowed to deploy to
testflight due to environment protection rules“). Der Testweg wird daher zweigeteilt:

1. **Vor dem Merge (lokal):** In einer Wegwerf-Kopie des Zweigs wird der `run:`-Text von „Set Claude switch“ ausgeführt, die App
   unsigniert archiviert (`xcodebuild archive … CODE_SIGNING_ALLOWED=NO`) und der `run:`-Text von „Check Claude switch in
   archive“ gegen das echte Archiv ausgeführt; dasselbe ohne Schalt-Schritt für „aus“. Belegt, dass die Werte aus
   `Generated-Info.plist` unverändert ins Archiv der App gelangen und die Prüfung beide Fälle als OK erkennt.
2. **Nach dem Merge (Endbeleg AC-12):** die beiden `dry_run`-Läufe von `main` (`--ref main`, `claude=true` und `claude=false`).
   Der Export läuft nur bei `!inputs.dry_run`, ein Upload ist damit ausgeschlossen. Da „aus“ der Standard ist, ändert der Merge
   am bisherigen Verhalten nichts. Das Issue wird erst nach diesem Beleg geschlossen.

### Verworfen (PO-Entscheidung 2026-12-09)

PO wörtlich: „Hier kommt doch nichts einfach soo in den AppStore. Das ist doch ein bewusster Schritt den ich veranlasse. Also
fokussiere dich darauf, die Version fertig zu stellen und nicht Nebenkriegsschauplätze zu eröffnen.“ Daher nicht Teil dieses
Auftrags:

- **Store-Sperre** (Marke „CLAUDE-BAU – nie für den App Store“ plus fail-closed-Sperre): der Weg in den Store ist ohnehin eine
  bewusste Handlung des PO.
- **Kennzeichnung im „Was testen?“-Text:** entfällt mit der Sperre.
- **Erweiterung von `scripts/asc_check.py`** (Lesen des Was-testen-Textes am Bau): entfällt mit der Sperre.
- **Eigene Versionsschiene** (`MARKETING_VERSION` nur im Claude-Bau) und Build-Nummern-Suffix: Nebenkriegsschauplatz.
- **Einschränkung auf Testergruppen** (nur interne Gruppe): keine Frage dieses Auftrags.

## Test Plan

### Automated Tests (TDD RED)

- [ ] Test 1: GIVEN `testflight.yml` ohne Eingabe `claude` WHEN `python3 scripts/test_testflight_workflow.py` läuft THEN Exit ≠ 0 (RED vor der Änderung), danach Exit 0.
- [ ] Test 2: GIVEN die Workflow-Datei WHEN die Eingaben gelesen werden THEN `claude` ist `boolean` mit Standard `false`.
- [ ] Test 3: GIVEN die Schritte WHEN „Set Claude switch“ gesucht wird THEN `if` ist `inputs.claude`, der Schritt steht vor „Archive“ und enthält beide `plutil`-Befehle mit `https://restock.henemm.com`.
- [ ] Test 4: GIVEN die Schritte WHEN „Check Claude switch in archive“ gesucht wird THEN er hat kein `if`, steht nach „Archive“ und vor Export, dry-run-Prüfung und Artefakt-Upload, und der Text enthält `bool` und die Adresse.
- [ ] Test 5: GIVEN eine Beispiel-Plist mit Schalter `true` (Typ bool) und Adresse WHEN der Prüfschritt mit `CLAUDE_BUILD=true` läuft THEN Exit 0 und eine OK-Zeile in der Zusammenfassung (nur mit `plutil`).
- [ ] Test 6: GIVEN Beispiel-Plists mit Schalter als String `"true"`, mit falscher Adresse, mit Adresse bei „aus“ und mit fehlender Adresse bei „an“ WHEN der Prüfschritt läuft THEN je Exit ≠ 0 (nur mit `plutil`).
- [ ] Test 7: GIVEN `RestockTests/ClaudeServiceTests.swift` WHEN T13 gelesen wird THEN beide Tests prüfen weiter „aus“ und „ohne Adresse“, Name oder Kommentar nennt „Claude-Bau nur im TestFlight-Lauf mit Eingabe claude“.
- [ ] Test 8: GIVEN zwei `dry_run`-Läufe auf dem Feature-Branch WHEN beide enden THEN grün, und das heruntergeladene Archiv trägt bei `claude=true` Schalter `true` plus Adresse, bei `claude=false` Schalter `false` ohne Adresse (manuell, `plutil`).

## Acceptance Criteria

- **AC-1:** GIVEN die geänderte `testflight.yml` WHEN `python3 scripts/test_testflight_workflow.py` läuft THEN Exit-Code 0; derselbe Test gegen den Stand ohne die Änderung endet mit Exit-Code ≠ 0 (RED nachgewiesen).
- **AC-2:** GIVEN `workflow_dispatch.inputs` WHEN `claude` gelesen wird THEN der Typ ist `boolean`, der Standard `false`, die Beschreibung steht auf Deutsch, und der Job-Env setzt `CLAUDE_BUILD` aus `inputs.claude`.
- **AC-3:** GIVEN der Schritt „Set Claude switch“ WHEN die Schrittliste gelesen wird THEN er hat `if: inputs.claude`, steht nach „Write API key“ und vor „Archive“ und setzt `RSClaudeEnabled` per `plutil -replace … -bool YES` und `RSServiceURL` per `plutil -insert … -string https://restock.henemm.com` in `SmartCart/Generated-Info.plist`.
- **AC-4:** GIVEN der Schritt „Check Claude switch in archive“ WHEN die Schrittliste gelesen wird THEN er hat keine `if:`-Bedingung (läuft bei „an“ und „aus“), steht nach „Archive“ und vor „Check signing (dry run)“, dem Artefakt-Upload und „Export and upload to TestFlight“.
- **AC-5:** GIVEN ein Archiv mit der Eingabe „an“ WHEN der Prüfschritt läuft THEN er verlangt in der Info.plist der App `RSClaudeEnabled` vom Typ `bool` mit Wert `true` und `RSServiceURL` genau `https://restock.henemm.com`; jede Abweichung beendet den Schritt mit Exit 1, sodass Export und Upload nicht laufen.
- **AC-6:** GIVEN ein Archiv mit der Eingabe „aus“ WHEN der Prüfschritt läuft THEN er verlangt `RSClaudeEnabled` vom Typ `bool` mit Wert `false` und kein `RSServiceURL`; ein Archiv mit Schalter „an“ oder mit Adresse bei „aus“ macht den Schritt rot.
- **AC-7:** GIVEN jeder Lauf WHEN der Prüfschritt endet THEN `$GITHUB_STEP_SUMMARY` enthält eine Tabellenzeile mit Eingabe, Schalter, Adresse und Ergebnis; Widget und Teilen-Erweiterung werden nicht geprüft und der Schritt sagt das in einem Kommentar.
- **AC-8:** GIVEN `plutil` ist vorhanden WHEN der Strukturtest den `run:`-Text des Prüfschritts gegen Beispiel-Plists ausführt THEN der gültige Fall „an“ und der gültige Fall „aus“ enden mit Exit 0, und mindestens vier Fehlfälle (String statt Bool, falsche Adresse, Adresse bei „aus“, Adresse fehlt bei „an“) enden mit Exit ≠ 0; ohne `plutil` wird dieser Teil mit Begründung übersprungen, nicht still ausgelassen.
- **AC-9:** GIVEN `RestockTests/ClaudeServiceTests.swift` WHEN T13 gelesen wird THEN beide Tests bestehen weiter mit unveränderten Prüfungen (Schalter `false` als Bool, kein `RSServiceURL`, Quelltext von `Generated-Info.plist` und `project.yml`), und Name oder Kommentar nennen „Claude-Bau entsteht nur im TestFlight-Lauf mit Eingabe claude“.
- **AC-10:** GIVEN der Diff dieses Auftrags WHEN er geprüft wird THEN er enthält keine Datei unter `SmartCart/`, `SmartCartWidgets/`, `RestockShareExtension/`, nicht `project.yml`, nicht `scripts/asc_*.py` und keine Store-Sperre.
- **AC-11:** GIVEN `docs/testflight-setup.md` WHEN der Abschnitt „Claude-Bau“ gelesen wird THEN er nennt den Start mit `claude=true`, die Prüfung am Archiv, dass die Quelle aus bleibt, und dass die Store-Einreichung ein bewusster Schritt des PO ist.
- **AC-12:** GIVEN je ein `dry_run`-Lauf auf dem Feature-Branch mit `claude=true` und mit `claude=false` WHEN beide Archive heruntergeladen und mit `plutil` gelesen werden THEN der erste zeigt Schalter `true` und die Adresse, der zweite Schalter `false` ohne Adresse, beide Läufe sind grün, und es gab keinen Upload und keinen Eintrag in App Store Connect.
- **AC-13:** GIVEN Issue #297 WHEN sein Text gelesen wird THEN er nennt Anmeldung ohne Entwicklermodus und den Claude-Bau über TestFlight (PO-Entscheidung 2026-12-07) und verweist auf #344 als Voraussetzung.
- **AC-14:** GIVEN die bestehende CI auf dem PR WHEN sie läuft THEN `test` (inklusive „Strukturtests (Python)“ auf Linux und macOS) bleibt grün, und die Strukturtests von #109 (Trigger, Schutz, Upload-Bedingung, Secrets, Archiv- und Export-Parameter) bestehen unverändert.

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine
- **Rationale:** Erweiterung eines bestehenden CI-Ablaufs nach dem Muster des Konto-Baus in Loose Ends; keine neue Struktur, kein App-Code. Die Festlegung „keine Store-Sperre“ ist eine PO-Entscheidung zum Umfang (2026-12-09) und steht hier unter „Verworfen“; würde die Zuordnung eines Claude-Baus zur Store-Version je zum Problem, wäre die Versionsschiene die zuerst zu prüfende Alternative.

## Definition of Done

- Der TestFlight-Ablauf kann mit der Eingabe `claude` einen Bau mit eingeschalteter Claude-Verbindung (Schalter und Dienstadresse) erzeugen; ohne die Eingabe bleibt der Bau wie bisher aus, und jeder Lauf belegt am fertigen Archiv den gewählten Zustand, sonst endet er rot vor dem Export.
- Alle Tests aus dem Test Plan sind grün (RED vorher belegt), beide `dry_run`-Läufe (an/aus) sind grün und am heruntergeladenen Archiv per `plutil` belegt, Doku und Issue #297 sind aktualisiert; kein Upload, nichts in App Store Connect.

## Changelog

- 2026-12-09: Initial spec created (Umfang nach PO-Entscheidung vom 2026-12-09: keine Store-Sperre, kein asc_check, keine Versionsschiene, keine Testergruppen-Einschränkung)
- 2026-12-09: Testweg zweigeteilt (lokales Archiv vor dem Merge, dry_run-Läufe von main danach), weil die Umgebung testflight nur main zulässt
