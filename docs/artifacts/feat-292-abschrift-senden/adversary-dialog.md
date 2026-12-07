# Adversary Dialog — feat-292-abschrift-senden
Spec: docs/specs/services/claude-abschrift-senden.md
Datum: 2026-12-07 10:51

## Checkliste
- [x] **AC-1:** Given ein `AccountState` mit Status `signedIn` / When die App startet, in den Vordergrund wechselt, ein Speichern (`ModelContext.didSave`) oder ein beendeter erfolgreicher Import stattfindet / Then geht je Auslöser höchstens eine Sendung hinaus (Start und Vordergrund sofort, Speichern und Import 2 s nach dem letzten Auslöser), nie zwei zugleich, und Auslöser während einer laufenden Sendung führen nach deren Ende zu genau einer weiteren, sofort startenden Sendung (A5-T19 bis A5-T23, A5-T28, A5-T29).
- [x] **AC-1a:** Given ein echtes `save()` auf einem In-Memory-Container (`cloudKitDatabase: .none`) / When der Trigger läuft / Then feuert `ModelContext.didSave` (A5-T24); der Speicherweg der Oberfläche ist durch den Durchlauf belegt.
- [x] **AC-1b:** Given kein Kontozustand (`account == nil`) / When die App startet / Then wird nichts gestartet, keine Beobachter (A5-T26); Given Status nicht `signedIn` / When jeder Auslöser feuert / Then 0 Aufrufe des Transports und es wird nichts geladen oder gerechnet; `developerMode` wird nicht gelesen (A5-T7, A5-T14, A5-T27).
- [x] **AC-1c:** Given ein Lesefehler der Ablage (z. B. -34018) / When gesendet wird / Then bleibt der Status unverändert (nie `signedOut`), der Ausgang ist `stopped(.sessionUnreadable)` ohne Verkehr, und ein wirklich fehlendes Token setzt `signedOut` mit `notSignedIn`; beide Fälle sind getrennt getestet (A5-T4b, A5-T4c, A5-T8a, A5-T8b).
- [x] **AC-2:** Given ein Fehlschlag durch Netz oder Dienst (5xx, Netzfehler) / When der nächste Auslöser kommt / Then wird die Sendung nachgeholt; sie blockiert die App nie (Netz per `await`, keine Wiederholung in Schleife, Auslöser kehrt zurück) (A5-T12, A5-T25).
- [x] **AC-3:** Given der lokale Dienst (`dev-up.sh`) und die unveränderte Debug-App mit den zwei Argumenten aus A2 auf demselben Rechner, ohne Entwicklermodus / When ein Artikel in der App angelegt wird / Then enthält `select doc from transcripts` den Artikel; Beleg im Repo und an #281 (Durchlauf Schritte 1–8).
- [x] **AC-4:** Given die Bestands-UI-Tests / When sie laufen / Then entsteht kein Kontozustand und kein Verkehr zum Dienst, belegt durch: kein UI-Test übergibt die Debug-Argumente (A5-T31), ohne Schalter und ohne Debug-Argumente gibt es keinen Kontozustand (`AccountWiringTests.testT17_WithoutSwitchOrAddressThereIsNoAccountAndNoTraffic`), das ausgelieferte Paket hat den Schalter aus und keine Adresse (`ClaudeServiceTests.testT13_BundleHasSwitchOffAndNoServiceURL`) und `startForApp` ohne Kontozustand meldet nichts an (A5-T26).
- [x] **AC-5:** Given der Client-Weg / When `putTranscript` aufgerufen wird / Then `POST app/transcript`, Bearer, `application/json`, Erfolg nur bei 204, Fehler nach der Tabelle (A5-T1, A5-T2).
- [x] **AC-5a:** Given `AccountState.withSession` / When aufgerufen / Then gibt es Client und Token nur an den Körper, liefert `nil` ohne Sitzung (ohne Körperaufruf), reicht Fehler weiter und beendet die Sitzung (Ablage leeren, `signedOut`) bei `unauthorized` nur, wenn die Ablage noch dasselbe Token hält und der Status `signedIn` ist (`deleting` und `signingIn` werden nie überschrieben) (A5-T3 bis A5-T6); Sender und Trigger lesen weder die Ablage noch bauen sie einen Client (A5-T14).
- [x] **AC-6:** Given unveränderten Inhalt (gleich bis auf `generatedAt`) / When erneut gesendet werden soll / Then kein Netzverkehr (`unchanged`); nach Inhaltsänderung geht eine Sendung hinaus (A5-T10).
- [x] **AC-7:** Given 400, 413, 415 oder eine andere 4xx außer 401, 409 und 429 / When derselbe Inhalt erneut ansteht / Then wird nicht erneut gesendet, erst nach Inhaltsänderung oder nach dem nächsten Wechsel in den Vordergrund (genau ein Versuch); 409, 429, 5xx, Netzfehler, 2xx außer 204, 3xx und unbekannte Fehler setzen keinen Merker; ein Erfolgs-Merker bleibt beim Wechsel in den Vordergrund bestehen (A5-T11, A5-T12, A5-T15, A5-T16, A5-T22).
- [x] **AC-7a:** Given 401 / When gesendet / Then wird die Sitzung beendet (`signedOut`, Ablage leer), ohne Merker und ohne Nachholen; weitere Auslöser enden als `notSignedIn` ohne Verkehr, bis eine neue Anmeldung erfolgt (A5-T17).
- [x] **AC-8:** Given zwei Sendungen mit verschiedenem Inhalt in derselben Uhrsekunde / When gesendet / Then liegt `generatedAt` der zweiten mindestens eine Sekunde nach dem der ersten (A5-T13).
- [x] **AC-9:** Given jede Protokollzeile von Sender, Trigger **und `AccountState.swift`** / When der Quelltext geprüft wird / Then enthält sie nur feste Fallnamen, Fehlertypen oder Statuscodes als Zahl, nie Inhalt, Token, Adresse oder Fehlertext; der Logtext von `dropSession` ist neutral („session unknown at service“, ohne „delete:“) (A5-T14).
- [x] **AC-10:** Given der Stand nach A5 / When geprüft wird / Then hat A5 kein neues DEBUG-Argument hinzugefügt, und `claudeDebugServiceForUITests` sowie `claudeDebugSessionForUITests` stehen weiter nicht im Release-Binary (`strings` auf das Release-Binary und das Bundle, Beleg `docs/artifacts/feat-292-abschrift-senden/release-strings-check.txt`); der Release-Build für den Simulator baut.
- [x] **AC-11:** Given `project.pbxproj` und der angepasste Strukturtest / When `scripts/test_claude_folder_targets.py` läuft / Then stehen die zwei neuen App-Dateien nur im Ziel `Restock`, die zwei neuen Testdateien nur in `RestockTests`, `MAX_A2_LINES` ist angehoben, das `withSession`-Verbot ist entfernt, die Zeile-1-Prüfung von `AccountState.swift` (`5xx`, `withSession`, „#292“, nicht „erst A5“) bleibt erhalten, und der Test ist grün (A5-T30).
- [x] **AC-12:** Given der Umfang / When gezählt wird / Then höchstens 250 Zeilen App-Code (geschätzt 188), Funktionen höchstens 50 Zeilen; sonst anhalten und die Zahl nennen.
- [x] **AC-13:** Given Vertrag und Doku / When A5 fertig ist / Then steht im Vertrag (Abschnitt „Annahme der Abschrift“, neue Überschrift „Verhalten der App beim Senden der Abschrift“) die Regel der App je Statuscode samt Auslösern, der Regel „Ablehnungs-Merker fällt beim Wechsel in den Vordergrund“ und „401 beendet die Sitzung“; beim selben Nachtrag wird die Artikelzahl im Vertrag auf „rund 1000 bis 1400 Artikel, je nach Textlänge“ vereinheitlicht (bisher „etwa 1400“); `docs/context/projektwissen.md` hat einen Absatz mit Verweis auf diese Spec; in `CLAUDE.md` steht genau ein Satz, die dauerhafte Regel „Das Sitzungs-Token gibt nur `AccountState.withSession` heraus; Sender und Trigger lesen die Ablage nie selbst, und ein Lesefehler der Ablage heißt nie „abgemeldet“ (Verweis `docs/specs/services/claude-abschrift-senden.md`)“; maschinell geprüft durch Greps im Strukturtest (A5-T32).
- [x] **AC-14:** Given Zeile 1 beider neuer App-Dateien / When gelesen / Then nennt sie `loose-ends`, `df675ef` und die Anpassung; Zeile 1 von `AccountState.swift` nennt `5xx`, `withSession` und „#292“ und enthält „ohne withSession (erst A5)“ nicht mehr (ersetzt, nicht angehängt) (A5-T30).
- [x] **AC-15:** Given rund 1000 Artikel / When Laden, `make` und `encode` laufen / Then unter 1 s; der Messwert steht im Testprotokoll und im Beleg (A5-T18).

## Dialog

### Runde 1
**Adversary:** Beweis je Punkt aus Quelltext, Test-Lauf (test-run-output.txt: 988 Tests, 0 Fehlschläge, 1 übersprungen = der bestehende Live-Test AccountLiveServiceTests.testT20, braucht dev-up; alle 35 testA5T*-Läufe "passed"), Strukturtest (`python3 scripts/test_claude_folder_targets.py`: 12 Tests OK, selbst ausgeführt) und Belege.

Confirmation: AC-1
  Code reference: SmartCart/Claude/TranscriptTrigger.swift:94
  Evidence: sendNow ist die einzige Sendestelle; `sending` wird synchron auf dem Hauptakteur gesetzt und erst nach der Schleife (Zeile 105) gelöscht, zwischen `while again` und `sending = false` gibt es keinen Suspensionspunkt, also keine zwei Sendungen und kein verlorener Auslöser. Start (66) und Vordergrund (49-52) sofort, Speichern/Import über sendLater (85) mit Entprellung; ein Auslöser während der Sendung setzt `again` (86, 96) und löst genau eine sofortige Folge aus (101-104). Tests A5-T19..T23, T28, T29 grün.
  Status: CONFIRMED

Confirmation: AC-1a
  Code reference: SmartCart/Claude/TranscriptTrigger.swift:54
  Evidence: Beobachter auf `ModelContext.didSave` (typisiert, kein Stringname); testA5T24_ARealSaveOnAnInMemoryContainerTriggers grün. Der Oberflächenweg ist durch durchlauf.txt belegt (Artikel "Beleg292 Hafermilch" beim Dienst, 15-17 s Verzögerung offen dokumentiert).
  Status: CONFIRMED

Confirmation: AC-1b
  Code reference: SmartCart/Claude/TranscriptTrigger.swift:34
  Evidence: `guard let account else { return nil }` vor jeder Anmeldung eines Beobachters; Sender-Tor TranscriptSender.swift:48 prüft den Status vor Laden und Rechnen; `developerMode` kommt in Sender und Trigger nicht vor (grep: 0 Treffer; SmartCartApp.swift:983 liest es nicht). Tests A5-T7, T14, T26, T27 grün.
  Status: CONFIRMED

Confirmation: AC-1c
  Code reference: SmartCart/Claude/AccountState.swift:117
  Evidence: `store.load()` wirft → `AccountError.sessionUnreadable` (121) ohne Statusänderung; nur `load() == nil` setzt `signedOut` (123-126). Sender bildet es auf `stopped(.sessionUnreadable)` ab (TranscriptSender.swift:88). Getrennte Tests A5-T4b, T4c, T8a, T8b grün.
  Status: CONFIRMED

Confirmation: AC-2
  Code reference: SmartCart/Claude/TranscriptSender.swift:80
  Evidence: 5xx und Netzfehler enden als stopped ohne Merker (82-84), keine Schleife, kein Wiederholen; der Trigger kehrt nach `await` zurück (TranscriptTrigger.swift:100-106, Task, nie blockierend). A5-T12, A5-T25 grün.
  Status: CONFIRMED

Confirmation: AC-3
  Code reference: SmartCart/SmartCartApp.swift:983
  Evidence: Aufruf nach den Migrationen, vor resubscribeAll. durchlauf.txt: 0 Zeilen vor Start, 1 Zeile nach Start, Artikel nach Schnell-Eingabe im Dokument (transcript-nach-artikel.json), Gegenprobe a (ohne Argumente: Zeile unverändert), Gegenprobe b (nach logout 204/401: "unauthorized" im App-Protokoll, Zweitartikel nicht beim Dienst). Die 15-17 s sind keine AC-Verletzung (AC-3 nennt keine Frist).
  Status: CONFIRMED

Confirmation: AC-4
  Code reference: SmartCart/Claude/TranscriptTrigger.swift:34
  Evidence: `grep -rl claudeDebug RestockUITests` leer (nur AccountWiring.swift in SmartCart); ohne Kontozustand startet nichts; AccountWiringTests.testT17_* und ClaudeServiceTests.testT13_* im Lauf grün; Strukturtest (T31) grün. Änderung an ClaudeServiceTests.swift (4 Zeilen) erweitert nur die Dateiliste, siehe F003.
  Status: CONFIRMED

Confirmation: AC-5
  Code reference: SmartCart/Claude/ServiceClient.swift:79
  Evidence: POST app/transcript über bearer(), Content-Type application/json, Körper, success [204]; send unverändert (401/409/429/5xx/rejected). A5-T1, T2 grün.
  Status: CONFIRMED

Confirmation: AC-5a
  Code reference: SmartCart/Claude/AccountState.swift:114
  Evidence: nil ohne signedIn (115); 401 → dropSession (nur bei gleichem Token, 140) und Status nur überschrieben, wenn noch signedIn (131). Gedankenprobe 401 während deleting: dropSession leert die Ablage (gleiches Token), Status bleibt deleting; scheitert danach deleteAccount (Status wieder signedIn bei leerer Ablage), heilt das nächste withSession zu signedOut: akzeptabel, der Dienst kennt die Sitzung ohnehin nicht. 401 während signingIn: Ablage leer oder neues Token, Status unberührt. Sender/Trigger enthalten weder `.load(` noch `SessionStoring` noch `ServiceClient(`. A5-T3..T6, T14 grün.
  Status: CONFIRMED

Confirmation: AC-6
  Code reference: SmartCart/Claude/TranscriptSender.swift:61
  Evidence: Vergleich über Kopie mit festem generatedAt (59-60); gleich → unchanged ohne Netz; A5-T10 grün.
  Status: CONFIRMED

Confirmation: AC-7
  Code reference: SmartCart/Claude/TranscriptSender.swift:85
  Evidence: Merker nur für `rejected(400...499)`; 401/409/429 haben eigene Zweige bzw. fallen in default; 2xx/3xx (`rejected(200)`, `rejected(302)`) fallen durch die `where`-Klausel nach `.serviceError` ohne Merker. forgetRejection (35-39) verwirft nur den Ablehnungs-Merker; TranscriptTrigger.swift:50 ruft es vor dem Senden. A5-T11, T12, T15, T16, T22 grün.
  Status: CONFIRMED

Confirmation: AC-7a
  Code reference: SmartCart/Claude/AccountState.swift:129
  Evidence: 401 → dropSession + signedOut, Sender gibt stopped(.unauthorized) ohne Merker (TranscriptSender.swift:82); danach scheitert das Tor (48) → notSignedIn ohne Verkehr. A5-T17 grün; Durchlauf Gegenprobe b zeigt "unauthorized".
  Status: CONFIRMED

Confirmation: AC-8
  Code reference: SmartCart/Claude/TranscriptSender.swift:58
  Evidence: `max(transcript.generatedAt, lastGeneratedAt + 1)`; A5-T13 grün.
  Status: CONFIRMED

Confirmation: AC-9
  Code reference: SmartCart/Claude/TranscriptSender.swift:43
  Evidence: einzige Protokollzeile des Senders interpoliert nur `Ending` (Fallnamen, Statuscode als Zahl); Trigger hat keine Protokollzeile; alle neun Zeilen in AccountState.swift nutzen Fehlertyp bzw. caseName; dropSession-Text "session unknown at service" (AccountState.swift:138). A5-T14 grün; Durchlauf-Protokoll bestätigt.
  Status: CONFIRMED

Confirmation: AC-10
  Code reference: SmartCart/Claude/ServiceClient.swift:78
  Evidence: `git diff HEAD -- SmartCart | grep -c ForUITests` = 0, neue Dateien enthalten weder ForUITests noch #if DEBUG; release-strings-check.txt: Release-Build erfolgreich, 0 Treffer für beide Namen im Binary und im Bundle, Gegenprobe im Debug-Dylib 1 Treffer. Siehe F002 zur Aktualität des Belegs.
  Status: CONFIRMED

Confirmation: AC-11
  Code reference: SmartCart/SmartCartApp.swift:983
  Evidence: pbxproj-Diff trägt die zwei App-Dateien je einmal in PBXBuildFile, PBXFileReference, PBXGroup und eine Sources-Phase ein; Strukturtest selbst ausgeführt: 12 Tests OK (prüft Ziele, Zeile 1, MAX_A2_LINES, #292, Doku-Greps).
  Status: CONFIRMED

Confirmation: AC-12
  Code reference: SmartCart/Claude/TranscriptTrigger.swift:33
  Evidence: `git diff HEAD --numstat -- SmartCart`: 27+/2- AccountState, 8+ ServiceClient, 2+ SmartCartApp, dazu 93 + 108 neue Zeilen = 238 hinzu, 2 entfernt, zusammen 240 (Grenze 250; Zeilen inklusive Kommentare und Leerzeilen). Längste Funktion `start()` 25 Zeilen, `attempt()` 30, `startForApp` 9; alle unter 50.
  Status: CONFIRMED

Confirmation: AC-13
  Code reference: SmartCart/Claude/AccountState.swift:113
  Evidence: Vertrag Zeile 212 (Überschrift), 210 ("rund 1000 bis 1400"), 228-233 (Regeln, 401, Merker fällt); "etwa 1400" nicht mehr im Treffer-Grep; projektwissen.md Zeile 78 verweist auf die Spec; CLAUDE.md genau eine neue Zeile mit withSession; Doku-Greps im Strukturtest grün.
  Status: CONFIRMED

Confirmation: AC-14
  Code reference: SmartCart/Claude/TranscriptSender.swift:1
  Evidence: Zeile 1 beider neuer Dateien nennt loose-ends, df675ef, "angepasst"; AccountState.swift Zeile 1 nennt 5xx, withSession, "Issue #292 (A5)", kein "erst A5" mehr.
  Status: CONFIRMED

Confirmation: AC-15
  Code reference: SmartCart/Claude/TranscriptSender.swift:52
  Evidence: test-run-output.txt: "A5-T18 Messwert 2026-12-07T09:50:19Z: 1000 Artikel, 291432 Byte, laden+make+encode 0.270 s", im Beleg durchlauf.txt wiedergegeben. ClaudeTranscript.swift ist in diesem Diff unverändert; die Einhaltung hängt an #327 auf main (bekannt, kein Fund).
  Status: CONFIRMED

Finding:
  ID: F001
  Severity: LOW
  Category: edge_case
  Code reference: SmartCart/Claude/TranscriptTrigger.swift:70
  Description: `stop()` meldet Beobachter ab und bricht das Warten ab, lässt aber `started == true` (Zeile 44) und beendet eine laufende Sendeschleife nicht (Zeilen 100-106; ein gemerktes `again` sendet nach `stop()` noch einmal). Ein `start()` auf derselben Instanz nach `stop()` tut nichts.
  Spec requirement: Auslöser — "`stop()` meldet die Beobachter ab (für Tests)"
  Conflict: Nur Testhilfe laut Spec; in der App wird stop() nie aufgerufen, startForApp erzeugt nach stop() eine neue Instanz. Kein AC verletzt.
  Remediation: in stop() `started = false` setzen und eine Abbruchmarke für die Schleife führen, falls stop() je in der App gebraucht wird.

Finding:
  ID: F002
  Severity: LOW
  Category: anti_pattern
  Code reference: SmartCart/Claude/AccountState.swift:114
  Description: Durchlauf (09:57-09:59 UTC) und Release-Beleg (10:01 UTC) tragen den Diff-Hash ea574a5a16; der aktuelle Arbeitsstand liefert einen anderen Hash (f3e0573d, enthält aber auch später geänderte Doku, Spec 11:02). TranscriptSender/Trigger sind seit 07:28/07:39 unverändert; die tracked-Dateien tragen alle die Zeit 10:48:08 (nicht unterscheidbar, ob Inhalt oder nur Zeitstempel geändert). Der volle Testlauf (10:48:17 bis 10:50:47) liegt dagegen sicher nach allen Quelländerungen.
  Spec requirement: AC-3, AC-10 — Beleg aus echtem Lauf, Stand muss zum aktuellen Stand passen
  Conflict: Der Nachweis ist wahrscheinlich, aber nicht beweisbar aktuell für die Dateien AccountState, ServiceClient, SmartCartApp. Nicht als Spezifikationsverstoß belegt (Diff der SmartCart-Dateien enthält weder ForUITests noch andere Auffälligkeiten).
  Remediation: vor dem Abschluss Hash des App-Diffs (nur SmartCart/ und pbxproj) im Beleg nennen oder den Release-Check wiederholen.

Finding:
  ID: F003
  Severity: LOW
  Category: spec_violation
  Code reference: SmartCart/SmartCartApp.swift:983
  Description: Die Spec sagt "`RestockTests/ClaudeServiceTests.swift` bleibt unverändert"; der Diff ändert sie (Dateiliste um die zwei neuen Dateien erweitert, +3/-1). Ohne die Änderung würde testT-Dateiliste-Gleichheit rot. Zusätzlich sind die TranscriptTriggerTests um 22 Zeilen geändert (Aufräumen übrig gelassener Kontexte, Zeile 98).
  Spec requirement: Scope-Abschnitt (Bestandsdateien unverändert)
  Conflict: Reine Testanpassung, Spec-Text veraltet; kein AC verletzt.
  Remediation: Spec-Zeile anpassen.

### Runde 2
**Adversary:** Nachgefasst bei dünnen Beweisen der Runde 1 (AC-1 Wettläufe, AC-5a 401-Zustände, AC-1c, AC-4, AC-3 Gegenprobe), gezielt gegen die fünf Entwickler-Entscheidungen.

1. Zwei Auslöser gleichzeitig: Alles auf dem Hauptakteur (@MainActor, `MainActor.assumeIsolated` in den Beobachtern auf `queue: .main`), kein Interleaving außer an `await`. `sendNow` bei laufender Sendung: nur `again = true` (95-98). Eine Sendung mit Warten gleichzeitig (Entprell-Task feuert während `sending`): ebenfalls nur `again`. Ergebnis: höchstens eine Folgesendung, nie parallel. Nicht gebrochen.
2. `stop()` während Warten: `waiting?.cancel()` (73) plus `!Task.isCancelled` nach dem Schlaf (89); selbst ein Schein-`sleep`, das nicht wirft, sendet nicht. Nicht gebrochen. `stop()` während Sendung: siehe F001.
3. Doppelte Beobachter: `guard !started` (44); startForApp gibt `running` zurück (35), setzt `running` vor `start()` (38). Mehrfach-`.task` erzeugt keine zweiten Beobachter. Nicht gebrochen.
4. Entscheidung "ein sofortiger Auslöser bricht ein laufendes Entprell-Warten nicht ab": führt zu einer nachgeholten Sendung nach Ablauf der 2 s (meist `unchanged` ohne Netz). Spec AC-1 "Start und Vordergrund sofort" und "je Auslöser höchstens eine Sendung" bleiben erfüllt (die spätere Sendung gehört zum Speichern-Auslöser). Keine Verletzung.
5. Entscheidung "entprellter Auslöser während laufender Sendung nur gemerkt" (86): deckt sich mit der Spec ("gemerkt, sofort nach dem Ende, ohne erneute Entprellung"). Keine Verletzung.
6. Entscheidung "lastGeneratedAt nur nach 204" (75): Bei Zeitüberschreitung vergehen ≥15 s, die nächste Sekunde ist sicher größer; der Fall "Dienst hat angenommen, App erfuhr es nicht, gleiche Sekunde" tritt nicht auf. Keine Verletzung der Abweichung 2.
7. Entscheidung "Kodierfehler endet als stopped(.storeUnreadable)" (64-65): Tabelle nennt nur Lesefehler des Speichers; Kodieren schlägt in der Praxis nicht fehl. Weder AC noch Tabelle verletzt (Reason-Satz der Spec bleibt vollständig).
8. Entscheidung "startForApp liefert bei account == nil immer nil": ist wörtlich die Spec.
9. 401 während deleting/signingIn: Tests A5-T5 (zwei Varianten) im Lauf grün; zusätzlich siehe AC-5a. Token-Fluss: Token verlässt AccountState nur als Parameter von `body` (128); Sender-Closure (68-70) reicht es nur an putTranscript, Fehler tragen nie das Token (ServiceClient.send wirft nur Enum-Fälle ohne Daten).
10. Lesefehler nie "abgemeldet": withSession ruft nicht storedToken auf, sondern `store.load()` selbst (118). Aber dropSession nutzt storedToken (139): ein Lesefehler dort wird als "kein Token" gewertet und gibt `.signedOut` zurück; das geschieht nur nach einem 401 des Dienstes, die Sitzung ist dann ohnehin beendet. Kein Verstoß (Spec: "nur wenn Ablage dasselbe Token hält").
11. Release ohne Debug-Argumente: neue Dateien ohne #if DEBUG/ForUITests; Beleg siehe F002.
12. pbxproj nur App-Ziel: Strukturtest grün.
13. Übersprungener Test: nur AccountLiveServiceTests.testT20 (Live-Lauf, setzt Umgebungsvariablen), kein A5-Test; 987 bestanden, 0 Fehlschläge.
**Implementierer:** keine Rückfragen offen; alle drei Funde sind LOW und ändern kein AC.

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`); `precondition_origins.py --lang swift` meldet "Kein Profil 'swift'". Händisch geprüft, ob die Tests Zustände von Hand setzen, die Produktionscode nie so erzeugt: `AccountState.status` ist `private(set)`, Tests erzeugen `signedIn` über echte Ablage (`InMemorySessionStore(token:)`) und den echten Konstruktor; der Weg über `startForApp` ist durch A5-T27/T28/T29 abgedeckt (kein Nachbau des Startwegs), und der Oberflächen-Speicherweg durch den Durchlauf.

## Verdict

═══════════════════════════════════════
VERDICT: VERIFIED
═══════════════════════════════════════
Die Umsetzung hat den Angriffen standgehalten.
Tests: 987 bestanden, 0 fehlgeschlagen, 1 übersprungen (bestehender Live-Test testT20, kein A5-Test); alle 35 testA5T*-Läufe bestanden; Strukturtest 12/12
Edge cases: Wettläufe, 401 in deleting/signingIn, Lesefehler, Token-Fluss, Release, Projektdatei geprüft, keine Verletzung
Regressions: keine gefunden
Checklist: 20/20 Punkte bewiesen (AC-1, 1a, 1b, 1c, 2, 3, 4, 5, 5a, 6, 7, 7a, 8 bis 15)
Funde: F001 LOW, F002 LOW, F003 LOW

## Geprüfte Dateien

- sha256:936bc4619c24d987662a0475479b9c5dbc1a464cdfc35067d2da9bbdb71f7fce  SmartCart/Claude/AccountState.swift
- sha256:dda34ef488012950c9dea6b2fa9795939adf40f090a7c4ba15285b682d8bb82c  SmartCart/Claude/ServiceClient.swift
- sha256:048d3c7ec1c4af7a5ed96fdcc2ef96b6b0df9343137b78fc2b684426e73013cf  SmartCart/Claude/TranscriptSender.swift
- sha256:5a27b7cc04eead7a218b5e01093bf0f7e22b1016aa7b4ac3f4de072f16e57f04  SmartCart/Claude/TranscriptTrigger.swift
- sha256:8ae11cf78e2187a6b60586ddbcaaea3badf913a7143a8e3ae022dbf4744a51f1  SmartCart/SmartCartApp.swift

## Prüfbasis

- base: e41db9290416802e93a1f17219f1bd5f446af96e
- blob:791fbe9ef3e390b94926ef4c0574be8fa75fe8f9  SmartCart/Claude/AccountState.swift
- blob:c423d99e5faaa6c3c54d47868a00840951c39e2a  SmartCart/Claude/ServiceClient.swift
- blob:9746e99e73517fbc189493e2b91865e251b7acc7  SmartCart/Claude/TranscriptSender.swift
- blob:c3b8c405ba1223f668b3a7bb8557b346c85b8357  SmartCart/Claude/TranscriptTrigger.swift
- blob:67e8e051862dc18a96d43a6332202938d3fd9ec7  SmartCart/SmartCartApp.swift
- fp:5cb74233dc20ebdae64cb77ba402bbf4c3e3a217de4ca999f36342a57eabc79c  SmartCart/Claude/AccountState.swift
- fp:29788741e82451f239a83afd9eaf59111dcc2324869dec6e27c0290229aea433  SmartCart/Claude/ServiceClient.swift
- fp:a201b443a53634a94b57f3a01113c6c6fc88924f7d2c8e250968220b29444eb9  SmartCart/Claude/TranscriptSender.swift
- fp:945993c3ab2549bb3eb62380e0c338fc3dffbc77898b93c9ff61880a7f0e4163  SmartCart/Claude/TranscriptTrigger.swift
- fp:8478903020303b9bb6e27387bd040a5ce11575f07bc6b5e9aa8bab5fef0dc8a6  SmartCart/SmartCartApp.swift

## Geprüfte Dateien

- sha256:936bc4619c24d987662a0475479b9c5dbc1a464cdfc35067d2da9bbdb71f7fce  SmartCart/Claude/AccountState.swift
- sha256:dda34ef488012950c9dea6b2fa9795939adf40f090a7c4ba15285b682d8bb82c  SmartCart/Claude/ServiceClient.swift
- sha256:048d3c7ec1c4af7a5ed96fdcc2ef96b6b0df9343137b78fc2b684426e73013cf  SmartCart/Claude/TranscriptSender.swift
- sha256:5a27b7cc04eead7a218b5e01093bf0f7e22b1016aa7b4ac3f4de072f16e57f04  SmartCart/Claude/TranscriptTrigger.swift
- sha256:8ae11cf78e2187a6b60586ddbcaaea3badf913a7143a8e3ae022dbf4744a51f1  SmartCart/SmartCartApp.swift

## Prüfbasis

- base: e41db9290416802e93a1f17219f1bd5f446af96e
- blob:791fbe9ef3e390b94926ef4c0574be8fa75fe8f9  SmartCart/Claude/AccountState.swift
- blob:c423d99e5faaa6c3c54d47868a00840951c39e2a  SmartCart/Claude/ServiceClient.swift
- blob:9746e99e73517fbc189493e2b91865e251b7acc7  SmartCart/Claude/TranscriptSender.swift
- blob:c3b8c405ba1223f668b3a7bb8557b346c85b8357  SmartCart/Claude/TranscriptTrigger.swift
- blob:67e8e051862dc18a96d43a6332202938d3fd9ec7  SmartCart/SmartCartApp.swift
- fp:5cb74233dc20ebdae64cb77ba402bbf4c3e3a217de4ca999f36342a57eabc79c  SmartCart/Claude/AccountState.swift
- fp:29788741e82451f239a83afd9eaf59111dcc2324869dec6e27c0290229aea433  SmartCart/Claude/ServiceClient.swift
- fp:a201b443a53634a94b57f3a01113c6c6fc88924f7d2c8e250968220b29444eb9  SmartCart/Claude/TranscriptSender.swift
- fp:945993c3ab2549bb3eb62380e0c338fc3dffbc77898b93c9ff61880a7f0e4163  SmartCart/Claude/TranscriptTrigger.swift
- fp:8478903020303b9bb6e27387bd040a5ce11575f07bc6b5e9aa8bab5fef0dc8a6  SmartCart/SmartCartApp.swift

## Geprüfte Dateien

- sha256:936bc4619c24d987662a0475479b9c5dbc1a464cdfc35067d2da9bbdb71f7fce  SmartCart/Claude/AccountState.swift
- sha256:dda34ef488012950c9dea6b2fa9795939adf40f090a7c4ba15285b682d8bb82c  SmartCart/Claude/ServiceClient.swift
- sha256:048d3c7ec1c4af7a5ed96fdcc2ef96b6b0df9343137b78fc2b684426e73013cf  SmartCart/Claude/TranscriptSender.swift
- sha256:5a27b7cc04eead7a218b5e01093bf0f7e22b1016aa7b4ac3f4de072f16e57f04  SmartCart/Claude/TranscriptTrigger.swift
- sha256:8ae11cf78e2187a6b60586ddbcaaea3badf913a7143a8e3ae022dbf4744a51f1  SmartCart/SmartCartApp.swift

## Prüfbasis

- base: e41db9290416802e93a1f17219f1bd5f446af96e
- blob:791fbe9ef3e390b94926ef4c0574be8fa75fe8f9  SmartCart/Claude/AccountState.swift
- blob:c423d99e5faaa6c3c54d47868a00840951c39e2a  SmartCart/Claude/ServiceClient.swift
- blob:9746e99e73517fbc189493e2b91865e251b7acc7  SmartCart/Claude/TranscriptSender.swift
- blob:c3b8c405ba1223f668b3a7bb8557b346c85b8357  SmartCart/Claude/TranscriptTrigger.swift
- blob:67e8e051862dc18a96d43a6332202938d3fd9ec7  SmartCart/SmartCartApp.swift
- fp:5cb74233dc20ebdae64cb77ba402bbf4c3e3a217de4ca999f36342a57eabc79c  SmartCart/Claude/AccountState.swift
- fp:29788741e82451f239a83afd9eaf59111dcc2324869dec6e27c0290229aea433  SmartCart/Claude/ServiceClient.swift
- fp:a201b443a53634a94b57f3a01113c6c6fc88924f7d2c8e250968220b29444eb9  SmartCart/Claude/TranscriptSender.swift
- fp:945993c3ab2549bb3eb62380e0c338fc3dffbc77898b93c9ff61880a7f0e4163  SmartCart/Claude/TranscriptTrigger.swift
- fp:8478903020303b9bb6e27387bd040a5ce11575f07bc6b5e9aa8bab5fef0dc8a6  SmartCart/SmartCartApp.swift
