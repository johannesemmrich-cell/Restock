# Adversary Dialog — fix-353-abmelden-offline
Spec: docs/specs/services/claude-abmelden-nachholen.md
Datum: 2026-12-14 19:03

## Checkliste
- [x] **AC-1:** Given der Nutzer meldet sich ab, während der Dienst nicht erreichbar ist oder mit 503 antwortet / When die App wieder gestartet wird oder in den Vordergrund kommt und der Dienst erreichbar ist / Then wird der Logout nachgeholt und das Gerätetoken beim Dienst gelöscht.
- [x] **AC-2:** Given der Dienst antwortet auf den Logout mit 401 oder einem anderen 4xx / When der Versuch endet / Then wird der offene Eintrag entfernt und nie erneut gesendet.
- [x] **AC-3:** Given die Installationskennung war beim Abmelden nicht lesbar / When sie beim Nachholen lesbar ist / Then sendet die App den Logout mit `X-Device` und der Dienst löscht die Gerätezeile.
- [x] **AC-4:** Given ein offenes Abmelden und danach eine neue Anmeldung desselben Kontos / When das offene Abmelden nachgeholt wird / Then trägt der Request kein `X-Device` und die frisch registrierte Gerätezeile bleibt erhalten.
- [x] **AC-5:** Given bereits 10 offene Abmeldungen / When eine weitere dazukommt / Then bleiben höchstens 10 Einträge und der älteste fällt weg.
- [x] **AC-6:** Given ein offener Eintrag, der älter als 90 Tage ist / When die App ihn lesen oder nachholen will / Then wird er verworfen und es geht kein Request an den Dienst.
- [x] **AC-7:** Given Start und Rückkehr in den Vordergrund lösen das Nachholen fast gleichzeitig aus / When ein Lauf noch auf die Antwort wartet / Then sendet die App je Eintrag genau einen Request und keinen doppelten.
- [x] **AC-8:** Given der Nutzer meldet sich ab / When der Request startet / Then steht der Eintrag schon im Schlüsselbund und die Sitzungsablage ist erst danach geleert, sodass ein Prozessabbruch nichts verliert.
- [x] **AC-9:** Given ein einzelnes Abmelden in einem bestehenden Test / When `signOut()` läuft / Then entsteht weiterhin genau ein Logout-Request und die bestehenden Tests (T10, A8T25/26, Wiring, TranscriptSender, PushWakeUp) bleiben unverändert grün.
- [x] **AC-10:** Given ein offenes Sitzungstoken / When man UserDefaults, App-Gruppe und Protokoll ansieht / Then steht das Token dort nie, sondern nur im Schlüsselbund dieses Geräts.
- [x] **AC-11:** Given der Dienst ist gestoppt / When der Abnahme-Durchlauf gegen `server/scripts/dev-up.sh` abmeldet, den Dienst startet und die App in den Vordergrund bringt / Then ist die Gerätezeile weg. Durchlauf in Phase 7 auf committetem Stand (Skript und UI-Fall statisch geprüft).
- [x] **AC-12:** Given die Änderung ist umgesetzt / When man App, Datenschutztext und Dienst vergleicht / Then ändert sich nichts Sichtbares, kein Rechtstext und kein Dienst-Code, und der Text „löscht das Gerätetoken“ stimmt.

## Dialog

### Runde 1
**Adversary:** Gesamtlauf bei der ersten Prüfung: 1229 Tests, 4 übersprungen, 1 Fehlschlag (Exit 65).

Finding:
  ID: F001
  Severity: HIGH
  Category: regression
  Code reference: RestockTests/ClaudeServiceTests.swift:121
  Description: testT14 (Dateiliste in SmartCart/Claude) rot, PendingLogout.swift fehlte; gezielter Lauf enthielt ihn nicht.
  Remediation: Datei in die Liste eintragen.
  Implementierer: Behoben, ClaudeServiceTests.swift:125.

Finding:
  ID: F002
  Severity: MEDIUM
  Category: edge_case
  Code reference: SmartCart/Claude/AccountState.swift:144
  Description: Nachholen nutzte Schnappschuss; withDevice nach Neuanmeldung während des Laufs wirkungslos (AC-4).
  Remediation: withDevice je Eintrag frisch lesen.
  Implementierer: Behoben, AccountState.swift:133-138, Test testF353T15.

Finding:
  ID: F003
  Severity: MEDIUM
  Category: edge_case
  Code reference: SmartCart/Claude/AccountState.swift:121
  Description: Sperre schützte nur flush gegen flush; signOut-Request und Nachholen konnten dasselbe Token doppelt senden (AC-7).
  Remediation: Menge Token in Flug.
  Implementierer: Behoben, inFlight AccountState.swift:37 und 143-145, Test testF353T16.

Finding:
  ID: F004
  Severity: LOW
  Category: edge_case
  Code reference: SmartCart/Claude/PendingLogout.swift:29
  Description: corruptData sperrte Anhängen und Nachholen dauerhaft.
  Remediation: Beim Anhängen neu beginnen.
  Implementierer: Behoben, PendingLogout.swift:41-50, Test testF353T17.

Finding:
  ID: F005
  Severity: LOW
  Category: anti_pattern
  Code reference: SmartCart/Claude/AccountState.swift:147
  Description: Schleife sendete nach offline an alle übrigen Einträge weiter.
  Remediation: Bei unavailable abbrechen.
  Implementierer: Behoben, Test testF353T18.

Bewertung der gemeldeten Abweichungen: (1) kein Request im signOut bei unlesbarer Kennung mit Eintrag: zulässig (AC-3, F353-T4); (2) unbekannte Fehler behalten den Eintrag: zulässig; (3) clear() bei leerer Liste: harmlos; (4) Walkthrough-Fall und Strukturtest-Anpassung: zulässig.

### Runde 2
**Adversary:** Neuprüfung der Nachbesserung am Code und an den Belegen.
- Beleg: test-run-output.txt: Executed 1233 tests, 4 übersprungen, 0 Fehlschläge, EXIT=0; green-targeted.txt 139 Tests grün; python3 scripts/test_claude_folder_targets.py grün (35 Tests, Lauf in Runde 1).
- inFlight wird in logout per `defer` geräumt (AccountState.swift:152-153), auch bei throw und Abbruch. Einfügen und Prüfen laufen auf dem Hauptakteur ohne await dazwischen, kein Fenster. Der frühe Rücksprung in signOut (ohne Kennung) berührt inFlight nicht.
- signOut sendet weiterhin genau einen Request (ein logout-Aufruf, AccountState.swift:112); Kennung unlesbar plus gespeicherter Eintrag: kein Request, Eintrag bleibt (T4); ohne pending-Speicher altes Verhalten.
- F002: withDevice wird je Token frisch gelesen (:133-138); verschwundene Einträge werden übersprungen. F003: Schleife überspringt Token in inFlight. F004: nur corruptData wird verworfen, andere Lesefehler werfen weiter (Keychain-Ausfall löscht nichts). F005: Rückgabe false nur bei unavailable, 5xx/429/Abbruch laufen weiter, was spezifikationskonform ist.
- Neue Beobachtung (kein Befund): nach CancellationError läuft die Schleife weiter, die Folge-Requests brechen sofort ab und bleiben stehen; harmlos.
- Zeilen: App-Code +171 (87+11+4+69), 4 Dateien plus project.pbxproj = 5; Funktionen alle unter 50 Zeilen; kein neuer DEBUG-Code; Token nirgends im Logger (nur Typname, Anzahl).
**Implementierer:** keine weitere Änderung nötig.

## Bestätigungen

Confirmation:
  AC: AC-1
  Code reference: SmartCart/SmartCartApp.swift:1029
  Evidence: Auslöser in .task und scenePhase .active; Tests F353-T1/T2 grün
  Status: CONFIRMED

Confirmation:
  AC: AC-2
  Code reference: SmartCart/Claude/AccountState.swift:182
  Evidence: isRetryable-Tabelle; F353-T3 grün
  Status: CONFIRMED

Confirmation:
  AC: AC-3
  Code reference: SmartCart/Claude/AccountState.swift:136
  Evidence: Kennung je Eintrag neu gelesen; F353-T4 grün
  Status: CONFIRMED

Confirmation:
  AC: AC-4
  Code reference: SmartCart/Claude/AccountState.swift:77
  Evidence: dropPendingDevice vor store.save; frisches Lesen je Eintrag; T5/T15 grün
  Status: CONFIRMED

Confirmation:
  AC: AC-5
  Code reference: SmartCart/Claude/PendingLogout.swift:48
  Evidence: suffix(limit); T6 grün
  Status: CONFIRMED

Confirmation:
  AC: AC-6
  Code reference: SmartCart/Claude/PendingLogout.swift:34
  Evidence: Filter at >= now-90d; T7 grün
  Status: CONFIRMED

Confirmation:
  AC: AC-7
  Code reference: SmartCart/Claude/AccountState.swift:143
  Evidence: flushing plus inFlight; T8/T16 grün
  Status: CONFIRMED

Confirmation:
  AC: AC-8
  Code reference: SmartCart/Claude/AccountState.swift:107
  Evidence: keepPending vor clearStore; T9/T13 grün
  Status: CONFIRMED

Confirmation:
  AC: AC-9
  Code reference: SmartCart/Claude/AccountWiring.swift:40
  Evidence: ein Request je signOut; Gesamtsuite 1233 Tests grün
  Status: CONFIRMED

Confirmation:
  AC: AC-10
  Code reference: SmartCart/Claude/PendingLogout.swift:41
  Evidence: Logger ohne Token, nur SessionStoring; T11 grün
  Status: CONFIRMED

Confirmation:
  AC: AC-11
  Code reference: scripts/run-claude-abmelden-nachholen-walkthrough.sh:1
  Evidence: Durchlauf in Phase 7 auf committetem Stand; Skript und UI-Fall statisch tauglich
  Status: CONFIRMED

Confirmation:
  AC: AC-12
  Code reference: SmartCart/Claude/AccountState.swift:1
  Evidence: kein Text-, Rechtstext- oder server/-Diff
  Status: CONFIRMED

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`)

## Verdict

VERDICT: VERIFIED

## Geprüfte Dateien

- sha256:2c0ea3e0171ca99749abb1dd2f9415bcc3040616cc218d72f19f52ea7ed20f32  RestockTests/ClaudeServiceTests.swift
- sha256:4c5ed7958fb1f49ab71d779a6cace9ee0c973f4ddceba085667cd9994a1dc656  SmartCart/Claude/AccountState.swift
- sha256:bf8a93a8328d9f9e4bbeb9466f151a883574be76232e971c2809eef4d343225d  SmartCart/Claude/AccountWiring.swift
- sha256:6577e99b484ac895849e490dc0ffca9d8f3318e13c7909f42ada47506f6b9773  SmartCart/Claude/PendingLogout.swift
- sha256:10c99731103a6d9520e5d64f637268ef532fe2bffc4333f8bfdd39e604d6896e  SmartCart/SmartCartApp.swift
- sha256:61a8df661af7aabad3d8a4310bded00d6ceb620bc20645abc08d9f42d4fe2709  scripts/run-claude-abmelden-nachholen-walkthrough.sh

## Prüfbasis

- base: 97032957a7b15ffaa9efec237bb06928e69f14e5
- blob:53bf2bd4075a30f201be2b2d80e680d903ba4d1d  RestockTests/ClaudeServiceTests.swift
- blob:4abad1dcf06f1b0d36b5052926a0f3618e48f686  SmartCart/Claude/AccountState.swift
- blob:abaecabb8de77917b4c3315e8b331743739ceb54  SmartCart/Claude/AccountWiring.swift
- blob:d89854a433ed61c3414704f1270c0775d09557ce  SmartCart/Claude/PendingLogout.swift
- blob:9c3eb12fa70345f3a56c35c0b3b0dec8465f0da1  SmartCart/SmartCartApp.swift
- blob:aefe3dea04affda5f1ccdcefda46588d6d2262b2  scripts/run-claude-abmelden-nachholen-walkthrough.sh
- fp:9e2d8e345633348ac791386be087ed65fa712af74edd29e154c5f3b4e1331400  RestockTests/ClaudeServiceTests.swift
- fp:8a67881388205c933b04e645963783abae984773ccee22742f2a37535162e33f  SmartCart/Claude/AccountState.swift
- fp:e69bcf6c2580ee0b867fe7c7cd22d1c72ef55fab98b850b56e54aad56e42517e  SmartCart/Claude/AccountWiring.swift
- fp:d6e5dd73a67f1b0973002da8a69182c72d909061ff04dfb88d0f92b12f80668e  SmartCart/Claude/PendingLogout.swift
- fp:2ae01034fa209886f36ee1f7d44d12a7696feef05af315a96f76e693476fd0db  SmartCart/SmartCartApp.swift
- fp:9ca2f8d54e22ddf764b656d6f045d5160e449d41fd23ad875095fb30420ac4ae  scripts/run-claude-abmelden-nachholen-walkthrough.sh

## Geprüfte Dateien

- sha256:2c0ea3e0171ca99749abb1dd2f9415bcc3040616cc218d72f19f52ea7ed20f32  RestockTests/ClaudeServiceTests.swift
- sha256:4c5ed7958fb1f49ab71d779a6cace9ee0c973f4ddceba085667cd9994a1dc656  SmartCart/Claude/AccountState.swift
- sha256:bf8a93a8328d9f9e4bbeb9466f151a883574be76232e971c2809eef4d343225d  SmartCart/Claude/AccountWiring.swift
- sha256:6577e99b484ac895849e490dc0ffca9d8f3318e13c7909f42ada47506f6b9773  SmartCart/Claude/PendingLogout.swift
- sha256:10c99731103a6d9520e5d64f637268ef532fe2bffc4333f8bfdd39e604d6896e  SmartCart/SmartCartApp.swift
- sha256:61a8df661af7aabad3d8a4310bded00d6ceb620bc20645abc08d9f42d4fe2709  scripts/run-claude-abmelden-nachholen-walkthrough.sh

## Prüfbasis

- base: 97032957a7b15ffaa9efec237bb06928e69f14e5
- blob:53bf2bd4075a30f201be2b2d80e680d903ba4d1d  RestockTests/ClaudeServiceTests.swift
- blob:4abad1dcf06f1b0d36b5052926a0f3618e48f686  SmartCart/Claude/AccountState.swift
- blob:abaecabb8de77917b4c3315e8b331743739ceb54  SmartCart/Claude/AccountWiring.swift
- blob:d89854a433ed61c3414704f1270c0775d09557ce  SmartCart/Claude/PendingLogout.swift
- blob:9c3eb12fa70345f3a56c35c0b3b0dec8465f0da1  SmartCart/SmartCartApp.swift
- blob:aefe3dea04affda5f1ccdcefda46588d6d2262b2  scripts/run-claude-abmelden-nachholen-walkthrough.sh
- fp:9e2d8e345633348ac791386be087ed65fa712af74edd29e154c5f3b4e1331400  RestockTests/ClaudeServiceTests.swift
- fp:8a67881388205c933b04e645963783abae984773ccee22742f2a37535162e33f  SmartCart/Claude/AccountState.swift
- fp:e69bcf6c2580ee0b867fe7c7cd22d1c72ef55fab98b850b56e54aad56e42517e  SmartCart/Claude/AccountWiring.swift
- fp:d6e5dd73a67f1b0973002da8a69182c72d909061ff04dfb88d0f92b12f80668e  SmartCart/Claude/PendingLogout.swift
- fp:2ae01034fa209886f36ee1f7d44d12a7696feef05af315a96f76e693476fd0db  SmartCart/SmartCartApp.swift
- fp:9ca2f8d54e22ddf764b656d6f045d5160e449d41fd23ad875095fb30420ac4ae  scripts/run-claude-abmelden-nachholen-walkthrough.sh
