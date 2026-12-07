# Mini-Spec: „Letzter Abgleich“ zeigt die angenommene Abschrift (Issue #333)

Epic #279, Lücke zwischen A3 (#290, Zeile „Letzter Abgleich“, `AccountState.lastSync`/`recordSync(at:)`) und A5 (#292,
`TranscriptSender`). Heute ruft niemand `recordSync`, die Zeile bleibt auf „noch keiner“.

## Fachfrage: zählt „unverändert, nicht gesendet“ als Abgleich?

**Nein.** Ein Abgleich ist eine vom Dienst angenommene Abschrift (204); die Zeile zeigt deren `generatedAt`.

Beleg Loose Ends (PO-Vorgabe 2026-12-07: Entscheidungen aus Loose Ends übernehmen), Repo `henemm/loose-ends`, Stand `9a7c70e`
(origin/main, 2026-12-07):

- `LooseEnds/Claude/ClaudeSync.swift`, `sendTranscript()`: „Sends the transcript of every task; 204 is `done`, whatever the
  service keeps.“ Erfolg ist nur die Antwort 204; einen Ausgang „unverändert“ gibt es dort nicht, jede Sendung trägt ein neues
  `generatedAt = now()` (`TranscriptCodec.transcript(of:now:calendar:)`).
- `LooseEnds/Claude/DeviceRegistration.swift`: der einzige Vorbild-Fall mit Merker unterscheidet `.registered` (gesendet, Zeile
  72 `lastSent = pair`) von `.unchanged` (Zeile 62, nichts gesendet); „unverändert“ ist dort ausdrücklich kein Erfolg des Wegs.
- Anleitung des Loose-Ends-Konnektors an Claude (`server/src/anleitung.ts`, Zeile 7): „… und den Stand der Abschrift
  (generatedAt)“. Für Claude ist der Stand das
  `generatedAt` der zuletzt angenommenen Abschrift.
- `LooseEnds/Views/AccountSection.swift` hat keine Zeile „Letzter Abgleich“ (#290, Abweichung 2); die Regel folgt daher aus den
  drei Punkten oben.

Folge für Restock: Weil `TranscriptSender` (anders als Loose Ends) unveränderte Abschriften nicht erneut sendet, bleibt bei
`.unchanged` der Stand beim Dienst der alte, und genau den zeigt die Zeile. Die Zeile und Claudes Angabe „Stand der Abschrift“
nennen so dieselbe Uhrzeit.

## Was ändert sich

- `SmartCart/Claude/TranscriptSender.swift`, `attempt()`: nach einer angenommenen Sendung (204, Ausgang `.done`) ruft der Sender
  `account.recordSync(at: generatedAt)`, mit dem `generatedAt` des gesendeten Körpers; nur, wenn der Status dann noch
  `signedIn` ist (wer während der Sendung abmeldet oder löscht, behält `lastSync == nil`, AC-9 aus #290).
- Zeile 1 von `TranscriptSender.swift` nennt den Zusatz (#333).
- Spec `docs/specs/views/claude-einstellungen.md` („Letzter Abgleich“, AC-2) und `docs/specs/services/claude-abschrift-senden.md`
  (Tabelle der Ausgänge): Verweis auf diese Regel, „bis A5 noch keiner“ entfällt.

## Was darf sich nicht ändern

- Alle anderen Ausgänge (`notSignedIn`, `unchanged`, `rejected`, `stopped(…)`) lassen `lastSync` unberührt, auch ein früher
  gesetzter Wert bleibt bei einem späteren Fehlschlag stehen.
- Merker, Entprellung, Fehlerabbildung und Netzverkehr des Senders bleiben gleich; kein neuer Request.
- `lastSync` lebt weiter nur im Prozess (Entscheidung #290); Abmelden, Löschen, neue Anmeldung setzen es zurück.
- Kein neues Launch-Argument, kein neuer Zustand außerhalb des Prozesses.

## Tests

`RestockTests/TranscriptSenderTests.swift` (Fake-Transport):
- [ ] S1: 204 → `.done`, `account.lastSync == generatedAt` des gesendeten Körpers.
- [ ] S2: danach unveränderte Daten, neue Uhrzeit → `.unchanged`, `lastSync` bleibt der Wert aus S1.
- [ ] S3: 503, 400, Transportfehler → `lastSync` bleibt `nil` bzw. der vorige Wert.
- [ ] S4: Abmelden während der Sendung (Transport ruft `signOut` vor der 204) → `lastSync == nil`.

`RestockUITests/ClaudeSettingsUITests.swift` (CI-Teil E, eigene Klasse, ein Test mehr):
- [ ] U1: Ein kleiner HTTP-Stummel im Testprozess (127.0.0.1, freier Port) antwortet auf `POST /app/transcript` mit 204;
  die App startet mit den Debug-Argumenten aus A2 auf diese Adresse; in den Einstellungen zeigt `claude.lastSyncRow` statt
  „noch keiner“ „Heute“ und eine Uhrzeit `H:MM`/`HH:MM`; der Stummel hat mindestens eine Anfrage mit dem Token erhalten.
- [ ] U2: Der Durchlauf T16 (`connected`) prüft dieselbe Uhrzeit gegen `server/scripts/dev-up.sh` (lokal, kein Tor).

## Durchlauf (Pflicht, Simulator, nicht auf Hennings Geräten)

`server/scripts/dev-up.sh` starten, T16 `connected` im Simulator hell und dunkel; Bilder unter
`docs/artifacts/fix-333-letzter-abgleich/durchlauf/` zeigen „Letzter Abgleich · Heute, HH:MM“; Befund je Bild in `befund.md`.

## Offene Grenzen

- Nach einem App-Start steht „noch keiner“, bis die erste Sendung angenommen ist (Merker und `lastSync` nur im Prozess; scheitert
  sie, bleibt es dabei, obwohl der Dienst eine ältere Abschrift hält).
- Der Wert ist das `generatedAt` der Abschrift (bis zu wenige Sekunden nach der Gerätezeit, Regel „nie dieselbe Sekunde“ aus #292).
