# Kontext: feat-292-abschrift-senden (Issue #292, Epic #279 Schritt A5)

## Auftrag
Die App schickt die Abschrift (Stand der Listen für Claude) von selbst an den Dienst: beim Start, beim Wechsel in den
Vordergrund, nach dem Speichern und nach einem iCloud-Import, entprellt; ohne Sitzung oder mit ausgeschaltetem
Schalter nie. Fehlschläge werden beim nächsten Auslöser nachgeholt und halten die App nie auf. Nur im Entwicklermodus.

## Was schon da ist (main, f55dceb)
- `SmartCart/Claude/ServiceClient.swift` (#288): Naht `HTTPTransport`, `ServiceError`, private Helfer `request`/`bearer`/
  `send(_:success:)`; Wege nur `auth/*`. `ClaudeService.client(info:)` liefert `nil` ohne `RSClaudeEnabled == true`
  und brauchbare `RSServiceURL` (fehlt in Info.plist; `http` nur localhost/127.0.0.1 unter DEBUG).
- `SessionStoring` mit `KeychainSessionStore` und `InMemorySessionStore(token:)`. Kein `AccountState` (kommt mit A2 #289,
  noch nicht auf main); A5 hängt laut Epic nur an A1, A4, D3.
- `ClaudeTranscript.make(stores:items:records:now:…)` und `encode` (#291), `generatedAt` auf Sekunden gerundet.
- Dienst (#283): `POST /app/transcript`, Bearer, `application/json`, höchstens 262144 Byte; 204 angenommen (auch gleich
  alt/älter, dann wirkungslos), 400 Inhalt, 401 Sitzung, 413 zu groß, 415, 5xx. Kein 429, kein Lese-Weg über HTTP;
  Zurücklesen nur über die Tabelle `transcripts` (Spalte `doc`).
- `server/scripts/dev-up.sh`: Wegwerf-Postgres (Homebrew 18) und Dienst auf 127.0.0.1, Sitzung über `dev-fixture.ts`,
  Zustandsdatei mit `DATABASE_URL`, `SERVICE_URL`, `SESSION_TOKEN`.

## Vorlage
henemm/loose-ends, Stand df675ef16f6957574ec8402c60161ffde79875ad: `LooseEnds/Claude/ClaudeSyncTrigger.swift` (178 Zeilen)
und der Sende-Teil von `ClaudeSync.swift` (Z. 56–76, Fehlerabbildung Z. 144–159). Beobachtet
`UIApplication.didBecomeActiveNotification`, `ModelContext.didSave`,
`NSPersistentCloudKitContainer.eventChangedNotification` (nur beendeter, erfolgreicher Import), entprellt 2 s, nie zwei
Sendungen zugleich, „noch einmal senden“ wird gemerkt. Kein Vergleich auf unveränderte Abschrift, kein Umgang mit 413.
Nicht zu übernehmen: Aufträge abholen (`pull`, `wake`, Warteliste) — das ist A6.

## Betroffene Stellen in Restock
- `SmartCartApp.swift`: Container in `init()`, `.task` und `.onChange(of: scenePhase)` im `body`; kein zentraler
  Beobachter für `ModelContext.didSave`. `CloudMirrorMonitor` hat keinen Rückruf, die Vorlage hört selbst mit.
- Entwicklermodus: `UserDefaults.standard`, Schlüssel `developerMode`.
- UI-Tests: kein allgemeines Kennzeichen; ohne `RSClaudeEnabled` entsteht kein Client, also kein Verkehr.
- `Restock.xcodeproj/project.pbxproj` von Hand gepflegt; `scripts/test_claude_folder_targets.py` kennt die Dateien der
  Gruppe `Claude` namentlich (`APP_FILES`, `GROUP_OTHERS`, `TEST_FILES`) und muss mitwachsen.
- Tests: `ServiceClientTests.FakeTransport`, `ClaudeTranscriptTests`; Qualitätstor `scripts/qa-unit-tests.sh`
  (Sperren, Gerät `Restock-Validate-iMac`).

## Vorgaben aus dem Auftrag des Leitstands (2026-12-06, gelten für die ganze Runde)
- Eine Workflow-Runde im Worktree `feat-292-abschrift-senden`; am Issue eingetragen (openspec-claim).
- Pflicht-Durchlauf im Simulator gegen den lokal gestarteten Dienst (`server/scripts/dev-up.sh`, Testmodus ohne
  Apple-Anmeldung, läuft auf diesem iMac ohne Docker, Beleg an #281); Simulator `Restock-Validate-iMac`
  (UDID 9F67DB93-8079-4721-961D-CCB2905564DB), sonst anlegen.
- Vorlage `LooseEnds/Claude/` in henemm/loose-ends; übernommene Dateien nennen in der ersten Zeile Herkunft und
  Anpassung. Kopien der Vorlage samt Tests liegen unter
  `/private/tmp/claude-501/-Users-hem-Developer-Restock/e14ec53f-5775-4145-a5ef-361c604b8266/scratchpad/loose-ends/`.
- ~~Die Funktion bleibt nur im Entwicklermodus sichtbar.~~ Aufgehoben durch den Product Owner am 2026-12-07 („ich
  möchte das ganz normal verfügbar haben über TestFlight. Nicht nur über den Entwickler-Modus.“): kein
  Entwicklermodus-Tor, Schranken sind nur Schalter samt Adresse und Sitzung.
- Höchstens 250 Zeilen App-Code; wird es mehr, die Arbeit unterbrechen und die Zahl melden.
- Je Mac höchstens ein schwerer Lauf: Sperren `/tmp/heavy-build.lock` und `/tmp/loose-ends-testlauf.lock` per `mkdir`,
  belegt heißt warten. Nichts auf Hennings Geräten.
- Versionsverwaltung, Einreichen, Prüfungen abwarten und Übernehmen macht die Sitzung selbst, keine technischen
  Rückfragen an den Product Owner. Am Ende Issue und eigenen Arbeitsbereich schließen.
- Der Auftrag verlangte „in dieser einen Sitzung bleiben“: keine weitere Übergabe an eine neue Sitzung anstoßen,
  `workflow.py context` und `workflow.py chain` nie im selben Befehl rufen.

## Entwurfsgedanken der ersten Sitzung (ungeprüft, Arbeitsstand für die Analyse)
- `ServiceClient.putTranscript(_ body: Data, sessionToken:)`: `app/transcript`, `Content-Type: application/json`,
  Erfolg nur 204; baut auf den privaten Helfern auf.
- Sender (Sende-Teil der Vorlage): Läden, Artikel, Kaufdatensätze aus `container.mainContext` holen,
  `ClaudeTranscript.make`/`encode`, Token aus `SessionStoring.load()` (kein `AccountState`, A2 fehlt); Ausgänge wie
  `ClaudeSync.Ending`. Tore: Client vorhanden (Schalter und Adresse), `developerMode` an, Token vorhanden.
- Unveränderte Abschrift nicht erneut senden: Inhalt ohne `generatedAt` vergleichen, Merker nur im Prozess (jeder
  App-Start sendet einmal). Derselbe Merker beantwortet den 413-Befund: eine endgültig abgelehnte Abschrift (413, 400)
  wird erst wieder gesendet, wenn sich der Inhalt geändert hat; Zustand ins Protokoll (`os.Logger`, nur Fallname).
  Alternative „kürzen, bis es passt“ verworfen: Claude sähe stillschweigend eine unvollständige Liste.
  401, Netzfehler und 5xx setzen den Merker nicht, der nächste Auslöser holt nach.
- Auslöser: Vorlage ohne `pull`, `wake` und Warteliste; hört selbst auf `eventChangedNotification` (beendeter,
  erfolgreicher Import), `CloudMirrorMonitor` bleibt unberührt. Start aus `SmartCartApp` (eine Zeile, z. B. im `.task`).
- Durchlauf: Sitzungs-Token des lokalen Dienstes über ein DEBUG-Launch-Argument (z. B.
  `-claudeSessionTokenForUITests <token>` → `InMemorySessionStore`, lebt nur im Prozess, kein Aufräum-Argument);
  `RSClaudeEnabled`/`RSServiceURL` für den Lauf im gebauten Paket setzen (PlistBuddy) statt in der Quelle, damit der
  ausgelieferte Stand „aus“ bleibt. Beleg: `psql "$DATABASE_URL" -c "select doc from transcripts"`.
- UI-Tests ohne Verkehr: folgt aus `RSClaudeEnabled: false`; als Test festhalten (Zähl-Transport, kein Aufruf).
- Schätzung App-Code: rund 190 Zeilen.

## Risiken und offene Punkte
- Befund am Issue: Schema erlaubt 2000 Artikel, der Dienst 256 KiB; ab etwa 1000–1400 Artikeln 413. A5 legt fest, was
  die App dann tut (nicht endlos erneut senden).
- Sitzung im Durchlauf: ohne A2 gibt es keinen Anmeldeweg in der App; der Durchlauf braucht einen DEBUG-Weg für das
  Sitzungs-Token des lokalen Dienstes und Schalter samt Adresse im gebauten Paket.
- `ModelContext.didSave` war in frühen SwiftData-Ständen unzuverlässig; in der Analyse belegen.
- Scoping: höchstens 250 Zeilen App-Code.

## Analysis

### Type
Feature (keine sichtbare Änderung, daher keine Entwurfsvorschau).

### Recherche
- `ModelContext.didSave`: Apple-Doku beschreibt die Mitteilung nach jedem Speichern eines Kontexts. In den Apple-Foren
  widersprüchliche Berichte: iOS 17 ohne Wirkung (Thread 731378), iOS 18 laut DTS-Ingenieur funktionsfähig, einzelne
  Gegenberichte zu 18.1 und einer 26-Beta. Loose Ends nutzt sie produktiv (df675ef). Folge: ein Test mit echtem
  `save()` belegt sie im Zielsystem; Rückfallebene sind die Auslöser „aktiv“ und „Import“. Kein Ausweichen auf den
  Core-Data-Stringnamen; schlägt der Test fehl, anhalten und berichten.
- Vertrag (`docs/vertrag/claude-verbindung.md`, „Annahme der Abschrift“): Weg, Köpfe, 262144 Byte, Statuscodes; keine
  Ablehnung nennt ihren Grund. Auslöser, Entprellen und das Verhalten der App je Statuscode regelt kein Dokument; das
  legt die Spec zu A5 fest und trägt es im Vertrag nach.

### Affected Files (with changes)
| File | Change Type | Description |
|------|-------------|-------------|
| SmartCart/Claude/ServiceClient.swift | MODIFY | `putTranscript(_:sessionToken:)`: `app/transcript`, Bearer, `application/json`, Erfolg nur 204 (~12 Zeilen) |
| SmartCart/Claude/TranscriptSender.swift | CREATE | Tore zuerst (Client, `developerMode`, Token), dann laden, `make`/`encode`, senden; Merker im Prozess (~70) |
| SmartCart/Claude/TranscriptTrigger.swift | CREATE | Vorlage ohne `pull`/`wake`: aktiv, `didSave`, beendeter erfolgreicher Import; 2 s entprellt, nie zwei zugleich (~70) |
| SmartCart/SmartCartApp.swift | MODIFY | Start im `.task` nach den Migrationen; DEBUG-Argument `-claudeSessionTokenForUITests <token>` (~10) |
| Restock.xcodeproj/project.pbxproj | MODIFY | zwei App-Dateien, zwei Testdateien (nur App- bzw. Testziel, kein Erweiterungsziel) |
| scripts/test_claude_folder_targets.py | MODIFY | `APP_FILES`, `TEST_FILES` |
| RestockTests/ServiceClientTests.swift | MODIFY | neuer Weg, Statusabbildung |
| RestockTests/TranscriptSenderTests.swift | CREATE | Tore (Zähl-Transport: 0 Aufrufe), Merker, 400/413, 401/Netz/5xx |
| RestockTests/TranscriptTriggerTests.swift | CREATE | Entprellen, keine Überlappung, Nachholen, echter `save()` löst aus |
| docs/vertrag/claude-verbindung.md, docs/specs/services/…, CLAUDE.md | MODIFY | Regel der App je Statuscode, Auslöser |

### Scope Assessment
- Files: 4 App-Dateien (2 neu), 3 Testdateien, Projekt, Strukturtest, Doku
- Estimated LoC: rund +165 App-Code (Grenze 250), Tests zusätzlich
- Risk Level: MEDIUM (`didSave` nur durch Test belegbar; Rechnen auf dem Hauptthread nach jedem Speichern)

### Technical Approach
Variante B der Bewertung (ohne Stringnamen-Rückfall):
1. Client-Weg mit Tests.
2. Sender: Ausgänge als Fallnamen (`notConfigured`, `notDeveloper`, `notSignedIn`, `unchanged`, `done`, `rejected`,
   `stopped(…)`); nur der Fallname erreicht `os.Logger`. Merker = kodierter Inhalt ohne `generatedAt`. `done` und
   endgültige Ablehnung (`rejected(400|413|415…)`) setzen ihn; 401, 409/429, Netz und 5xx nicht. Damit höchstens eine
   Sendung je Inhaltsänderung und Prozess, auch bei 413.
3. Trigger: Import-Regel inline (`type == .import`, `succeeded`, `endDate != nil`); `CloudMirrorMonitor` bleibt unberührt.
4. Start im `.task` nach den vier Migrationen (die speichern selbst), vor `resubscribeAll()`.
5. Durchlauf: `dev-up.sh`, `RSClaudeEnabled`/`RSServiceURL` per PlistBuddy im gebauten Paket, Token per DEBUG-Argument,
   Entwicklermodus per Argument-Domain; Artikel anlegen, `select doc from transcripts` als Beleg; einmal die Dauer mit
   großer Liste protokollieren.

### Alternativen
- #311 zuerst (Abschrift kürzen, Kennungen eindeutig): verworfen für diese Runde. A5 kommt ohne aus, weil der Merker
  Wiederholungen verhindert; ohne #311 legt ein Bestand über rund 1000–1400 Artikel oder mit doppelten geteilten Läden
  aber nichts ab (nur im Protokoll sichtbar). #311 bleibt Pflicht vor der Öffnung (F2); am Issue vermerken.
- Ausdrückliche Sendeaufrufe an den rund 65 `save()`-Stellen statt `didSave`: sprengt den Umfang.
- Kürzen bei 413 in A5: verworfen, Claude sähe stillschweigend eine unvollständige Liste; gehört zu #311 mit Regel.
- Merker über Neustarts hinweg (UserDefaults): verworfen, ein Senden je App-Start ist billig und heilt Dienstverlust.

### Dependencies
- Upstream: `ServiceClient`, `SessionStoring`, `ClaudeService.client`, `ClaudeTranscript`, `HabitService`, SwiftData.
- Downstream: A6 (#293) erweitert den Trigger um das Abholen; A2 (#289) ersetzt `SessionStoring.load()` durch den
  Kontozustand; A3 zeigt den Stand.

### Open Questions
- Keine an den Product Owner. Bekannte Grenzen für die Spec: Änderungen aus Widget/Siri und am Banner-Zustand
  (UserDefaults) lösen kein `didSave` im App-Prozess aus und reisen erst beim nächsten Auslöser; ohne A2 gibt es
  außerhalb des DEBUG-Arguments keine Sitzung, die Funktion bleibt bis dahin ohne Wirkung.
