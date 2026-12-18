---
entity_id: xcode-27-umstellung
type: feature
created: 2026-12-17
updated: 2026-12-17
status: draft
workflow: ci-358-xcode-27
tags: [ci, github-actions, testflight, xcode-27, itms-90725]
---

# CI und TestFlight-Ablauf bauen mit Xcode 27.2 und dem iOS-27-SDK (Issue #358)

## Approval

- [ ] Approved

## Purpose

App Store Connect nimmt ab April 2027 keine Pakete mehr an, die mit einem älteren SDK als iOS 27 gebaut sind (Meldung
ITMS-90725). CI und TestFlight-Ablauf bauen heute auf `macos-26` mit Xcode 26.x. Diese Spec stellt beide fest auf den
Runner `xcode-27` mit Xcode 27.2 und das Gerät „iPhone 17“ auf iOS 27.2 um und belegt in jedem TestFlight-Lauf am Archiv, dass
das SDK stimmt. Die Mindestversion der App bleibt iOS 18; am App-Code ändert sich nichts. PO-Entscheidung 2026-12-17: jetzt
umsetzen. Version 1.3 liegt bei Apple in Prüfung: kein Upload, nichts in App Store Connect, `testflight.yml` nur als `dry_run`
von `main`.

## Source

- **Files:** `.github/workflows/ci.yml`, `.github/workflows/testflight.yml`, `scripts/ci-select-xcode.sh`,
  `scripts/ci-pick-simulator.sh`, `scripts/check_archive_sdk.py`
- **Identifier:** Schritte „Select Xcode“, „Pick iPhone simulator“ (id `sim`), „Check SDK in archive“

## Dependencies

| Entity | Type | Purpose |
|--------|------|---------|
| Runner-Image `xcode-27` (20261123.0387.2, macOS 27.0.1, arm64) | extern | bringt Xcode 27.0, 27.1 (Standard) und 27.2 (`/Applications/Xcode_27.2.app`, Verweis `Xcode_27.2.0.app`) mit; iOS 27.2 in zwei Laufzeiten (eine mit iPhone 17/17e/18 Pro/18 Pro Max/Air, eine nur mit iPhone Duo) |
| `xcrun simctl`, `jq`, `plistlib`, PyYAML | tools | Geräteliste, Auswertung, Archivprüfung, Strukturtests |
| `scripts/ci_changed_paths.py` (#114) | modul (unverändert) | `scripts/ci-*.sh` und `check_archive_sdk.py` müssen weiter die macOS-Jobs auslösen |
| `docs/specs/ci/testflight-claude-bau.md` (#344) | spec | Vorlage des Archiv-Prüfschritts; „Check Claude switch in archive“ bleibt |
| `docs/specs/ci/testflight-upload-workflow.md` (#109) | spec | AC-4, AC-9 und Beschreibung werden nachgezogen |
| `docs/specs/ci/pfadpruefung-macos-jobs.md`, `ui-test-job-in-zwei-haelften.md` | spec | Linux-Hülle und UI-Matrix A–E bleiben unverändert |
| `cloudkit-schema.yml`, `asc-crashes.yml`, `asc-offer-codes.yml` | workflows | bauen keine App, bleiben auf `macos-26` |
| Issue #358 | issue | Auftrag; AC1 des Issues ist nur teilweise belegbar (siehe Known Limitations) |

## Scope

### Affected Files

| File | Change Type | Description |
|------|-------------|-------------|
| `.github/workflows/ci.yml` | MODIFY | `runs-on` `xcode-27` in 4 macOS-Jobs; Schritt „Select Xcode“ (ruft `ci-select-xcode.sh`) in 4 Jobs; Schritt „Pick iPhone simulator“ (ruft `ci-pick-simulator.sh`) in 3 Jobs; `test_ci_xcode_select.py` in die Testliste |
| `.github/workflows/testflight.yml` | MODIFY | `runs-on` `xcode-27`; „Select Xcode“; neuer Schritt „Check SDK in archive“ |
| `scripts/ci-select-xcode.sh` | CREATE | wählt Xcode 27.2 aus `${XCODE_APPS_DIR:-/Applications}`, schreibt `DEVELOPER_DIR` |
| `scripts/ci-pick-simulator.sh` | CREATE | wählt iPhone 17 auf iOS 27.2, schreibt `udid` |
| `scripts/check_archive_sdk.py` | CREATE | prüft SDK und Mindestversion in App und Erweiterungen eines `.xcarchive` |
| `scripts/test_ci_xcode_select.py` | CREATE | führt die drei Skripte gegen nachgebaute Ordner, Gerätelisten und Archive aus (auch auf Linux) |
| `scripts/test_ci_path_filter.py`, `test_ci_release_build.py`, `test_ci_share_extension.py`, `test_testflight_workflow.py` | MODIFY | Läufer `xcode-27`, neue Schrittnamen, Erwartung „kein `macos-26`“, Schritt „Check SDK in archive“, Pfadprüfung der neuen Skripte |
| `scripts/make-test-receipt-image.swift` | MODIFY | Selbstprüfung warnt, wenn die Texterkennung des Macs fehlt |
| `scripts/test_claude_folder_targets.py` | MODIFY | einmaliger Wächter gegen Änderungen an `testflight.yml` (#295) entfällt |
| `scripts/test_cloudkit_schema_workflow.py` | MODIFY | `test_xcode_like_ci` vergleicht nur noch die beiden eigenen Schritte untereinander |
| `docs/testflight-setup.md`, `docs/specs/ci/testflight-upload-workflow.md`, `docs/context/projektwissen.md`, `CLAUDE.md` | MODIFY | Doku (AC-4, AC-9 und Beschreibung der Upload-Spec; ein Absatz; eine Zeile) |

Kein Swift-Code, kein `project.pbxproj`, kein `project.yml`, keine Berechtigung ändert sich.

### Estimated Changes

- Files: 5 Ablauf- und Skriptdateien (2 Abläufe, 3 Skripte) plus Tests (6) und Doku (4)
- LoC: etwa +150/-60 ohne Tests und Doku

## Implementation Details

### Runner

`runs-on` der vier macOS-Jobs in `ci.yml` (`test`, `release-build`, `ui-test`, `share-extension`) lautet
`${{ needs.changes.outputs.macos == 'false' && 'ubuntu-latest' || 'xcode-27' }}`; die Linux-Hülle der Pfadprüfung (#114) bleibt.
Timeouts: 30 / 30 / 90 / 45 (UI-Teile von 60 auf 90, siehe „UI-Laufzeit“). `testflight.yml`: `runs-on: xcode-27`, Timeout 30. Jeder neue Schritt in `ci.yml`
behält das Tor `if: env.RUN_MACOS != 'false'` (Strukturtest #114).

### UI-Laufzeit

Der Rechner `xcode-27` ist langsamer als `macos-26` (Lauf 50005417153: Teil D 2509 s Testzeit statt 1957 s; A und B am 60-min-Limit
abgebrochen, hochgerechnet 74 und 70 min). Das Limit der fünf UI-Teile steigt auf 90 min, die Aufteilung A–E bleibt. Das löst die
frühere Ablehnung in `ui-test-job-in-zwei-haelften.md` (Variante a) ab, die für `macos-26` galt.

### Bon-Bild für den Teilen-Lauf (`scripts/make-test-receipt-image.swift`)

Auf dem Rechner bricht `VNRecognizeTextRequest` des Macs mit `nilError` ab; im Simulator arbeitet die Texterkennung. Wirft die
Selbstprüfung, gibt das Skript `::warning::` aus und endet mit Exit 0. Ein gelesenes, aber unlesbares Bild bleibt Exit 1.
Positionen und Endsumme prüft weiter `scripts/run-share-extension-uitest.sh`.

### Xcode-Wahl (`scripts/ci-select-xcode.sh`)

Schritt „Select Xcode“ ersetzt „Select latest available Xcode“ in allen fünf Jobs (4 in `ci.yml`, 1 in `testflight.yml`) und ruft das
Skript. Es sucht in `${XCODE_APPS_DIR:-/Applications}` nur Ordner namens `Xcode_27.2.app` oder `Xcode_27.2.<Zahl>.app`, nimmt
die höchste Zahl (numerisch, `Xcode_27.2.10` vor `Xcode_27.2.9`; der Ordner ohne Zahl zählt als niedrigste) und schreibt
`DEVELOPER_DIR=<Ordner>/Contents/Developer` nach `$GITHUB_ENV`. Beta-, RC- und alle anderen Versionen werden nie gewählt.
Ohne Treffer: Exit 1, `::error::` mit gesuchter Version und Liste der vorhandenen `Xcode*`-Ordner, `$GITHUB_ENV` bleibt
unberührt. Kein Rückfall auf `Xcode.app` oder „neueste“. Das Skript bleibt mit bash 3.2 (macOS) lauffähig.

### Simulator-Wahl (`scripts/ci-pick-simulator.sh`)

Schritt „Pick iPhone simulator“ (id `sim`) in `test`, `ui-test`, `share-extension`. Eingabe: `xcrun simctl list -j devices available`;
für Tests liest das Skript stattdessen die Datei aus der Umgebungsvariable `SIMCTL_JSON` (jq läuft auch auf Linux). Gewählt wird
das verfügbare Gerät mit dem exakten Namen „iPhone 17“ in einer Laufzeit mit Schlüssel `…SimRuntime.iOS-27-2` oder
`…SimRuntime.iOS-27-2-…`; die Laufzeit mit nur iPhone Duo scheidet dadurch aus. `udid=<UDID>` geht nach `$GITHUB_OUTPUT`, Gerät
und Laufzeit stehen im Log. Ohne Treffer: Exit 1 mit Liste der iOS-Laufzeiten und Geräte, `$GITHUB_OUTPUT` bleibt leer. Keine
andere iOS-Version, kein Nachladen von iOS 26. Die folgenden Schritte (Boot, Rechte, Tests) lesen weiter `steps.sim.outputs.udid`.

### Archivprüfung (`scripts/check_archive_sdk.py`)

Schritt „Check SDK in archive“ in `testflight.yml` nach „Archive“, vor „Check signing (dry run)“, Artefakt-Upload und Export,
ohne `if` (jeder Lauf). Aufruf `python3 -I scripts/check_archive_sdk.py "$RUNNER_TEMP/Restock.xcarchive"`. Das Skript liest per
`plistlib` die `Info.plist` der App unter `Products/Applications/*.app` und aller `PlugIns/*.appex`. Verlangt:
`DTSDKName` beginnt mit `iphoneos`, die Hauptversion (Zahl nach dem Präfix, ganzzahlig verglichen, nicht als Text) ist ≥ 27;
`MinimumOSVersion` ist genau `18.0`; App sowie `SmartCartWidgets.appex` und `RestockShareExtension.appex` sind vorhanden.
Eine Tabelle (Paket, SDK, Mindestversion, Ergebnis) geht nach `$GITHUB_STEP_SUMMARY`. Bei Abweichung, fehlendem Schlüssel,
fehlender App oder fehlender Erweiterung: `::error::` und Exit 1 (der Lauf endet vor dem Export rot). „Check Claude switch in
archive“ (#344) bleibt unverändert; die Reihenfolge der beiden Prüfschritte ist frei, beide stehen vor „Check signing (dry run)“.

### Strukturtests

`scripts/test_ci_xcode_select.py` baut Ordner (inklusive Beta, RC, anderer Versionen, Verweis), Geräte-JSON (inklusive
Duo-Laufzeit, iPhone 17 Pro/17e, iOS-26.5, nicht verfügbare Geräte) und Archive (gültig und Fehlfälle) nach und führt die drei Skripte
aus; es braucht kein macOS. Der Test steht in der Liste des Schritts „Strukturtests (Python)“ in `ci.yml`. Die vier bestehenden Tests
verlangen `xcode-27` statt `macos-26`, die neuen Schrittnamen und keinen Text `macos-26` in `ci.yml` und `testflight.yml`.
`test_cloudkit_schema_workflow.py::test_xcode_like_ci` vergleicht nur noch die beiden eigenen Schritte untereinander (der Test steht nicht
in der CI-Liste und wird lokal ausgeführt). Pfadprüfung: `scripts/ci-select-xcode.sh`, `scripts/ci-pick-simulator.sh` und
`scripts/check_archive_sdk.py` sind nicht überspringbar (heute durch die Regel in `ci_changed_paths.py`, die nur `test_*.py` und `asc_*.py`
überspringt); ein Test sichert das ab, damit eine Änderung an den Skripten immer die macOS-Jobs auslöst. `scripts/test_ci_xcode_select.py` selbst
ist überspringbar wie die übrigen `test_*.py`.

### Doku

`docs/testflight-setup.md` (Runner, Auswahl, Prüfschritt, Nachziehen der Version), `docs/specs/ci/testflight-upload-workflow.md`
(AC-4 `runs-on`, AC-9 Xcode-Auswahl gleich wie `ci.yml` über das Skript, Beschreibung), `docs/context/projektwissen.md` (ein Absatz),
`CLAUDE.md` (eine Zeile: CI fest auf Xcode 27.2 und iPhone 17 / iOS 27.2; die Version steht in `scripts/ci-select-xcode.sh` und
`scripts/ci-pick-simulator.sh`; zum Nachziehen beide Skripte, die Strukturtests und diese Zeile gemeinsam ändern).

### Verworfene Alternativen

| Variante | Vorteil | Nachteil |
|---|---|---|
| **Fest 27.2 über Skripte (gewählt)** | reproduzierbar, eine Stelle je Auswahl, testbar | nimmt GitHub 27.2 aus dem Image, wird die CI rot und die Version muss nachgezogen werden |
| Neueste Version im Ordner (wie heute) | keine Pflege | trifft Beta/RC; neue Version kann Tests ohne Anlass brechen |
| 27.1 (Standard des Images) | längste Haltbarkeit im Image | iOS 27.1 nur mit iPhone Duo, Tests müssten auf iOS 27.0 laufen |
| Sieben UI-Teile statt Limit 90 | Abstand zu 60 min | je Teil rund 15 min Vorlauf bei fünf gleichzeitigen macOS-Jobs, Gesamtlauf länger; C und D sind je eine Klasse |
| Nur `testflight.yml` umstellen | kleinster Eingriff | Prüfung und Auslieferung mit verschiedenen Versionen; widerspricht dem Akzeptanzkriterium des Issues |

## Test Plan

### Automated Tests (TDD RED)

Reihenfolge: Tests rot, dann Skripte und Abläufe, Strukturtests grün, dann Auswahl-Skripte lokal gegen echtes `simctl`.

- [ ] Test 1: GIVEN `ci.yml` und `testflight.yml` WHEN `test_ci_path_filter.py`, `test_ci_release_build.py`, `test_ci_share_extension.py`, `test_testflight_workflow.py` laufen THEN Exit 0 mit Läufer `xcode-27`, ohne den Text `macos-26`, mit gleichen Schritten „Select Xcode“ und „Pick iPhone simulator“.
- [ ] Test 2: GIVEN nachgebaute Programmordner (27.2, 27.2.0, 27.2.1, 27.2.10, 27.2.9, 27.1, 27.3, 26.5, Beta, RC, Zusatz) WHEN `ci-select-xcode.sh` mit `XCODE_APPS_DIR` läuft THEN `DEVELOPER_DIR` zeigt auf `Xcode_27.2.10.app/Contents/Developer`; ohne die Zahlen-Ordner auf `Xcode_27.2.app`.
- [ ] Test 3: GIVEN Ordner ohne 27.2 (nur 27.1, 27.3, Beta) oder leer WHEN `ci-select-xcode.sh` läuft THEN Exit 1, `::error::` nennt „27.2“ und die vorhandenen Ordner, `GITHUB_ENV` bleibt leer.
- [ ] Test 4: GIVEN nachgebaute Geräteliste mit zwei iOS-27.2-Laufzeiten, iOS 26.5, iPhone 17 Pro, 17e WHEN `ci-pick-simulator.sh` mit `SIMCTL_JSON` läuft THEN `udid` ist die des „iPhone 17“ der Laufzeit mit iPhone-17-Gerät; Gerät und Laufzeit stehen im Log.
- [ ] Test 5: GIVEN Geräteliste ohne iPhone 17 auf iOS 27.2 (nur Duo, nur iOS 26.5, nur nicht verfügbar) WHEN das Skript läuft THEN Exit 1, Liste der Laufzeiten und Geräte, `GITHUB_OUTPUT` bleibt leer.
- [ ] Test 6: GIVEN nachgebaute Archive WHEN `check_archive_sdk.py` läuft THEN gültig (`iphoneos27.2`, `18.0`, App und beide Erweiterungen) ergibt Exit 0 und Tabelle; je Fehlfall (SDK `iphonesimulator`, `iphoneos26.5`, `iphoneos9.0`, `iphoneos100.0` gültig, Mindestversion `17.0`, `18.1`, `18`, Schlüssel fehlt, App fehlt, Erweiterung fehlt) das erwartete Ergebnis.
- [ ] Test 7: GIVEN `testflight.yml` WHEN gelesen THEN „Check SDK in archive“ hat kein `if`, steht nach „Archive“ und vor „Check signing (dry run)“, Artefakt-Upload und Export.
- [ ] Test 8: GIVEN `ci_changed_paths.needs_macos` WHEN nur `scripts/ci-select-xcode.sh`, `scripts/ci-pick-simulator.sh` oder `scripts/check_archive_sdk.py` geändert sind THEN Ergebnis `true`.
- [ ] Test 9: GIVEN das Projekt WHEN `project.pbxproj` gelesen wird THEN jede der 12 Zeilen `IPHONEOS_DEPLOYMENT_TARGET` lautet `18.0`.
- [ ] Test 10: GIVEN das lokale `xcrun simctl` WHEN `ci-pick-simulator.sh` ohne `SIMCTL_JSON` läuft THEN `udid` gehört zu einem „iPhone 17“ auf iOS 27.2 (manuell, Nachweis im PR).

### Zuordnung Test → AC

| Test | ACs |
|---|---|
| 1 (vier bestehende Strukturtests, angepasst) | AC-1, AC-2, AC-3, AC-10, AC-16 |
| 2 | AC-4, AC-5 |
| 3 | AC-6 |
| 4 | AC-7, AC-8 |
| 5 | AC-9 |
| 6 | AC-11, AC-12, AC-13 |
| 7 | AC-14 |
| 8 | AC-15 |
| 9 | AC-17 |
| 10 | AC-18 |
| `test_cloudkit_schema_workflow.py` (lokal) | AC-19 |
| `git diff --stat` gegen `main` | AC-20 |
| Doku-Lesung | AC-21 |
| `test_ci_share_extension.py`, Gegenproben lokal | AC-22 |

## Acceptance Criteria

- **AC-1:** GIVEN `ci.yml` WHEN die Läufer der Jobs `test`, `release-build`, `ui-test`, `share-extension` gelesen werden THEN jeder lautet `needs.changes.outputs.macos == 'false' && 'ubuntu-latest' || 'xcode-27'`, der Job `changes` bleibt `ubuntu-latest`, und die Timeouts sind 30, 30, 90, 45.
- **AC-2:** GIVEN `testflight.yml` WHEN gelesen THEN `runs-on` ist `xcode-27` bei `timeout-minutes: 30`, und weder `ci.yml` noch `testflight.yml` enthalten den Text `macos-26`.
- **AC-3:** GIVEN `ci.yml` und `testflight.yml` WHEN die Xcode-Schritte gelesen werden THEN alle fünf Jobs haben einen Schritt „Select Xcode“, der `scripts/ci-select-xcode.sh` aufruft, zeichengleich im Text; in `ci.yml` mit dem Tor `env.RUN_MACOS != 'false'`; keine Auswahl „neueste“ (`sort -V | tail`) und kein Rückfall `Xcode.app` bleibt.
- **AC-4:** GIVEN nachgebaute Ordner mit mehreren 27.2-Fassungen WHEN `ci-select-xcode.sh` läuft THEN schreibt es genau eine Zeile `DEVELOPER_DIR=<Ordner>/Contents/Developer` mit der numerisch höchsten Fassung (`Xcode_27.2.10.app` vor `Xcode_27.2.9.app`, beide vor `Xcode_27.2.app`) nach `$GITHUB_ENV`.
- **AC-5:** GIVEN Ordner mit 27.1, 27.3, 26.5, `Xcode_27.2_beta.app`, `Xcode_27.2_RC.app` und `Xcode_27.2.1_beta.app` WHEN das Skript läuft THEN wählt es keinen davon; mit zusätzlichem `Xcode_27.2.app` ist dieses das Ergebnis.
- **AC-6:** GIVEN Ordner ohne `Xcode_27.2.app` und ohne `Xcode_27.2.<Zahl>.app` (auch leer) WHEN das Skript läuft THEN Exit 1, `::error::` nennt die gesuchte Version 27.2 und die Liste der vorhandenen Ordner, `$GITHUB_ENV` bleibt leer, und es gibt keinen Rückfall auf einen anderen Ordner.
- **AC-7:** GIVEN eine Geräteliste mit iOS-27.2-Laufzeit `…SimRuntime.iOS-27-2` (mit „iPhone 17“), einer Laufzeit `…iOS-27-2-…`-Zusatz, der Duo-Laufzeit und iOS 26.5 WHEN `ci-pick-simulator.sh` läuft THEN `$GITHUB_OUTPUT` erhält genau eine Zeile `udid=<UDID>` des „iPhone 17“ in einer iOS-27.2-Laufzeit, und das Log nennt Gerät und Laufzeit.
- **AC-8:** GIVEN Geräte „iPhone 17 Pro“, „iPhone 17e“, „iPhone 17“ mit `isAvailable` false, Laufzeit `iOS-27-20` und iOS 26.5 WHEN das Skript läuft THEN keines davon wird gewählt; nur der exakte Name „iPhone 17“, verfügbar, in `iOS-27-2` oder `iOS-27-2-…` zählt.
- **AC-9:** GIVEN eine Geräteliste, in der kein verfügbares „iPhone 17“ auf iOS 27.2 steht (nur Duo, nur iOS 26.5, leer) WHEN das Skript läuft THEN Exit 1, die Ausgabe listet die iOS-Laufzeiten und ihre Geräte, `$GITHUB_OUTPUT` bleibt leer, und keine andere iOS-Version wird gewählt.
- **AC-10:** GIVEN `ci.yml` WHEN die Schritte „Pick iPhone simulator“ in `test`, `ui-test`, `share-extension` gelesen werden THEN alle drei tragen `id: sim`, rufen `scripts/ci-pick-simulator.sh` zeichengleich auf, behalten das Tor `env.RUN_MACOS != 'false'`, und das Muster `sort | last` kommt in `ci.yml` nicht mehr vor.
- **AC-11:** GIVEN ein nachgebautes Archiv mit App und beiden Erweiterungen (`SmartCartWidgets.appex`, `RestockShareExtension.appex`), je `DTSDKName` `iphoneos27.2` und `MinimumOSVersion` `18.0` WHEN `check_archive_sdk.py` läuft THEN Exit 0 und je Paket eine Tabellenzeile (Paket, SDK, Mindestversion, Ergebnis OK) in `$GITHUB_STEP_SUMMARY`.
- **AC-12:** GIVEN ein Archiv, in dem bei App oder einer Erweiterung `DTSDKName` `iphonesimulator27.2` oder `iphoneos26.5` lautet, `MinimumOSVersion` `17.0`, `18.1` oder `18` lautet, oder `DTSDKName` beziehungsweise `MinimumOSVersion` fehlt WHEN das Skript läuft THEN Exit 1 und `::error::` mit Paket und Abweichung; die Tabelle zeigt die Zeile mit Ergebnis ABWEICHUNG.
- **AC-13:** GIVEN ein Archiv ohne App, ohne `PlugIns` oder ohne eine der beiden Erweiterungen, oder mit `DTSDKName` `iphoneos100.0` und `iphoneos9.0` WHEN das Skript läuft THEN fehlende Teile ergeben Exit 1 mit `::error::`, und der Vergleich ist ganzzahlig: `iphoneos100.0` besteht, `iphoneos9.0` nicht.
- **AC-14:** GIVEN `testflight.yml` WHEN die Schrittliste gelesen wird THEN „Check SDK in archive“ ruft `scripts/check_archive_sdk.py` mit dem Archivpfad auf, hat kein `if` und steht nach „Archive“ sowie vor „Check signing (dry run)“, Artefakt-Upload und Export.
- **AC-15:** GIVEN `ci_changed_paths.needs_macos` WHEN nur `scripts/ci-select-xcode.sh`, `scripts/ci-pick-simulator.sh` oder `scripts/check_archive_sdk.py` geändert sind THEN liefert sie `true`; `scripts/test_ci_xcode_select.py` allein bleibt überspringbar wie die übrigen `test_*.py`.
- **AC-16:** GIVEN der Schritt „Strukturtests (Python)“ in `ci.yml` WHEN seine Testliste gelesen wird THEN sie enthält `scripts/test_ci_xcode_select.py`, und alle Tests der Liste laufen auf Linux wie auf macOS mit Exit 0.
- **AC-17:** GIVEN `Restock.xcodeproj/project.pbxproj` WHEN geprüft wird THEN jede Zeile `IPHONEOS_DEPLOYMENT_TARGET` lautet `18.0` (heute 12 von 12) und die Zahl der Zeilen ist unverändert.
- **AC-18:** GIVEN das lokale `xcrun simctl` mit installierter iOS-27.2-Laufzeit WHEN `ci-pick-simulator.sh` ohne `SIMCTL_JSON` läuft THEN `udid` gehört zu „iPhone 17“ auf iOS 27.2 und nicht zur Duo-Laufzeit; `ci-select-xcode.sh` gegen den echten Ordner `/Applications` endet mit Exit 1 und der Liste der vorhandenen Ordner, wenn dort kein Xcode 27.2 liegt (lokal liegt nur Xcode 27.3 als `Xcode.app`).
- **AC-19:** GIVEN `cloudkit-schema.yml`, `asc-crashes.yml`, `asc-offer-codes.yml` WHEN gelesen THEN sie laufen weiter auf `macos-26`, und `test_cloudkit_schema_workflow.py::test_xcode_like_ci` verlangt nur noch, dass die beiden eigenen Xcode-Schritte zeichengleich sind.
- **AC-20:** GIVEN der Zweig WHEN `git diff --stat` gegen `main` gelesen wird THEN er enthält keine Datei unter `SmartCart/`, `SmartCartWidgets/`, `RestockShareExtension/`, `RestockTests/`, `RestockUITests/` und weder `project.pbxproj` noch `project.yml`, außer ein roter UI-Test auf iOS 27.2 erzwingt eine Testanpassung (dann einzeln begründet im PR).
- **AC-21:** GIVEN `docs/testflight-setup.md`, `docs/specs/ci/testflight-upload-workflow.md` (AC-4, AC-9, Beschreibung), `docs/context/projektwissen.md` und `CLAUDE.md` WHEN gelesen THEN sie nennen Runner `xcode-27`, feste Xcode-Version 27.2 und iPhone 17 / iOS 27.2, die Orte der Version und das Nachziehen; `CLAUDE.md` enthält dazu genau eine Zeile.
- **AC-22:** GIVEN `scripts/make-test-receipt-image.swift` WHEN die Texterkennung des Macs einen Fehler wirft THEN gibt das Skript `::warning::` aus und endet mit Exit 0, das Bild ist geschrieben; WHEN sie das Bild liest, aber Kopfzeile oder mindestens 6 der ersten 8 Artikelnamen fehlen, THEN Exit 1.

## Nachweis nach dem Push

Diese Punkte lassen sich erst am PR beziehungsweise nach dem Zusammenführen belegen und sind keine Vorbedingung für den Push.

- **N-1:** GIVEN der PR WHEN die CI mit allen Jobs läuft THEN `changes`, `test`, `release-build`, `ui-test` A bis E und `share-extension` sind grün; die Zahl der gelaufenen Tests steht aus dem Lauf (nicht geschätzt) im PR; kein Job ist übersprungen oder abgebrochen.
- **N-2:** GIVEN die Laufzeiten dieses Laufs WHEN sie gegen den Vergleichslauf 49807985151 (`main`, 2026-12-16, `macos-26`: `test` 19, `release-build` 7, `share-extension` 18, A 55, B 51, C 50, D 46, E 29 Minuten) gestellt werden THEN jede Hälfte liegt unter ihrem Limit (UI 90, `test` 30, `share-extension` 45); die gemessenen Werte stehen im PR, Abweichungen nach oben sind benannt.
- **N-3:** GIVEN der PR grün ist und `main` keinen lesbaren Branch-Schutz hat WHEN zusammengeführt wird THEN erst nach Prüfung aller Jobs durch die Hauptsitzung.
- **N-4:** GIVEN die Zusammenführung WHEN `testflight.yml` als `dry_run` von `main` läuft THEN der Lauf ist grün, die Tabelle „Check SDK in archive“ zeigt SDK ≥ 27 und Mindestversion 18.0 für App, Widget und Teilen-Erweiterung; es gibt keinen Upload und nichts in App Store Connect (Version 1.3 in Prüfung).

## Known Limitations

- **ITMS-90725:** Dass die Meldung ausbleibt, zeigt erst der nächste echte Upload. Bis dahin ist nur das SDK im Archiv belegt (`DTSDKName`, `MinimumOSVersion`); AC1 des Issues #358 bleibt damit teilweise offen und wird nicht als erfüllt gemeldet.
- **Testabdeckung:** Die CI testet danach nicht mehr auf iOS 26.5 und, wie bisher, nirgends auf iOS 18; die Mindestversion iOS 18 ist nur über `IPHONEOS_DEPLOYMENT_TARGET` und `MinimumOSVersion` belegt, nicht durch einen Lauf.
- **Image-Pflege:** Nimmt GitHub Xcode 27.2 aus dem Image `xcode-27`, wird die CI absichtlich rot (Exit 1 mit Liste der vorhandenen Ordner); die Version wird dann bewusst nachgezogen (zwei Skripte, Tests, `CLAUDE.md`).
- **Lokal gegen CI:** Lokal läuft Xcode 27.3, das Image hat 27.2; ein grüner lokaler Lauf ersetzt den CI-Lauf nicht. `ci-select-xcode.sh` ist lokal nur gegen nachgebaute Ordner prüfbar.
- **Laufzeit:** Der neue Rechner ist langsamer; ein hängender UI-Teil blockiert jetzt bis zu 90 Minuten. Gemessene Werte siehe N-2.
- **UI-Tests auf iOS 27.2:** Die Suite lief in der CI noch nie auf iOS 27.2 und dem neuen Rechner (Beschriftungen unterscheiden sich stellenweise, etwa in `StoreStationsUITests`, `PaywallUITests`). Brechen UI-Tests, kommen Testanpassungen dazu; ein echter App-Fehler geht als Produktfrage an den Leitstand und wird nicht in dieser Umstellung behoben.
- **Rechnermangel:** Die letzten roten Läufe auf `main` (2026-12-16) bestehen nur aus abgebrochenen Jobs; ein roter Lauf ist nicht automatisch ein Fehler dieser Umstellung.
- **Nicht umgestellt:** `cloudkit-schema.yml`, `asc-crashes.yml`, `asc-offer-codes.yml` bleiben auf `macos-26`; sie bauen keine App.

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine
- **Rationale:** Konfiguration der CI und zwei kleine Hilfsskripte, kein neuer Mechanismus; ADR 0001 regelt nur die Claude-Verbindung und ist nicht betroffen.

## Definition of Done

- Alle ACs 1 bis 22 belegt (Strukturtests grün, Auswahl-Skripte lokal geprüft), keine Platzhalter, kein App-Code geändert.
- Nach dem Push: N-1 bis N-4 erledigt; kein Upload ohne Wort des PO.

## Changelog

- 2026-12-17: Initial spec created (Issue #358, PO-Entscheidung „jetzt umsetzen“)
- 2026-12-17: Nach dem ersten CI-Lauf (50005417153): UI-Limit 90 min, Selbstprüfung des Bon-Bildes, AC-1, AC-22, N-2
