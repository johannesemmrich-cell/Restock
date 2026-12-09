---
entity_id: claude-abschrift-neue-sitzung
type: bugfix
created: 2026-12-09
updated: 2026-12-09
status: draft
workflow: fix-342-neu-anmelden-sendet
tags: [bugfix, claude-verbindung, abschrift, senden, kontozustand, issue-342, epic-279]
---

# Claude-Verbindung: Abschrift nach neuer Anmeldung wieder senden (Issue #342)

## Approval

- [ ] Approved

Kein PO-Entwurf nötig: nichts Sichtbares ändert sich. Quelle: `docs/context/fix-342-neu-anmelden-sendet.md` (Abschnitte
„Befund“, „Analysis“), End-to-End-Review im Epic #279 vom 2026-12-09, PO-Entscheidung vom 2026-12-09 (Schritt vor #297).

## Purpose

Nach „Konto löschen“ oder einer vom Dienst nicht mehr anerkannten Sitzung (401) und einer neuen Anmeldung im selben App-Lauf
schickt die App ihre Abschrift wieder an den Dienst, auch wenn sich die Liste nicht geändert hat. Heute hält ein Merker im
Sender („dieser Inhalt ist schon angenommen“) über das Ende der Sitzung hinaus, und Claude sieht `transcript: missing`.

## Source

- `SmartCart/Claude/TranscriptSender.swift` Z. 66 (Vergleich mit `lastContent` ohne Bezug zur Sitzung), Z. 78–80 (Merker setzen),
  `ending(after:content:)` (Ablehnungs-Merker).
- `SmartCart/Claude/AccountState.swift` `completeSignIn` (einziger Weg zu einer neuen Sitzung).
- Vorlage `henemm/loose-ends` @ df675ef: `ClaudeSync.swift` sendet ohne Inhalts-Merker; es gibt dort keine Entscheidung zum
  Rücksetzen. Übernommen wird nichts Neues; der bestehende Merker (Restock, #292) wird an die Sitzung gebunden.

## Dependencies

- A2 Kontozustand (#289, Spec `claude-kontozustand.md`), A5 Senden (#292, Spec `claude-abschrift-senden.md`), #333 (Letzter Abgleich).
- Vertrag `docs/vertrag/claude-verbindung.md`, Abschnitt „Verhalten der App beim Senden der Abschrift“.
- Dienst unverändert; Testmodus `server/scripts/dev-up.sh` für den Durchlauf.

## Lösung

### Sitzungszähler (`AccountState.swift`)

- Neu: `private(set) var sessionEpoch = 0` (beobachtbar, kein Token, kein Inhalt). Ein Start mit gespeicherter Sitzung ist Epoche 0.
- `completeSignIn` erhöht `sessionEpoch` um 1 genau dann, wenn das neue Token gespeichert wurde (unmittelbar vor `status = .signedIn`).
- Abmelden, Konto löschen und 401 ändern den Zähler nicht: ohne Sitzung endet jede Sendung als `notSignedIn`; eine neue Sitzung
  entsteht nur über `completeSignIn`.
- Zeile 1 der Datei nennt zusätzlich „#342: sessionEpoch“.

### Merker je Sitzung (`TranscriptSender.swift`)

- Neu: `private var lastEpoch: Int?` zum bestehenden Merker (`lastContent`, `lastRejection`).
- `attempt()` liest `let epoch = account.sessionEpoch` direkt nach der Prüfung `status == .signedIn`.
- „Unverändert“ bzw. „abgelehnt“ gilt nur, wenn `content == lastContent && epoch == lastEpoch`; sonst wird gesendet.
- Gemerkt wird nach einer Antwort (Erfolg wie Ablehnung) nur, wenn `account.sessionEpoch == epoch` noch gilt; sonst bleibt der
  Merker unverändert. Damit blockiert eine Antwort der alten Sitzung nie die neue. `lastGeneratedAt` wird wie bisher nach jedem
  Erfolg gesetzt (Regel „nie dieselbe Sekunde“ gilt sitzungsübergreifend).
- `recordSync` unverändert (nur bei `status == .signedIn`).
- Der Sender liest weiterhin weder Ablage noch Token außerhalb von `withSession`.
- Zeile 1 nennt zusätzlich „#342: Merker je Sitzung“.

### Strukturtest (`scripts/test_claude_folder_targets.py`)

`MAX_A2_LINES` von 260 auf 265 mit Kommentar „#342: sessionEpoch“ (A2-Dateien heute 258 Zeilen).

### Vertrag (Ergänzung, keine Umdeutung)

Im Abschnitt „Verhalten der App beim Senden der Abschrift“ nach dem Satz zum Merker: „Der Merker gilt nur für die Sitzung, mit der
gesendet wurde (#342): nach jeder neuen Anmeldung, auch nach Konto löschen oder einer abgelaufenen Sitzung, geht beim nächsten
Auslöser die Abschrift hinaus, auch wenn sie unverändert ist.“

### Pflicht-Durchlauf (kein App-Code)

Neues Skript `scripts/run-claude-resignin-live.sh [Zielordner] [Simulator-Name]` nach dem Muster von
`run-claude-settings-walkthrough.sh`: nur auf committetem Stand, Sperren `/tmp/heavy-build.lock` und `/tmp/loose-ends-testlauf.lock`
per `mkdir`, eigener Wegwerf-Simulator (Standard `Restock-Resignin-342`, wird angelegt und am Ende gelöscht), einmal
`build-for-testing`, je Fall (`delete`, `unauthorized`) ein frischer `dev-up.sh`. Vor dem Test legt das Skript per `psql` gegen
`DATABASE_URL` der Zustandsdatei ein zweites Konto (`apple_sub` `dev.resignin.second`) mit einer Sitzung an (32 Zufallsbytes,
base64url; gespeichert nur SHA-256) und schreibt `SECOND_SESSION_TOKEN=` in eine eigene Datei (Modus 600). Der Test
`TranscriptResignInLiveTests` (Unit-Ziel, überspringt sich ohne `TEST_RUNNER_RESTOCK_CLAUDE_RESIGNIN_STATE`, also auch in der CI):

1. Kontozustand über `ClaudeService.account(info: [:], arguments: <Debug-Weg>, transport: <Hülle>)`; die Hülle reicht jeden Request
   an `URLSessionTransport` weiter, nur `POST /auth/apple` beantwortet sie mit `{"sessionToken": <SECOND_SESSION_TOKEN>}` (Ersatz für
   Apple, das im Simulator nicht anmeldet) und zählt jeden `POST /app/transcript` samt Körper.
2. In-Memory-Container (`cloudKitDatabase: .none`) mit zwei Artikeln, echter `TranscriptSender`; erste Sendung `done`.
3. Fall `delete`: `deleteAccount()` (echt, 204) → `signedOut`. Fall `unauthorized`: `client.logout` mit der ersten Sitzung direkt
   am Dienst, dann `withSession { claimOrder }` → 401 → `signedOut`.
4. `beginSignIn` / `completeSignIn` → `signedIn`, Epoche 1.
5. Zweite Sendung ohne Änderung an der Liste: `done`, zweiter `PUT` unterwegs, Inhalt bis auf `generatedAt` gleich dem ersten.

Danach prüft das Skript per `psql`: Fall `delete` erstes Konto weg, zweites Konto genau eine Abschrift; Fall `unauthorized`
zweites Konto genau eine Abschrift. Protokoll und Abfrage-Ergebnisse unter
`docs/artifacts/fix-342-neu-anmelden-sendet/durchlauf/` mit Commit und Uhrzeit.

Ein Bedien-Durchlauf über die Einstellungen ist nicht möglich: „Anmelden“ braucht Apple, und der Testmodus antwortet auf
`/auth/apple` mit 503 (Spec `claude-kontozustand.md`, T20). Ersetzt wird ausschließlich dieser eine Schritt.

## Scope

### Affected Files

| Datei | Art | Zeilen ca. |
|---|---|---|
| `SmartCart/Claude/AccountState.swift` | MODIFY | +3 |
| `SmartCart/Claude/TranscriptSender.swift` | MODIFY | +8 |
| `RestockTests/TranscriptSenderTests.swift` | MODIFY (Tests) | +90 |
| `RestockTests/TranscriptResignInLiveTests.swift` | CREATE (Test) | +110 |
| `Restock.xcodeproj/project.pbxproj` | MODIFY | +4 |
| `scripts/run-claude-resignin-live.sh` | CREATE | +110 |
| `scripts/test_claude_folder_targets.py` | MODIFY | +1 |
| `docs/vertrag/claude-verbindung.md`, `docs/specs/services/claude-abschrift-senden.md`, `docs/context/projektwissen.md` | MODIFY | Doku |

### Estimated Changes

App-Code rund 11 Zeilen (Grenze 250). Zwei App-Dateien.

## Side-Effects

- Keine neuen Berechtigungen, keine AppStorage-Schlüssel, kein CloudKit-Feld, keine Abhängigkeit, nichts Sichtbares.
- Nach jeder neuen Anmeldung höchstens eine zusätzliche Sendung (gewollt).
- `ClaudeAccountSection` und Auslöser unverändert.

## Test Plan

### Automated Tests (TDD RED)

Unit, `TranscriptSenderTests` (Fake-Draht, kein Netz):

- **F342-T1** (AC-1): Sendung `done` → `deleteAccount` (204) → `beginSignIn`/`completeSignIn` (neues Token „T2“) → zweite Sendung
  ohne Änderung: `done`, genau ein weiterer `PUT /app/transcript` mit `Bearer T2`, Inhalt bis auf `generatedAt` gleich. Heute rot (`unchanged`).
- **F342-T2** (AC-2): Sendung `done` → 401 aus `withSession` (anderer Weg, `claimOrder`) → neu anmelden → zweite Sendung `done`. Heute rot.
- **F342-T3** (AC-3): Abmelden und neu anmelden, während die erste Sendung läuft (Haken am Draht): die erste endet wie bisher, die
  nächste Sendung ohne Änderung geht trotzdem hinaus (`done`). Heute rot.
- **F342-T4** (AC-4): Abgelehnte Sendung (400) → abmelden → neu anmelden → gleicher Inhalt wird erneut gesendet. Heute rot.
- **F342-T5** (AC-5): Ohne neue Anmeldung bleibt es bei `unchanged` (Gegenprobe), Epoche startet bei 0 und steigt nur bei
  erfolgreicher Anmeldung (gescheiterte Anmeldung, Abmelden, Löschen lassen sie gleich).
- Bestehende A5-T7 … T18 und #333-S1 … S4 bleiben unverändert grün.

Struktur: `test_claude_folder_targets.py` grün mit 265.

### F342-T6: Durchlauf im Simulator (AC-6, Pflicht)

`scripts/run-claude-resignin-live.sh` wie oben, beide Fälle; Beleg im Artefaktordner.

## Acceptance Criteria

- **AC-1:** Nach „Konto löschen“ und neuer Anmeldung im selben App-Lauf geht die nächste Abschrift hinaus, auch wenn die Liste unverändert ist.
- **AC-2:** Nach einem 401 (Sitzung beendet) und neuer Anmeldung im selben App-Lauf geht die nächste Abschrift hinaus, auch unverändert.
- **AC-3:** Eine Antwort, die zu einer früheren Sitzung gehört, setzt keinen Merker, der die neue Sitzung am Senden hindert.
- **AC-4:** Eine Ablehnung aus einer früheren Sitzung hindert die neue Sitzung nicht, denselben Inhalt einmal zu senden.
- **AC-5:** Innerhalb derselben Sitzung bleibt alles wie bisher: unveränderter Inhalt wird nicht erneut gesendet, Ablehnung bleibt gemerkt.
- **AC-6:** Im Simulator gegen den lokalen Testdienst liegt nach Konto löschen bzw. 401 und neuer Anmeldung die Abschrift beim Dienst, ohne dass sich die Liste ändert.
- **AC-7:** Vertrag (Ergänzung), Spec A5 und Projektwissen nennen die Regel „Merker je Sitzung“.

## Definition of Done

- F342-T1 … T5 erst rot (Beleg), dann grün; alle Unit-Tests über `scripts/qa-unit-tests.sh` grün, Struktur- und Python-Tests grün.
- F342-T6 Durchlauf beider Fälle grün, Beleg mit Commit und Uhrzeit im Artefaktordner.
- Vertrag, Spec A5, Projektwissen ergänzt; CI des PR vollständig grün, gemergt, Issue #342 geschlossen mit Kommentar.

## Nicht in diesem Schritt

- Eine Sendung unmittelbar bei der Anmeldung (neuer Auslöser): die nächste Sendung kommt beim nächsten vertraglichen Auslöser.
- Die Liste der Claude-Einträge nach Abmelden/Löschen (#347).

## Alternativen

- B: Merker an einen Hash des Sitzungs-Tokens binden, Prüfung innerhalb `withSession` — verworfen: Token-Material im Sender,
  Ablage wird auch bei „unverändert“ gelesen, mehr Code.
- C: Merker verwerfen, sobald der Sender `status != .signedIn` sieht, oder Rückruf aus `AccountState` — verworfen: übersieht den
  Zwischenzustand bzw. drei leicht vergessene Stellen.
- Auslöser „Anmeldung“ zusätzlich: würde die Auslöser-Liste aus #292 (Vertrag) ändern; nur auf Wunsch des PO.

## Offene Grenzen

- Nach der Anmeldung wartet die Abschrift auf den nächsten Auslöser (Vordergrund, Speichern, Import, Start). Kehrt der Nutzer
  nach dem Apple-Dialog in die App zurück, ist das in der Regel der Wechsel in den Vordergrund; belegt ist das nicht.
