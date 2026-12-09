# Adversary Dialog — feat-344-claude-testflight
Spec: docs/specs/ci/testflight-claude-bau.md
Datum: 2026-12-09 16:21

## Checkliste
- [ ] **AC-1:** GIVEN die geänderte `testflight.yml` WHEN `python3 scripts/test_testflight_workflow.py` läuft THEN Exit-Code 0; derselbe Test gegen den Stand ohne die Änderung endet mit Exit-Code ≠ 0 (RED nachgewiesen).
- [ ] **AC-2:** GIVEN `workflow_dispatch.inputs` WHEN `claude` gelesen wird THEN der Typ ist `boolean`, der Standard `false`, die Beschreibung steht auf Deutsch, und der Job-Env setzt `CLAUDE_BUILD` aus `inputs.claude`.
- [ ] **AC-3:** GIVEN der Schritt „Set Claude switch“ WHEN die Schrittliste gelesen wird THEN er hat `if: inputs.claude`, steht nach „Write API key“ und vor „Archive“ und setzt `RSClaudeEnabled` per `plutil -replace … -bool YES` und `RSServiceURL` per `plutil -insert … -string https://restock.henemm.com` in `SmartCart/Generated-Info.plist`.
- [ ] **AC-4:** GIVEN der Schritt „Check Claude switch in archive“ WHEN die Schrittliste gelesen wird THEN er hat keine `if:`-Bedingung (läuft bei „an“ und „aus“), steht nach „Archive“ und vor „Check signing (dry run)“, dem Artefakt-Upload und „Export and upload to TestFlight“.
- [ ] **AC-5:** GIVEN ein Archiv mit der Eingabe „an“ WHEN der Prüfschritt läuft THEN er verlangt in der Info.plist der App `RSClaudeEnabled` vom Typ `bool` mit Wert `true` und `RSServiceURL` genau `https://restock.henemm.com`; jede Abweichung beendet den Schritt mit Exit 1, sodass Export und Upload nicht laufen.
- [ ] **AC-6:** GIVEN ein Archiv mit der Eingabe „aus“ WHEN der Prüfschritt läuft THEN er verlangt `RSClaudeEnabled` vom Typ `bool` mit Wert `false` und kein `RSServiceURL`; ein Archiv mit Schalter „an“ oder mit Adresse bei „aus“ macht den Schritt rot.
- [ ] **AC-7:** GIVEN jeder Lauf WHEN der Prüfschritt endet THEN `$GITHUB_STEP_SUMMARY` enthält eine Tabellenzeile mit Eingabe, Schalter, Adresse und Ergebnis; Widget und Teilen-Erweiterung werden nicht geprüft und der Schritt sagt das in einem Kommentar.
- [ ] **AC-8:** GIVEN `plutil` ist vorhanden WHEN der Strukturtest den `run:`-Text des Prüfschritts gegen Beispiel-Plists ausführt THEN der gültige Fall „an“ und der gültige Fall „aus“ enden mit Exit 0, und mindestens vier Fehlfälle (String statt Bool, falsche Adresse, Adresse bei „aus“, Adresse fehlt bei „an“) enden mit Exit ≠ 0; ohne `plutil` wird dieser Teil mit Begründung übersprungen, nicht still ausgelassen.
- [ ] **AC-9:** GIVEN `RestockTests/ClaudeServiceTests.swift` WHEN T13 gelesen wird THEN beide Tests bestehen weiter mit unveränderten Prüfungen (Schalter `false` als Bool, kein `RSServiceURL`, Quelltext von `Generated-Info.plist` und `project.yml`), und Name oder Kommentar nennen „Claude-Bau entsteht nur im TestFlight-Lauf mit Eingabe claude“.
- [ ] **AC-10:** GIVEN der Diff dieses Auftrags WHEN er geprüft wird THEN er enthält keine Datei unter `SmartCart/`, `SmartCartWidgets/`, `RestockShareExtension/`, nicht `project.yml`, nicht `scripts/asc_*.py` und keine Store-Sperre.
- [ ] **AC-11:** GIVEN `docs/testflight-setup.md` WHEN der Abschnitt „Claude-Bau“ gelesen wird THEN er nennt den Start mit `claude=true`, die Prüfung am Archiv, dass die Quelle aus bleibt, und dass die Store-Einreichung ein bewusster Schritt des PO ist.
- [ ] **AC-12:** GIVEN je ein `dry_run`-Lauf auf dem Feature-Branch mit `claude=true` und mit `claude=false` WHEN beide Archive heruntergeladen und mit `plutil` gelesen werden THEN der erste zeigt Schalter `true` und die Adresse, der zweite Schalter `false` ohne Adresse, beide Läufe sind grün, und es gab keinen Upload und keinen Eintrag in App Store Connect.
- [ ] **AC-13:** GIVEN Issue #297 WHEN sein Text gelesen wird THEN er nennt Anmeldung ohne Entwicklermodus und den Claude-Bau über TestFlight (PO-Entscheidung 2026-12-07) und verweist auf #344 als Voraussetzung.
- [ ] **AC-14:** GIVEN die bestehende CI auf dem PR WHEN sie läuft THEN `test` (inklusive „Strukturtests (Python)“ auf Linux und macOS) bleibt grün, und die Strukturtests von #109 (Trigger, Schutz, Upload-Bedingung, Secrets, Archiv- und Export-Parameter) bestehen unverändert.

## Dialog

### Runde 1
**Adversary:**
Tests: `python3 scripts/test_testflight_workflow.py` Exit 0, 17 Tests, 0 Fehler, 0 uebersprungen (plutil vorhanden).
RED: Test aus 33d8ae3 gegen testflight.yml aus 33d8ae3 in Wegwerf-Verzeichnis: FAILED (failures=12, errors=4), Exit != 0.
Prueflogik (`run:`-Text, `bash -e`) gegen 20 eigene Plists: on/off OK rc 0; Integer 1, Schraegstrich am Ende, http, CLAUDE_BUILD leer/ungesetzt/"True", kein Archiv, keine Info.plist, String "true", Schalter fehlt, Adresse bei aus, Schalter falsch, leere Adresse: alle rc 1 mit Summary-Zeile (ABWEICHUNG). Pfad mit Leerzeichen: korrekt. Summary-Zeile wird in jedem Fall vor dem exit geschrieben.

Finding:
  ID: F001
  Severity: LOW
  Category: edge_case
  Code reference: .github/workflows/testflight.yml:81
  Description: `set -- .../Applications/*.app/Info.plist; INFO="$1"` nimmt bei mehreren .app im Archiv still die erste.
  Spec requirement: AC-5/AC-6 — Info.plist "der App" pruefen
  Conflict: Zwei .app im Archiv (Beispiel A.app/B.app) ergibt rc 0, nur die erste wird geprueft. Das Archiv hat realistisch genau eine App; kein Spec-Fehlfall.
  Remediation: optional Anzahl pruefen; nicht blockierend.

Finding:
  ID: F002
  Severity: LOW
  Category: edge_case
  Code reference: .github/workflows/testflight.yml:84
  Description: Sentinel `fehlt` ist zugleich Textwert; RSServiceURL literal "fehlt" bei "aus" gilt als OK; Adresse mit angehaengtem Zeilenumbruch wird durch $(...) abgeschnitten und gilt als OK.
  Spec requirement: AC-6 — bei aus kein RSServiceURL
  Conflict: rein theoretisch, kein realer Pfad (Set-Schritt schreibt nur die feste Adresse).
  Remediation: optional `plutil -type RSServiceURL` statt Sentinel-Text.

**Implementierer:** (nicht beteiligt)

### Runde 2
**Adversary:**
Gegenpruefung: GitHub wertet `${{ inputs.claude }}` bei boolean-Eingabe im env als Text "true"/"false" aus; `inputs.*` ist (anders als `github.event.inputs.*`) ein echter Boolean, `if: inputs.claude` ist daher korrekt. Es gibt nur den Trigger workflow_dispatch, ein leeres CLAUDE_BUILD (anderer Trigger) wuerde rot (getestet), also fail-closed.
Export-Schritt: `if: github.ref == 'refs/heads/main' && !inputs.dry_run` (Zeile 109): bei dry_run kein Upload; zusaetzlich implizites success(), daher blockiert ein roter Prueffschritt den Export. Der Prueffschritt steht vor Signaturpruefung, Artefakt und Export (Reihenfolge im Test geprueft).
Set-Schritt: Generated-Info.plist hat RSClaudeEnabled (false) und kein RSServiceURL, daher funktionieren -replace und -insert; INFOPLIST_FILE der App-Konfiguration ist SmartCart/Generated-Info.plist (project.pbxproj:1693), das Archiv traegt also die Werte. Dass sie im echten Archiv ankommen, belegt erst AC-12 (lokal noch offen).
AC-8: 2 gueltige + 7 Fehlfaelle (>= 4 gefordert); ohne plutil skipUnless mit Begruendung.
AC-9: Diff gegen 436c93d nur 2 Kommentarzeilen. AC-10: keine Datei unter SmartCart/, SmartCartWidgets/, RestockShareExtension/, nicht project.yml, nicht scripts/asc_*; keine Store-Sperre. AC-11: Abschnitt "Claude-Bau" in docs/testflight-setup.md nennt claude=true, Archivpruefung, Quelle bleibt aus, PO-Einreichung. AC-13: Issue #297 Text enthaelt Anmeldung ohne Entwicklermodus, Claude-Bau ueber TestFlight, #344 als Voraussetzung. AC-14: die 10 Tests von #109 in derselben Datei gruen.
OFFEN (nicht BROKEN): AC-12 — local-archive-proof.txt existiert noch nicht; dry_run-Laeufe von main folgen nach Merge.
**Implementierer:** (nicht beteiligt)

## Confirmations
Confirmation:
  AC: AC-1
  Code reference: scripts/test_testflight_workflow.py:211
  Evidence: Exit 0 (17 Tests); RED-Stand 12 Fehler + 4 Errors.
  Status: CONFIRMED
Confirmation:
  AC: AC-2
  Code reference: .github/workflows/testflight.yml:15
  Evidence: boolean, default false, deutsche Beschreibung, env CLAUDE_BUILD Zeile 30.
  Status: CONFIRMED
Confirmation:
  AC: AC-3
  Code reference: .github/workflows/testflight.yml:61
  Evidence: if inputs.claude, nach Write API key, vor Archive, beide plutil-Befehle.
  Status: CONFIRMED
Confirmation:
  AC: AC-4
  Code reference: .github/workflows/testflight.yml:77
  Evidence: kein if; zwischen Archive und Check signing/Artefakt/Export.
  Status: CONFIRMED
Confirmation:
  AC: AC-5
  Code reference: .github/workflows/testflight.yml:95
  Evidence: Typ, Wert, genaue Adresse; sonst exit 1 (20 Fallproben).
  Status: CONFIRMED
Confirmation:
  AC: AC-6
  Code reference: .github/workflows/testflight.yml:90
  Evidence: aus verlangt false/bool und fehlende Adresse; Adresse bei aus und Schalter an rot.
  Status: CONFIRMED
Confirmation:
  AC: AC-7
  Code reference: .github/workflows/testflight.yml:97
  Evidence: Tabellenzeile in jedem Fall vor exit; Kommentar zu Widget/Erweiterung Zeile 79.
  Status: CONFIRMED
Confirmation:
  AC: AC-8
  Code reference: scripts/test_testflight_workflow.py:149
  Evidence: skipUnless mit Begruendung; 2 gueltige + 7 Fehlfaelle.
  Status: CONFIRMED
Confirmation:
  AC: AC-9
  Code reference: RestockTests/ClaudeServiceTests.swift:78
  Evidence: nur Kommentar, Pruefungen unveraendert.
  Status: CONFIRMED
Confirmation:
  AC: AC-14
  Code reference: scripts/test_testflight_workflow.py:22
  Evidence: #109-Tests gruen und unveraendert.
  Status: CONFIRMED

AC-10, AC-11, AC-13 CONFIRMED (docs/testflight-setup.md, git diff, gh issue view 297). AC-12 OFFEN.

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`)

## Verdict
VERIFIED (mit offenem Punkt AC-12: lokaler Archivbeleg noch nicht vorhanden, Endbeleg nach Merge)

## Geprüfte Dateien

- sha256:921b76f90d11d09db6582abdeb505e5a7f8781eea2c359b7c2139b0fabdad693  .github/workflows/testflight.yml
- sha256:b69dea636a7e663867ddada1a6a424f1b4d6d2b2d67eb35396ba83f89da336dc  RestockTests/ClaudeServiceTests.swift
- sha256:0cfdb326d200a34c48f635afac563af4917381fc3f119265fc72779f3d9a567d  scripts/test_testflight_workflow.py

## Prüfbasis

- base: 436c93d88d6e4b2bcae73af50bd92dcb817b01d1
- blob:0e3e02a9f12a8e0b05fcd19a62a0af1a91a9acd7  .github/workflows/testflight.yml
- blob:ae1175c7e8f77a3eb0c7dd07ac82d92a07764f84  RestockTests/ClaudeServiceTests.swift
- blob:d0e713949200c8c51e85d89940bdbd67834a2810  scripts/test_testflight_workflow.py
- fp:c576cf93a3387b460c45ff8edf9abd058b273b540f8a8a3b85a961bf3455ab33  .github/workflows/testflight.yml
- fp:157286dc874b32a5564f5d5f44fb58926a2737e4fec6200ab25003da4b28ae9c  RestockTests/ClaudeServiceTests.swift
- fp:bc8515628af5d056478fd62e9d84b1a45d103c76da65e7a8d76816cca2fbbaaa  scripts/test_testflight_workflow.py

## Nachtrag Orchestrator: AC-12 (lokaler Archivbeleg)

Lokales unsigniertes Release-Archiv aus Commit b1c50c8 (Wegwerf-Worktree), run:-Texte der beiden Schritte aus der YAML ausgeführt; vollständige Ausgabe in `local-archive-proof.txt`.
- claude=true: App-Info.plist `RSClaudeEnabled => true (bool)`, `RSServiceURL => https://restock.henemm.com`, Prüfschritt Exit 0, Summary OK.
- claude=false: `RSClaudeEnabled => false (bool)`, keine Adresse, Prüfschritt Exit 0, Summary OK.
- Widget und Teilen-Erweiterung: 0 Claude-Schlüssel.
- Gegenprobe Archiv „an“ mit Eingabe „aus“: Exit 1, `::error::`.
Endbeleg auf GitHub (dry_run von main, an/aus) folgt nach dem Merge; Issue bleibt bis dahin offen.
F001/F002 (LOW) bewusst nicht umgesetzt: genau eine App im Archiv, Set-Schritt schreibt nur die feste Adresse.

## Geprüfte Dateien

- sha256:921b76f90d11d09db6582abdeb505e5a7f8781eea2c359b7c2139b0fabdad693  .github/workflows/testflight.yml
- sha256:b69dea636a7e663867ddada1a6a424f1b4d6d2b2d67eb35396ba83f89da336dc  RestockTests/ClaudeServiceTests.swift
- sha256:0cfdb326d200a34c48f635afac563af4917381fc3f119265fc72779f3d9a567d  scripts/test_testflight_workflow.py

## Prüfbasis

- base: 436c93d88d6e4b2bcae73af50bd92dcb817b01d1
- blob:0e3e02a9f12a8e0b05fcd19a62a0af1a91a9acd7  .github/workflows/testflight.yml
- blob:ae1175c7e8f77a3eb0c7dd07ac82d92a07764f84  RestockTests/ClaudeServiceTests.swift
- blob:d0e713949200c8c51e85d89940bdbd67834a2810  scripts/test_testflight_workflow.py
- fp:c576cf93a3387b460c45ff8edf9abd058b273b540f8a8a3b85a961bf3455ab33  .github/workflows/testflight.yml
- fp:157286dc874b32a5564f5d5f44fb58926a2737e4fec6200ab25003da4b28ae9c  RestockTests/ClaudeServiceTests.swift
- fp:bc8515628af5d056478fd62e9d84b1a45d103c76da65e7a8d76816cca2fbbaaa  scripts/test_testflight_workflow.py
