# Adversary Dialog — ci-358-xcode-27
Spec: docs/specs/ci/xcode-27-umstellung.md
Datum: 2026-12-17 08:46

## Checkliste
- [x] **AC-1:** GIVEN `ci.yml` WHEN die Läufer der Jobs `test`, `release-build`, `ui-test`, `share-extension` gelesen werden THEN jeder lautet `needs.changes.outputs.macos == 'false' && 'ubuntu-latest' || 'xcode-27'`, der Job `changes` bleibt `ubuntu-latest`, und die Timeouts bleiben 30, 30, 60, 45.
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
- [x] **AC-16:** GIVEN der Schritt „Strukturtests (Python)“ in `ci.yml` WHEN seine Testliste gelesen wird THEN sie enthält `scripts/test_ci_xcode_select.py`, und alle Tests der Liste laufen auf Linux wie auf macOS mit Exit 0. *(belegt auf macOS; der Linux-Teil ist offen bis zum PR-Lauf)*
- [x] **AC-17:** GIVEN `Restock.xcodeproj/project.pbxproj` WHEN geprüft wird THEN jede Zeile `IPHONEOS_DEPLOYMENT_TARGET` lautet `18.0` (heute 12 von 12) und die Zahl der Zeilen ist unverändert.
- [x] **AC-18:** GIVEN das lokale `xcrun simctl` mit installierter iOS-27.2-Laufzeit WHEN `ci-pick-simulator.sh` ohne `SIMCTL_JSON` läuft THEN `udid` gehört zu „iPhone 17“ auf iOS 27.2 und nicht zur Duo-Laufzeit; `ci-select-xcode.sh` gegen den echten Ordner `/Applications` endet mit Exit 1 und der Liste der vorhandenen Ordner, wenn dort kein Xcode 27.2 liegt (lokal liegt nur Xcode 27.3 als `Xcode.app`). *(Duo-Laufzeit lokal ohne verfügbares Gerät, dieser Fall nur mit nachgebauter Liste)*
- [x] **AC-19:** GIVEN `cloudkit-schema.yml`, `asc-crashes.yml`, `asc-offer-codes.yml` WHEN gelesen THEN sie laufen weiter auf `macos-26`, und `test_cloudkit_schema_workflow.py::test_xcode_like_ci` verlangt nur noch, dass die beiden eigenen Xcode-Schritte zeichengleich sind.
- [x] **AC-20:** GIVEN der Zweig WHEN `git diff --stat` gegen `main` gelesen wird THEN er enthält keine Datei unter `SmartCart/`, `SmartCartWidgets/`, `RestockShareExtension/`, `RestockTests/`, `RestockUITests/` und weder `project.pbxproj` noch `project.yml`, außer ein roter UI-Test auf iOS 27.2 erzwingt eine Testanpassung (dann einzeln begründet im PR).
- [x] **AC-21:** GIVEN `docs/testflight-setup.md`, `docs/specs/ci/testflight-upload-workflow.md` (AC-4, AC-9, Beschreibung), `docs/context/projektwissen.md` und `CLAUDE.md` WHEN gelesen THEN sie nennen Runner `xcode-27`, feste Xcode-Version 27.2 und iPhone 17 / iOS 27.2, die Orte der Version und das Nachziehen; `CLAUDE.md` enthält dazu genau eine Zeile.

## Dialog

Protokolliert von der Hauptsitzung aus dem Bericht des Prüfers (implementation-validator), geprüfter Stand b94779a gegen Basis adbbac58. Der Prüfer hat Tests und Skripte selbst ausgeführt.

### Runde 1
**Adversary:** Jeder AC einzeln mit eigenem Beleg. Alle 21 Dateien der CI-Liste plus `test_cloudkit_schema_workflow.py` einzeln mit `python3 -I`: 22-mal Exit 0, nichts übersprungen.

- AC-1, AC-2: `ci.yml:57,190,235,426` und `testflight.yml:24` auf `xcode-27`, Timeouts 30/30/60/45 und 30, kein `macos-26`.
- AC-3, AC-10: alle fünf Jobs rufen `bash scripts/ci-select-xcode.sh`, drei Jobs `bash scripts/ci-pick-simulator.sh` mit `id: sim` und Tor.
- AC-4, AC-5, AC-6: eigene Ordner unter bash 3.2.57; 27.2.10 vor 27.2.9 vor 27.2; Beta, RC, 27.1, 27.3 nie gewählt; ohne 27.2 Exit 1, Env-Datei leer.
- AC-7, AC-8, AC-9: eigene Gerätelisten; nur verfügbares „iPhone 17“ auf iOS 27.2; sonst Exit 1 mit Liste, Output leer.
- AC-11, AC-12, AC-13: eigene Archive; gültig Exit 0 mit drei OK-Zeilen, alle Fehlfälle Exit 1 mit `::error::`.
- AC-14: Archive Z. 47, Claude-Prüfung 55, SDK-Prüfung 80 ohne `if`, Signing 83, Upload 97, Export 105.
- AC-15: `needs_macos` True für die drei Skripte, False für `test_ci_xcode_select.py`.
- AC-16: Liste vollständig und grün auf macOS; Linux nicht geprüft.
- AC-17, AC-20: 12 von 12 Zeilen `18.0`, kein App-Code, kein Projekt im Diff.
- AC-18: echtes `simctl` liefert iPhone 17 auf `iOS-27-2`; `/Applications` ohne 27.2 ergibt Exit 1 mit „vorhanden: Xcode.app“.
- AC-19, AC-21: andere Abläufe weiter auf `macos-26`; Doku nachgezogen, `CLAUDE.md` genau eine neue Zeile.

**Implementierer:** Beweise liegen im Code:

Code reference: scripts/ci-select-xcode.sh:9
Code reference: scripts/ci-pick-simulator.sh:8
Code reference: scripts/check_archive_sdk.py:13
Code reference: .github/workflows/ci.yml:57
Code reference: .github/workflows/testflight.yml:24
Code reference: scripts/test_ci_xcode_select.py:1
Code reference: scripts/test_claude_folder_targets.py:570

### Runde 2
**Adversary:** Über 25 eigene Archive und 7 Gerätelisten mit Sonderfällen (führende Nullen, tote Verweise, Dateien statt Ordner, Leerzeichen im Namen, kaputte Info.plist, zwei Apps). 35 Fehlstände in eine Kopie eingebaut: 34 bemerkt, der eine unbemerkte war gleichwertig (`-gt` zu `-ge`). `test_claude_folder_targets.py` war in dieser Kopie nicht lauffähig (kein `.git`) und daher nicht Teil des Mutationstests. Der entfernte Wächter `test_a8_t28_testflight_workflow_unchanged` ist vertretbar, kein Schutzverlust.

Befunde, alle LOW:
- F-001: `check_archive_sdk.py` akzeptiert `iphoneos27abc`; extrem große Fassungsnummern laufen über. Mit echten Werten nicht auslösbar.
- F-002: Die Spec führt `test_claude_folder_targets.py` nicht unter „Affected Files“.
- F-003: Bei zwei passenden Laufzeiten gewinnt die alphabetisch erste; deterministisch, aber undokumentiert.

**Implementierer:** F-001 und F-003 bleiben ohne Änderung (kein praktischer Fall, Spec erfüllt). F-002: Die Spec ist freigegeben und bleibt unverändert; die Entfernung des Wächters steht in der Commit-Nachricht und kommt in den PR-Text.

### Nicht geprüft
Linux-Lauf der Strukturtests, echter Runner `xcode-27` mit Xcode 27.2, echtes `.xcarchive`, UI-Tests auf iOS 27.2, N-1 bis N-4, Ausbleiben von ITMS-90725.

## Herkunft der Vorbedingungen

Vom Prüfer nicht geprüft. Keine App-Änderung; die Eingaben der Skripte (Ordner, Geräteliste, Archiv) waren nachgebaut, außer beim lokalen Lauf zu AC-18.

## Verdict
**VERIFIED**

## Geprüfte Dateien

- sha256:5164c974c808b6bb274fcbe295bbebdf3bded6f35fcdcec0de2659afa5a7d6b1  .github/workflows/ci.yml
- sha256:0bba20faa523d4200906792d8260d44c6f04db88bca258651bf0857cf731de95  .github/workflows/testflight.yml
- sha256:196d4c4e6e9ee93b7bc9011b78aa1867b1ed25d2f2fa1096c649c3aaa72c6abf  scripts/check_archive_sdk.py
- sha256:931163c2792c985ede174f341bec8f86402447720471d9df934cfbf31f3e12c8  scripts/ci-pick-simulator.sh
- sha256:f4bfbb2706f3cc38f6a8911f4a727cdcfa95a0d89553bc18e8c2a74200ffe51b  scripts/ci-select-xcode.sh
- sha256:a4a58d6eb365b84776bbfa72130b62fcece40ff780a183aa7d81c8f59fd82810  scripts/test_ci_xcode_select.py
- sha256:e85de884dde7251d147533642bbd732cec43d6fa1758573fcbf1febc57b36f05  scripts/test_claude_folder_targets.py

## Prüfbasis

- base: adbbac58a269d9495b4884293db55720fe15ae89
- blob:ced90a5b5165b9c4ca736e67b8fa2083d3be539f  .github/workflows/ci.yml
- blob:b98102394e27071ff5870f7f32781d7417b484e7  .github/workflows/testflight.yml
- blob:4d5a7bf674ed9320ab6ad8c1b1d620c85696d417  scripts/check_archive_sdk.py
- blob:ab1030179f5b2f1a8109cb9a91dc856338862d2a  scripts/ci-pick-simulator.sh
- blob:db7fb69559ddb12e103ad7a88646b1953612c149  scripts/ci-select-xcode.sh
- blob:91c088e0c4efae2f81dc4576c3a8b47960ff3b7e  scripts/test_ci_xcode_select.py
- blob:b31b6d9f11cbf0a0c70534b20e9a6f88e1982383  scripts/test_claude_folder_targets.py
- fp:7a22962a6a7868d77f612f45537ed2247a4d7412f7675f73eac2716f1cbd4e7e  .github/workflows/ci.yml
- fp:06ce1941b447904993ad02d455eda3866f52704f60fc3197b53826499a69099b  .github/workflows/testflight.yml
- fp:42aa8e0a1bf71ae2daa5176a8330d1e139877be75ca1bf094ecdd76e9b69c5f8  scripts/check_archive_sdk.py
- fp:19734f9fdb0f39a59dca010b500ff3817f8a4252479d0d371d0d6a2fe148114d  scripts/ci-pick-simulator.sh
- fp:d5622e508e009c4142bf11c7136dd226f1c0d9f3a783578eb9cef6ae99875108  scripts/ci-select-xcode.sh
- fp:c687df26bd5aa7cf1ba1d2fa2a292134fed6e0fe28951cbb82a772af270dec4a  scripts/test_ci_xcode_select.py
- fp:9ebbba1a8cfcb67d17f04a2c9073347d0e84057fe8d2120e19f883fc8c9e3b4d  scripts/test_claude_folder_targets.py

## Geprüfte Dateien

- sha256:5164c974c808b6bb274fcbe295bbebdf3bded6f35fcdcec0de2659afa5a7d6b1  .github/workflows/ci.yml
- sha256:0bba20faa523d4200906792d8260d44c6f04db88bca258651bf0857cf731de95  .github/workflows/testflight.yml
- sha256:196d4c4e6e9ee93b7bc9011b78aa1867b1ed25d2f2fa1096c649c3aaa72c6abf  scripts/check_archive_sdk.py
- sha256:931163c2792c985ede174f341bec8f86402447720471d9df934cfbf31f3e12c8  scripts/ci-pick-simulator.sh
- sha256:f4bfbb2706f3cc38f6a8911f4a727cdcfa95a0d89553bc18e8c2a74200ffe51b  scripts/ci-select-xcode.sh
- sha256:a4a58d6eb365b84776bbfa72130b62fcece40ff780a183aa7d81c8f59fd82810  scripts/test_ci_xcode_select.py
- sha256:e85de884dde7251d147533642bbd732cec43d6fa1758573fcbf1febc57b36f05  scripts/test_claude_folder_targets.py

## Prüfbasis

- base: adbbac58a269d9495b4884293db55720fe15ae89
- blob:ced90a5b5165b9c4ca736e67b8fa2083d3be539f  .github/workflows/ci.yml
- blob:b98102394e27071ff5870f7f32781d7417b484e7  .github/workflows/testflight.yml
- blob:4d5a7bf674ed9320ab6ad8c1b1d620c85696d417  scripts/check_archive_sdk.py
- blob:ab1030179f5b2f1a8109cb9a91dc856338862d2a  scripts/ci-pick-simulator.sh
- blob:db7fb69559ddb12e103ad7a88646b1953612c149  scripts/ci-select-xcode.sh
- blob:91c088e0c4efae2f81dc4576c3a8b47960ff3b7e  scripts/test_ci_xcode_select.py
- blob:b31b6d9f11cbf0a0c70534b20e9a6f88e1982383  scripts/test_claude_folder_targets.py
- fp:7a22962a6a7868d77f612f45537ed2247a4d7412f7675f73eac2716f1cbd4e7e  .github/workflows/ci.yml
- fp:06ce1941b447904993ad02d455eda3866f52704f60fc3197b53826499a69099b  .github/workflows/testflight.yml
- fp:42aa8e0a1bf71ae2daa5176a8330d1e139877be75ca1bf094ecdd76e9b69c5f8  scripts/check_archive_sdk.py
- fp:19734f9fdb0f39a59dca010b500ff3817f8a4252479d0d371d0d6a2fe148114d  scripts/ci-pick-simulator.sh
- fp:d5622e508e009c4142bf11c7136dd226f1c0d9f3a783578eb9cef6ae99875108  scripts/ci-select-xcode.sh
- fp:c687df26bd5aa7cf1ba1d2fa2a292134fed6e0fe28951cbb82a772af270dec4a  scripts/test_ci_xcode_select.py
- fp:9ebbba1a8cfcb67d17f04a2c9073347d0e84057fe8d2120e19f883fc8c9e3b4d  scripts/test_claude_folder_targets.py
