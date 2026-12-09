# Kontext: fix-342-neu-anmelden-sendet (Issue #342, Epic #279)

## Auftrag

Nach „Konto löschen“ oder einem 401 und neuer Anmeldung im selben App-Lauf sendet die App ihre Abschrift nicht mehr,
solange sich die Liste nicht ändert; Claude bekommt `transcript: missing`. PO-Entscheidung 2026-12-09: Schritt vor der
iPhone-Abnahme #297. Fertig: Test „löschen bzw. 401 → neu anmelden → Sendung geht hinaus“ rot, dann grün; Pflicht-Durchlauf
im Simulator gegen `server/scripts/dev-up.sh`: nach Konto löschen und neuer Anmeldung liegt die Abschrift im Dienst, ohne
dass sich die Liste ändert. ≤ 250 Zeilen App-Code. Vertrag nur ergänzen.

## Befund (am Code nachgeprüft, `main` @ a9d270a)

- `SmartCart/Claude/TranscriptSender.swift:66`: `if content == lastContent { return lastRejection.map(Ending.rejected) ?? .unchanged }`
  vor jeder Sitzungsprüfung über `withSession`.
- `lastContent` wird nur in `forgetRejection()` (nur nach Ablehnung, Vordergrund) und nach Sendung/Ablehnung gesetzt.
  `AccountState` (`signOut`, `deleteAccount`, `dropSession` bei 401, `completeSignIn`) weiß nichts vom Merker.
- `POST /auth/delete` löscht die Abschrift im Dienst (Review-Durchgang: `transcripts` 0 Zeilen). Ein 401 heißt: Sitzung
  unbekannt; die neue Anmeldung bekommt eine neue Sitzung (bei Löschen ein neues Konto), dort liegt nichts.
- Vertrag „Verhalten der App beim Senden der Abschrift“: nicht erneut senden nur bei Gleichheit mit dem zuletzt
  *angenommenen* Inhalt; beim neuen Konto/der neuen Sitzung ist nichts angenommen. Spec `claude-abschrift-senden.md`:
  „damit eine spätere Anmeldung ohne Neustart wirkt“.

## Betroffene Stellen

- `SmartCart/Claude/TranscriptSender.swift` (99 Zeilen, A5-Datei; Zeile 1 nennt Herkunft `loose-ends`/`df675ef`).
- `SmartCart/Claude/AccountState.swift` (184 Zeilen; Strukturtest `MAX_A2_LINES = 260`, die drei A2-Dateien haben 258).
- Tests: `RestockTests/TranscriptSenderTests.swift` (Fake-Draht `AccountWire` mit `.token`, `.status`), `AccountStateTests`,
  `AccountLiveServiceTests` (Muster für Läufe gegen `dev-up.sh` per `TEST_RUNNER_RESTOCK_CLAUDE_LIVE_*`).
- Doku: Spec `docs/specs/services/claude-abschrift-senden.md`, Vertrag Abschnitt „Verhalten der App beim Senden“.

## Loose Ends

`LooseEnds/Claude/ClaudeSync.swift` sendet die Abschrift ohne Inhalts-Merker; das einzige Merker-Muster ist
`DeviceRegistration.lastSent` (ebenfalls ohne Bezug zur Sitzung). Eine Loose-Ends-Entscheidung zum Rücksetzen gibt es nicht;
nichts wird neu erfunden, nur der Merker an die Sitzung gebunden.

## Simulator-Durchlauf: Grenze

Die echte Anmeldung braucht Apple (Identity-Token, Prüfung beim Dienst); im Testmodus antwortet `/auth/apple` mit 503 (T20).
Ein Bedien-Durchlauf „Konto löschen → Anmelden“ ist im Simulator deshalb nicht möglich. Gangbar: Live-Test im Simulator
(Test-Host) mit echtem `AccountState`, echtem `TranscriptSender`, echtem HTTP gegen `dev-up.sh`; nur der Apple-Schritt
(`POST /auth/apple`) wird durch eine zweite, vorher im Wegwerf-Dienst angelegte Sitzung ersetzt. Prüfung „liegt im Dienst“
per Datenbankabfrage durch das Lauf-Skript nach dem Test.

## Analysis

**Art:** Bugfix, Ursache belegt (`TranscriptSender.swift:66`, Merker ohne Bezug zur Sitzung). Strategische Bewertung
(Plan-Agent, unabhängig) und eigene Prüfung kommen zur selben Empfehlung.

| Variante | App-Zeilen | Risiko | Wettlauf-Festigkeit | Token-Regel |
|---|---|---|---|---|
| **A** Sitzungszähler `sessionEpoch` in `AccountState` (+1 je erfolgreicher Anmeldung), Sender merkt ihn zum Inhalt | ~7 | gering | gut, mit Prüfung vor dem Merken | eingehalten (nur eine Zahl) |
| B Merker an SHA-256 des Tokens, Vergleich innerhalb `withSession` | 10–15 | mittel | gut | zweifelhaft (Token-Material im Sender), lädt Token auch bei „unverändert“, bricht T7/T10-Annahmen |
| C Merker verwerfen bei `status != .signedIn` bzw. Rückruf bei Sitzungsende | 8–10 | mittel | schwach (Zwischenzustand wird übersehen) bzw. drei Stellen leicht vergessen | eingehalten |

**Empfehlung A.** Einzelheiten:
- `AccountState`: `private(set) var sessionEpoch = 0`; in `completeSignIn` nach erfolgreichem `store.save` `+= 1`. Der Start
  mit gespeicherter Sitzung ist Epoche 0. Löschen, Abmelden, 401 brauchen den Zähler nicht zu ändern: ohne Sitzung endet jede
  Sendung als `notSignedIn`, und erst die neue Anmeldung macht eine neue Sitzung.
- `TranscriptSender`: Epoche am Anfang von `attempt()` lesen; „unverändert/abgelehnt“ gilt nur, wenn `lastEpoch == epoch`.
  Gemerkt wird (Erfolg wie Ablehnung) nur, wenn die Epoche nach der Antwort noch dieselbe ist; sonst kein Merker (eine
  Antwort der alten Sitzung blockiert die neue nie).
- Strukturtest: `MAX_A2_LINES` 260 → 265 mit Grund #342 (A2-Dateien heute 258).
- Vertrag ergänzen (nicht umdeuten): „Der Merker gilt nur für die Sitzung, mit der gesendet wurde; nach jeder neuen
  Anmeldung geht die nächste Abschrift hinaus, auch unverändert.“ Spec `claude-abschrift-senden.md` und Projektwissen nachziehen.
- Nicht im Umfang: eine Sendung direkt bei der Anmeldung (neuer Auslöser würde den Vertrag ändern). Die nächste Sendung kommt
  beim nächsten Auslöser (Vordergrund, Speichern, Import, Start). Alternative, falls der PO es will: Auslöser „Anmeldung“.
  Welche frühere Entscheidung dafür kippt: die Auslöser-Liste aus #292/A5.

**Tests (TDD):** Unit (Fake-Draht): (1) senden → `deleteAccount` → neu anmelden → gleiche Liste → `done` mit PUT unter neuem
Token; (2) dasselbe mit 401 aus `withSession` (Abholweg); (3) Abmelden + Neuanmelden während laufender Sendung → danach
geht die nächste Sendung hinaus; (4) ohne neue Anmeldung bleibt „unverändert“ (T10 unverändert grün).
Live (Pflicht-Durchlauf, Simulator, `dev-up.sh`): Test-Host mit echtem `AccountState` über `ClaudeService.account` (Debug-Weg),
echtem Sender und HTTP; nur `POST /auth/apple` liefert eine zweite, vom Lauf-Skript per `psql` angelegte Sitzung eines zweiten
Kontos. Fälle `delete` und `unauthorized` (Sitzung A per `/auth/logout` am Dienst beendet, dann 401 beim Abholen). Das Skript
prüft danach per Datenbank: Konto A ohne Abschrift (delete), Konto B mit genau einer Abschrift; der Test prüft, dass der
gesendete Inhalt bis auf `generatedAt` dem ersten gleicht.

## Risiken

- Anmeldezustand: Änderungen an `AccountState` berühren Login-Code (Sicherheits-Risikofrage Ja).
- Sitzungs-Token darf nirgends außerhalb von `withSession` gelesen oder im Klartext gemerkt werden.
