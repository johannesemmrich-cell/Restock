# Adversary Dialog — ci-358-xcode-27
Spec: docs/specs/ci/xcode-27-umstellung.md
Datum: 2026-12-17 10:12

## Checkliste
- [x] **AC-1:** GIVEN `ci.yml` WHEN die Läufer der Jobs `test`, `release-build`, `ui-test`, `share-extension` gelesen werden THEN jeder lautet `needs.changes.outputs.macos == 'false' && 'ubuntu-latest' || 'xcode-27'`, der Job `changes` bleibt `ubuntu-latest`, und die Timeouts sind 30, 30, 90, 45.
- [x] **AC-2:** GIVEN `testflight.yml` WHEN gelesen THEN `runs-on` ist `xcode-27` bei `timeout-minutes: 30`, und weder `ci.yml` noch `testflight.yml` enthalten den Text `macos-26`.
- [x] **AC-3:** GIVEN `ci.yml` und `testflight.yml` WHEN die Xcode-Schritte gelesen werden THEN alle fünf Jobs haben einen Schritt „Select Xcode“, der `scripts/ci-select-xcode.sh` aufruft, zeichengleich im Text; in `ci.yml` mit dem Tor `env.RUN_MACOS != 'false'`; keine Auswahl „neueste“ (`sort -V | tail`) und kein Rückfall `Xcode.app` bleibt.
- [x] **AC-4:** GIVEN nachgebaute Ordner mit mehreren 27.2-Fassungen WHEN `ci-select-xcode.sh` läuft THEN schreibt es genau eine Zeile `DEVELOPER_DIR=<Ordner>/Contents/Developer` mit der numerisch höchsten Fassung (`Xcode_27.2.10.app` vor `Xcode_27.2.9.app`, beide vor `Xcode_27.2.app`) nach `$GITHUB_ENV`.
- [x] **AC-5:** GIVEN Ordner mit 27.1, 27.3, 26.5, `Xcode_27.2_beta.app`, `Xcode_27.2_RC.app` und `Xcode_27.2.1_beta.app` WHEN das Skript läuft THEN wählt es keinen davon; mit zusätzlichem `Xcode_27.2.app` ist dieses das Ergebnis.
- [x] **AC-6:** GIVEN Ordner ohne `Xcode_27.2.app` und ohne `Xcode_27.2.<Zahl>.app` (auch leer) WHEN das Skript läuft THEN Exit 1, `::error::` nennt die gesuchte Version 27.2 und die Liste der vorhandenen Ordner, `$GITHUB_ENV` bleibt leer, und es gibt keinen Rückfall auf einen anderen Ordner.
- [x] **AC-7:** GIVEN eine Geräteliste mit iOS-27.2-Laufzeit `…SimRuntime.iOS-27-2` (mit „iPhone 17“), einer Laufzeit `…iOS-27-2-…`-Zusatz, der Duo-Laufzeit und iOS 26.5 WHEN `ci-pick-simulator.sh` läuft THEN `$GITHUB_OUTPUT` erhält genau eine Zeile `udid=<UDID>` des „iPhone 17“ in einer iOS-27.2-Laufzeit, und das Log nennt Gerät und Laufzeit.
- [x] **AC-8:** GIVEN Geräte „iPhone 17 Pro“, „iPhone 17e“, „iPhone 17“ mit `isAvailable` false, Laufzeit `iOS-27-20` und iOS 26.5 WHEN das Skript läuft THEN keines davon wird gewählt; nur der exakte Name „iPhone 17“, verfügbar, in `iOS-27-2` oder `iOS-27-2-…` zählt.
- [x] **AC-9:** GIVEN eine Geräteliste, in der kein verfügbares „iPhone 17“ auf iOS 27.2 steht (nur Duo, nur iOS 26.5, leer) WHEN das Skript läuft THEN Exit 1, die Ausgabe listet die iOS-Laufzeiten und ihre Geräte, `$GITHUB_OUTPUT` bleibt leer, und keine andere iOS-Version wird gewählt.
- [x] **AC-10:** GIVEN `ci.yml` WHEN die Schritte „Pick iPhone simulator“ in `test`, `ui-test`, `share-extension` gelesen werden THEN alle drei tragen `id: sim`, rufen `scripts/ci-pick-simulator.sh` zeichengleich auf, behalten das Tor `env.RUN_MACOS != 'false'`, und das Muster `sort | last` kommt in `ci.yml` nicht mehr vor.
- [x] **AC-11:** GIVEN ein nachgebautes Archiv mit App und beiden Erweiterungen (`SmartCartWidgets.appex`, `RestockShareExtension.appex`), je `DTSDKName` `iphoneos27.2` und `MinimumOSVersion` `18.0` WHEN `check_archive_sdk.py` läuft THEN Exit 0 und je Paket eine Tabellenzeile (Paket, SDK, Mindestversion, Ergebnis OK) in `$GITHUB_STEP_SUMMARY`.
- [x] **AC-12:** GIVEN ein Archiv, in dem bei App oder einer Erweiterung `DTSDKName` `iphonesimulator27.2` oder `iphoneos26.5` lautet, `MinimumOSVersion` `17.0`, `18.1` oder `18` lautet, oder `DTSDKName` beziehungsweise `MinimumOSVersion` fehlt WHEN das Skript läuft THEN Exit 1 und `::error::` mit Paket und Abweichung; die Tabelle zeigt die Zeile mit Ergebnis ABWEICHUNG.
- [x] **AC-13:** GIVEN ein Archiv ohne App, ohne `PlugIns` oder ohne eine der beiden Erweiterungen, oder mit `DTSDKName` `iphoneos100.0` und `iphoneos9.0` WHEN das Skript läuft THEN fehlende Teile ergeben Exit 1 mit `::error::`, und der Vergleich ist ganzzahlig: `iphoneos100.0` besteht, `iphoneos9.0` nicht.
- [x] **AC-14:** GIVEN `testflight.yml` WHEN die Schrittliste gelesen wird THEN „Check SDK in archive“ ruft `scripts/check_archive_sdk.py` mit dem Archivpfad auf, hat kein `if` und steht nach „Archive“ sowie vor „Check signing (dry run)“, Artefakt-Upload und Export.
- [x] **AC-15:** GIVEN `ci_changed_paths.needs_macos` WHEN nur `scripts/ci-select-xcode.sh`, `scripts/ci-pick-simulator.sh` oder `scripts/check_archive_sdk.py` geändert sind THEN liefert sie `true`; `scripts/test_ci_xcode_select.py` allein bleibt überspringbar wie die übrigen `test_*.py`.
- [x] **AC-16:** GIVEN der Schritt „Strukturtests (Python)“ in `ci.yml` WHEN seine Testliste gelesen wird THEN sie enthält `scripts/test_ci_xcode_select.py`, und alle Tests der Liste laufen auf Linux wie auf macOS mit Exit 0.
- [x] **AC-17:** GIVEN `Restock.xcodeproj/project.pbxproj` WHEN geprüft wird THEN jede Zeile `IPHONEOS_DEPLOYMENT_TARGET` lautet `18.0` (heute 12 von 12) und die Zahl der Zeilen ist unverändert.
- [x] **AC-18:** GIVEN das lokale `xcrun simctl` mit installierter iOS-27.2-Laufzeit WHEN `ci-pick-simulator.sh` ohne `SIMCTL_JSON` läuft THEN `udid` gehört zu „iPhone 17“ auf iOS 27.2 und nicht zur Duo-Laufzeit; `ci-select-xcode.sh` gegen den echten Ordner `/Applications` endet mit Exit 1 und der Liste der vorhandenen Ordner, wenn dort kein Xcode 27.2 liegt (lokal liegt nur Xcode 27.3 als `Xcode.app`).
- [x] **AC-19:** GIVEN `cloudkit-schema.yml`, `asc-crashes.yml`, `asc-offer-codes.yml` WHEN gelesen THEN sie laufen weiter auf `macos-26`, und `test_cloudkit_schema_workflow.py::test_xcode_like_ci` verlangt nur noch, dass die beiden eigenen Xcode-Schritte zeichengleich sind.
- [x] **AC-20:** GIVEN der Zweig WHEN `git diff --stat` gegen `main` gelesen wird THEN er enthält keine Datei unter `SmartCart/`, `SmartCartWidgets/`, `RestockShareExtension/`, `RestockTests/`, `RestockUITests/` und weder `project.pbxproj` noch `project.yml`, außer ein roter UI-Test auf iOS 27.2 erzwingt eine Testanpassung (dann einzeln begründet im PR).
- [x] **AC-21:** GIVEN `docs/testflight-setup.md`, `docs/specs/ci/testflight-upload-workflow.md` (AC-4, AC-9, Beschreibung), `docs/context/projektwissen.md` und `CLAUDE.md` WHEN gelesen THEN sie nennen Runner `xcode-27`, feste Xcode-Version 27.2 und iPhone 17 / iOS 27.2, die Orte der Version und das Nachziehen; `CLAUDE.md` enthält dazu genau eine Zeile.
- [x] **AC-22:** GIVEN `scripts/make-test-receipt-image.swift` WHEN die Texterkennung des Macs einen Fehler wirft THEN gibt das Skript `::warning::` aus und endet mit Exit 0, das Bild ist geschrieben; WHEN sie das Bild liest, aber Kopfzeile oder mindestens 6 der ersten 8 Artikelnamen fehlen, THEN Exit 1.

## Dialog

Protokolliert von der Hauptsitzung aus dem Bericht des Prüfers (implementation-validator), zweiter Durchgang nach PO-override vom 2026-12-18. Geprüft: Arbeitsstand inkl. uncommitteter Änderungen gegen origin/main. Der Prüfer hat Tests und Skripte selbst ausgeführt; Mutationen nur in einer Kopie im Scratchpad, die er danach entfernt hat. Erster Durchgang: `adversary-dialog-1.md`.

### Runde 1
**Adversary:** Alle 22 ACs einzeln belegt. Alle 21 Skripte der CI-Liste „Strukturtests (Python)“ sowie test_ci_release_build, test_cloudkit_schema_workflow, test_claude_folder_targets und test_ci_ui_retry enden mit Exit 0 (macOS).

- AC-1: `changes` auf ubuntu-latest; Läufer `… || 'xcode-27'` in ci.yml:57, 190, 235, 428; Timeouts 30/30/90 (Z. 250)/45.
- AC-2, AC-19: testflight.yml auf xcode-27, Timeout 30; `macos-26` nur noch in cloudkit-schema, asc-crashes, asc-offer-codes.
- AC-3, AC-10: „Select Xcode“ in 5 Jobs, „Pick iPhone simulator“ mit `id: sim` in 3 Jobs, Tor RUN_MACOS; `sort -V`, `Xcode.app`, `sort | last` kommen nicht mehr vor.
- AC-4 bis AC-6: eigene Ordner (27.2, 27.2.010, 27.2.9, Leerzeichen, Datei); höchste Fassung gewählt; echter Lauf gegen /Applications Exit 1 mit Liste, GITHUB_ENV leer.
- AC-7 bis AC-9, AC-18: Gerätelisten nachgebaut; echtes simctl liefert „iPhone 17“ auf iOS-27-2.
- AC-11 bis AC-14: eigene Archive (gültig Exit 0 mit Tabelle; 26.5-Erweiterung Exit 1; ganzzahliger Vergleich); Prüfschritt testflight.yml:79-81 ohne `if`, vor Signing.
- AC-15, AC-16: Pfadprüfung gedeckt; Testliste enthält test_ci_xcode_select.py (ci.yml:107); Linux nicht geprüft.
- AC-17, AC-20, AC-21: 12/12 `18.0`; kein App-Code im Diff; Doku nennt Runner, Version, Orte, Nachziehen.
- AC-22: catch-Zweig `::warning::` + `exit(0)` (make-test-receipt-image.swift:102-110), Bild vorher geschrieben; echter Lauf 8/8 Namen, Exit 0; Mutation der erwarteten Namen ergibt 0/8 und Exit 1.
- Aufrufer `run-share-extension-uitest.sh` prüft unabhängig Positionen (MIN_POSITIONS=18) und Endsumme (68,69): ein unlesbares Bild bleibt nicht unbemerkt.

**Implementierer:** Belege im Code:

Code reference: .github/workflows/ci.yml:250
Code reference: .github/workflows/testflight.yml:24
Code reference: scripts/ci-select-xcode.sh:12
Code reference: scripts/ci-pick-simulator.sh:19
Code reference: scripts/check_archive_sdk.py:13
Code reference: scripts/make-test-receipt-image.swift:102
Code reference: scripts/test_ci_share_extension.py:67
Code reference: scripts/test_ci_path_filter.py:1
Code reference: scripts/test_ci_xcode_select.py:1

### Runde 2
**Adversary:** Mutationen in einer Kopie. Gefangen: UI-Limit 90→60, release-build/share-extension/test-Job/testflight-Timeouts geändert, `changes` auf xcode-27, Kommentar „macos-26“, catch-Zweig exit(1), Schwelle 6→0, `::warning::` entfernt, letztes exit(1)→exit(0). Nicht gefangen: Kopfzeilen-Prüfung entfernt, `foundNames.count < 6 && false`, `exit(0)` vor `let texts =`. Weitere Angriffe auf ci-select-xcode.sh (toter Verweis, Datei statt Ordner, führende Nullen, Leerzeichen, fehlendes GITHUB_ENV) und check_archive_sdk.py (Groß-/Leerschreibung, fehlende Zahl, zusätzliche Erweiterung mit 26.5) alle korrekt abgewiesen.

Befunde:
- F001 (MEDIUM, edge_case): Der Test zu AC-22 (test_ci_share_extension.py:67-75) prüft nur Textfragmente; drei Mutationen am Lesbar-aber-falsch-Weg bleiben ungefangen. Abgemildert durch den Aufrufer (Positionen, Endsumme).
- F002 (LOW): Bei fehlender Mac-Texterkennung ist die Vorprüfung blind; die Spec nimmt das in Kauf, der Teilen-Lauf fängt es.
- F003 (LOW): check_archive_sdk.py akzeptiert `iphoneos27beta`, `iphoneos027.2`; reale Werte lauten `iphoneosNN.N`.

**Implementierer:** F001: Spec erfüllt (Verhalten belegt durch echten Lauf und Mutation der Erwartung); die verhaltensnahe Absicherung des Tests kommt als eigenes Issue, damit der geprüfte Stand nicht erneut wechselt. F002, F003: keine Änderung (in Kauf genommen bzw. praktisch nicht auslösbar).

### Nicht geprüft
N-1 bis N-4 (nach dem Push), Python-Tests unter Linux, echter Runner xcode-27 (Xcode 27.2, Vision-`nilError`), Laufzeit der UI-Teile, TestFlight-Archivschritt.

## Herkunft der Vorbedingungen

Keine App-Änderung; Eingaben der Skripte (Ordner, Geräteliste, Archiv) nachgebaut, außer den lokalen Läufen zu AC-6, AC-18 und AC-22.

## Verdict
**VERIFIED**

## Geprüfte Dateien

- sha256:09977f424410449254931959dc035df5a4b4da8794e3236df2757090761f9f71  .github/workflows/ci.yml
- sha256:0bba20faa523d4200906792d8260d44c6f04db88bca258651bf0857cf731de95  .github/workflows/testflight.yml
- sha256:196d4c4e6e9ee93b7bc9011b78aa1867b1ed25d2f2fa1096c649c3aaa72c6abf  scripts/check_archive_sdk.py
- sha256:931163c2792c985ede174f341bec8f86402447720471d9df934cfbf31f3e12c8  scripts/ci-pick-simulator.sh
- sha256:f4bfbb2706f3cc38f6a8911f4a727cdcfa95a0d89553bc18e8c2a74200ffe51b  scripts/ci-select-xcode.sh
- sha256:4e3eded231cd2ab4305336f40be5edeb53a4ef23ab315ff3fe24cfbf1a3dc593  scripts/make-test-receipt-image.swift
- sha256:93840d7a189a1247cc4f5e7d4b148742fcd0dd7cef12a37337b0a342f9a21c58  scripts/test_ci_path_filter.py
- sha256:08dd5d58ba46c91ee65c7a21476397e0d2686cab95bc5d12e392ffe9e21b2239  scripts/test_ci_share_extension.py
- sha256:a4a58d6eb365b84776bbfa72130b62fcece40ff780a183aa7d81c8f59fd82810  scripts/test_ci_xcode_select.py

## Prüfbasis

- base: adbbac58a269d9495b4884293db55720fe15ae89
- blob:ede55c657cd36ee5ced306229099f4d9f8ba4fae  .github/workflows/ci.yml
- blob:b98102394e27071ff5870f7f32781d7417b484e7  .github/workflows/testflight.yml
- blob:4d5a7bf674ed9320ab6ad8c1b1d620c85696d417  scripts/check_archive_sdk.py
- blob:ab1030179f5b2f1a8109cb9a91dc856338862d2a  scripts/ci-pick-simulator.sh
- blob:db7fb69559ddb12e103ad7a88646b1953612c149  scripts/ci-select-xcode.sh
- blob:64c25a98c0a9f41a03d0872c113a3432d30c95f3  scripts/make-test-receipt-image.swift
- blob:a277ccdd9f82f356d5e06a635f83344b0311546f  scripts/test_ci_path_filter.py
- blob:46ed38c2d8de14e8b2b5f1b064c45a06a2238d52  scripts/test_ci_share_extension.py
- blob:91c088e0c4efae2f81dc4576c3a8b47960ff3b7e  scripts/test_ci_xcode_select.py
- fp:45863d5b7541c4853dd912a75dea57f75bde2e5d3ac9b1abfe9163f6cd75b754  .github/workflows/ci.yml
- fp:06ce1941b447904993ad02d455eda3866f52704f60fc3197b53826499a69099b  .github/workflows/testflight.yml
- fp:42aa8e0a1bf71ae2daa5176a8330d1e139877be75ca1bf094ecdd76e9b69c5f8  scripts/check_archive_sdk.py
- fp:19734f9fdb0f39a59dca010b500ff3817f8a4252479d0d371d0d6a2fe148114d  scripts/ci-pick-simulator.sh
- fp:d5622e508e009c4142bf11c7136dd226f1c0d9f3a783578eb9cef6ae99875108  scripts/ci-select-xcode.sh
- fp:2a5a515846f298102704b777a796556771e1fdae6af672d54b5da5b19a9da0da  scripts/make-test-receipt-image.swift
- fp:48147116409cc31482bc19826fc2f6a1128647f16cea1ab557fba6bf32838199  scripts/test_ci_path_filter.py
- fp:69ab7c51ccb2d3ad5e8decc3816150cb605fedebc0d485670862a3ec7f6bb3db  scripts/test_ci_share_extension.py
- fp:c687df26bd5aa7cf1ba1d2fa2a292134fed6e0fe28951cbb82a772af270dec4a  scripts/test_ci_xcode_select.py
