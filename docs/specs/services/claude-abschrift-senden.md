---
entity_id: claude-abschrift-senden
type: feature
created: 2026-12-06
updated: 2026-12-07
status: draft
workflow: feat-292-abschrift-senden
tags: [feature, claude-verbindung, abschrift, senden, auslöser, kontozustand, issue-292, epic-279]
---

# Claude-Verbindung A5: App sendet die Abschrift (Issue #292)

## Approval

- [ ] Approved

Kein PO-Entwurf nötig: nichts Sichtbares. Quelle aller Festlegungen: `docs/context/feat-292-abschrift-senden.md`
(Abschnitte „Analysis“, „Technical Approach“, „Alternativen“), Epic #279 Schritt A5, aufgesetzt auf den Hauptstand mit A2
(#289, Spec `docs/specs/services/claude-kontozustand.md`).

**PO-Entscheidung vom 2026-12-07 (wörtlich):** „ich möchte das ganz normal verfügbar haben über TestFlight. Nicht nur über den
Entwickler-Modus.“ Damit ist die Vorgabe des Leitstands „nur im Entwicklermodus“ aufgehoben: A5 hat keine Entwicklermodus-Schranke
(kein Lesen von `developerMode`). Was „verfügbar über TestFlight“ nach A5 heißt, steht in „Offene Grenzen“.

## Purpose

Die App legt die Abschrift (A4, `ClaudeTranscript`) von selbst beim Dienst ab: beim Start, beim Wechsel in den Vordergrund,
nach dem Speichern und nach einem beendeten iCloud-Import, entprellt. Client und Sitzung kommen aus dem einen Kontozustand der
App (`AccountState`, A2). Ohne Kontozustand (kein Schalter, keine Adresse, kein Debug-Weg) wird nichts gestartet, ohne
angemeldete Sitzung fließt nie ein Byte. Ein Fehlschlag durch Netz oder Dienst wird beim nächsten Auslöser nachgeholt und
blockiert die App nie; eine vom Dienst nicht mehr anerkannte Sitzung wird beendet.

## Source

Vorlage ist `henemm/loose-ends`, Stand `df675ef`: `LooseEnds/Claude/ClaudeSyncTrigger.swift` (Auslöser), der Sende-Teil von
`ClaudeSync.swift` (`sendTranscript`, Fehlerabbildung) und `AccountState.withSession`. Eine Kopie der Vorlage von
`AccountState.swift` liegt in keinem der Scratchpad-Ordner, und der lokale Pfad der Vorlage-Kopie ist nicht vorhanden;
`withSession` ist deshalb nach dem Aufrufmuster der Kopie von `ClaudeSync.swift` (`account.withSession { client, token in … }`,
`nil` bei fehlender Sitzung) selbst festgelegt. Nicht übernommen: `pull`, `wake`, Warteliste, Geräte-Kennung (A6, #293). Zeile 1
jeder neuen App-Datei nennt Herkunft (`loose-ends`, `df675ef`) und Anpassung. In Zeile 1 von `AccountState.swift` wird der Teil
„ohne withSession (erst A5)“ **ersetzt** (nicht angehängt) durch die Aussage, dass `withSession` mit #292 (A5) dazukam; `5xx`
und `withSession` bleiben in der Zeile stehen, „erst A5“ nicht.

**Bezeichnung der Tests:** Alle Tests dieser Spec heißen im Text `A5-T1` bis `A5-T33` und im Code `testA5T<n>_…` (Funktionsname).
Die Bestandsdateien tragen schon `testT1_…`/`testT2_…` (`ServiceClientTests`) und `testT3_…` bis `testT14_…`
(`AccountStateTests`); deshalb kollidieren die Nummern dieser Spec nie mit ihnen. Bestandstests werden immer mit Datei und echtem
Testnamen genannt.

| Datei | Änderung |
|---|---|
| `SmartCart/Claude/ServiceClient.swift` | MODIFY: `putTranscript(_:sessionToken:)`; `send` und die Auth-Wege bleiben unverändert |
| `SmartCart/Claude/AccountState.swift` | MODIFY: `withSession`, `AccountError.sessionUnreadable`, Zeile 1, neutrale Logzeile in `dropSession` |
| `SmartCart/Claude/TranscriptSender.swift` | CREATE |
| `SmartCart/Claude/TranscriptTrigger.swift` | CREATE (enthält auch den Start `TranscriptTrigger.startForApp(…)`) |
| `SmartCart/SmartCartApp.swift` | MODIFY: eine Zeile im `.task` |

## Dependencies

| Entität | Art | Zweck |
|---|---|---|
| `AccountState`, `AccountState.Status`, `AccountError`, `ClaudeService.account(info:arguments:transport:persistentStore:)`, `ClaudeService.debugService(arguments:)`, `SmartCartApp.account` (A2, #289) | Upstream | der eine Kontozustand; Besitzer ist `SmartCartApp`; Debug-Weg über `-claudeDebugServiceForUITests` und `-claudeDebugSessionForUITests` |
| `ServiceClient`, `ServiceError`, `HTTPTransport`, `ClaudeService.client(info:transport:)` (A1) | nutzt | Weg und Fehlerarten |
| `SessionStoring`, `SessionStoreError`, `InMemorySessionStore` (A1) | nutzt | nur im Kontozustand (das Token verlässt `AccountState` nur über `withSession`) |
| `ClaudeTranscript.make(stores:items:records:now:banner:addedByClaude:calendar:)`, `encode(_:)`, `ClaudeTranscript.BannerState` (A4) | nutzt | Abschrift rechnen und kodieren; Banner-Zustand als Vorgabe `.current()` |
| `Store`, `ShoppingItem`, `PurchaseRecord`, `ModelContainer` (`mainContext`, `FetchDescriptor`) | nutzt | Daten der Abschrift laden |
| Dienst D3 (#283), Vertrag `docs/vertrag/claude-verbindung.md`, Abschnitt „Annahme der Abschrift durch den Dienst“ | Gegenstelle | `POST /app/transcript`, Statuscodes |
| `ModelContext.didSave`, `UIApplication.didBecomeActiveNotification`, `NSPersistentCloudKitContainer.eventChangedNotification` | System | Auslöser |
| `CloudMirrorMonitor` | bestehend, unberührt | hört selbst auf dieselbe Mitteilung; kein Rückruf nötig |
| A6 (#293) | Downstream | erweitert den Trigger um das Abholen von Aufträgen |
| A3 (#290) | Downstream | zeigt den Stand und die Anmelde-Taste |

## Geprüfte Annahmen der Analyse (gegen den Code)

Stimmen: private Helfer `request(path:)` (setzt `POST`, 15 s, kein Cache), `bearer(path:_:)` (unbeschriftetes zweites Argument) und
`send(_:success:)` in `ServiceClient`; `ServiceError` kennt `unauthorized`, `unavailable`, `rejected(Int)`, `serverError(Int)`,
`invalidResponse`, `tooManyRequests`, `refused`. `ClaudeTranscript.make(…)` hat `banner: .current()` und `calendar: .current` als
Vorgabe, `encode(_:)` ist statisch (`.sortedKeys`, `.iso8601`). `generatedAt` ist ein Feld auf oberster Ebene, auf ganze Sekunden
abgeschnitten, und `ClaudeTranscript` ist `Equatable`.

Abweichungen von der Analyse und Entscheidungen, nach dem Code gerichtet:

1. **Merker über Struktur statt Text:** auf einer Kopie wird `generatedAt` auf einen festen Wert gesetzt
   (`Date(timeIntervalSince1970: 0)`), dann `encode`. Zuverlässig, weil `generatedAt` ein gewöhnliches Feld ist. Aber `make` nutzt
   `now` auch für das 7-Tage-Fenster von `recentlyCompleted` und für `dueSoon`: Wandert ein Fenster, ändert sich der Inhalt, ohne dass
   Daten geändert wurden, und es entsteht eine weitere Sendung (nur Mehrverkehr, kein Fehler; siehe Offene Grenzen).
2. **Gleiche Sekunde:** Der Dienst behält bei gleichem `generatedAt` die alte Abschrift (204 ohne Wirkung). Der Sender hält das
   zuletzt gesendete `generatedAt` und nimmt als `now` mindestens eine Sekunde danach (Abweichung wenige Sekunden, weit unter den
   15 Minuten, die der Dienst nach vorn erlaubt).
3. **Ablehnungs-Merker:** jede 4xx-Antwort außer 401, 409 und 429 setzt ihn (nicht nur 400/413/415); 409 (`refused`) und 429
   (`tooManyRequests`) sind vorübergehend und setzen keinen Merker. Er fällt beim nächsten Wechsel in den Vordergrund. Der Dienst
   nennt keinen Grund, die App kann eine Uhr-400 (Geräteuhr mehr als 15 min vor) nicht von einer Inhalts-400 unterscheiden; so heilt
   eine korrigierte Uhr ohne Neustart, bei höchstens einem Versuch je Wechsel.
4. **Kontozustand statt eigener Sitzung (A2 liegt auf `main`):** Die Analyse las das Token direkt aus `SessionStoring.load()` und
   baute einen eigenen Client. Jetzt gibt es genau einen Kontozustand; A5 ergänzt `AccountState.withSession` (Kopfzeile von A2:
   „ohne withSession (erst A5)“). Token und Client verlassen `AccountState` nicht anderweitig.
5. **Uneingeordnete Antworten:** `ServiceClient.send` bleibt unverändert (die Auth-Wege teilen es), also meldet der Client auch
   2xx außer 204 und 3xx als `rejected(Code)`. Der Sender wertet `rejected` nur für 400…499 außer 401, 409 und 429 als
   Ablehnung; alles andere ist `stopped(.serviceError)` ohne Merker.
6. **Kein Entwicklermodus-Tor (PO 2026-12-07, Zitat oben):** Die Analyse und der Auftrag des Leitstands sahen `developerMode` als
   zweites Tor vor; es entfällt vollständig. Tore sind nur: Kontozustand vorhanden (sonst wird nichts gestartet) und Status
   `signedIn`.
7. **401 beendet die Sitzung:** Antwortet der Dienst 401, verwirft `withSession` die Sitzung über `dropSession` (Status
   `signedOut`); weitere Auslöser enden als `notSignedIn` ohne Verkehr, bis eine neue Anmeldung (A3) erfolgt. Damit entfällt die
   frühere Grenze „bei 401 sendet jeder Auslöser erneut“.
8. **Lesefehler der Ablage ist nie „abgemeldet“ (Projektregel, -34018):** `AccountState.storedToken(in:)` behandelt einen Lesefehler
   als „kein Token“; `withSession` darf das nicht übernehmen. Es liest die Ablage selbst und wirft bei einem Lesefehler
   `AccountError.sessionUnreadable`, ohne den Status zu ändern. Nur ein wirklich fehlendes Token (`load()` liefert `nil`) setzt
   `signedOut`.
9. **Kein eigenes DEBUG-Argument, keine Plist-Änderung im Paket:** `-claudeSessionTokenForUITests` und das Setzen von
   `RSClaudeEnabled`/`RSServiceURL` per PlistBuddy entfallen ersatzlos; der Durchlauf nutzt die zwei vorhandenen Argumente aus A2.

## Lösung

### Client-Weg (`ServiceClient.swift`)

`putTranscript(_ body: Data, sessionToken: String) async throws`: `POST app/transcript`, `Authorization: Bearer <token>`,
`Content-Type: application/json`, Körper = übergebene Daten; Erfolg nur 204. Alle anderen Status über die vorhandene Abbildung.
Der Fehler trägt nie Token oder Körper.

### `AccountState.withSession` (`AccountState.swift`)

Endgültige Signatur:

```
enum AccountError: Error, Equatable { case notPossibleNow, sessionUnreadable }
@MainActor func withSession<T>(_ body: (ServiceClient, String) async throws -> T) async throws -> T?
```

Gibt dem Aufrufer Client und Token für genau einen Request; das Token liegt nur für die Dauer von `body` beim Aufrufer.

- Status nicht `signedIn` → `nil`, `body` wird nicht aufgerufen, nichts gesendet, Zustand unverändert.
- Status `signedIn`, `store.load()` liefert `nil` (wirklich kein Token) → Status `signedOut`, Ergebnis `nil`, `body` nicht aufgerufen.
- Status `signedIn`, `store.load()` wirft (Lesefehler, auch -34018) → wirft `AccountError.sessionUnreadable`; Status und Ablage bleiben
  unverändert, `body` nicht aufgerufen, Protokoll nur der Fehlertyp (nie „abgemeldet“).
- `body` liefert → Ergebnis wird durchgereicht, Zustand unverändert.
- `body` wirft `ServiceError.unauthorized` → die Sitzung wird mit dem vorhandenen `dropSession(token)` verworfen (Ablage leeren, nur
  wenn sie noch dasselbe Token hält); der Status geht auf `signedOut`, **aber nur, wenn er noch `signedIn` ist: ein laufendes
  `deleting` oder `signingIn` wird nie überschrieben**. Danach wird derselbe Fehler weitergeworfen. Hält die Ablage inzwischen ein
  neueres Token, bleibt alles unangetastet (`signedIn`).
- Jeder andere Fehler (`unavailable`, `serverError`, `CancellationError`, `rejected`, …) wird unverändert weitergeworfen, Status und
  Ablage bleiben.
- Läuft auf dem Hauptakteur wie der Rest von `AccountState`; die Logzeile in `dropSession` heißt künftig neutral
  „session unknown at service“ statt „delete: session unknown at service“ (sie wird jetzt auch von `withSession` erreicht);
  kein Protokollinhalt außer Fehlerart.
- Anmerkung: `AccountState.init` bildet einen Lesefehler beim Start weiter auf `signedOut` ab (Entscheidung aus A2, unverändert); der
  Fall `sessionUnreadable` entsteht daher erst nach dem Start.

### Sender (`TranscriptSender.swift`)

`@MainActor final class TranscriptSender` mit `init(account: AccountState, container: ModelContainer, now: @escaping () -> Date,
calendar: Calendar)`, `func send() async -> Ending` und `func forgetRejection()`.

Tor vor allem anderen: Status nicht `signedIn` → `notSignedIn`, ohne zu laden oder zu rechnen. Dann: Läden, Artikel und
Kaufdatensätze aus `container.mainContext` holen (Fehler → `stopped(.storeUnreadable)`), `make`, den Vergleichsinhalt bilden
(Kopie mit festem `generatedAt`, kodiert) und mit dem Merker vergleichen; gleich → `unchanged`, kein Netz. Sonst `generatedAt`
setzen (Abweichung 2), kodieren und `account.withSession { client, token in try await client.putTranscript(body, sessionToken: token) }`;
Ergebnis `nil` → `notSignedIn` (Sitzung zwischenzeitlich beendet oder Token wirklich fehlend), `AccountError.sessionUnreadable` →
`stopped(.sessionUnreadable)`. Das Netz wartet per `await` nicht auf dem Hauptthread; Laden und Rechnen laufen auf ihm.

`Ending`: `notSignedIn`, `unchanged`, `done`, `rejected(Int)`, `stopped(Reason)`. `Reason` hat genau diese Fälle:
`unauthorized`, `serverError`, `unavailable`, `serviceError`, `cancelled`, `storeUnreadable`, `sessionUnreadable`.
Nur der Fallname (und der Name von `Reason`, optional der Statuscode als Zahl) geht an `os.Logger` (Kategorie `claude-transcript`),
nie Inhalt, Token, Adresse oder Fehlertext; jede Protokollzeile nutzt feste Fallnamen.

| Antwort des Dienstes / Fehler | Ausgang | Merker | Was die App tut |
|---|---|---|---|
| Status nicht `signedIn` (vor dem Laden), Token wirklich fehlend oder Sitzung zwischenzeitlich weg | `notSignedIn` | keiner | nichts gesendet; vor dem Laden auch nichts gerechnet |
| Lesefehler der Ablage (z. B. -34018) | `stopped(.sessionUnreadable)` | keiner | Status bleibt `signedIn`, nächster Auslöser versucht erneut |
| Lesefehler des Datenspeichers (`fetch` wirft) | `stopped(.storeUnreadable)` | keiner | nichts gesendet, nächster Auslöser versucht erneut |
| 204 | `done` | Erfolgs-Merker | unveränderte Abschrift wird nicht erneut gesendet |
| 400 (Inhalt oder Uhr), 413 (ab rund 1000 bis 1400 Artikeln, je nach Textlänge), 415, jede andere 4xx außer 401, 409 und 429 | `rejected(Code)` | Ablehnungs-Merker | nicht erneut; erst nach Inhaltsänderung oder nach dem nächsten Wechsel in den Vordergrund (dann ein Versuch); nichts wird gekürzt (gehört zu #311) |
| 401 | `stopped(.unauthorized)` | keiner | Sitzung wird beendet (`signedOut`); weitere Auslöser enden als `notSignedIn` ohne Verkehr, bis eine neue Anmeldung erfolgt; nichts wird nachgeholt |
| 5xx (500, 503 …) | `stopped(.serverError)` | keiner | nächster Auslöser |
| Netzfehler, Zeitüberschreitung | `stopped(.unavailable)` | keiner | nächster Auslöser |
| 409 (`refused`), 429 (`tooManyRequests`), 2xx außer 204, 3xx, `invalidResponse`, jeder unbekannte Fehler | `stopped(.serviceError)` | keiner | nächster Auslöser |
| Abbruch (`CancellationError`) | `stopped(.cancelled)` | keiner | nichts |

Der Merker (`lastContent: Data?`, Art Erfolg/Ablehnung, `lastGeneratedAt: Date?`) lebt nur im Prozess; je App-Start geht
mindestens eine Sendung hinaus. `forgetRejection()` verwirft einen Ablehnungs-Merker, einen Erfolgs-Merker nicht.

### Auslöser (`TranscriptTrigger.swift`)

`@MainActor final class TranscriptTrigger` mit `init(send: @escaping () async -> Void, onActive: @escaping () -> Void = {},
debounce: Duration = .seconds(2), sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) })`;
`start()` einmal, `stop()` meldet die Beobachter ab (für Tests).

- **Start** (`start()`): sofort senden.
- **Vordergrund** (`UIApplication.didBecomeActiveNotification`): zuerst `onActive()` (der Start-Helfer verdrahtet es mit
  `forgetRejection()`), dann sofort senden.
- **Speichern** (`ModelContext.didSave`) und **Import** (`NSPersistentCloudKitContainer.eventChangedNotification`, nur
  `type == .import`, `succeeded`, `endDate != nil`): `debounce` nach dem letzten Auslöser; jeder neue Auslöser bricht nur das Warten ab.
- Nie zwei Sendungen zugleich. Ein Auslöser während einer Sendung wird gemerkt; die eine nachgeholte Sendung startet sofort nach dem
  Ende der laufenden, ohne erneute Entprellung (wie `drain` der Vorlage), meist als `unchanged` ohne Netz.
- Der Trigger kennt weder Netz noch Daten, nur die Aktion; `CloudMirrorMonitor` bleibt unberührt.

`TranscriptTrigger.startForApp(container:account:) -> TranscriptTrigger?` (statisch, `@MainActor`; hält die gestartete Instanz
zusätzlich in einer statischen Variablen, damit sie den Prozess überlebt): `account == nil` → Rückgabe `nil`, keine Beobachter,
nichts gestartet. **Idempotent:** Hält `startForApp` schon eine Instanz, gibt es diese zurück und meldet keine zweiten Beobachter
an. Sonst `TranscriptSender(account:container:now:calendar:)`,
`TranscriptTrigger(send: { _ = await sender.send() }, onActive: { sender.forgetRejection() })`, `start()`, Rückgabe der Instanz.
Die Beobachter laufen auch, solange der Status nicht `signedIn` ist (jede Sendung endet dann als `notSignedIn`), damit eine spätere
Anmeldung ohne Neustart wirkt. Aufruf in `SmartCartApp.body` im `.task` mit dem dort gehaltenen `account`
(`@State private var account: AccountState?` aus A2), nach den vier Migrationen und vor `resubscribeAll()`; weil ein `.task`
mehrfach laufen kann, ist die Idempotenz nötig. `stop()` gibt die statische Instanz wieder frei (für Tests).

### Durchlauf-Konfiguration

Kein neues DEBUG-Argument. Der Durchlauf startet die unveränderte Debug-App mit den zwei vorhandenen Argumenten aus A2:
`-claudeDebugServiceForUITests <SERVICE_URL>` und `-claudeDebugSessionForUITests <SESSION_TOKEN>` (beide aus der Zustandsdatei von
`server/scripts/dev-up.sh`; nur gegen die Wegwerf-Datenbank). Sie gelten auch ohne Schalter, halten die Sitzung nur im Speicher
(`InMemorySessionStore`, Status `signedIn`) und erzeugen keinen Zustand, daher kein Aufräum-Argument. Kein PlistBuddy, kein
Entwicklermodus. Der ausgelieferte Stand bleibt „aus“ (das Einschalten ist nicht Teil von A5).

**App Transport Security:** Laut Apple-Dokumentation zu `NSAppTransportSecurity` gilt ATS nur für öffentliche Hostnamen, nicht für
IP-Adressen; ein Forenbericht (developer.apple.com/forums/thread/6205) bestätigt Klartext-HTTP zu `127.0.0.1` ohne Ausnahme.
Belegt am eigenen Code: `docs/artifacts/feat-289-apple-anmeldung/live-lauf.txt` (Läufe `logout` und `delete` von
`AccountLiveServiceTests` gegen `dev-up.sh` auf `http://127.0.0.1:<port>` im Simulator, Schritt 0 und `GET /app/ping` 204 grün,
Exit 0). Dass auch die laufende App (nicht nur der Test-Host) ohne Ausnahme verbindet, belegt der Durchlauf. Notweg nur, falls er an
ATS scheitert (-1022): `NSAppTransportSecurity:NSAllowsLocalNetworking = true` per PlistBuddy ausschließlich im gebauten Paket,
im Beleg vermerkt; der ausgelieferte Stand bleibt unverändert.

### Anpassung des Strukturtests (`scripts/test_claude_folder_targets.py`)

Anforderungen, weil A5 `AccountState.swift` ändert und der Test aus A2 das heute verbietet:

- `MAX_A2_LINES` von 240 auf 255 anheben (die drei A2-Dateien haben 228 Zeilen; `withSession`, `AccountError.sessionUnreadable`
  und Zeile 1 bringen rund 20), Kommentar nennt A5 als Grund.
- In `test_no_ui_no_with_session_no_environment` das Verbot der Nadel `withSession` entfernen (die Nadel `AuthenticationServices` und
  die `.environment(`-Prüfungen bleiben).
- Die Zeile-1-Prüfung von `AccountState.swift` (T22 aus A2) bleibt erhalten (`5xx`, `withSession`) und verlangt zusätzlich „#292“;
  die Zeile darf „erst A5“ nicht mehr enthalten.
- `APP_FILES` und `TEST_FILES` wachsen um die zwei neuen App- und Testdateien; die Zeile-1-Prüfung (`loose-ends`, `df675ef`,
  „angepasst“) gilt auch für `TranscriptSender.swift` und `TranscriptTrigger.swift`.
- Neu: keine Datei unter `RestockUITests/` enthält `claudeDebugServiceForUITests` oder `claudeDebugSessionForUITests`.
- Neu (Doku-Greps, AC-13): Der Vertrag enthält den Abschnitt zum Verhalten der App (Überschrift „Verhalten der App beim Senden der
  Abschrift“) und die Wendung „rund 1000 bis 1400“; `docs/context/projektwissen.md` verweist auf
  `docs/specs/services/claude-abschrift-senden.md`; `CLAUDE.md` enthält den einen Satz mit `AccountState.withSession`.

## Scope

| Datei | Änderung | Umfang App-Code |
|---|---|---|
| `SmartCart/Claude/ServiceClient.swift` | MODIFY | +12 |
| `SmartCart/Claude/AccountState.swift` | MODIFY | +20 (`withSession`, `sessionUnreadable`, Zeile 1, Logzeile) |
| `SmartCart/Claude/TranscriptSender.swift` | CREATE | ~70 |
| `SmartCart/Claude/TranscriptTrigger.swift` | CREATE | ~84 (inkl. Idempotenz) |
| `SmartCart/SmartCartApp.swift` | MODIFY | +2 |
| `Restock.xcodeproj/project.pbxproj` | MODIFY | 2 App-Dateien nur im Ziel `Restock`, 2 Testdateien nur in `RestockTests` (PBXBuildFile, PBXFileReference, PBXGroup, Sources-Phase) |
| `scripts/test_claude_folder_targets.py` | MODIFY | siehe „Anpassung des Strukturtests“ |
| `RestockTests/ServiceClientTests.swift`, `AccountStateTests.swift` | MODIFY | neuer Weg, `withSession` |
| `RestockTests/TranscriptSenderTests.swift`, `TranscriptTriggerTests.swift` | CREATE | Tests |
| `docs/vertrag/claude-verbindung.md`, `docs/context/projektwissen.md` | MODIFY | Regel je Statuscode und Auslöser; ein Absatz mit Verweis auf diese Spec |
| `CLAUDE.md` | MODIFY | ein Satz (siehe AC-13) |
| `docs/artifacts/feat-292-abschrift-senden/` | CREATE | Durchlauf-Beleg, Release-Prüfung, Messwert |

Fünf App-Dateien (ServiceClient, AccountState, TranscriptSender, TranscriptTrigger, SmartCartApp). `RestockTests/ClaudeServiceTests.swift`,
`AccountWiringTests.swift` und `scripts/qa-unit-tests.sh` bleiben unverändert. Geschätzt rund 188 Zeilen App-Code
(12 + 20 + 70 + 84 + 2; Grenze 250, Testcode zählt nicht); Funktionen höchstens 50 Zeilen. **Wird die Grenze überschritten,
anhalten und die Zahl nennen.**

## Test Plan

### Automatisierte Tests (TDD RED)

Funktionsnamen: `testA5T<n>_…` (bei Teilfällen `testA5T4b_…`). Die Nummern sind unten die der Spec.

`RestockTests/ServiceClientTests.swift` (erweitert, `FakeTransport`):

- [ ] A5-T1: GIVEN `putTranscript` WHEN Request geprüft THEN `POST`, Pfad `app/transcript`, `Authorization: Bearer <token>`, `Content-Type: application/json`, Körper unverändert; 204 ist Erfolg.
- [ ] A5-T2: GIVEN 200, 302, 401, 400, 413, 415, 500, 503, 409, 429 und `URLError` WHEN `putTranscript` THEN `rejected(200)`, `rejected(302)`, `unauthorized`, `rejected(400)`, `rejected(413)`, `rejected(415)`, `serverError(500)`, `serverError(503)`, `refused`, `tooManyRequests`, `unavailable`.

`RestockTests/AccountStateTests.swift` (erweitert, vorhandene Hilfen `AccountWire` und `make(_:token:)`):

- [ ] A5-T3: GIVEN `signedIn` mit Token `T1` WHEN `withSession` mit einem Körper, der Client und Token zurückgibt THEN Körper genau einmal mit `T1` aufgerufen, Ergebnis durchgereicht, Status und Ablage unverändert, `AccountWire` 0 Requests (der Körper sendet selbst).
- [ ] A5-T4a: GIVEN `signedOut`, `signingIn`, `deleting`, `notAllowed`, `retryLater` WHEN `withSession` THEN Ergebnis `nil`, Körper nicht aufgerufen, 0 Requests, Status unverändert.
- [ ] A5-T4b (Token wirklich fehlend): GIVEN `signedIn`, die Ablage wird danach geleert (`load()` liefert `nil`) WHEN `withSession` THEN Ergebnis `nil`, Körper nicht aufgerufen, Status `signedOut`.
- [ ] A5-T4c (Lesefehler, getrennt von A5-T4b): GIVEN `signedIn` mit Token, `InMemorySessionStore.failNext(load: true)` WHEN `withSession` THEN wirft `AccountError.sessionUnreadable`, Körper nicht aufgerufen, Status bleibt `signedIn`, Ablage unberührt (das Token ist danach wieder lesbar).
- [ ] A5-T5: GIVEN Körper wirft `ServiceError.unauthorized` WHEN `withSession` THEN derselbe Fehler kommt zurück, Ablage leer, Status `signedOut`; GIVEN die Ablage hält währenddessen `T2` (Haken) THEN bleibt `T2` stehen und der Status `signedIn`; GIVEN der Status ist währenddessen `deleting` oder `signingIn` THEN wird er nie überschrieben.
- [ ] A5-T6: GIVEN Körper wirft `unavailable`, `serverError(503)`, `rejected(400)`, `CancellationError` WHEN `withSession` THEN Fehler unverändert zurück, Status `signedIn`, Ablage unverändert.

`RestockTests/TranscriptSenderTests.swift` (In-Memory-Container mit `cloudKitDatabase: .none`, `AccountState` aus Zähl-Transport und `InMemorySessionStore`):

- [ ] A5-T7: GIVEN Status `signedOut`, `signingIn`, `deleting`, `notAllowed`, `retryLater` WHEN `send()` THEN `notSignedIn`, Zähl-Transport 0 Aufrufe, der Container wurde nicht geladen (Zähler).
- [ ] A5-T8a: GIVEN `signedIn`, aber die Ablage ist inzwischen leer WHEN `send()` THEN `notSignedIn` und Status `signedOut`, kein Request.
- [ ] A5-T8b (getrennt): GIVEN `signedIn` und ein Lesefehler der Ablage (`failNext(load: true)`) WHEN `send()` THEN `stopped(.sessionUnreadable)`, Status bleibt `signedIn`, kein Request; der nächste `send()` mit lesbarer Ablage sendet (`done`).
- [ ] A5-T9: GIVEN `signedIn` und ein Laden mit Artikel WHEN `send()` THEN `done`, genau ein Aufruf, Körper dekodiert zu einer Abschrift mit dem Artikel, Bearer mit dem Token des Kontozustands.
- [ ] A5-T10: GIVEN `done` WHEN `send()` erneut mit unveränderten Daten und späterer Uhr THEN `unchanged`, kein weiterer Aufruf; kommt ein Artikel hinzu THEN `done` und zweiter Aufruf.
- [ ] A5-T11: GIVEN Antwort 400, 413, 415 bzw. 404 WHEN `send()` zweimal ohne Änderung THEN je `rejected(Code)` und nur ein Aufruf; nach Inhaltsänderung wieder ein Aufruf.
- [ ] A5-T12: GIVEN 503 bzw. Netzfehler WHEN `send()`, danach `send()` mit 204 THEN erster Ausgang `stopped(.serverError)` bzw. `stopped(.unavailable)`, Merker nicht gesetzt, Status `signedIn`, der zweite Aufruf geht hinaus und endet `done`.
- [ ] A5-T13: GIVEN zwei Sendungen mit verschiedenem Inhalt und gleicher Uhrsekunde WHEN gesendet THEN `generatedAt` der zweiten mindestens eine Sekunde nach dem der ersten.
- [ ] A5-T14 (Quelltextprüfung, AC-9): GIVEN `TranscriptSender.swift`, `TranscriptTrigger.swift` **und `AccountState.swift`** WHEN durchsucht THEN nutzt jede Protokollzeile (`logger.`) nur feste Fallnamen, Fehlertypen oder Statuscodes als Zahl, keine Interpolation von Inhalt, Token, Adresse oder Fehlertext; der Logtext von `dropSession` lautet „session unknown at service“ und enthält kein „delete:“; `developerMode` kommt in Sender und Trigger nicht vor; weder Sender noch Trigger lesen die Ablage (`SessionStoring`, `.load(`) oder bauen einen `ServiceClient`.
- [ ] A5-T15: GIVEN Antworten 200, 302, 409, 429 und ein unbekannter Fehler WHEN `send()` zweimal THEN je `stopped(.serviceError)`, kein Merker, der zweite Aufruf geht hinaus.
- [ ] A5-T16 (Uhr-400): GIVEN 400, dann `forgetRejection()`, dann `send()` mit unverändertem Inhalt THEN ein zweiter Aufruf; GIVEN `done`, dann `forgetRejection()`, dann `send()` THEN `unchanged`.
- [ ] A5-T17 (401): GIVEN Antwort 401 WHEN `send()` THEN `stopped(.unauthorized)`, Status `signedOut`, Ablage leer, kein Merker; GIVEN danach `send()` mehrfach THEN je `notSignedIn` und kein weiterer Aufruf.
- [ ] A5-T18 (Rechendauer): GIVEN rund 1000 erzeugte Artikel in einem In-Memory-Container (`cloudKitDatabase: .none`) WHEN Laden, `make` und `encode` gemessen werden THEN Dauer unter 1 s; der Messwert wird mit Zeitstempel ins Testprotokoll geschrieben (`print`, kein `os.Logger` im App-Code) und kommt in den Beleg.

`RestockTests/TranscriptTriggerTests.swift` (Aktion mit Zähler, `sleep` durch Schein-Uhr ersetzt statt echter 2 s):

- [ ] A5-T19: GIVEN `start()` WHEN Aufruf THEN sofort eine Sendung; zweiter `start()` ändert nichts.
- [ ] A5-T20: GIVEN fünf Speichern-Mitteilungen kurz hintereinander WHEN die Entprellzeit verstreicht THEN genau eine Sendung, erst nach Ablauf; eine neue Mitteilung vor Ablauf verschiebt sie.
- [ ] A5-T21: GIVEN laufende Sendung WHEN zwei Auslöser kommen THEN nie zwei Sendungen zugleich, danach genau eine weitere, sofort nach dem Ende der ersten, ohne Entprellung.
- [ ] A5-T22: GIVEN `didBecomeActive` WHEN gepostet THEN `onActive` wird vor der Sendung gerufen, sofort eine Sendung; bei Start, Speichern und Import wird `onActive` nicht gerufen.
- [ ] A5-T23: GIVEN Import-Ereignisse (beendet und erfolgreich; laufend; fehlgeschlagen; Export; Setup) WHEN gepostet THEN löst nur das erste aus.
- [ ] A5-T24 (`ModelContext.didSave` im Zielsystem): GIVEN In-Memory-Container (`cloudKitDatabase: .none`) und gestarteter Trigger WHEN ein Artikel eingefügt und `context.save()` aufgerufen wird THEN feuert der Auslöser (Aktion zählt 1). **Schlägt dieser Test fehl, wird angehalten und berichtet; kein Ausweichen auf den Core-Data-Stringnamen.**
- [ ] A5-T25 (AC-2 Ende zu Ende): GIVEN Sender mit Fake-Dienst, der erst 503 und dann 204 liefert, und Trigger WHEN zwei Auslöser nacheinander THEN erste Sendung `stopped`, zweite `done`; der Auslöser kehrt nach beiden zurück, ohne zu werfen oder zu warten.
- [ ] A5-T26 (echter Startweg, kein Kontozustand): GIVEN `startForApp(container:account: nil)` WHEN aufgerufen THEN Rückgabe `nil`, keine Beobachter angemeldet.
- [ ] A5-T27 (echter Startweg, nicht angemeldet): GIVEN `AccountState` mit Zähl-Transport und leerer Ablage (`signedOut`) WHEN `startForApp`, danach ein echtes `save()` und eine `didBecomeActive`-Mitteilung THEN Rückgabe nicht `nil`, Zähl-Transport 0 Aufrufe; `stop()` räumt die Beobachter ab.
- [ ] A5-T28 (echter Startweg, angemeldet): GIVEN `AccountState` mit Zähl-Transport (Antwort 204), `InMemorySessionStore(token:)` und einem Artikel im Container WHEN `startForApp` THEN genau ein Aufruf `POST app/transcript` mit Bearer (Wartezeit höchstens wenige Sekunden per Erwartung); `stop()` räumt auf.
- [ ] A5-T29 (Idempotenz): GIVEN `startForApp` wurde einmal mit einem angemeldeten Kontozustand aufgerufen WHEN es ein zweites Mal aufgerufen wird (auch mit anderem Kontozustand) THEN kommt dieselbe Instanz zurück (Identität), es gibt keine zweiten Beobachter (ein `save()` löst genau eine Sendung aus) und kein zweiter Start-Aufruf.

Strukturtest `scripts/test_claude_folder_targets.py`:

- [ ] A5-T30: GIVEN `project.pbxproj` und die zwei neuen App-Dateien WHEN geparst THEN stehen die neuen App-Dateien nur im Ziel `Restock`, die zwei neuen Testdateien nur in `RestockTests`; Zeile 1 der zwei neuen App-Dateien enthält `loose-ends`, `df675ef` und „angepasst“; Zeile 1 von `AccountState.swift` enthält `5xx`, `withSession` und „#292“, aber nicht „erst A5“; die A2-Prüfungen sind wie unter „Anpassung des Strukturtests“ angepasst (`MAX_A2_LINES` 255, kein `withSession`-Verbot) und grün.
- [ ] A5-T31: GIVEN alle Dateien unter `RestockUITests/` WHEN durchsucht THEN kommt weder `claudeDebugServiceForUITests` noch `claudeDebugSessionForUITests` vor (kein Bestands-UI-Test schaltet den Debug-Weg ein).
- [ ] A5-T32 (Doku-Greps, AC-13): GIVEN Vertrag, `docs/context/projektwissen.md` und `CLAUDE.md` WHEN durchsucht THEN enthält der Vertrag die Überschrift „Verhalten der App beim Senden der Abschrift“ und die Wendung „rund 1000 bis 1400“ (nicht mehr „etwa 1400“), `projektwissen.md` verweist auf `docs/specs/services/claude-abschrift-senden.md`, und `CLAUDE.md` enthält den einen Satz mit `AccountState.withSession`.

Ergänzend (A5-T33): Die Bestands-UI-Suite läuft grün; sie ersetzt A5-T31 nicht.

Bestehende Belege, nicht doppelt gebaut: `AccountWiringTests.testT17_WithoutSwitchOrAddressThereIsNoAccountAndNoTraffic` (ohne Schalter und ohne Debug-Argumente kein Kontozustand, 0 Aufrufe), `AccountWiringTests.testT17_SwitchOnWithAddressUsesThePersistentStoreOnceAndSendsNothing`, `AccountWiringTests.testT18_DebugPathKeepsTheTestSessionInMemoryOnly`, `ClaudeServiceTests.testT11_SwitchNotTrulyOnGivesNoClientAndNoTraffic` und `ClaudeServiceTests.testT13_BundleHasSwitchOffAndNoServiceURL` (das ausgelieferte Paket hat den Schalter aus und keine Adresse).

### Durchlauf im Simulator (AC-3, Pflicht)

Dienst und Simulator laufen auf demselben Rechner (iMac), weil `dev-up.sh` an `127.0.0.1` bindet.

1. Sperren per `mkdir` nehmen: `/tmp/heavy-build.lock`, dann `/tmp/loose-ends-testlauf.lock` (belegt = warten, fremde nie anfassen).
2. `server/scripts/dev-up.sh` starten; aus der Zustandsdatei `SERVICE_URL` (IP-Form `http://127.0.0.1:<port>`), `SESSION_TOKEN`, `DATABASE_URL` lesen.
3. Unveränderten Debug-Build auf `Restock-Validate-iMac` (UDID 9F67DB93-8079-4721-961D-CCB2905564DB) installieren, kein PlistBuddy. Scheitert der Lauf mit -1022: Notweg `NSAllowsLocalNetworking` nur im Paket (siehe oben), im Beleg vermerken.
4. Start mit `-claudeDebugServiceForUITests <SERVICE_URL> -claudeDebugSessionForUITests <SESSION_TOKEN>`; `psql "$DATABASE_URL" -c "select doc from transcripts"` zeigt nach dem Start eine Zeile.
5. In der App einen Artikel anlegen (Schnell-Eingabe); nach etwa 3 s zeigt dieselbe Abfrage den Artikel im Dokument. Beleg (Abfrage, Zeitstempel, Commit-Kennung) unter `docs/artifacts/feat-292-abschrift-senden/` und als Kommentar an #281.
6. Gegenprobe a: Start desselben Builds ohne die zwei Argumente (kein Kontozustand) verändert das Dokument nicht.
7. Gegenprobe b (401): Sitzung am Dienst beenden mit `curl -sS -o /dev/null -w '%{http_code}' -X POST -H "Authorization: Bearer $SESSION_TOKEN" "$SERVICE_URL/auth/logout"` (erwartet 204), danach `curl -sS -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $SESSION_TOKEN" "$SERVICE_URL/app/ping"` (erwartet 401). Dann in der App einen weiteren Artikel anlegen: kein neues Dokument (401 → `signedOut`, danach `notSignedIn`).
8. Aufräumen: `dev-up.sh` beenden, Sperren freigeben.

Im Beleg steht ausdrücklich: Der Speicherweg der Oberfläche (Schnell-Eingabe, ihr eigenes Speichern) ist nur durch diesen Durchlauf belegt; der Unit-Test A5-T24 prüft nur ein ausdrückliches `save()` auf einem In-Memory-Container. Die Rechendauer misst A5-T18, nicht der Durchlauf; der Messwert kommt in den Beleg.

### Release-Nachweis (AC-10)

A5 fügt kein neues DEBUG-Argument hinzu. Geprüft wird, dass die zwei vorhandenen weiter nicht im Release stehen, wie #289 es belegte
(`docs/artifacts/feat-289-apple-anmeldung/release-strings-check.txt`: Release-Build mit der Signatur des CI-Jobs `release-build`,
`strings -a` auf das Release-Binary und `grep -rl` über das ganze Bundle, beides 0 Treffer; Gegenprobe im Debug-Dylib 1 Treffer).
Für A5 derselbe Ablauf, Ablage `docs/artifacts/feat-292-abschrift-senden/release-strings-check.txt`.

## Acceptance Criteria

- **AC-1:** Given ein `AccountState` mit Status `signedIn` / When die App startet, in den Vordergrund wechselt, ein Speichern (`ModelContext.didSave`) oder ein beendeter erfolgreicher Import stattfindet / Then geht je Auslöser höchstens eine Sendung hinaus (Start und Vordergrund sofort, Speichern und Import 2 s nach dem letzten Auslöser), nie zwei zugleich, und Auslöser während einer laufenden Sendung führen nach deren Ende zu genau einer weiteren, sofort startenden Sendung (A5-T19 bis A5-T23, A5-T28, A5-T29).
- **AC-1a:** Given ein echtes `save()` auf einem In-Memory-Container (`cloudKitDatabase: .none`) / When der Trigger läuft / Then feuert `ModelContext.didSave` (A5-T24); der Speicherweg der Oberfläche ist durch den Durchlauf belegt.
- **AC-1b:** Given kein Kontozustand (`account == nil`) / When die App startet / Then wird nichts gestartet, keine Beobachter (A5-T26); Given Status nicht `signedIn` / When jeder Auslöser feuert / Then 0 Aufrufe des Transports und es wird nichts geladen oder gerechnet; `developerMode` wird nicht gelesen (A5-T7, A5-T14, A5-T27).
- **AC-1c:** Given ein Lesefehler der Ablage (z. B. -34018) / When gesendet wird / Then bleibt der Status unverändert (nie `signedOut`), der Ausgang ist `stopped(.sessionUnreadable)` ohne Verkehr, und ein wirklich fehlendes Token setzt `signedOut` mit `notSignedIn`; beide Fälle sind getrennt getestet (A5-T4b, A5-T4c, A5-T8a, A5-T8b).
- **AC-2:** Given ein Fehlschlag durch Netz oder Dienst (5xx, Netzfehler) / When der nächste Auslöser kommt / Then wird die Sendung nachgeholt; sie blockiert die App nie (Netz per `await`, keine Wiederholung in Schleife, Auslöser kehrt zurück) (A5-T12, A5-T25).
- **AC-3:** Given der lokale Dienst (`dev-up.sh`) und die unveränderte Debug-App mit den zwei Argumenten aus A2 auf demselben Rechner, ohne Entwicklermodus / When ein Artikel in der App angelegt wird / Then enthält `select doc from transcripts` den Artikel; Beleg im Repo und an #281 (Durchlauf Schritte 1–8).
- **AC-4:** Given die Bestands-UI-Tests / When sie laufen / Then entsteht kein Kontozustand und kein Verkehr zum Dienst, belegt durch: kein UI-Test übergibt die Debug-Argumente (A5-T31), ohne Schalter und ohne Debug-Argumente gibt es keinen Kontozustand (`AccountWiringTests.testT17_WithoutSwitchOrAddressThereIsNoAccountAndNoTraffic`), das ausgelieferte Paket hat den Schalter aus und keine Adresse (`ClaudeServiceTests.testT13_BundleHasSwitchOffAndNoServiceURL`) und `startForApp` ohne Kontozustand meldet nichts an (A5-T26).
- **AC-5:** Given der Client-Weg / When `putTranscript` aufgerufen wird / Then `POST app/transcript`, Bearer, `application/json`, Erfolg nur bei 204, Fehler nach der Tabelle (A5-T1, A5-T2).
- **AC-5a:** Given `AccountState.withSession` / When aufgerufen / Then gibt es Client und Token nur an den Körper, liefert `nil` ohne Sitzung (ohne Körperaufruf), reicht Fehler weiter und beendet die Sitzung (Ablage leeren, `signedOut`) bei `unauthorized` nur, wenn die Ablage noch dasselbe Token hält und der Status `signedIn` ist (`deleting` und `signingIn` werden nie überschrieben) (A5-T3 bis A5-T6); Sender und Trigger lesen weder die Ablage noch bauen sie einen Client (A5-T14).
- **AC-6:** Given unveränderten Inhalt (gleich bis auf `generatedAt`) / When erneut gesendet werden soll / Then kein Netzverkehr (`unchanged`); nach Inhaltsänderung geht eine Sendung hinaus (A5-T10).
- **AC-7:** Given 400, 413, 415 oder eine andere 4xx außer 401, 409 und 429 / When derselbe Inhalt erneut ansteht / Then wird nicht erneut gesendet, erst nach Inhaltsänderung oder nach dem nächsten Wechsel in den Vordergrund (genau ein Versuch); 409, 429, 5xx, Netzfehler, 2xx außer 204, 3xx und unbekannte Fehler setzen keinen Merker; ein Erfolgs-Merker bleibt beim Wechsel in den Vordergrund bestehen (A5-T11, A5-T12, A5-T15, A5-T16, A5-T22).
- **AC-7a:** Given 401 / When gesendet / Then wird die Sitzung beendet (`signedOut`, Ablage leer), ohne Merker und ohne Nachholen; weitere Auslöser enden als `notSignedIn` ohne Verkehr, bis eine neue Anmeldung erfolgt (A5-T17).
- **AC-8:** Given zwei Sendungen mit verschiedenem Inhalt in derselben Uhrsekunde / When gesendet / Then liegt `generatedAt` der zweiten mindestens eine Sekunde nach dem der ersten (A5-T13).
- **AC-9:** Given jede Protokollzeile von Sender, Trigger **und `AccountState.swift`** / When der Quelltext geprüft wird / Then enthält sie nur feste Fallnamen, Fehlertypen oder Statuscodes als Zahl, nie Inhalt, Token, Adresse oder Fehlertext; der Logtext von `dropSession` ist neutral („session unknown at service“, ohne „delete:“) (A5-T14).
- **AC-10:** Given der Stand nach A5 / When geprüft wird / Then hat A5 kein neues DEBUG-Argument hinzugefügt, und `claudeDebugServiceForUITests` sowie `claudeDebugSessionForUITests` stehen weiter nicht im Release-Binary (`strings` auf das Release-Binary und das Bundle, Beleg `docs/artifacts/feat-292-abschrift-senden/release-strings-check.txt`); der Release-Build für den Simulator baut.
- **AC-11:** Given `project.pbxproj` und der angepasste Strukturtest / When `scripts/test_claude_folder_targets.py` läuft / Then stehen die zwei neuen App-Dateien nur im Ziel `Restock`, die zwei neuen Testdateien nur in `RestockTests`, `MAX_A2_LINES` ist angehoben, das `withSession`-Verbot ist entfernt, die Zeile-1-Prüfung von `AccountState.swift` (`5xx`, `withSession`, „#292“, nicht „erst A5“) bleibt erhalten, und der Test ist grün (A5-T30).
- **AC-12:** Given der Umfang / When gezählt wird / Then höchstens 250 Zeilen App-Code (geschätzt 188), Funktionen höchstens 50 Zeilen; sonst anhalten und die Zahl nennen.
- **AC-13:** Given Vertrag und Doku / When A5 fertig ist / Then steht im Vertrag (Abschnitt „Annahme der Abschrift“, neue Überschrift „Verhalten der App beim Senden der Abschrift“) die Regel der App je Statuscode samt Auslösern, der Regel „Ablehnungs-Merker fällt beim Wechsel in den Vordergrund“ und „401 beendet die Sitzung“; beim selben Nachtrag wird die Artikelzahl im Vertrag auf „rund 1000 bis 1400 Artikel, je nach Textlänge“ vereinheitlicht (bisher „etwa 1400“); `docs/context/projektwissen.md` hat einen Absatz mit Verweis auf diese Spec; in `CLAUDE.md` steht genau ein Satz, die dauerhafte Regel „Das Sitzungs-Token gibt nur `AccountState.withSession` heraus; Sender und Trigger lesen die Ablage nie selbst, und ein Lesefehler der Ablage heißt nie „abgemeldet“ (Verweis `docs/specs/services/claude-abschrift-senden.md`)“; maschinell geprüft durch Greps im Strukturtest (A5-T32).
- **AC-14:** Given Zeile 1 beider neuer App-Dateien / When gelesen / Then nennt sie `loose-ends`, `df675ef` und die Anpassung; Zeile 1 von `AccountState.swift` nennt `5xx`, `withSession` und „#292“ und enthält „ohne withSession (erst A5)“ nicht mehr (ersetzt, nicht angehängt) (A5-T30).
- **AC-15:** Given rund 1000 Artikel / When Laden, `make` und `encode` laufen / Then unter 1 s; der Messwert steht im Testprotokoll und im Beleg (A5-T18).

## Alternativen

- **Entwicklermodus als zweites Tor (Stand der Analyse):** durch die PO-Entscheidung vom 2026-12-07 verworfen; das Senden soll ganz normal über TestFlight verfügbar sein.
- **Eigener Client und `SessionStoring.load()` im Sender (Stand der Analyse vor A2):** verworfen; zwei Besitzer der Sitzung widersprechen dem einen Kontozustand, und 401 würde die Sitzung nirgends beenden.
- **Eigenes DEBUG-Argument `-claudeSessionTokenForUITests` und PlistBuddy-Schalter:** verworfen; die zwei Argumente aus A2 leisten dasselbe ohne neuen Code im Release-Pfad.
- **`withSession` nutzt `storedToken(in:)` und gibt bei Lesefehler `nil` zurück:** verworfen; ein Lesefehler würde zu „abgemeldet“ und verstieße gegen die Projektregel zu -34018.
- **#311 zuerst (Abschrift kürzen, Kennungen eindeutig):** verworfen für diese Runde; der Merker verhindert Wiederholungen, ein zu großer Bestand legt nur nichts ab (im Protokoll sichtbar). #311 bleibt Pflicht vor der Öffnung.
- **Ausdrückliche Sendeaufrufe an den rund 65 `save()`-Stellen** statt `didSave`: sprengt den Umfang und vergisst Stellen.
- **Kürzen bei 413:** Claude sähe stillschweigend eine unvollständige Liste; gehört mit klarer Regel zu #311.
- **Merker über Neustarts (UserDefaults):** ein Senden je App-Start ist billig und heilt Verlust im Dienst.
- **Core-Data-Stringname statt `ModelContext.didSave`:** nein; schlägt A5-T24 fehl, wird angehalten und berichtet.
- **Vergleich über Zeitstempel statt Inhalt:** erkennt Änderungen aus Widget/Siri nicht und ist an Uhrzeit gebunden; verworfen.
- **Ablehnungs-Merker nur bis Inhaltsänderung:** eine zu weit vorgehende Geräteuhr (400) bliebe bis zum Neustart hängen; verworfen zugunsten „bis Vordergrundwechsel“.
- **`ServiceClient.send` für 2xx/3xx anpassen:** würde die geteilten Auth-Wege berühren; die Einordnung im Sender genügt.

Keine frühere ADR wird gekippt.

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine (neue); folgt `docs/adr/0001-claude-verbindung.md` (Abschrift statt direktem iCloud-Zugriff).
- **Rationale:** Der Sender setzt die vorhandenen Nähte (Transport, Kontozustand) fort und legt Verhalten fest, das Vertrag und frühere ADR nicht berührt.

## Nicht im Umfang

Aufträge abholen (A6, #293), Oberfläche für Anmeldung und Anzeige des Stands (A3, #290), Kürzen der Abschrift und eindeutige Kennungen
(#311), Kennungsliste `addedByClaude`, das Einschalten von `RSClaudeEnabled` und das Setzen einer Dienst-Adresse im ausgelieferten
Stand, die Fähigkeit „Mit Apple anmelden“ (B2, #296).

## Offene Grenzen

- **Was „über TestFlight verfügbar“ nach A5 heißt:** A5 baut das Senden ohne Entwicklermodus-Schranke. Anmeldelogik und Kontozustand sind
  seit A2 da, aber ohne Oberfläche (A3). Der ausgelieferte Stand hat `RSClaudeEnabled` weiter auf aus und keine Dienst-Adresse, weil der
  Dienst noch nicht in Betrieb ist (B1/B2), und die Fähigkeit „Mit Apple anmelden“ fehlt bis B2. Wirksam für Tester wird das Senden,
  sobald Dienst-Adresse und Schalter gesetzt sind und eine Anmeldung möglich ist. Das Einschalten des Schalters ist nicht Teil von A5.
- Der Schalter (und der Debug-Weg, der nur im Debug-Build existiert) ist die einzige Sperre für die Bestands-UI-Tests; wer den Schalter
  später einschaltet, braucht für diese Tests einen eigenen Schutz (Folgearbeit bei B1/B2). A5-T31 hält nur fest, dass heute kein UI-Test
  den Debug-Weg benutzt.
- Eine Anmeldung löst selbst keine Sendung aus; gesendet wird beim nächsten Auslöser (Vordergrund, Speichern, Import). A3 kann bei
  Bedarf nach der Anmeldung einen Auslöser setzen.
- Nach 401 ist die Sitzung beendet; die Abschrift liegt dann so alt beim Dienst, bis der Nutzer sich neu anmeldet (A3).
- `AccountState.init` bildet einen Lesefehler beim Start auf `signedOut` ab (A2-Entscheidung, unverändert); A5 ändert das nicht. Erst
  ein Lesefehler nach dem Start führt zu `stopped(.sessionUnreadable)`.
- **Mehrverkehr durch wandernde Fenster:** `make` nutzt `now` auch für das 7-Tage-Fenster von `recentlyCompleted` und für `dueSoon`.
  Fällt ein Artikel aus dem Fenster oder wird ein Nachkauf fällig, ändert sich der Inhalt ohne Datenänderung, und beim nächsten
  Auslöser geht eine weitere Sendung hinaus (nur Mehrverkehr, kein Fehler).
- Änderungen aus Widget und Siri sowie am Banner-Zustand (UserDefaults) lösen im App-Prozess kein `didSave` aus und reisen erst beim nächsten Auslöser.
- Beim App-Start feuern Start und `didBecomeActive`; es entsteht ein zweiter Versuch, der bei unverändertem Inhalt als `unchanged` endet, nach einer Ablehnung dagegen ein zusätzlicher Versuch ist (der Vordergrundwechsel verwirft den Ablehnungs-Merker).
- Bestände über rund 1000 bis 1400 Artikel, je nach Textlänge (413), oder mit doppelten geteilten Läden (400) legen nichts ab, nur das Protokoll zeigt es; #311 ist Pflicht vor der Öffnung (F2). Je Vordergrundwechsel folgt höchstens ein erneuter Versuch.
- Die App kann eine Uhr-400 (Geräteuhr mehr als 15 min vor der Dienstuhr) nicht von einer Inhalts-400 unterscheiden; der Ablehnungs-Merker fällt deshalb beim nächsten Wechsel in den Vordergrund, eine korrigierte Uhr heilt ohne Neustart. Fällt der Vordergrundwechsel in eine laufende Sendung, die dann abgelehnt wird, bleibt der Ablehnungs-Merker bis zum nächsten Wechsel.
- Rechnen und Laden auf dem Hauptthread nach jedem Speichern (entprellt); die Dauer misst A5-T18 mit rund 1000 Artikeln, optimiert wird nicht. Ein Lesefehler der Ablage wird erst nach dem Rechnen sichtbar (das Tor vor dem Laden prüft nur den Status).
- `ModelContext.didSave` ist nur durch A5-T24 im Zielsystem belegt (Apple-Foren widersprüchlich); Rückfall sind Start, Vordergrund und Import.
- Der Merker ist nur im Prozess; Verlust von Daten im Dienst heilt der nächste App-Start.
- `withSession` ist ohne Kopie der Vorlage nach deren Aufrufmuster selbst festgelegt; Unterschiede zur Vorlage im Detail (etwa Behandlung eines parallelen `signOut`) sind ungeprüft.
- Dass Klartext-HTTP zu `127.0.0.1` auch in der laufenden App ohne ATS-Ausnahme läuft, belegt der Durchlauf; der Testlauf aus #289 belegt es für den Test-Host.
- **Verzögerung nach der Schnell-Eingabe (Durchlauf 2026-12-07):** Die Oberfläche fügt den Artikel nur ein (`HomeView`, `context.insert` ohne `save()`); das Speichern kommt erst mit dem automatischen Sichern von SwiftData. Gemessen an drei Artikeln: 15 bis 17 s bis zur Abschrift beim Dienst statt der in Schritt 5 angenommenen rund 3 s. AC-3 nennt keine Frist und ist erfüllt; ein ausdrückliches Speichern der Oberfläche wäre eine Änderung außerhalb von A5.
- **`ClaudeServiceTests.testT14`** wurde entgegen der Scope-Tabelle angepasst (erwartete Dateimenge um die zwei neuen Dateien erweitert); `TranscriptTriggerTests` spült im `setUp` Fremdkontexte früherer Tests aus (Reihenfolge-Unabhängigkeit).
- **AC-15** wurde erst mit #327 (Stichwort-Index der Kategorie-Erkennung) erreicht: vorher 5,96 s, danach 0,270 s; A5 hat an `ClaudeTranscript.make` nichts geändert.
- Nichts auf Hennings Geräten geprüft; Simulator und Rechner sind frei.

## Definition of Done

- [ ] Build grün (Debug und Release für den Simulator)
- [ ] A5-T1 bis A5-T32 grün, Bestandssuite (Unit und UI, A5-T33) grün, `scripts/test_claude_folder_targets.py` grün
- [ ] Durchlauf AC-3 mit Beleg im Repo und an #281 (inklusive Vermerk zum Speicherweg der Oberfläche)
- [ ] Release-Prüfung: `strings` ohne die zwei Debug-Argumente, Datei `release-strings-check.txt` abgelegt
- [ ] Messwert von A5-T18 im Beleg
- [ ] App-Code gezählt (≤ 250), Zahl im PR genannt
- [ ] Vertrag (inkl. Überschrift „Verhalten der App beim Senden der Abschrift“ und vereinheitlichter Artikelzahl), `docs/context/projektwissen.md` und der eine Satz in `CLAUDE.md` ergänzt (A5-T32); Issue #292 kommentiert

## Changelog

- 2026-12-06: Erstfassung (Issue #292, Epic #279 A5).
- 2026-12-06: Überarbeitet nach Prüfung: ATS-Recherche (IP-Form), `startForApp` mit Einspielwerten, Ablehnungs-Merker bis Vordergrundwechsel, Einordnung von 2xx/3xx, Quelltextprüfung der Protokollzeilen, Rechendauer als Unit-Test, Release-Beleg, Zeile-1-Prüfung im Strukturtest.
- 2026-12-06: Zweite Prüfung: 409/429 überall ohne Ablehnungs-Merker, Bestandstests nur mit Datei und Testnamen, Vertrag-Artikelzahl vereinheitlicht, Start-Doppelauslöser als Grenze.
- 2026-12-07: PO-Entscheidung („ich möchte das ganz normal verfügbar haben über TestFlight. Nicht nur über den Entwickler-Modus.“): Entwicklermodus-Tor entfällt; Grenzen zur Verfügbarkeit über TestFlight ergänzt.
- 2026-12-07: Auf Hauptstand mit #289 umgestellt: Sitzung und Client über `AccountState` (`withSession`, 401 beendet die Sitzung, Lesefehler der Ablage nie „abgemeldet“ via `AccountError.sessionUnreadable`), `startForApp(container:account:)`, eigenes DEBUG-Argument und PlistBuddy entfallen (Durchlauf mit den zwei A2-Argumenten), ATS-Beleg aus `live-lauf.txt`, Doku nach `projektwissen.md`, Strukturtest-Anpassungen (Zeilengrenze, `withSession`-Nadel, Zeile 1).
- 2026-12-07: Frische Prüfung eingearbeitet: Tests heißen `A5-T1` bis `A5-T33` / `testA5T<n>_…` (keine Kollision mit den Bestandsnummern); Quelltextprüfung der Logzeilen auch auf `AccountState.swift` (AC-9); Zeile 1 von `AccountState.swift` ersetzt statt angehängt; Abweichung 1 um wandernde Fenster ergänzt; `startForApp` idempotent (A5-T29); `Reason` vollständig; Doku-Greps (A5-T32); Durchlauf mit gleichem Rechner, `curl`-Befehl für die Sitzungsbeendigung und Vermerk zum Speicherweg der Oberfläche; Umsetzungshinweis zu `deleting`/`signingIn`.
- 2026-12-07: Umsetzung: offene Grenzen um Verzögerung nach der Schnell-Eingabe, Anpassung von `testT14`/Trigger-`setUp` und die Abhängigkeit von #327 für AC-15 ergänzt.
