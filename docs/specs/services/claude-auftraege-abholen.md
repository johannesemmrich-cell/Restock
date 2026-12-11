---
entity_id: claude-auftraege-abholen
type: feature
created: 2026-12-07
updated: 2026-12-07
status: draft
workflow: claude-auftraege-abholen
tags: [feature, claude-verbindung, auftraege, abholen, add_items, ledger, issue-293, epic-279]
---

# Claude-Verbindung A6: Aufträge abholen und „Artikel hinzufügen“ ausführen (Issue #293)

## Approval

- [ ] Approved

Kein PO-Entwurf nötig: nichts Sichtbares ändert sich (kein Screen, keine Zeile, kein Sheet, kein Banner, kein Text). Quelle aller
Festlegungen: `docs/context/claude-auftraege-abholen.md` (Abschnitte „Was fehlt“, „Übernommene Entscheidungen aus Loose Ends“,
„Analysis“ mit Entscheidung V2 und den Festlegungen 1 bis 8). Sie sind entschieden und werden hier nur ausformuliert. Bindend ist
der Vertrag `docs/vertrag/claude-verbindung.md` samt `contracts/claude/`. Aufgesetzt auf A5 (#292, Spec
`docs/specs/services/claude-abschrift-senden.md`) und A2 (#289, Spec `docs/specs/services/claude-kontozustand.md`); der Dienst
liegt mit D6 (#286, Spec `docs/specs/services/claude-dienst-auftraege.md`) vor.

PO-Vorgabe vom 2026-12-07 (gilt wie bei A5): kein Entwicklermodus-Tor. Schranken sind nur `RSClaudeEnabled` samt Adresse (sie
entscheiden, ob es einen Kontozustand gibt) und die angemeldete Sitzung.

## Purpose

Die App holt Aufträge, die Claude beim eigenen Dienst abgelegt hat (`POST /app/orders/claim`), führt die Art `add_items` auf dem
Gerät aus wie eine Eingabe der Schnell-Eingabe und meldet je Auftrag genau ein Ergebnis (`POST /app/orders/result`). Jede
Zeile wirkt höchstens einmal, auch bei erneuter Zustellung, zweitem Gerät oder Absturz; von Claude angelegte Artikel sind lokal
gemerkt und erscheinen als `addedByClaude` in der Abschrift. Die fünf anderen Arten (A7, #294) und der Weckruf (A8, #295) sind nicht
Teil dieses Schritts.

## Source

Vorlage ist `henemm/loose-ends`, Stand `df675ef` (Kopien im Scratchpad der Sitzung unter `loose-ends/`: `OrderExecutor.swift`,
`ClaudeSync.swift` (Abholer, `pullOrders`, Fehlerabbildung), `ClaudeSyncTrigger.swift`, `DeviceIdentity.swift`, `ServiceClient.swift`).
Zeile 1 jeder neuen App-Datei nennt Herkunft (`loose-ends`, `df675ef`) und Anpassung. Nicht übernommen: die Arten außer `add_items`,
`wake`, die Geräte-Anmeldung für den Weckruf, die Warteliste, ein Fehlerweg „Aufgabe“. **Neu gegenüber Loose Ends:** das
Zeilen-Ledger (verlangt der Vertrag; Loose Ends hat keines, ein zurückgeholtes `capture` konnte dort doppelt erfassen). Ab #343 gibt es
zusätzlich das Ergebnis-Ledger je Auftrag (`claudeOrderResultLedger`, Spec `claude-auftraege-ergebnis-ledger.md`); das Zeilen-Ledger von
`add_items` bleibt.

**Bezeichnung der Tests:** `A6-T1` bis `A6-T43`; im Swift-Code Funktionsname `testA6T<n>_…` (Teilfälle `testA6T7b_…`), im
Dienst-Test der Titel beginnt mit `A6-T<n>`. Bestandstests werden immer mit Datei und echtem Testnamen genannt (`testT…` in
`ServiceClientTests`/`AccountStateTests`, `testA5T<n>_…` in den A5-Dateien); die Nummern kollidieren nie.

**Zur „Lieferprobe mit fünf Zeilen“ im Issue:** Ein einzelnes Beispiel mit fünf Zeilen gibt es in `contracts/claude/` nicht. Die
Lieferprobe nimmt die beiden gültigen Beispiele `valid/order-add_items-mit-laden.json` (1 Zeile) und `valid/order-add_items.json`
(4 Zeilen), zusammen fünf Zeilen. Kein neues Beispiel, keine Vertragsänderung dafür.

### Schnitt der App-Dateien (fünf, `SmartCartApp.swift` unverändert)

| Datei | Änderung | Inhalt |
|---|---|---|
| `SmartCart/Claude/ServiceClient.swift` | MODIFY | `claimOrder(sessionToken:device:) -> Data?`, `putResult(_:sessionToken:device:)`, Kopf `X-Device`; Zeile 1 nennt #293 |
| `SmartCart/Claude/OrderExecutor.swift` | CREATE | Formprüfung („zweite Wand“), Ergebnistypen, Ausführung `add_items`, Ledger, Kennungsliste |
| `SmartCart/Claude/OrderPuller.swift` | CREATE | Abhol-Lauf (bis 204, höchstens 15, eigene Sperre, Fehlerabbildung), Installations-Kennung |
| `SmartCart/Claude/TranscriptTrigger.swift` | MODIFY | Start und Vordergrund: senden, danach abholen; `startForApp` baut den Abholer; Zeile 1 aktualisiert |
| `SmartCart/Claude/TranscriptSender.swift` | MODIFY | reicht die Kennungsliste als `addedByClaude` an `ClaudeTranscript.make` |

## Dependencies

| Entität | Art | Zweck |
|---|---|---|
| `AccountState`, `AccountState.withSession`, `AccountError.sessionUnreadable`, `SmartCartApp.account` (A2, A5) | Upstream | der eine Kontozustand; Client und Token verlassen ihn nur über `withSession`; 401 beendet die Sitzung |
| `ServiceClient`, `ServiceError`, `HTTPTransport`, `ClaudeService` (A1, A5) | nutzt, erweitert | Wege und Fehlerarten |
| `KeychainSessionStore(operations:service:)`, `KeychainOperations`, `KeychainQuery` (A1) | nutzt | Ablage der Installations-Kennung unter eigenem Dienstnamen (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, nur dieses Gerät) |
| `TranscriptTrigger`, `TranscriptTrigger.startForApp`, `TranscriptSender` (A5) | erweitert | Auslöser und Abschrift |
| `ClaudeTranscript.make(…addedByClaude:…)` (A4) | nutzt | Parameter `addedByClaude: Set<UUID>` existiert, die Liste dahinter fehlte |
| `QuickAddParser.parse`, `AssignmentService.category(for:)`, `AssignmentService.assignDetailed(itemName:to:purchaseRecords:)`, `ShoppingItem(name:category:quantity:quantityAmount:unit:store:otherStores:)` | nutzt | Ausführung wie `HomeView.quickAdd` (Z. 1461 bis 1488) |
| `ReplenishmentItemIdentity.formalKey(_:)` (`HabitService.swift`) | nutzt | Schlüssel der Doppelten-Regel |
| `Store` (`id`, `isActive`, `shareID`), `PurchaseRecord`, `ModelContainer.mainContext`, `FetchDescriptor` | nutzt | Daten |
| `SyncCoordinator.shared.pushInBackground(_ stores: [Store?])` | nutzt | Abgleich geteilter Läden; Test mit `SyncCoordinator.shared.sharedStoreService = SharedStoreService(database: FakeSharedStoreDatabase(…))` wie `SharedStoreSchemaTests` |
| `UserDefaults(suiteName: SharedModelContainer.appGroupID)` | nutzt | Ledger und Kennungsliste (Muster `CheckoffQueue`) |
| Dienst D6 (#286), Vertrag Abschnitte „Aufträge“, „`add_items`“, „Absender“, „Geteilte Läden“, „Zustellung“, „Ergebnis“, „Abholen und Ergebnis“, Schemata `order-v1.schema.json`, `result-v1.schema.json` | Gegenstelle | `POST /app/orders/claim`, `POST /app/orders/result` |
| Dienst D4/D5 (`/mcp`, OAuth-Aussteller `server/src/oauth-provider.ts`) | Gegenstelle des Durchlaufs | echter `tools/call add_items` |
| A7 (#294) | Downstream | die fünf anderen Arten, die vier `lastModified`-Lücken |
| A8 (#295) | Downstream | Weckruf und Geräte-Anmeldung rufen denselben Abholer (deshalb eigene Sperre) |
| A3 (#290) | Downstream | Anmeldung und Anzeige |

## Vertragsänderungen in diesem Schritt

Sie stehen zuerst im Vertrag (Ergänzung, nichts Bestehendes wird in der Bedeutung geändert) und werden von A6-T40 maschinell geprüft.

- **(a) Unter „Zustellung“** kommt der Satz: „Eine App-Version, die eine Art noch nicht ausführt, meldet kein Ergebnis für sie; der
  Auftrag bleibt offen.“ Begründung: `invalid` wäre sachlich falsch und endgültig (der Auftrag ist gültig, die App kann ihn nur noch
  nicht). Der Auftrag bleibt beim Dienst offen, geht nach 10 Minuten erneut hinaus und verfällt nach 7 Tagen (`expired`); A7 führt
  ihn aus. Eine Art außerhalb der sechs verletzt dagegen das Schema und wird `rejected/invalid` gemeldet.
- **(b) Abschnitt „Befund `lastModified`“:** Die Zeile „Lücken, Aufgabe für A6 (vor dem ersten Schreibauftrag zu schließen, mit
  Test):“ lautet künftig „Lücken, Aufgabe für A7 (#294), vor dem ersten Auftrag mit erwartetem Stand zu schließen, mit Test:“.
  Begründung im Text: `add_items` trägt keinen erwarteten Stand und ist deshalb von den Lücken nicht betroffen; A7 baut den
  view-freien Weg „Artikel in Laden verschieben“ für `move_item`, an dem zwei der vier Lücken (Laden ändern, `assign`) hängen. Die
  vier Lücken selbst (`QuickAddTargetViews.assign`, `HomeView.correctQuickAddStore`, `ReceiptScannerView` Fall `.rateOnly`,
  `CommunityPriceService.apply` bei `unitOverride`) bleiben unverändert beschrieben. **Dazu ein Kommentar an Issue #294** mit der
  Aufgabe (die Sitzung schreibt ihn selbst).
- **(c) Neuer Abschnitt „Verhalten der App beim Abholen“** als Unterabschnitt von „Abholen und Ergebnis“, analog zu „Verhalten der
  App beim Senden der Abschrift“: Auslöser und Reihenfolge, Obergrenze, die Tabelle „Antwort → was die App tut“ (siehe „Fehlerverhalten
  des Abholens“), Ledger-Frist (App: 60 Tage, Vertrag: mindestens 30), Doppelte-Regel in Kurzform, „Ein Lesefehler der Ablage beendet
  die Sitzung nie“, „Kein Fehlschlag wird in einer Schleife wiederholt“. Verweis auf diese Spec.

## Lösung

### Client-Wege (`ServiceClient.swift`)

- `claimOrder(sessionToken:device: UUID) async throws -> Data?`: `POST app/orders/claim`, `Authorization: Bearer`, `X-Device: <UUID>`
  (`uuidString`), kein Körper. 200 mit Körper → die Daten; 204 → `nil`. Ein leerer Körper heißt „kein Auftrag“ (der Dienst
  sendet 200 nie ohne Körper; eine Unterscheidung ist über `send` nicht möglich und nicht nötig). Alle anderen Status über die
  vorhandene Abbildung (`unauthorized`, `refused`, `tooManyRequests`, `serverError`, `rejected`).
- `putResult(_ body: Data, sessionToken:device:) async throws`: `POST app/orders/result`, Bearer, `X-Device`, `Content-Type:
  application/json`, Körper unverändert; Erfolg nur 204; 409 ist `refused`.
- `send` und die Auth-Wege bleiben unverändert. Kein Fehler trägt Token, Kennung oder Körper.

### Installations-Kennung

`KeychainSessionStore(service: "com.johannesemmrich.Restock.claude.device")` (eigener Dienstname, nur dieses Gerät, lesbar nach dem
ersten Entsperren, nie synchronisiert, nie dieselbe Ablage wie die Sitzung) hält eine UUID als Text. Sie wird einmal je Durchgang
gelesen, **im Körper des ersten `withSession`** (ohne Sitzung wird sie weder gelesen noch angelegt):

- `load()` liefert eine UUID → sie gilt, nie ersetzt.
- `load()` liefert `nil` (wirklich kein Eintrag) → neue UUID, `save`, danach gilt sie.
- Lesefehler (auch -34018), Schreibfehler oder Daten, die keine UUID sind → der Durchgang endet mit `stopped(.deviceIdentity)`, es
  geht keine Anfrage hinaus, ein kaputter Eintrag wird nie überschrieben. Protokoll nur der Fehlertyp.
- Zwei Durchgänge laufen nie zugleich (eigene Sperre, Hauptakteur); deshalb braucht die Anlage keinen zweiten Lesevorgang wie in
  Loose Ends. A8 liest dieselbe Kennung.

### Formprüfung („zweite Wand“, `OrderExecutor.swift`)

Der Dienst prüft die Form schon; die App prüft sie ein zweites Mal, weil `Codable` unbekannte Schlüssel verschluckt. Geprüft wird mit
`JSONSerialization`:

1. Der Körper ist ein JSON-Objekt, `id` ist eine UUID in der Schreibweise des Schemas (Großbuchstaben).
2. `version` ist 1, `kind` ist eine der sechs Arten.
3. Nur die Schlüssel der Art kommen vor; kein unbekannter Schlüssel.
4. `add_items`: `lines` hat 1 bis 50 Einträge, jeder genau `id` (UUID, Großbuchstaben) und `text` (1 bis 200 Zeichen, nicht nur
   Leerraum), keine Zeilenkennung doppelt; `storeID` (optional) ist eine UUID.

Ausgang der Prüfung, bevor irgendetwas ausgeführt wird:

| Befund | Ausgang |
|---|---|
| Form gültig, Art `add_items` | wird ausgeführt |
| Kennung lesbar, `version` 1, Art eine der fünf anderen (`check_off`, `uncheck`, `update_item`, `move_item`, `withdraw_item`) | **noch nicht ausführbar**: nichts melden, nichts ändern, der Durchgang läuft weiter. In A6 entscheiden bei diesen Arten allein Kennung, `version` und `kind`; ihre Schlüssel prüft erst A7 (ein Zusatzschlüssel an einem `check_off` wird also in A6 nicht gemeldet, sondern bleibt offen) |
| Auftragskennung lesbar, aber Form verletzt (auch Art außerhalb der sechs, falsche Version, Zusatzschlüssel) | `rejected/invalid` melden, nichts ausführen |
| Auftragskennung nicht lesbar (kein JSON-Objekt, `id` fehlt oder keine UUID) | nichts melden, der Durchgang endet mit `stopped(.unreadableOrder)` |

Der Dienst gibt einen unlesbaren Auftrag nie aus; der Fall ist eine zweite Wand. Käme er vor, würde er den Durchgang bei jedem
Abholen beenden, bis er nach 7 Tagen verfällt (hingenommen, Protokoll zeigt den Fall).

### Ausführung `add_items` (`OrderExecutor.swift`)

Synchron auf dem Hauptakteur über `container.mainContext`, **kein `await` zwischen Prüfen und Speichern**. Reihenfolge:

1. **Ledger:** Sind alle Zeilenkennungen des Auftrags im Ledger bekannt, liefert die App das gemerkte Ergebnis (Zeilen in der
   Reihenfolge des Auftrags), prüft den Laden nicht, legt nichts an. Ist nur ein Teil bekannt, läuft der Auftrag normal weiter und
   die bekannten Zeilen liefern ihr gemerktes Ergebnis, ohne etwas anzulegen (Randfall bei wiederverwendeten Zeilenkennungen oder
   abgelaufenen Einträgen; fehlt dann der Laden, wird der ganze Auftrag `missing`, auch wenn eine bekannte Zeile früher angelegt
   wurde: hingenommen).
2. **Laden:** Mit `storeID` muss es einen aktiven Laden dieser Kennung geben; sonst ist der Auftrag `rejected/missing`, das Gerät
   bleibt unverändert, ins Ledger kommt nichts.
3. **Je neue Zeile** in der Reihenfolge des Auftrags: `QuickAddParser.parse(text)`. Bleibt kein Name, ist die Zeile `invalid`
   (ohne `itemID`, ohne `storeID`), die anderen laufen weiter. Sonst Ziel: mit `storeID` dieser Laden, ohne
   `AssignmentService.assignDetailed(itemName:to: aktive Läden, purchaseRecords:)` (kein Laden gefunden heißt Artikel ohne Laden).
   Kategorie über `AssignmentService.category(for:)`.
4. **Doppelte:** siehe „Doppelte-Regel“. Ein Doppel meldet `duplicate`, sonst entsteht `ShoppingItem(name:category:quantity:quantityAmount:
   unit:store:otherStores:)` wie in `HomeView.quickAdd` (`otherStores` = aktive Läden) und wird eingefügt (`added`).
5. **Ein Speichern** (`context.save()`). Scheitert es: `context.rollback()`, **nichts melden**, der Durchgang endet mit
   `stopped(.executionFailed)`, Ledger und Kennungsliste bleiben unberührt; der Auftrag kommt nach 10 Minuten wieder.
6. **Nach dem Speichern** in dieser Reihenfolge: Kennungsliste (Artikelkennungen der Zeilen `added`), Ledger (alle Zeilen dieses
   Auftrags mit Ergebnis und Datum, auch `invalid` und `duplicate`), dann `SyncCoordinator.shared.pushInBackground` einmal mit den
   Läden, die neue Artikel bekamen (geteilte Läden reisen darüber; ohne neuen Artikel kein Abgleich).
7. Das Ergebnis ist `done` mit `lines` (je `lineID`, `outcome` und bei `added`/`duplicate` `itemID` und, wenn der Artikel in einem
   Laden steht, `storeID`); kodiert mit sortierten Schlüsseln, UUIDs in Großbuchstaben, nach `result-v1.schema.json`.

Kein Mengenvorschlag aus der Kaufhistorie, keine Preise von Claude (der Preis entsteht in `ShoppingItem.init` wie bei der
Schnell-Eingabe), keine Korrektur-Merkung in `StoreAssignmentOverrideService`, kein Hinweis-Banner, keine Haptik, keine
Widget-Aktualisierung über das hinaus, was die Schnell-Eingabe tut (beim Wechsel in den Hintergrund). `addedBy` trägt den Namen des
Nutzers wie bei einer Eingabe in der App (Vertrag „Absender“). Die Speicher-Naht ist ein Parameter (`save: (ModelContext) throws ->
Void`, Vorgabe `{ try $0.save() }`), damit Tests ein Scheitern erzeugen können.

### Doppelte-Regel

- **Schlüssel:** Ziel-Laden (`Store.id` oder „kein Laden“) plus `ReplenishmentItemIdentity.formalKey(parsed.name)` (Groß-/Kleinschreibung,
  Leerraum, Satzzeichen an den Rändern; nie unscharf: „Tomate“ und „Tomaten“ sind verschieden).
- **Vergleichsmenge:** alle offenen Artikel (`isCompleted == false`) im Ziel-Laden; ohne Laden bilden die offenen Artikel ohne Laden
  eine eigene Gruppe. Abgehakte Artikel zählen nicht; ein gleichnamiger Artikel in einem anderen Laden ist kein Doppel.
- **Im selben Auftrag:** Die Vergleichsmenge ist ein eigenes Wörterbuch (Schlüssel → Artikelkennung), gefüllt aus den vorhandenen
  offenen Artikeln und erweitert um jeden in diesem Auftrag neu angelegten; so meldet die zweite gleiche Zeile `duplicate` auf die
  erste (deren `itemID`).
- `duplicate` trägt die `itemID` des vorhandenen Artikels und, wenn er in einem Laden steht, dessen `storeID`.

### Ledger und Kennungsliste (App-Gruppe)

- **Ort:** `UserDefaults(suiteName: SharedModelContainer.appGroupID)`, Schlüssel `claudeOrderLineLedger` (JSON: Zeilenkennung → Ergebnis
  der Zeile samt Datum) und `claudeAddedItemIDs` (Liste der Artikelkennungen, ohne Verfall). Kein SwiftData-Feld, kein CloudKit.
- **Frist:** Ein Ledger-Eintrag gilt 60 Tage (Vertrag: mindestens 30). Beim Schreiben werden Einträge, die älter sind, entfernt.
- **Ergebnis-Ledger (#343):** Daneben merkt sich die App je Auftragskennung das gemeldete Ergebnis unter `claudeOrderResultLedger`
  (Spec `claude-auftraege-ergebnis-ledger.md`); die Absturz-Tabelle und A6-T17, A6-T18, A6-T20 bleiben gültig.
- **Konto (#347):** Die Kennungsliste gehört zu einem Konto (Merkmal `claudeAddedItemsOwner`). Was Abmelden, Löschen und Kontowechsel mit
  Liste und Ledgern tun, steht in der Spec `claude-kontowechsel-restzustand.md`.
- **Schreibzeitpunkt nach dem Speichern, mit dieser Absturz-Tabelle:**

| Absturz zwischen | Folge bei der Wiederholung (Zustellung nach 10 Minuten) |
|---|---|
| vor dem Speichern | nichts ist angelegt; der Auftrag wird vollständig ausgeführt |
| Speichern und Kennungsliste | Artikel stehen da; die Zeilen melden `duplicate` auf die eigenen Artikel; `addedByClaude` fehlt dauerhaft für sie (hingenommen, im Code benannt) |
| Kennungsliste und Ledger | Zeilen melden `duplicate` auf die eigenen Artikel (statt `added`); `addedByClaude` stimmt |
| Ledger und Melden | die Wiederholung liefert das gemerkte Ergebnis (`added`), nichts wird angelegt |

Umgekehrt (Ledger vor dem Speichern) würde Claude „hinzugefügt“ erfahren, ohne dass es den Artikel gibt; deshalb nach dem Speichern.
Die Reihenfolge Kennungsliste vor Ledger ist die Schärfung gegenüber der Analyse: Sie verkleinert das schlechteste Fenster. Ein
Verlust des Abgleichs (`pushInBackground`) nach dem Speichern ist kein neuer Fall (wie bei der Schnell-Eingabe).

### Abhol-Lauf (`OrderPuller.swift`)

`@MainActor final class OrderPuller` mit `init(account: AccountState, execute: @escaping @MainActor (Data) -> Execution, device:
@escaping () throws -> UUID)` (die echte Ausführung und die Kennung werden als Closures eingespeist; so ist der Lauf ohne echte
Ausführung testbar) und `func pull() async -> Ending`. `Execution` ist `.report(Data)` (kodiertes Ergebnis), `.skip` (noch nicht
ausführbare Art), `.stopped(Reason)` (unlesbare Kennung, Speichern gescheitert).

Ablauf: Tor `account.status == .signedIn`, sonst `notSignedIn`. Ist schon ein Durchgang aktiv, `busy` (eigene Sperre, unabhängig vom
`sending` des Triggers, weil A8 den Abholer vom Weckruf aus ruft; sie fällt in jedem Ausgang). Dann höchstens **15** Wiederholungen
von: abholen (`withSession`, im ersten Körper die Kennung lesen) → ausführen → melden (`withSession`) → nächster Auftrag. Bei 204
`done`, nach dem fünfzehnten Auftrag `limitReached` (der Rest folgt beim nächsten Anlass, nie in einer Schleife).

`Ending`: `notSignedIn`, `busy`, `done`, `limitReached`, `stopped(Reason)`. `Reason`: `unauthorized`, `tooManyRequests`,
`serverError`, `unavailable`, `serviceError`, `cancelled`, `deviceIdentity`, `sessionUnreadable`, `unreadableOrder`,
`executionFailed`. Nur der Fallname (und optional ein Statuscode als Zahl) geht an `os.Logger` (Kategorie `claude-orders`), nie
Auftragsinhalt, Zeilentext, Artikelname, Token, Adresse, Kennung oder Fehlertext.

### Fehlerverhalten des Abholens

| Antwort / Lage | Ausgang | Was die App tut |
|---|---|---|
| `claim` 200 mit Auftrag | weiter | ausführen, melden, nächsten abholen |
| `claim` 204 | `done` | Durchgang beendet |
| 401 (abholen oder melden) | `stopped(.unauthorized)` | `withSession` beendet die Sitzung (`signedOut`, Ablage leer); nichts wird nachgeholt; weitere Anlässe enden als `notSignedIn` |
| `result` 409 | weiter | Ergebnis fallen lassen (Auftrag gehört einem anderen Gerät oder ist unbekannt), die lokale Änderung und das Ledger bleiben, weiter abholen |
| `claim` 409 (vom Dienst nicht vorgesehen) | `stopped(.serviceError)` | Durchgang endet |
| 429 | `stopped(.tooManyRequests)` | Durchgang endet; keine Wiederholung, der nächste Anlass kommt von außen |
| 5xx (500, 503 …) | `stopped(.serverError)` | Durchgang endet |
| Netzfehler, Zeitüberschreitung | `stopped(.unavailable)` | Durchgang endet; geschah das beim Melden, bleibt der Auftrag ausgeführt (Ledger), die Wiederholung liefert dasselbe Ergebnis |
| andere 4xx (z. B. 400, 413, 415), 2xx außer 200/204, 3xx, unlesbare Antwort, unbekannter Fehler | `stopped(.serviceError)` | Durchgang endet |
| Auftragskennung nicht lesbar | `stopped(.unreadableOrder)` | nichts melden, Durchgang endet |
| Auftrag mit lesbarer Kennung, Form verletzt (auch Art außerhalb der sechs) | weiter | `rejected/invalid` melden |
| Art eine der fünf anderen (A7) | weiter | nichts melden, nichts ändern; Auftrag bleibt beim Dienst offen; zählt zur Obergrenze |
| Speichern scheitert | `stopped(.executionFailed)` | zurückrollen, nichts melden, Durchgang endet |
| Kennung des Geräts unlesbar | `stopped(.deviceIdentity)` | keine Anfrage |
| Lesefehler der Sitzungsablage | `stopped(.sessionUnreadable)` | Status bleibt `signedIn`, nie „abgemeldet“ |
| Status nicht `signedIn`, Token wirklich fehlend | `notSignedIn` | nichts gesendet, nichts gelesen (auch die Kennung nicht) |
| Abbruch (`CancellationError`) | `stopped(.cancelled)` | nichts |
| 15 Aufträge erreicht | `limitReached` | Durchgang endet, Rest folgt später |
| zweiter Aufruf während eines Durchgangs | `busy` | keine Anfrage |

### Auslöser (`TranscriptTrigger.swift`)

`TranscriptTrigger.init` bekommt `pull: @escaping () async -> Void = {}` (Vorgabe leer, die A5-Tests bleiben gültig). Der Trigger
kennt weiter nur Aktionen, weder Netz noch Daten.

- **Start und Vordergrund:** erst `send()`, danach `pull()`, nacheinander in derselben Aufgabe. `sending` bleibt bis nach dem
  Abholen gesetzt, damit nie zwei Läufe zugleich laufen.
- **Speichern und Import:** nur senden, **nie abholen**. Das Ausführen eines Auftrags speichert selbst; das löst über `didSave`
  genau eine weitere Sendung aus (die Abschrift mit den neuen Artikeln und `addedByClaude`), aber kein weiteres Abholen: keine Schleife.
- **Auslöser während eines Laufs:** wird nur gemerkt. Danach folgt genau eine weitere Runde, sofort und ohne Entprellung; sie holt nur
  dann ab, wenn der gemerkte Auslöser Start oder Vordergrund war, sonst sendet sie nur.
- `startForApp(container:account:)` bleibt idempotent und gibt ohne Kontozustand `nil`. Mit Kontozustand baut es zusätzlich
  `OrderPuller(account:execute:device:)` mit `OrderExecutor` (Container, Uhr, Kalender, App-Gruppen-Defaults) und
  `pull: { _ = await puller.pull() }`. `SmartCartApp.swift` bleibt unverändert.
- `TranscriptSender` liest die Kennungsliste bei jeder Sendung und gibt sie als `addedByClaude` an `ClaudeTranscript.make`; eine
  Änderung der Liste ändert den Vergleichsinhalt und führt so zu einer Sendung.

### Dienst-Testmodus (kein App-Code)

Ein echter `tools/call add_items` an `/mcp` verlangt ein Claude-Token (OAuth); `server/scripts/dev-up.sh` entfernt heute die
OAuth-Schlüssel und stellt nur eine App-Sitzung aus. Ergänzung nur für den Testmodus:

- `server/scripts/dev-up.sh` erzeugt die zwei Schlüssel frisch (Cookie-Schlüssel mit mindestens 32 Zeichen, ES256-JWK
  `P-256` mit `d`, per `node:crypto`) und gibt sie nur dem Dienstprozess (`OAUTH_COOKIE_KEYS`, `OAUTH_SIGNING_JWK`) und dem Fixture,
  statt sie zu entfernen. Sie liegen nie in der Zustandsdatei, im Repo oder in der Ausgabe.
- `server/scripts/dev-fixture.ts` stellt für das Testkonto ein Zugriffs-Token für `/mcp` aus (Ressource `<PUBLIC_URL>/mcp`, Bereich
  `restock`, Client wie `anmeldung.test.ts`) und gibt es als `MCP_TOKEN=…` aus; `dev-up.sh` schreibt es in die Zustandsdatei
  (Rechte 600), neben `SESSION_TOKEN`. Weg: das Fixture baut den Aussteller wie der Dienst (`createProvider` mit denselben Schlüsseln,
  ohne HTTP-Server) und speichert ein `AccessToken` über dessen Ablage; kein Weg über Anmeldung im Browser.
- Es ändert sich kein Produktionsweg: Das Fixture bleibt hinter denselben Sperren (Loopback, kein `NODE_ENV=production`), liegt nicht im
  Image, und `src/` importiert nichts daraus (`server/test/testmodus.test.ts` prüft das und bleibt grün).
- **Rückfall, falls das Ausstellen ohne laufenden Aussteller nicht geht** (Bibliothek verlangt einen Request-Kontext): der Eintrag
  wird direkt über die Datenbank-Ablage (`PgAdapter.upsert`) im Format der Bibliothek geschrieben. Das ist dann eine **dokumentierte
  Abweichung** mit Begründung in dieser Spec (Changelog) und im Beleg, nicht stillschweigend. Scheitern beide Wege, hält die Sitzung an
  und meldet es.
- Die Dienst-Tests (`server/scripts/test-local.sh` auf dem Mac) laufen vollständig mit und bleiben grün.

## Scope

### Affected Files

| Datei | Änderung | Umfang App-Code |
|---|---|---|
| `SmartCart/Claude/ServiceClient.swift` | MODIFY | +24 |
| `SmartCart/Claude/OrderExecutor.swift` | CREATE | ~130 |
| `SmartCart/Claude/OrderPuller.swift` | CREATE | ~80 |
| `SmartCart/Claude/TranscriptTrigger.swift` | MODIFY | +14 |
| `SmartCart/Claude/TranscriptSender.swift` | MODIFY | +2 |
| `Restock.xcodeproj/project.pbxproj` | MODIFY | 2 App-Dateien nur im Ziel `Restock`, 2 Testdateien nur in `RestockTests` (PBXBuildFile, PBXFileReference, PBXGroup, PBXSourcesBuildPhase) |
| `scripts/test_claude_folder_targets.py` | MODIFY | `A6_APP_FILES`, `TEST_FILES`, Zeile-1-Prüfungen, Doku-Greps |
| `RestockTests/OrderExecutorTests.swift`, `OrderPullerTests.swift` | CREATE | Tests |
| `RestockTests/ServiceClientTests.swift`, `TranscriptTriggerTests.swift` | MODIFY | neue Wege; A5-Tests nach Pfad zählen (siehe Side-Effects) |
| `docs/vertrag/claude-verbindung.md` | MODIFY | Vertragsänderungen (a) bis (c) |
| `docs/context/projektwissen.md` | MODIFY | ein Absatz mit Verweis auf diese Spec |
| `server/scripts/dev-up.sh`, `server/scripts/dev-fixture.ts`, `server/test/testmodus.test.ts` | MODIFY | Dienst-Testmodus |
| `docs/artifacts/claude-auftraege-abholen/` | CREATE | Durchlauf-Beleg: Protokoll, Belegbilder |

### Estimated Changes

- Dateien: 5 App-Dateien (Grenze 4 bis 5), dazu Tests, Projektdatei, Skripte, Doku.
- Zeilen App-Code: geschätzt **250** (24 + 130 + 80 + 14 + 2), die Grenze ist 250, die Schätzung liegt also auf der Grenze. Gezählt wird
  mit `git diff --numstat origin/main -- SmartCart/` (nur App-Code; Testcode zählt nicht). Die Änderungen der Zeile 1 in `ServiceClient`,
  `TranscriptTrigger` und `TranscriptSender` zählen mit. **Wird die Grenze überschritten, hält die Sitzung an und meldet die Zahl**;
  der vorbereitete Rückfall ist Schnitt V3 (A6a Abholen und Melden, A6b Ausführung und Ledger). Funktionen höchstens 50 Zeilen.
- Tests: 43 (42 automatisiert, einer als Bestandsnachweis); `RestockTests` zählen nicht zur Grenze, werden aber voll geprüft.

## Side-Effects

- **Geändert:** `ServiceClient.swift`, `TranscriptTrigger.swift`, `TranscriptSender.swift` (Zeile 1 und Verhalten), `project.pbxproj`,
  `scripts/test_claude_folder_targets.py`, `ServiceClientTests.swift`, `TranscriptTriggerTests.swift`, Vertrag, `projektwissen.md`,
  `dev-up.sh`, `dev-fixture.ts`, `testmodus.test.ts`. **Neu:** `OrderExecutor.swift`, `OrderPuller.swift`, `OrderExecutorTests.swift`,
  `OrderPullerTests.swift`, Beleg unter `docs/artifacts/claude-auftraege-abholen/`.
- **Neuer Schlüsselbund-Eintrag:** die Installations-Kennung, Dienstname `com.johannesemmrich.Restock.claude.device`, nur dieses Gerät
  (`ThisDeviceOnly`), lesbar nach dem ersten Entsperren, nie synchronisiert; angelegt erst beim ersten Durchgang mit Sitzung.
- **Neue Schlüssel der App-Gruppen-UserDefaults:** `claudeOrderLineLedger` (60 Tage) und `claudeAddedItemIDs`. Keine neuen `@AppStorage`-Schlüssel
  der App, keine Änderung an bestehenden Schlüsseln.
- **Keine neue Berechtigung**, keine Änderung an `Info.plist`, Entitlements, `PrivacyInfo.xcprivacy`. Kein neues `@Model`, kein neues
  Feld an einem gespiegelten Typ (`MirroredSchemaSnapshotTests` unverändert grün), **kein CloudKit-Schema-Schritt**. Keine Audio- oder
  Textdateien, keine neuen Texte (`String(localized:)` entfällt, nichts Sichtbares).
- **Kein neues DEBUG-Launch-Argument**; der Durchlauf nutzt die zwei vorhandenen aus A2 (`-claudeDebugServiceForUITests`,
  `-claudeDebugSessionForUITests`).
- **Bestehende A5-Tests ändern sich in ihrer Zählung:** Mit angemeldetem Kontozustand folgt auf die Sendung jetzt ein `claim`. `testA5T28_…`
  und `testA5T29_…` in `TranscriptTriggerTests.swift` zählen deshalb nur noch Aufrufe an `app/transcript` (der Zähl-Transport antwortet
  auf `claim` mit 204); `testA5T27_…` (nicht angemeldet) bleibt bei 0 Aufrufen insgesamt.
- Ein Auftrag, der im Vordergrund ausgeführt wird, lädt das Widget wie die Schnell-Eingabe erst beim Wechsel in den Hintergrund neu.
- Die Verbindung bleibt im ausgelieferten Stand aus (`RSClaudeEnabled` Standard `false`, keine Adresse); A6 schaltet nichts ein.

## Implementation Details

Die Ausführung bleibt ein zustandsloser Namensraum (`enum OrderExecutor`) mit statischen Funktionen; der Abholer bekommt sie als Closure,
nicht als Typ (Muster Loose Ends). Eingespeist werden Container, Uhr (`now`), Kalender, `UserDefaults` und die Speicher-Naht, damit alle
Tests ohne App-Gruppe und ohne CloudKit laufen (In-Memory-Container immer mit `cloudKitDatabase: .none`). Der Hauptkontext ist der
einzige Ort, an dem geschrieben wird; es gibt keinen zweiten `ModelContext`, damit Ansicht und Auftrag denselben Stand sehen und `didSave`
des Hauptkontexts die neue Abschrift anstößt. Texte gehen nie ins Protokoll. Die Reihenfolge der Tests unter „Test Plan“ ist die
Reihenfolge der Umsetzung (TDD): A6-T1 ist der erste rote Test.

## Test Plan

### Automated Tests (TDD RED)

Alle Swift-Tests laufen im Unit-Job (`scripts/qa-unit-tests.sh`); Beispiele werden je Testklasse über `#filePath` aus
`contracts/claude/` gelesen. Neue Testdateien kommen in `RestockTests/` und `Restock.xcodeproj` (nur Ziel `RestockTests`).

`RestockTests/OrderPullerTests.swift` (Fake-Transport mit Antworten samt Körper, `AccountState` mit `InMemorySessionStore`):

- [ ] A6-T1 (Lieferprobe, erster roter Test): GIVEN die Läden und Kaufdatensätze, die jede Zeile eindeutig zuordnen, und die beiden gültigen Beispiele `order-add_items-mit-laden.json` und `order-add_items.json` als zwei Aufträge am Fake-Dienst WHEN `pull()` THEN stehen die fünf Artikel mit Menge und Einheit im richtigen Laden, je Auftrag wurde ein Ergebnis `done` gemeldet (zwei `result`-Aufrufe, Körper gegen `result-v1.schema.json`-Form geprüft), das Ende ist `done` nach dem dritten `claim` (204).
- [ ] A6-T6 (Installations-Kennung): GIVEN leere Kennungs-Ablage (Fake-`KeychainOperations`) WHEN zwei Durchgänge THEN wird genau einmal eine UUID angelegt (`ThisDeviceOnly`, `AfterFirstUnlock`, Dienstname `….claude.device`, nicht der der Sitzung), beide `claim` tragen dieselbe `X-Device`; GIVEN ein Eintrag, der keine UUID ist WHEN Durchgang THEN `stopped(.deviceIdentity)`, keine Anfrage, der Eintrag unverändert; Lesefehler (-34018) und Schreibfehler ebenso.
- [ ] A6-T23 (401): GIVEN `claim` 401 WHEN `pull()` THEN `stopped(.unauthorized)`, Status `signedOut`, Ablage leer, kein weiterer Aufruf; GIVEN 401 erst beim Melden THEN dasselbe, das Ledger bleibt; weitere `pull()` enden als `notSignedIn` ohne Verkehr.
- [ ] A6-T24 (409 beim Melden): GIVEN `result` 409 für den ersten von drei Aufträgen WHEN `pull()` THEN Ergebnis fallen gelassen, der Artikel bleibt angelegt, das Ledger behält die Zeilen, der zweite und dritte Auftrag werden abgeholt und gemeldet, Ende `done`.
- [ ] A6-T25 (429): GIVEN `claim` 429 bzw. `result` 429 WHEN `pull()` THEN `stopped(.tooManyRequests)`, genau ein Aufruf nach dem 429, keine Wiederholung.
- [ ] A6-T26 (5xx und Netz): GIVEN 500, 503 und `URLError` (je bei `claim` und bei `result`) WHEN `pull()` THEN `stopped(.serverError)` bzw. `stopped(.unavailable)`, kein weiterer Aufruf; GIVEN der Fehler beim Melden und danach derselbe Auftrag noch einmal ausgegeben THEN liefert die Wiederholung dasselbe Ergebnis aus dem Ledger, kein zweiter Artikel.
- [ ] A6-T27 (sonstige): GIVEN `claim` 409, 400, 415, 302, ein unbekannter Fehler (ein 200 mit leerem Körper gilt nach „Client-Wege“ als „kein Auftrag“, ein 200 mit unlesbarem Körper ist A6-T8) WHEN `pull()` THEN je `stopped(.serviceError)`, kein weiterer Aufruf; `result` 400 ebenso.
- [ ] A6-T28 (Kennung unlesbar, Ablauf): GIVEN die Kennung ist nicht lesbar WHEN `pull()` THEN keine Anfrage jeder Art; GIVEN beim nächsten `pull()` lesbar THEN geht der `claim` hinaus.
- [ ] A6-T29 (Obergrenze 15): GIVEN 20 bereite Aufträge WHEN `pull()` THEN genau 15 Ergebnisse und `limitReached`, kein 16. `claim`; der nächste `pull()` holt die übrigen fünf und endet mit `done`.
- [ ] A6-T30 (Sperre): GIVEN ein Durchgang wartet auf eine Antwort WHEN ein zweiter `pull()` kommt THEN `busy` ohne Anfrage; nach dem Ende des ersten (auch nach einem Fehler) läuft ein weiterer wieder.
- [ ] A6-T31 (ohne Sitzung): GIVEN Status `signedOut`, `signingIn`, `deleting`, `notAllowed`, `retryLater` WHEN `pull()` THEN `notSignedIn`, 0 Aufrufe, die Kennungs-Ablage wurde nicht berührt; GIVEN `signedIn` und Lesefehler der Sitzungsablage THEN `stopped(.sessionUnreadable)`, Status bleibt `signedIn`; GIVEN die Ablage wurde geleert THEN `notSignedIn` und `signedOut`.
- [ ] A6-T32 (noch nicht ausführbare Art): GIVEN die fünf gültigen Beispiele der anderen Arten (`order-check_off.json`, `order-uncheck.json`, `order-update_item.json`, `order-move_item.json`, `order-withdraw_item.json`) und danach ein `add_items` WHEN `pull()` THEN wird für die fünf kein `result` gesendet, nichts verändert, der `add_items` wird ausgeführt und gemeldet; die fünf zählen zur Obergrenze; GIVEN `order-create_store.json` (Art außerhalb der sechs) THEN `rejected/invalid` gemeldet.
- [ ] A6-T37 (echter Startweg, Kette): GIVEN `TranscriptTrigger.startForApp(container:account:)` mit angemeldetem Kontozustand (Zähl-Transport, ein Auftrag `add_items`, ein Artikel im Container) WHEN gestartet THEN gehen die Aufrufe in der Reihenfolge `app/transcript`, `app/orders/claim`, `app/orders/result`, `app/orders/claim` (204), danach eine zweite `app/transcript` hinaus, deren Körper den neuen Artikel mit `addedByClaude: true` und den vorhandenen mit `false` enthält; `stop()` räumt auf. Die angepassten `testA5T27_…` bis `testA5T29_…` (Zählung nach Pfad) bleiben grün.
- [ ] A6-T38 (Quelltextprüfung, AC-16/AC-15/AC-17): GIVEN `OrderExecutor.swift` und `OrderPuller.swift` WHEN durchsucht THEN nutzt jede Protokollzeile (`logger.`) nur feste Fallnamen, Fehlertypen oder Statuscodes als Zahl; `developerMode`, `CommandLine`, `launchArguments`, `@Model`, `ServiceClient(` (Client bauen) und `KeychainQuery.service` (Sitzungs-Dienstname) kommen nicht vor; die Sitzungsablage wird nicht gelesen (kein `SessionStoring` außer der Kennungs-Ablage mit eigenem Dienstnamen).

`RestockTests/ServiceClientTests.swift` (erweitert, `FakeTransport`):

- [ ] A6-T2 (`claimOrder`): GIVEN `claimOrder` WHEN Request geprüft THEN `POST`, Pfad `app/orders/claim`, `Authorization: Bearer <token>`, `X-Device: <UUID>`, kein Körper; 200 mit Körper liefert die Daten unverändert, 204 liefert `nil`.
- [ ] A6-T3 (`claimOrder`, Fehler): GIVEN 401, 409, 429, 400, 500, 503 und `URLError` WHEN `claimOrder` THEN `unauthorized`, `refused`, `tooManyRequests`, `rejected(400)`, `serverError(500)`, `serverError(503)`, `unavailable`; kein Fehler trägt Token oder Kennung.
- [ ] A6-T4 (`putResult`): GIVEN `putResult` WHEN Request geprüft THEN `POST`, Pfad `app/orders/result`, Bearer, `X-Device`, `Content-Type: application/json`, Körper unverändert; 204 ist Erfolg.
- [ ] A6-T5 (`putResult`, Fehler): GIVEN 409, 401, 429, 400, 413, 415, 500 und `URLError` WHEN `putResult` THEN `refused`, `unauthorized`, `tooManyRequests`, `rejected(400)`, `rejected(413)`, `rejected(415)`, `serverError(500)`, `unavailable`; 200 und 302 sind `rejected(200)` bzw. `rejected(302)`.

`RestockTests/OrderExecutorTests.swift` (In-Memory-Container mit `cloudKitDatabase: .none`, eigene `UserDefaults`-Suite, `FakeClock`):

- [ ] A6-T7 (Formprüfung): GIVEN `invalid/order-add_items-doppelte-zeilenkennung.json`, `-leer`, `-leere-zeile`, `-zeile-ohne-kennung`, `-zu-viele-zeilen`, `order-zusatzschluessel.json` und `order-withdraw_item-version-2.json` WHEN ausgeführt THEN je `rejected/invalid`, der Container, das Ledger und die Kennungsliste unverändert; GIVEN ein Text mit 201 Zeichen oder nur Leerraum THEN ebenso (der ganze Auftrag, im Unterschied zu „Zeile ohne Namen“).
- [ ] A6-T8 (Kennung): GIVEN Körper, die kein JSON-Objekt sind, ohne `id` oder mit einer `id`, die keine UUID ist WHEN ausgeführt THEN kein Ergebnis und `stopped(.unreadableOrder)`; GIVEN lesbare `id` und verletzte Form THEN `rejected/invalid` mit genau dieser `orderID`.
- [ ] A6-T9 (Zeile ohne Namen): GIVEN ein Auftrag mit den Zeilen `500 g`, `Milch` WHEN ausgeführt THEN die erste Zeile `invalid` ohne `itemID` und `storeID`, die zweite `added`, der Auftrag `done`.
- [ ] A6-T10 (Laden): GIVEN `storeID` eines unbekannten und eines deaktivierten Ladens WHEN ausgeführt THEN `rejected/missing`, Container, Ledger und Kennungsliste unverändert; GIVEN ein aktiver Laden THEN landen alle Zeilen darin, auch wenn `AssignmentService` einen anderen gewählt hätte.
- [ ] A6-T11 (Doppelte im Laden): GIVEN ein offener Artikel `Hackfleisch` im Ziel-Laden WHEN Zeilen `hackfleisch`, `  Hackfleisch! ` und `Hackfleisch` ausgeführt werden THEN je `duplicate` mit `itemID` und `storeID` des vorhandenen, kein neuer Artikel; GIVEN `Hack`, `Tomate` bei vorhandenem `Tomaten` THEN `added` (nie unscharf).
- [ ] A6-T12 (Doppelte ohne Laden): GIVEN ein offener Artikel ohne Laden und eine Zeile, für die `AssignmentService` keinen Laden findet, mit gleichem Namen WHEN ausgeführt THEN `duplicate` ohne `storeID`; GIVEN derselbe Name als offener Artikel in einem Laden THEN ist die Zeile `added` (eigene Gruppe).
- [ ] A6-T13 (Doppelte im selben Auftrag): GIVEN zwei gleiche Zeilen (formal gleich) in einem Auftrag WHEN ausgeführt THEN die erste `added`, die zweite `duplicate` mit der `itemID` der ersten; nur ein Artikel entsteht; gilt auch gegen einen vorhandenen offenen Artikel (beide `duplicate` auf diesen).
- [ ] A6-T14 (kein Doppel): GIVEN der gleichnamige Artikel ist abgehakt WHEN ausgeführt THEN `added`; GIVEN er steht offen in einem anderen Laden THEN `added` im Ziel-Laden.
- [ ] A6-T15 (wie die Schnell-Eingabe): GIVEN `500 g Hackfleisch` und `2 Dosen Tomaten` WHEN ausgeführt THEN `quantity`, `quantityAmount`, `unit` und `name` wie `QuickAddParser.parse`, Kategorie wie `AssignmentService.category(for:)`, `addedBy` wie bei der Eingabe, `otherStores` die aktiven Läden, kein Mengenvorschlag aus Kaufdatensätzen (auch bei vorhandener Historie), `StoreAssignmentOverrideService` unverändert.
- [ ] A6-T16 (höchstens einmal): GIVEN derselbe Auftrag zweimal ausgeführt WHEN der Container geprüft wird THEN genau ein Artikel je Zeile, das zweite Ergebnis ist gleich dem ersten (gleiche `itemID`, `added`), nichts wird angelegt.
- [ ] A6-T17 (Zeilenkennung wiederverwendet): GIVEN ein zweiter Auftrag mit anderer Kennung, aber derselben Zeilenkennung WHEN ausgeführt THEN liefert die Zeile das gemerkte Ergebnis und legt nichts an; GIVEN nur eine von zwei Zeilen bekannt THEN wird die neue Zeile ausgeführt, die bekannte meldet ihr gemerktes Ergebnis.
- [ ] A6-T18 (Ledger, Ort und Frist): GIVEN `UserDefaults(suiteName:)` der App-Gruppe als Vorgabewert WHEN geprüft THEN heißen die Schlüssel `claudeOrderLineLedger` und `claudeAddedItemIDs`; GIVEN ein Eintrag von vor 59 Tagen THEN gilt er, GIVEN einer von vor 61 Tagen THEN wird er beim nächsten Schreiben entfernt und die Zeile neu ausgeführt; die Kennungsliste behält ihre Einträge.
- [ ] A6-T19 (Speichern scheitert): GIVEN die Speicher-Naht wirft WHEN ausgeführt THEN `rollback`, kein Artikel im Container, Ledger und Kennungsliste unverändert, Ausgang `stopped(.executionFailed)`, kein Ergebnis; GIVEN die Wiederholung mit funktionierendem Speichern THEN werden die Zeilen `added`.
- [ ] A6-T20 (Schreibreihenfolge, Absturzfenster): GIVEN eine aufzeichnende Naht WHEN ausgeführt THEN ist die Reihenfolge Speichern, Kennungsliste, Ledger, Abgleich; GIVEN die vier Zustände der Absturz-Tabelle (Artikel gespeichert und Liste und Ledger leer; Liste da, Ledger leer; Ledger da) WHEN der Auftrag wiederholt wird THEN entstehen die in der Tabelle genannten Ergebnisse (`duplicate` auf eigene Artikel, `addedByClaude` wie beschrieben, gemerktes `added`) und nie ein zweiter Artikel.
- [ ] A6-T21 (`addedByClaude`): GIVEN ein ausgeführter Auftrag und ein vom Nutzer angelegter Artikel WHEN `TranscriptSender.send()` THEN trägt der Körper `addedByClaude: true` nur für die von Claude angelegten Artikel (nicht für `duplicate`-Treffer auf Artikel des Nutzers); GIVEN nur die Kennungsliste ändert sich THEN geht eine Sendung hinaus (Vergleichsinhalt ändert sich).
- [ ] A6-T22 (geteilter Laden): GIVEN ein Laden mit `shareID` und `SyncCoordinator.shared.sharedStoreService = SharedStoreService(database: FakeSharedStoreDatabase(…))` wie in `SharedStoreSchemaTests` WHEN ein Auftrag mit zwei Zeilen in diesen Laden ausgeführt wird THEN steht der Artikel nach dem Abgleich in der Fake-Datenbank, es wurde genau ein Abgleich für diesen Laden angestoßen; GIVEN ein Auftrag, der nur `duplicate` meldet, THEN kein Abgleich.

`RestockTests/TranscriptTriggerTests.swift` (Aktionen mit Zähler und Ereignisliste, `sleep` durch Schein-Uhr ersetzt):

- [ ] A6-T33 (Start): GIVEN `start()` mit `send` und `pull` WHEN aufgerufen THEN läuft zuerst `send` bis zum Ende, danach `pull`, nie umgekehrt, nie zugleich.
- [ ] A6-T34 (Vordergrund): GIVEN `didBecomeActive` WHEN gepostet THEN `onActive`, dann `send`, dann `pull`.
- [ ] A6-T35 (Speichern und Import holen nie ab): GIVEN fünf `didSave`-Mitteilungen und ein beendeter erfolgreicher Import WHEN die Entprellzeit verstreicht THEN je Auslöser höchstens eine Sendung und `pull` wird nie gerufen.
- [ ] A6-T36 (Auslöser während des Laufs): GIVEN eine laufende Sendung WHEN Vordergrund kommt THEN folgt nach dem Ende genau eine Runde `send`, `pull`; GIVEN `pull` läuft und ein `didSave` kommt (wie beim Ausführen) THEN folgt nach dem Ende genau eine weitere Sendung ohne `pull`, sofort, ohne Entprellung; GIVEN eine `pull`-Aktion, die selbst speichert, THEN endet die Folge nach genau einer Sendung (keine Schleife).

Strukturtest `scripts/test_claude_folder_targets.py`:

- [ ] A6-T39 (Ziele, Zeile 1, Umfang): GIVEN `project.pbxproj` WHEN geparst THEN stehen `OrderExecutor.swift` und `OrderPuller.swift` nur im Ziel `Restock` (nicht im Widget- und Teilen-Ziel) und in der Gruppe `Claude`, `OrderExecutorTests.swift` und `OrderPullerTests.swift` nur in `RestockTests`; Zeile 1 der zwei neuen App-Dateien enthält `loose-ends`, `df675ef` und „angepasst“ samt einer Anpassung von mehr als 20 Zeichen; Zeile 1 von `ServiceClient.swift`, `TranscriptTrigger.swift` und `TranscriptSender.swift` nennt „#293“, und die von `TranscriptTrigger.swift` enthält „kein pull“ nicht mehr; `SmartCartApp.swift`, `AccountWiring.swift` und `SmartCart/Models/` sind nicht Teil des Diffs gegen `main`, wenn `git` verfügbar ist (sonst übersprungen), und die neuen App-Dateien enthalten keine Oberfläche (`import SwiftUI` kommt nicht vor).
- [ ] A6-T40 (Vertrag und Doku): GIVEN Vertrag und `docs/context/projektwissen.md` WHEN durchsucht THEN enthält der Vertrag die Überschrift „Verhalten der App beim Abholen“, den Satz „Eine App-Version, die eine Art noch nicht ausführt, meldet kein Ergebnis für sie; der Auftrag bleibt offen.“ und „Aufgabe für A7 (#294)“, aber nicht mehr „Aufgabe für A6“; `projektwissen.md` verweist auf `docs/specs/services/claude-auftraege-abholen.md`.

Dienst (`server/test/testmodus.test.ts`, läuft mit `server/scripts/test-local.sh`):

- [ ] A6-T41 (Token für `/mcp`): GIVEN das Fixture gegen eine lokale Wegwerf-Datenbank mit frischen Schlüsseln WHEN gestartet THEN gibt es `SESSION_TOKEN=` und `MCP_TOKEN=` aus; das `MCP_TOKEN` besteht `initialize` an `/mcp` eines Dienstes mit denselben Schlüsseln und wird an `/app/ping` mit 401 abgewiesen, das `SESSION_TOKEN` an `/mcp` ebenso; die Ausgabe nennt weder Schlüssel noch Adresse; die bestehenden Verweigerungen (Nicht-Loopback, Parameter, `NODE_ENV=production`, fehlende Adresse) bleiben unverändert grün.
- [ ] A6-T42 (`dev-up.sh`): GIVEN der Quelltext von `dev-up.sh` WHEN geprüft THEN steht `OAUTH_COOKIE_KEYS OAUTH_SIGNING_JWK` nicht mehr im `unset`, beide Schlüssel werden frisch erzeugt (Cookie-Schlüssel mit mindestens 32 Zeichen) und nur dem Dienstprozess und dem Fixture gegeben, `MCP_TOKEN` steht in der Zustandsdatei (Rechte 600), kein Schlüssel wird ausgegeben oder in die Zustandsdatei geschrieben.

Ergänzend (A6-T43): Die Bestandssuite (Unit, `ClaudeTranscriptTests`, `MirroredSchemaSnapshotTests`, `LocalizationKeyParityTests`, Strukturtests) läuft grün; sie ersetzt keinen der Tests oben. Eine UI-Testklasse entsteht nicht, weil sich nichts Sichtbares ändert; kein Bestands-UI-Test übergibt die Debug-Argumente (`testA5T31`-Wächter im Strukturtest bleibt).

### A6-T44: Durchlauf im Simulator (AC-6, Pflicht)

Dienst und Simulator laufen auf demselben Rechner (iMac), weil `dev-up.sh` an `127.0.0.1` bindet. Nichts auf Hennings Geräten.

1. Sperren per `mkdir` nehmen: `/tmp/heavy-build.lock`, dann `/tmp/loose-ends-testlauf.lock` (belegt heißt warten, fremde nie anfassen).
2. `server/scripts/dev-up.sh` starten; aus der Zustandsdatei `SERVICE_URL`, `SESSION_TOKEN`, `MCP_TOKEN`, `DATABASE_URL` lesen.
3. Unveränderten Debug-Build auf `Restock-Validate-iMac` (UDID `9F67DB93-8079-4721-961D-CCB2905564DB`) installieren und mit
   `-claudeDebugServiceForUITests <SERVICE_URL> -claudeDebugSessionForUITests <SESSION_TOKEN>` starten; mindestens ein Laden vorhanden;
   `select doc from transcripts` zeigt nach dem Start eine Zeile (A5-Weg). Belegbild `vor.png` (`xcrun simctl io … screenshot`).
4. Aus der Abschrift (`doc`) die `storeID` eines Ladens lesen. Zwei Aufträge **per echtem MCP-Aufruf** anlegen: `tools/call add_items` an
   `<SERVICE_URL>/mcp` mit `Authorization: Bearer <MCP_TOKEN>` (derselbe SDK-Client wie in `server/test/anmeldung.test.ts`, als Einzeiler,
   kein neues Skript im Repo): einer mit `storeID` und einer Zeile, einer ohne `storeID` mit vier Zeilen. Antwort mit `orderID` und
   `state: "pending"` ins Protokoll.
5. Die App in den Vordergrund holen (Wechsel in den Hintergrund und zurück, bzw. `simctl launch` auf den laufenden Prozess). Erwartet
   binnen weniger Sekunden: die Artikel stehen mit Menge und Einheit im Laden, `select id, kind, result from orders` zeigt `done` mit den
   Zeilenergebnissen, `get_order_result` (wieder per MCP) meldet `done`, die nächste Abschrift im Dienst enthält die Artikel mit
   `addedByClaude: true`. Belegbild `nach.png`.
6. Gegenprobe a (kein Kontozustand): Start desselben Builds ohne die zwei Argumente; ein neuer Auftrag bleibt `pending`
   (`result is null`), nichts wird abgeholt.
7. Gegenprobe b (401): Sitzung beenden (`POST /auth/logout` mit `SESSION_TOKEN`, 204; `GET /app/ping` danach 401), neuer Auftrag per MCP,
   App in den Vordergrund: bleibt `pending`.
8. Aufräumen: `dev-up.sh` beenden, Sperren freigeben. Beleg (Protokoll mit Befehlen, Zeitstempeln, Commit-Kennung; Belegbilder)
   unter `docs/artifacts/claude-auftraege-abholen/`, als Kommentar an #293 und #281. Im Beleg steht ausdrücklich, dass der Speicherweg
   der Oberfläche (Schnell-Eingabe) hier nicht berührt wird und dass die Unit-Tests die Ausführung über denselben Hauptkontext prüfen.

## Acceptance Criteria

Die Akzeptanzkriterien des Issues #293 sind AC-1 bis AC-6, unverändert übernommen und geschärft, keines gestrichen.

- **AC-1:** (Lieferprobe) Given die beiden gültigen Beispiele `order-add_items-mit-laden.json` (1 Zeile) und `order-add_items.json` (4 Zeilen), zusammen fünf Zeilen (das Issue spricht von „fünf Zeilen aus `contracts/claude/`“; ein einzelnes Beispiel mit fünf Zeilen gibt es nicht) / When die App abholt / Then stehen die Artikel mit Menge und Einheit im richtigen Laden und je Auftrag ist ein Ergebnis `done` gemeldet (A6-T1, A6-T15).
- **AC-2:** (höchstens einmal) Given dieselbe Auftrags- oder Zeilenkennung wird ein zweites Mal ausgeliefert (Rückholen nach 10 Minuten, zweites Gerät, Wiederholung, Absturz) / When die App sie ausführt / Then entsteht kein zweiter Artikel und das gemerkte Ergebnis wird geliefert (A6-T16, A6-T17, A6-T20, A6-T26).
- **AC-3:** (`addedByClaude`) Given von Claude hinzugefügte Artikel / When sie angelegt sind / Then stehen ihre Kennungen in der Liste der App-Gruppe und erscheinen als `addedByClaude` in der Abschrift (A6-T20, A6-T21, A6-T37).
- **AC-4:** (geteilter Laden) Given ein geteilter Laden / When ein Auftrag dort Artikel anlegt / Then reisen sie über den bestehenden Abgleich (genau ein Abgleich je betroffenem Laden), belegt mit `FakeSharedStoreDatabase` wie in `SharedStoreSchemaTests` (A6-T22).
- **AC-5:** (Ablehnungen) Given ungültige Aufträge / When die App sie prüft / Then werden sie mit dem Grund aus dem Vertrag abgelehnt: `invalid` (Form verletzt, auch Art außerhalb der sechs) und `missing` (unbekannter oder deaktivierter Laden) für den Auftrag, `invalid` und `duplicate` je Zeile; bei jeder Ablehnung bleibt das Gerät unverändert (A6-T7 bis A6-T10, A6-T32).
- **AC-6:** (Durchlauf) Given der lokale Dienst (`dev-up.sh`, Testmodus) und der Simulator `Restock-Validate-iMac` / When ein Auftrag per echtem MCP-Aufruf (`tools/call add_items` an `/mcp`) angelegt und die App geöffnet wird / Then ist der Artikel da und das Ergebnis beim Dienst `done`; Belegbilder und Protokoll unter `docs/artifacts/claude-auftraege-abholen/` (A6-T44: der Durchlauf im Simulator, Schritte 1 bis 8, als Pflicht-Nachweis; dazu A6-T41, A6-T42).
- **AC-7:** (Client-Wege) Given `claimOrder` und `putResult` / When aufgerufen / Then `POST`, Bearer, `X-Device`, Erfolg bei `claim` nur 200 mit Körper oder 204, bei `result` nur 204, Fehler nach der Abbildung von `ServiceError` (409 ist `refused`), nie Token oder Kennung im Fehler (A6-T2 bis A6-T5).
- **AC-8:** (Installations-Kennung) Given der Schlüsselbund / When ein Durchgang mit Sitzung läuft / Then wird die Kennung einmal angelegt und nie ersetzt, liegt unter eigenem Dienstnamen nur auf diesem Gerät (nach dem ersten Entsperren lesbar), und ist sie nicht lesbar, geht keine Anfrage hinaus (A6-T6, A6-T28, A6-T31).
- **AC-9:** (Fehlerverhalten) Given die Tabelle „Fehlerverhalten des Abholens“ / When die jeweilige Antwort oder Lage eintritt / Then verhält sich die App genau so: 200, 204, 401, 409 beim Melden, 429, 5xx, Netzfehler, unlesbare Auftragskennung, scheiterndes Speichern, unlesbarer Auftrag mit und ohne lesbare Kennung, Obergrenze 15, parallele Läufe und fehlende Sitzung; nichts wird in einer Schleife wiederholt und nichts hält die App auf (A6-T8, A6-T19, A6-T23 bis A6-T31).
- **AC-10:** (noch nicht ausführbare Art) Given eine der fünf anderen Arten / When abgeholt / Then wird nichts gemeldet und nichts geändert, der Durchgang läuft weiter und der Auftrag bleibt beim Dienst offen; eine Art außerhalb der sechs wird `rejected/invalid` gemeldet (A6-T32).
- **AC-11:** (Auslöser und Reihenfolge) Given Start und Wechsel in den Vordergrund / When sie eintreten / Then wird erst gesendet, dann abgeholt; Speichern und iCloud-Import holen nie ab; nie zwei Läufe zugleich; ein Auslöser während eines Laufs führt zu genau einer weiteren Runde ohne Schleife (A6-T33 bis A6-T37).
- **AC-12:** (Ledger) Given das Zeilen-Ledger / When Aufträge ausgeführt werden / Then liegt es in der App-Gruppe mit Ergebnis und Datum je Zeilenkennung, gilt 60 Tage (Vertrag: mindestens 30), und wird erst nach dem erfolgreichen Speichern geschrieben, in der Reihenfolge Kennungsliste, Ledger, mit den Folgen der Absturz-Tabelle (A6-T17, A6-T18, A6-T20).
- **AC-13:** (Doppelte-Regel) Given offene Artikel / When eine Zeile ankommt / Then gilt der Schlüssel Laden plus `formalKey`, ohne Laden eine eigene Gruppe, im selben Auftrag meldet die zweite gleiche Zeile `duplicate` auf die erste, abgehakte Artikel zählen nicht, ein gleichnamiger Artikel in einem anderen Laden ist kein Doppel, nie unscharf (A6-T11 bis A6-T14).
- **AC-14:** (Ausführung in einem Zug) Given ein `add_items`-Auftrag / When er ausgeführt wird / Then sind alle Prüfungen vor dem Schreiben erledigt, es gibt kein `await` zwischen Prüfen und Speichern, genau ein `save()`, bei einem Fehler `rollback()` und kein Ergebnis (A6-T19).
- **AC-15:** (keine Abkürzungen) Given Ausführung und Schranken / When geprüft / Then gibt es keinen Mengenvorschlag, keine Preise von Claude, keine Korrektur-Merkung, kein Entwicklermodus-Tor (Schranken nur `RSClaudeEnabled` samt Adresse und die Sitzung); `developerMode` kommt nicht vor (A6-T15, A6-T38).
- **AC-16:** (Protokoll) Given jede Protokollzeile in `OrderExecutor.swift` und `OrderPuller.swift` / When der Quelltext geprüft wird / Then enthält sie nur feste Fallnamen, Fehlertypen oder Statuscodes als Zahl, nie Auftragsinhalt, Zeilentext, Artikelnamen, Token, Adresse, Kennung oder Fehlertext (A6-T38).
- **AC-17:** (nichts Neues an Daten und Argumenten) Given der Stand nach A6 / When geprüft / Then gibt es kein neues DEBUG-Launch-Argument, kein neues SwiftData-Feld, kein neues `@Model`, keinen CloudKit-Schema-Schritt, keine neue Berechtigung und keine Änderung an `SmartCartApp.swift`, `AccountWiring.swift` und `SmartCart/Models/` (A6-T38, A6-T39, Bestandstest `MirroredSchemaSnapshotTests`).
- **AC-18:** (Herkunft) Given Zeile 1 beider neuer App-Dateien / When gelesen / Then nennt sie `loose-ends`, `df675ef` und die Anpassung; Zeile 1 der drei geänderten Dateien nennt #293 (A6-T39).
- **AC-19:** (Umfang) Given der Diff / When mit `git diff --numstat origin/main -- SmartCart/` gezählt wird / Then höchstens 250 Zeilen App-Code (Schätzung 250), Funktionen höchstens 50 Zeilen, höchstens fünf App-Dateien; sonst anhalten und die Zahl nennen (A6-T39, Teil „Umfang“).
- **AC-20:** (Projektdatei und Strukturtest) Given `project.pbxproj` und `scripts/test_claude_folder_targets.py` / When der Test läuft / Then stehen die neuen Dateien an den vier Stellen, App-Dateien nur im Ziel `Restock`, Testdateien nur in `RestockTests`, und der Strukturtest ist grün (A6-T39).
- **AC-21:** (Vertrag) Given der Vertrag / When A6 fertig ist / Then enthält er die Ergänzungen (a) „Zustellung“, (b) „Befund `lastModified`“ mit „Aufgabe für A7 (#294)“ samt Begründung und (c) den Abschnitt „Verhalten der App beim Abholen“; `docs/context/projektwissen.md` verweist auf diese Spec; an #294 steht ein Kommentar mit der Aufgabe (A6-T40).
- **AC-22:** (Dienst-Testmodus) Given `dev-up.sh` und `dev-fixture.ts` / When der Testmodus läuft / Then gibt es ein Zugriffs-Token für `/mcp` als `MCP_TOKEN` in der Zustandsdatei, die Schlüssel entstehen frisch und stehen nur dem Dienstprozess und dem Fixture zur Verfügung, es ändert sich kein Produktionsweg, und `server/scripts/test-local.sh` bleibt grün; ein nötiger Rückfall ist als Abweichung dokumentiert (A6-T41, A6-T42).
- **AC-23:** (Bestand) Given die Bestandssuite / When sie läuft / Then ist sie grün, die angepassten A5-Tests zählen nach Pfad, und „Executed 0 tests“ gilt nicht als Grün (A6-T43).

## Nicht in diesem Schritt

- Die fünf anderen Arten `check_off`, `uncheck`, `update_item`, `move_item`, `withdraw_item` (A7, #294), samt ihrer Formprüfung.
- Weckruf und Geräte-Anmeldung (A8, #295); der Abholer ist dafür schon aus anderem Kontext aufrufbar (eigene Sperre).
- Einstellungen, Anmeldung und Anzeige in der Oberfläche (A3, #290).
- UI-Tests: nichts Sichtbares ändert sich; keine neue UI-Testklasse, kein Teil E der CI.
- Die vier `lastModified`-Lücken (`QuickAddTargetViews.assign`, `HomeView.correctQuickAddStore`, `ReceiptScannerView` Fall `.rateOnly`,
  `CommunityPriceService.apply` bei `unitOverride`): Aufgabe für A7 (#294), siehe „Vertragsänderungen“ (b).
- Einschalten von `RSClaudeEnabled`, Dienst-Adresse im ausgelieferten Stand, Datenschutz-Folgen der Geräte-Kennung (gehören zur Öffnung
  der Verbindung, B1/B2; `PrivacyInfo.xcprivacy`, `LegalView` und Fragebogen ändern sich in A6 nicht).

## Alternativen

- **V1 alles in einem Schritt samt der vier `lastModified`-Lücken (255 bis 290 Zeilen, 9 Dateien):** verworfen; reißt 250 Zeilen und die Dateigrenze,
  zwei der Lücken sind private View-Funktionen ohne Testnaht.
- **V3 zwei Schritte (A6a Abholen und Melden, A6b Ausführung und Ledger):** vorbereiteter Rückfall bei Überschreitung; A6a würde Aufträge
  abholen, die niemand ausführt.
- **Artikelkennung aus der Zeilenkennung ableiten** (wäre auch im Absturzfenster exakt, kein Ledger nötig): verworfen; neu gegenüber Loose Ends,
  teurer, und der Vertrag verlangt ein Ledger. Würde Vertrag („Jede Zeile höchstens einmal wirksam“) und Analyse kippen; eine ADR gibt es dazu nicht.
- **Ledger vor dem Speichern:** verworfen (Claude erführe „hinzugefügt“ ohne Artikel).
- **Ledger in SwiftData:** verworfen; neues gespiegeltes Feld, CloudKit-Schema-Schritt, und der Vertrag legt die App-Gruppe fest.
- **Abholen auch nach Speichern und Import:** verworfen; das Ausführen speichert selbst, es entstünde eine Schleife. Nur Start und Vordergrund.
- **Abholen in `TranscriptSender`:** verworfen; Senden und Abholen haben verschiedene Fehlerarten und A8 ruft den Abholer allein.
- **Nicht ausführbare Art mit `rejected/invalid` melden:** verworfen; sachlich falsch und endgültig, A7 könnte den Auftrag nie mehr ausführen.
- **Eigener Schlüsselbund-Typ wie `DeviceIdentity` aus Loose Ends:** verworfen; `KeychainSessionStore` mit eigenem Dienstnamen leistet
  dasselbe mit weniger Code (kein zweiter Lesevorgang nötig, weil Durchgänge nie parallel laufen).
- **Modell statt Regeln:** nicht gebraucht; die Zerlegung der Zeile macht `QuickAddParser`, die Zuordnung `AssignmentService`, die Doppelten
  `formalKey`. Ohne ein Sprachmodell geht es, weil der Vertrag dieselben Regeln wie die Schnell-Eingabe verlangt.

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine (neue); folgt `docs/adr/0001-claude-verbindung.md` und dem Vertrag.
- **Rationale:** A6 setzt die vorhandenen Nähte fort (Transport, Kontozustand, Trigger) und legt nur Verhalten fest, das Vertrag und ADR-0001
  nicht berühren. Keine frühere ADR wird gekippt.

## Offene Grenzen

- Die Schätzung liegt genau auf der Grenze von 250 App-Zeilen; die Zahl steht erst im Code fest. Bei Überschreitung: anhalten, melden, V3.
- Ob das Ausstellen eines `/mcp`-Tokens im Fixture ohne laufenden Aussteller geht, zeigt erst die Umsetzung; der Rückfall steht unter „Dienst-Testmodus“.
- Der Absturz zwischen Speichern und Kennungsliste lässt `addedByClaude` für diese Artikel dauerhaft fehlen; Claude kann sie dann nicht zurückziehen (hingenommen).
- Auf einem zweiten Gerät desselben Kontos ist `addedByClaude` falsch (Vertrag „Absender“, Version 1 hingenommen).
- Ein Auftrag, der unlesbar ist, würde den Durchgang bei jedem Abholen beenden, bis er nach 7 Tagen verfällt; der Dienst gibt so etwas nicht aus.
- Das Widget wird nach einem im Vordergrund ausgeführten Auftrag wie bei der Schnell-Eingabe erst beim Wechsel in den Hintergrund neu geladen; für den Weckruf im Hintergrund (A8) ist das dort zu prüfen.
- Der App-Privacy-Fragebogen (Geräte-Kennung, Inhalte der Aufträge) ist vor der Öffnung der Verbindung zu prüfen (B1/B2); in 1.0 ist die Verbindung aus.
- Nichts auf Hennings Geräten geprüft; Simulator und Rechner sind frei.

## Definition of Done

- [ ] Build grün (Debug und Release für den Simulator)
- [ ] A6-T1 bis A6-T43 grün (Swift, Strukturtest, Dienst-Test), Bestandssuite grün, `scripts/test_claude_folder_targets.py` und `server/scripts/test-local.sh` grün
- [ ] Durchlauf AC-6 mit Beleg und Belegbildern im Repo und Kommentar an #293 und #281
- [ ] App-Code gezählt (`git diff --numstat origin/main -- SmartCart/`, höchstens 250), Zahl im PR genannt
- [ ] Vertrag (a) bis (c), `projektwissen.md` ergänzt, Kommentar an #294 geschrieben (A6-T40)
- [ ] Issue #293 kommentiert, Epic #279 aktualisiert

## Changelog

- 2026-12-07: Erstfassung (Issue #293, Epic #279 A6) nach `docs/context/claude-auftraege-abholen.md` (Entscheidung V2). Gegenüber der Analyse
  geschärft: Kennungsliste vor Ledger geschrieben (kleineres Absturzfenster), teilweise bekanntes Ledger, Fehlertabelle, Dienst-Test A6-T41/T42,
  Anpassung der A5-Tests nach Pfad.
