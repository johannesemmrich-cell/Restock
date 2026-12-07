# Kontext: Aufträge abholen und „Artikel hinzufügen“ ausführen (Issue #293, Epic #279, Schritt A6)

## Auftrag

Die App holt Aufträge von Claude beim eigenen Dienst ab (`POST /app/orders/claim`), führt die Art `add_items` auf dem
Gerät aus wie eine Eingabe der Schnell-Eingabe und meldet ein Ergebnis (`POST /app/orders/result`). Die anderen fünf
Arten folgen in A7 (#294), der Weckruf in A8 (#295).

Vorgaben aus dem Auftrag des Leitstands (gelten für die ganze Runde, auch nach einer Übergabe):

- Eine Sitzung, ein Worktree (`293-auftraege-abholen`), kein `workflow.py chain` bei `CONTEXT_HANDOFF=on`.
- Höchstens 250 Zeilen App-Code; wird es mehr: anhalten und die Zahl melden.
- Kein Entwicklermodus-Tor (PO 2026-12-07 bei #290/#292). Schranken sind nur `RSClaudeEnabled` samt Adresse und die Sitzung.
- Entscheidungen aus Loose Ends übernehmen; übernommene Dateien nennen in Zeile 1 Herkunft (`loose-ends`, `df675ef`) und Anpassung.
- Pflicht-Durchlauf im Simulator `Restock-Validate-iMac` gegen `server/scripts/dev-up.sh` (Testmodus), Belegbilder.
- Sperren `/tmp/heavy-build.lock` und `/tmp/loose-ends-testlauf.lock` per `mkdir`; belegt heißt warten.
- Neue lange UI-Testklassen nicht in einen vollen CI-Teil (Hinweis auf Teil E bei #290; auf `main` gibt es heute nur A–D).
- Nichts auf Hennings Geräten. Git, PR, CI, Merge, Issue und Arbeitsbereich schließen erledigt die Sitzung selbst.

## Quellen

| Was | Wo |
|---|---|
| Vertrag | `docs/vertrag/claude-verbindung.md`: „Aufträge“, „`add_items`“, „Absender“, „Geteilte Läden“, „Zustellung“, „Ergebnis“, „Abholen und Ergebnis“, „Befund `lastModified`“ |
| Beispiele | `contracts/claude/valid/order-add_items.json` (4 Zeilen, ohne Laden), `order-add_items-mit-laden.json` (1 Zeile), `result-add_items.json`, `result-add_items-ohne-laden.json`, `result-invalid.json`, `result-missing.json`; `invalid/order-add_items-*.json`, `order-zusatzschluessel.json` |
| Dienst-Seite | `docs/specs/services/claude-dienst-auftraege.md`, `server/src/orders.ts`, `server/migrations/006_orders.sql` |
| Senden der Abschrift (A5) | `docs/specs/services/claude-abschrift-senden.md` (Z. 69: A6 erweitert den Trigger) |
| Vorlage Loose Ends (Stand df675ef) | Kopien im Scratchpad der Sitzung unter `loose-ends/`: `OrderExecutor.swift` (437 Z.), `ClaudeSync.swift` (160), `ClaudeSyncTrigger.swift` (178), `ServiceClient.swift`, `DeviceIdentity.swift` (66) und die Tests |

## Vorhandene Bausteine in Restock

- `SmartCart/Claude/ServiceClient.swift`: `HTTPTransport`, `ServiceError` (401 `unauthorized`, 409 `refused`, 429
  `tooManyRequests`, 5xx `serverError`, sonst `rejected`), Wege `signIn`, `logout`, `deleteAccount`, `putTranscript`.
  **Fehlt:** `claimOrder`, `putResult`, Kopf `X-Device`.
- `AccountState.withSession` gibt Client und Token für genau eine Anfrage; 401 beendet die Sitzung, Lesefehler nie.
- `TranscriptSender` (rechnet und sendet; ruft `ClaudeTranscript.make` **ohne** `addedByClaude`) und `TranscriptTrigger`
  (Start, Vordergrund sofort; Speichern und iCloud-Import nach 2 s; nie zwei Sendungen zugleich). Verdrahtet in
  `SmartCartApp.swift` im `.task` der Hauptszene über `TranscriptTrigger.startForApp`.
- `ClaudeTranscript.make(… addedByClaude: Set<UUID> = [] …)`: der Parameter existiert, eine Liste dahinter nicht.
- `AccountWiring.swift`: DEBUG-Argumente `-claudeDebugServiceForUITests <Adresse>` und
  `-claudeDebugSessionForUITests <Token>` für den Lauf gegen `dev-up.sh`.
- Schnell-Eingabe (Startseite, `HomeView.quickAdd`): `QuickAddParser.parse` → `AssignmentService.category(for:)` →
  `AssignmentService.assignDetailed(itemName:to:purchaseRecords:)` → `ShoppingItem(name:category:quantity:quantityAmount:unit:store:otherStores:)`
  → `context.insert` → `SyncCoordinator.shared.pushInBackground(store)`. Kein Mengenvorschlag (den hat nur die
  Eingabe im Laden; der Vertrag schließt ihn für Claude aus). `ShoppingItem.init` setzt `addedBy`, `lastModified` und den Preis.
- View-freies Muster: `AddShoppingItemIntent.add` (lädt aktive Läden und Kaufdatensätze per `FetchDescriptor`).
- Doppelte: `ReplenishmentItemIdentity.formalKey(_:)` in `HabitService.swift`.
- App-Gruppe: `UserDefaults(suiteName:)` über `SharedModelContainer.appGroupID`, schon genutzt von `CheckoffQueue`.
- Tests: `AccountWire` (Fake-Netz, kennt bisher keine Antwort mit Körper), `TranscriptFixtures` (In-Memory-Container
  mit `cloudKitDatabase: .none`, Konto, Artikel), `FakeClock`, `FakeSharedStoreDatabase` in `SharedStoreSchemaTests.swift`.
  Beispiele werden je Testklasse über `#filePath` aus `contracts/claude/` gelesen.
- Strukturtest `scripts/test_claude_folder_targets.py`: neue Dateien in `SmartCart/Claude/` und ihre Tests müssen dort
  und an vier Stellen in `project.pbxproj` stehen.

## Was fehlt (Umfang dieses Schritts)

1. Client: `claimOrder` (200 mit Auftrag, 204 keiner) und `putResult` (204; 409 fallen lassen), Kopf `X-Device`.
2. Installations-Kennung für `X-Device` (in Loose Ends eine UUID im Schlüsselbund, `DeviceIdentity.swift`). Auch A8 braucht sie.
3. Auftrags- und Ergebnistypen nach den Schemata, samt „zweiter Wand“ (Formprüfung in der App → `invalid`).
4. Ausführung `add_items`: Laden prüfen (`missing`), je Zeile parsen, Doppelte erkennen, anlegen, in einem Zug speichern,
   geteilte Läden anstoßen.
5. Zeilen-Ledger (Zeilenkennung → Ergebnis, App-Gruppe, mindestens 30 Tage) und Liste der von Claude angelegten
   Artikelkennungen (App-Gruppe); der Sender reicht die Liste an die Abschrift weiter.
6. Abhol-Lauf: bis 204, höchstens 15 je Durchgang, Sperre gegen parallele Läufe; Auslöser Start und Vordergrund
   **nach** dem Senden, nie nach Speichern oder Import (das Ausführen speichert selbst und löst so die neue Abschrift aus).
7. Die vier `lastModified`-Lücken aus dem Vertrag schließen, mit Test: `QuickAddTargetViews.assign`,
   `HomeView.correctQuickAddStore`, `ReceiptScannerView` Fall `.rateOnly`, `CommunityPriceService.apply` bei `unitOverride`.
   Alle vier sind auf `main` noch offen.

## Übernommene Entscheidungen aus Loose Ends

- Ausführung als zustandsloser Namensraum, in den Abholer als Closure eingespeist (testbar ohne echte Ausführung).
- Erst alle Prüfungen, dann ein Schreiben und ein Speichern; scheitert das Speichern: zurückrollen, **nichts melden**,
  Durchgang endet (der Auftrag kommt nach 10 Minuten wieder).
- Ablehnungen sind normale Ergebnisse und werden gemeldet. Ein Auftrag, von dem nur die Kennung lesbar ist, wird
  `rejected/invalid` gemeldet, ohne Ausführung.
- 409 beim Melden: Ergebnis fallen lassen, lokale Änderung bleibt, weiter abholen. 429 und jeder andere Fehler beenden
  den Durchgang; nichts wird in einer Schleife wiederholt, der nächste Anlass kommt von außen.
- Kennung des Geräts einmal je Durchgang lesen; ist sie nicht lesbar, geht keine Anfrage hinaus.
- Reihenfolge bei Start und Vordergrund: erst senden, dann abholen. Protokoll nur mit festen Fallnamen.

**Neu gegenüber Loose Ends (verlangt der Vertrag):** das Zeilen-Ledger. Loose Ends hat keines; ein Absturz zwischen
Ausführen und Melden kann dort doppelt erfassen. Restock schließt diese Lücke.

## Risiken und offene Punkte für die Analyse

- **Zeilenbudget.** Vorlage: 437 + 160 + 178 + 66 Zeilen für sieben Arten samt Weckruf. Für eine Art ohne Weckruf muss
  die Schätzung zeigen, ob Client, Kennung, Typen, Ausführung, Ledger, Abholer, Verdrahtung und die vier Lücken in 250
  Zeilen passen. Passt es nicht: anhalten, Zahl nennen, Schnitt vorschlagen.
- **Fünf Zeilen.** Das Issue verlangt eine Lieferprobe „mit fünf Zeilen aus `contracts/claude/`“; es gibt nur ein
  Beispiel mit vier und eines mit einer Zeile. Ergänzung nur über den Vertrag (neues gültiges Beispiel) oder die
  Lieferprobe nimmt beide Beispiele (zusammen fünf Zeilen).
- **Auftrag lokal per MCP anlegen.** `/mcp` verlangt ein Claude-Token (OAuth); `dev-up.sh` stellt nur eine App-Sitzung
  aus. Zu klären: Gibt es im Testmodus einen Weg zu einem MCP-Token, oder braucht der Durchlauf eine Ergänzung an
  `dev-up.sh`/`dev-fixture.ts` (Dienst-Code, zählt nicht als App-Code)?
- **CI-Teil.** Auf `main` gibt es die Teile A–D; ob Teil E aus #290 schon da ist, zeigt der Stand von #290. Für diesen
  Schritt sind Unit-Tests der Kern; ein UI-Test ist nur nötig, wenn sich Sichtbares ändert (hier nicht geplant).
- **Geteilter Laden.** `Store.shareID` liegt in `UserDefaults.standard`; der Test mit `FakeSharedStoreDatabase` muss
  zeigen, dass nach der Ausführung genau ein Abgleich für den Laden angestoßen wird.
- **Widget.** Die Schnell-Eingabe lädt das Widget nicht neu (erst beim Wechsel in den Hintergrund). Ein Auftrag, der im
  Vordergrund ausgeführt wird, verhält sich damit gleich; für den Weckruf im Hintergrund (A8) ist das dort zu prüfen.
- **Kein neues gespiegeltes Modellfeld:** Ledger und Kennungsliste liegen in der App-Gruppe, nicht in SwiftData.

## Analysis

Stand: `HEAD` = `origin/main` = 61811a5. Art: Feature. Risiko: mittel (Zeilengrenze knapp; Nebenläufigkeit um den
Hauptkontext; „höchstens einmal wirksam“).

### Varianten

| Variante | App-Zeilen (Schätzung) | App-Dateien | Risiko | Folge für Vertrag/Issues |
|---|---|---|---|---|
| V1 alles in einem Schritt, samt der vier `lastModified`-Lücken | 255–290 | 9 | hoch: reißt 250 und „4–5 Dateien“; zwei der Lücken sind private View-Funktionen ohne Testnaht | keine |
| **V2 A6 ohne die vier Lücken, diese in A7 (#294)** | 235–255 | 5 | mittel: knapp, Zahl steht erst im Code fest | Vertragssatz berichtigen: Lücken sind „vor dem ersten Auftrag mit erwartetem Stand (A7)“ zu schließen; Kommentar an #294 |
| V3 zwei Schritte: A6a Abholen/Melden, A6b Ausführung/Ledger | 165 + 95 | 3–4 je Schritt | niedrig je PR; A6a holt Aufträge, die niemand ausführt | zweites Issue im Epic |

### Entscheidung (Tech Lead): V2

- Die Lücken betreffen nur Aufträge mit erwartetem Stand (`update_item`, `move_item` …); `add_items` hat keinen. A7 baut
  für `move_item` ohnehin den view-freien Weg „Artikel in Laden verschieben“, an dem zwei der vier Lücken hängen. Der
  Vertrag wird an dieser Stelle berichtigt (Begründung im Text), #294 bekommt die Aufgabe als Kommentar.
- Rückfall: Zählt die Umsetzung über 250 App-Zeilen, hält die Sitzung an und meldet die Zahl (Vorgabe des Auftrags);
  der vorbereitete Schnitt ist dann V3.
- Verworfene Alternative zum Ledger: Artikelkennung aus der Zeilenkennung ableiten (wäre auch im Absturzfenster exakt),
  neu gegenüber Loose Ends und teurer.

### Schnitt (5 App-Dateien, `SmartCartApp.swift` unverändert)

| Datei | Art | Zeilen | Inhalt |
|---|---|---|---|
| `SmartCart/Claude/ServiceClient.swift` | ändern | +24 | `claimOrder(sessionToken:device:) -> Data?` (200 Körper, 204 `nil`), `putResult(_:sessionToken:device:)` (204; 409 = `refused`), Kopf `X-Device` klein |
| `SmartCart/Claude/OrderExecutor.swift` | neu | ~130 | Formprüfung („zweite Wand“), Ergebnistypen, Ausführung `add_items`, Ledger und Kennungsliste (App-Gruppe) |
| `SmartCart/Claude/OrderPuller.swift` | neu | ~80 | Abhol-Lauf (bis 204, höchstens 15, Sperre, Fehlerabbildung), Installations-Kennung über `KeychainSessionStore` mit eigenem Dienstnamen |
| `SmartCart/Claude/TranscriptTrigger.swift` | ändern | +14 | Start und Vordergrund: senden, danach abholen; Speichern/Import nie abholen. `startForApp` baut den Abholer |
| `SmartCart/Claude/TranscriptSender.swift` | ändern | +2 | Kennungsliste an `ClaudeTranscript.make(addedByClaude:)` |

Dazu ohne Zählung: Tests, `project.pbxproj`, `scripts/test_claude_folder_targets.py`, Vertrag, Spec, Dienst-Skripte.

### Festlegungen

1. **Formprüfung in der App:** `JSONSerialization` (Codable schluckt unbekannte Schlüssel): Version 1, nur bekannte
   Schlüssel, 1–50 Zeilen mit genau `id` und `text`, Kennungen sind UUIDs, keine doppelte Zeilenkennung. Auftragskennung
   lesbar, Form verletzt → `rejected/invalid` melden, nichts ausführen. Kennung nicht lesbar → Durchgang endet.
2. **Ausführung** synchron auf dem Hauptakteur über `mainContext`, kein `await` zwischen Prüfen und Speichern:
   Ledger zuerst (alle Zeilen bekannt → gemerktes Ergebnis, ohne Laden-Prüfung) → Laden (`missing`) → je Zeile
   `QuickAddParser.parse` (kein Name → Zeile `invalid`), Laden fest oder `AssignmentService.assignDetailed`, Doppelte über
   Schlüssel „Laden + `formalKey`“ (eigenes Wörterbuch, auch für Zeilen desselben Auftrags), sonst `ShoppingItem` wie
   `HomeView.quickAdd` → ein `save()`, bei Fehler `rollback()` und nichts melden → danach Ledger und Kennungsliste →
   `SyncCoordinator.shared.pushInBackground` einmal für die Läden mit neuen Artikeln.
3. **Ledger:** Schlüssel in der App-Gruppe, je Zeilenkennung Ergebnis und Datum, Aufräumen nach 60 Tagen (Vertrag:
   mindestens 30). Kennungsliste ohne Verfall. Schreibzeitpunkt nach dem Speichern: Ein Absturz genau dazwischen macht aus
   der Wiederholung `duplicate` auf die eigenen Artikel (kein zweiter Eintrag, aber `addedByClaude` fehlt); hingenommen
   und im Code benannt. Umgekehrt (Ledger vor Speichern) würde Claude „hinzugefügt“ melden, ohne dass es den Artikel gibt.
4. **Noch nicht ausführbare Arten** (die fünf aus A7): nicht melden, Durchgang läuft weiter; der Auftrag bleibt beim
   Dienst offen und A7 führt ihn aus. `invalid` wäre sachlich falsch und endgültig. Ergänzung im Vertrag unter
   „Zustellung“. Eine Art außerhalb der sechs verletzt das Schema → `rejected/invalid`.
5. **Fünf Zeilen:** Die Lieferprobe nimmt beide gültigen Beispiele (`order-add_items-mit-laden.json` mit einer,
   `order-add_items.json` mit vier Zeilen); kein neues Beispiel nötig.
6. **Durchlauf per MCP:** `dev-up.sh` entfernt heute die OAuth-Schlüssel, `/mcp` lehnt dann jedes Token ab. Ergänzung
   nur im Testmodus des Dienstes: Schlüssel frisch erzeugen, `dev-fixture.ts` stellt ein Zugriffs-Token für das
   Testkonto aus (`MCP_TOKEN` in der Zustandsdatei). Der Aufruf ist dann ein echtes `tools/call add_items` an `/mcp`.
   Dienst-Code, zählt nicht als App-Code; die Dienst-Tests laufen mit.
7. **CI:** kein neuer UI-Test (nichts Sichtbares ändert sich); Teil E aus #290 ist noch nicht auf `main` und wird nicht
   gebraucht. Unit-Tests laufen im Unit-Job.
8. **Abholer als eigene Sperre** neben dem `sending` des Triggers, weil A8 ihn vom Weckruf aus ruft.

### Reihenfolge der Tests

1. Lieferprobe (erster roter Test): beide Beispiele werden abgeholt, fünf Artikel stehen mit Menge und Einheit im
   richtigen Laden, je Auftrag ein Ergebnis `done`.
2. Client (Kopf, 200/204, 409), Kennung (einmal erzeugt, nie ersetzt), Formprüfung mit den ungültigen Beispielen.
3. Zeile ohne Namen, Laden unbekannt/deaktiviert, Doppelte (im Laden, ohne Laden, im selben Auftrag, anderer Laden ist
   kein Doppel, abgehakt ist kein Doppel).
4. Höchstens einmal wirksam (derselbe Auftrag zweimal; Ledger-Frist), Speichern scheitert.
5. `addedByClaude` in der Abschrift, geteilter Laden über `FakeSharedStoreDatabase`.
6. Abholen: 401, 409, 429, 5xx, Netz, Kennung unlesbar, Obergrenze 15, Sperre, ohne Sitzung; nicht ausführbare Art.
7. Trigger: Start und Vordergrund senden dann abholen; Speichern und Import nie.
