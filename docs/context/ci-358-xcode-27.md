# Context: ci-358-xcode-27

## Request Summary
Issue #358: CI und TestFlight-Ablauf bauen mit Xcode 27 / iOS-27-SDK statt 26.5, weil App Store Connect ab April 2027 nichts Älteres annimmt (ITMS-90725). Mindestversion iOS 18 bleibt. PO 2026-12-17: jetzt umsetzen. Version 1.3 liegt bei Apple: kein Upload, nichts in App Store Connect, `testflight.yml` nur als `dry_run` (nur von `main`).

## Stand der Rechner
`macos-26` hat nur Xcode 26.x. `xcode-27` (Image 20261123.0387.2, macOS 27.0.1, arm64) hat 27.0, 27.1 (Standard) und 27.2 (27B52, `/Applications/Xcode_27.2.app`, Verweis `Xcode_27.2.0.app`). iOS 27.2 gibt es dort in zwei Laufzeiten: eine mit iPhone 17/17e/18 Pro/18 Pro Max/Air, eine nur mit iPhone Duo. Quelle: Image-Readme (Links im Issue-Kommentar „Vorklärung Intake“).

## Related Files
| File | Relevance |
|------|-----------|
| `.github/workflows/ci.yml` | 4 macOS-Jobs (`test`, `release-build`, `ui-test` A–E, `share-extension`): `runs-on`, 4× Xcode-Wahl, 3× Simulator-Wahl |
| `.github/workflows/testflight.yml` | `runs-on`, Xcode-Wahl, neuer Prüfschritt am Archiv |
| `.github/workflows/cloudkit-schema.yml`, `asc-crashes.yml`, `asc-offer-codes.yml` | `macos-26`, bauen keine App; bleiben |
| `scripts/test_ci_path_filter.py`, `test_ci_release_build.py`, `test_ci_share_extension.py`, `test_testflight_workflow.py` | schreiben `macos-26` fest; laufen in der CI |
| `scripts/test_cloudkit_schema_workflow.py` | `test_xcode_like_ci` verlangt gleichen Xcode-Schritt wie `ci.yml`; nicht in der CI-Liste |
| `scripts/run-share-extension-uitest.sh` | nutzt `DEVELOPER_DIR` und die übergebene UDID; keine Änderung nötig |
| `docs/testflight-setup.md`, `docs/specs/ci/testflight-upload-workflow.md`, `docs/context/projektwissen.md`, `CLAUDE.md` | Doku des Ablaufs |

## Existing Patterns
- Xcode-Wahl wortgleich in allen Jobs, Strukturtests vergleichen die Schritte.
- Prüfschritt „Check Claude switch in archive“ (#344): liest das fertige Archiv, Tabelle in die Zusammenfassung, rot vor dem Export; der Test führt den `run`-Text gegen nachgebaute Archive aus. Vorlage für die SDK-Prüfung.
- Alle App-Ziele stehen auf `IPHONEOS_DEPLOYMENT_TARGET = 18.0`.

## Dependencies
- Upstream: Runner-Image `xcode-27`, `simctl`, `jq`, `xcresulttool`, PyYAML per pip.
- Downstream: jeder PR und jeder TestFlight-Lauf.

## Existing Specs
- `docs/specs/ci/testflight-upload-workflow.md`, `testflight-claude-bau.md`, `pfadpruefung-macos-jobs.md`, `cloudkit-schema-workflow.md`, `ui-test-job-in-zwei-haelften.md`

## Risks & Considerations
- `sort | last` über die Laufzeiten träfe die iPhone-Duo-Laufzeit: ausdrücklich iPhone 17 auf iOS 27.2 wählen.
- Bisher lief die UI-Suite auf iPhone 17 Pro / iOS 26.5; Beschriftungen unterscheiden sich stellenweise (Emoji/Name in `StoreStationsUITests`, Link/Button in `PaywallUITests`). Lokal laufen die Tests bereits auf iOS 27.2.
- Die CI prüft danach nicht mehr auf iOS 26.5, und auch iOS 18 wird wie bisher nirgends ausgeführt.
- Laufzeiten der UI-Teile (22–52 min von 60) auf dem neuen Rechner neu messen.
- Rechnermangel: die letzten roten Läufe auf `main` (2026-12-16) enthalten nur abgebrochene Jobs; einer (`ui-test (A)`) brach nach 61 min am Limit ab.
- Kein Upload als Nachweis möglich: Prüfung am Archiv (`DTSDKName`, `MinimumOSVersion`), `dry_run` nach dem Zusammenführen.

## Analysis

### Type
Feature (CI-Umstellung, keine Änderung an der App)

### Befunde
- `ci.yml` wählt Xcode und Simulator in 4 bzw. 3 wortgleichen Kopien, `testflight.yml` hat eine fünfte. `test_testflight_workflow.py::test_xcode_like_ci`, `test_ci_release_build.py` und `test_ci_share_extension.py` vergleichen die Kopien.
- `sort | last` nimmt als Laufzeit den alphabetisch letzten Schlüssel, `.[0]` das erste iPhone. Beides ist auf `xcode-27` falsch oder zufällig. Auf dem eigenen Mac liegen dieselben zwei 27.2-Laufzeiten, die Auswahl ist also lokal prüfbar.
- Lokal läuft Xcode 27.3, das Image hat 27.2: Ein grüner lokaler Lauf ersetzt den CI-Lauf nicht.
- `main` hat keinen Branch-Schutz, den wir lesen können (404): Vor dem Zusammenführen alle Jobs selbst prüfen.
- Vergleichslauf 49807985151 (`main`, 2026-12-16, grün, `macos-26`): `test` 19 min, `release-build` 7, `share-extension` 18, A 55, B 51, C 50, D 46, E 29 min.

### Ansatz (Empfehlung)
1. `runs-on: xcode-27` in den 4 macOS-Jobs und in `testflight.yml`.
2. Zwei kleine Skripte statt der Kopien: Xcode-Wahl (fest 27.2, sonst Abbruch mit Liste der vorhandenen Versionen) und Simulator-Wahl (iPhone 17 auf iOS 27.2, sonst Abbruch). Beide lesen ihre Eingabe so, dass die Strukturtests sie mit nachgebauten Ordnern und Gerätelisten ausführen können, auch auf Linux.
3. Neuer Prüfschritt in `testflight.yml` nach „Archive“, vor dem Export, in jedem Lauf: `DTSDKName` ab `iphoneos27` und `MinimumOSVersion` 18.0 für App und alle Erweiterungen; Tabelle in die Zusammenfassung, sonst rot.
4. Strukturtests anpassen. `cloudkit-schema.yml` bleibt auf `macos-26`, sein Vergleich mit `ci.yml` entfällt.
5. Doku: Ablaufbeschreibung, `CLAUDE.md` (eine Zeile zur CI-Version), `projektwissen.md`.

### Alternativen
| Variante | Vorteil | Nachteil |
|---|---|---|
| **Fest 27.2 über Skripte (Empfehlung)** | reproduzierbar, eine Stelle je Auswahl, testbar | Nimmt GitHub 27.2 aus dem Image, wird die CI rot und die Version muss nachgezogen werden |
| Neueste Version im Ordner (wie heute) | keine Pflege | trifft Beta/RC; neue Version kann Tests ohne Anlass brechen |
| 27.1 (Standard des Images) | längste Haltbarkeit im Image | iOS 27.1 nur mit iPhone Duo, Tests müssten auf iOS 27.0 laufen |
| Nur `testflight.yml` umstellen | kleinster Eingriff | Prüfung und Auslieferung mit verschiedenen Versionen; widerspricht dem Akzeptanzkriterium |

Keine ADR betroffen (ADR 0001 regelt nur die Claude-Verbindung).

### Affected Files
| File | Change |
|------|--------|
| `.github/workflows/ci.yml` | MODIFY |
| `.github/workflows/testflight.yml` | MODIFY |
| `scripts/` Xcode-Wahl, Simulator-Wahl | CREATE (2) |
| `scripts/test_ci_path_filter.py`, `test_ci_release_build.py`, `test_ci_share_extension.py`, `test_testflight_workflow.py`, `test_cloudkit_schema_workflow.py` | MODIFY (Tests) |
| `docs/testflight-setup.md`, `docs/specs/ci/*`, `docs/context/projektwissen.md`, `CLAUDE.md` | MODIFY (Doku) |

### Scope
4 Ablaufdateien ohne Tests und Doku, geschätzt ±130 Zeilen, kein App-Code. Werden UI-Tests auf iOS 27.2 rot, kommen Testanpassungen dazu. Zeigt sich ein Fehler der App selbst, geht er als Produktfrage an den Leitstand.

### Risiko
Mittel: Die UI-Suite lief in der CI noch nie auf iOS 27.2 und dem neuen Rechner. Teil A lag schon bei 55 von 60 min.

### Reihenfolge und Nachweis
Tests rot → Skripte und Abläufe → Strukturtests grün → Auswahl-Skripte lokal gegen echtes `simctl` → voller CI-Lauf am PR, Laufzeiten messen → zusammenführen → `dry_run` von `main`, Prüftabelle lesen. Dass ITMS-90725 ausbleibt, zeigt erst der nächste echte Upload; das AC dazu bleibt bis dahin nur über das SDK im Archiv belegt.

### Open Questions
- keine
