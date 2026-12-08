# Kontext: feat-294-auftragsarten (Issue #294, Epic #279 Schritt A7)

## Auftrag (Wortlaut der Vorgaben, für Wiedereinstieg)
- Eine Workflow-Runde in eigenem Worktree, eine Sitzung. Erster roter Test ist ein Auftrag aus `contracts/claude/` (Beispiele = Testfälle).
- Vorlage `Shared/Services/OrderExecutor.swift` aus henemm/loose-ends, Stand df675ef (lokal `/Users/hem/Developer/Loose_Ends`, `git show df675ef:…`); übernommene Dateien nennen in Zeile 1 Herkunft und Anpassung.
- PO 2026-12-07: Claude-Verbindung nicht hinter dem Entwicklermodus; Entscheidungen aus Loose Ends übernehmen, nichts neu erfinden.
- Fertig: jede Auftragsart wirkt im Simulator `Restock-Validate-iMac` gegen `server/scripts/dev-up.sh` ohne Zutun, Belegbilder hell und dunkel, Rückmeldung an Claude (done, rejected, stale) stimmt.
- ≤ 250 Zeilen App-Code, sonst anhalten und Zahl melden. Sperren `/tmp/heavy-build.lock`, `/tmp/loose-ends-testlauf.lock` per mkdir.
- Neue lange UI-Testklassen nicht in vollen CI-Teil (Teil E existiert). Vor Neustart einer Prüfung Protokoll jedes roten Teils lesen; übernehmen nur auf vollständig grünem letztem Stand.
- Nichts auf Hennings Geräten. Am Ende Issue und eigenen herdr-Arbeitsbereich (w32) schließen. Vorgänger-Arbeitsbereich #293 war schon geschlossen.

## Betroffene Stellen
- `SmartCart/Claude/OrderExecutor.swift` (105 Z.): heute nur `add_items`; die fünf anderen Arten → `.skip` (`otherKinds`). Formprüfung per `JSONSerialization`. `execute` ist synchron, `@MainActor`, Nähte `now`, `save`, `push`.
- `SmartCart/Claude/OrderPuller.swift`: ruft `execute(order)` synchron; `.skip` meldet nichts.
- `SmartCart/Models/ShoppingItem.swift:414/437`: `markCompleted()` / `markPending()` setzen `lastModified`, Kaufdatensatz, Widget-Reload. Der Einkaufsweg wird separat über `Store.recordCheckOff/recordUncheck` gelernt (StoreDetailView.toggle, CheckoffQueue) — Aufträge rufen das NICHT (AC Issue).
- Bearbeiten: `EditItemView.save()` (Menge → `quantity`, `quantityAmount`, `quantitySource = "user"`; Einheit; Notiz; Preisneuberechnung bei Einheitwechsel `applyPriceEdit` statisch; Ladenwechsel mit Löschvermerk im alten geteilten Laden + Push beider).
- Dringend: `StoreDetailView` Wischen: `isUrgent.toggle()`, `lastModified`, Push.
- Laden ändern: `HomeView.correctQuickAddStore(to:)` (Lücke 2, merkt Korrektur), `QuickAddTargetViews.assign(_:to:remember:)` (Lücke 1), beide `adoptCategory(of:from:)` + `item.store =` + save + push, ohne `lastModified`; `EditItemView` mit Löschvermerk.
- Löschen: `StoreDetailView.deleteItem` / `EditItemView.deleteItem`: in geteiltem Laden erst `await SharedStoreService.shared.recordLocalDeletion` (Actor), dann `context.delete`, dann Push; sonst nur `context.delete`.
- Lücken 3/4 (Einheit ohne `lastModified`): `ReceiptScannerView.swift:275` (`.rateOnly`, `unit = "g"`), `CommunityPriceService.swift:289` (`unitOverride`).

## Vertrag (maßgeblich)
- `docs/vertrag/claude-verbindung.md` Abschnitte „Aufträge auf vorhandene Artikel“, „Ergebnis“, „Verhalten der App beim Abholen“, „Befund lastModified“.
- Prüfreihenfolge: Form (`invalid`) → Artikel/Ziel-Laden vorhanden und aktiv (`missing`) → erwarteter Stand in ganzen Sekunden (`stale`) → Zustand passt zur Art (`invalid`). Danach ein Schreiben.
- Ergebnis trägt `itemID`, wo ein Artikel betroffen ist.
- Schema `contracts/claude/schema/order-v1.schema.json`: `additionalProperties:false`, UUID groß, Zeitstempel `YYYY-MM-DDTHH:MM:SSZ`, `fields` minProperties 1, quantity >0 ≤9999, unit ≤20 (bekannte Einheit der Schnell-Eingabe oder leer), note ≤500, urgent bool.
- Beispiele valid: `order-check_off`, `order-uncheck`, `order-update_item`, `order-move_item`, `order-withdraw_item`, `result-check_off`, `result-stale`, `result-missing`, `result-invalid`; invalid: `order-check_off-ohne-stand`, `order-move_item-ohne-laden`, `order-uncheck-kleine-kennung`, `order-update_item-*`, `order-withdraw_item-version-2`, `order-zusatzschluessel`, `order-delete_item`, `order-create_store`.
- `addedByClaude` = Kennungsliste `OrderLedger.addedItems()` (App-Gruppe).

## Vorlage Loose Ends
`OrderExecutor` dort: je Art eine Funktion, Prüfungen vor dem ersten Schreiben, `commit` mit Rollback, `same()` vergleicht in ganzen Sekunden (`ISO8601Format`), `refuse(order, reason, task:)` mit Kennung. Übernommen wird dieses Muster, nicht die Revisions-Logik (gibt es in Restock nicht).

## Vorhandene Tests / Werkzeuge
- `RestockTests/OrderExecutorTests.swift` (A6-T7…T22), `OrderPullerTests.swift`, `OrderFixtures` (Laden, Artikel, `contract(…)`).
- A6-T7c erwartet heute `.skip` für `order-zusatzschluessel.json` → wird in A7 zu `rejected/invalid` (gewollte Änderung).
- Durchlauf-Muster A6: `docs/specs/services/claude-auftraege-abholen.md` A6-T44 (dev-up.sh, `MCP_TOKEN`, Launch-Argumente `-claudeDebugServiceForUITests`, `-claudeDebugSessionForUITests`), Belege unter `docs/artifacts/claude-auftraege-abholen/`.

## Risiken
- Löschen in geteiltem Laden braucht Löschvermerk vor dem lokalen Löschen (Actor, `await`) → `execute` wird `async` (Puller ruft schon in async-Kontext).
- `move_item` aus/in geteilte Läden: Löschvermerk im alten Laden wie `EditItemView`, sonst Wiederauferstehung.
- Neue Pflicht „lastModified“ an zwei View-Wegen (Lücken 1/2) über eine gemeinsame Fassade; UI-Tests der Schnell-Eingabe dürfen nicht brechen.
- Einheiten-Lücken 3/4 nur bei tatsächlicher Änderung `lastModified` setzen (Abgleich last-write-wins).

## Analysis

**Art:** Feature (Epic-Schritt A7). **Risiko:** mittel–hoch: Aufträge von außen ändern und löschen Nutzerdaten, auch in geteilten Läden.

### Befunde (Explore + eigene Lektüre)
- Aufrufer: `TranscriptTrigger.swift:47` baut `OrderPuller(account:, execute: OrderExecutor(container:, ledger:).execute, device:)`; der Puller ruft `execute(order)` in `OrderPuller.swift:60` (schon in `async`). Tests: 8 Aufrufe in `OrderExecutorTests`, 1 in `OrderPullerTests:248`.
- Einheiten der Schnell-Eingabe: `QuickAddParser.knownUnits` (`QuickAddParser.swift:11`, privat).
- Lücke 1/2 nur über UI-Tests abgedeckt (`QuickAddAssignmentUITests`: `testChangeStoreMovesItemAndRemembersCorrection`, `testAcceptAllAssignsEverythingAndRemovesCard`, `testChoosingStoreForOneItemLeavesTheOtherOpen`); Lücke 3 `ReceiptLearningTests`, `PriceSourceTests`; Lücke 4 `CommunityPriceTests` (ohne `unitOverride`-Fall).
- CI: Unit-Tests in einem Job (`-only-testing:RestockTests`); UI-Teil E = `OWN_CLASSES: "ClaudeSettingsUITests"`. A7 plant keine neue UI-Testklasse (Durchlauf im Simulator ist der Oberflächennachweis, wie A6).

### Varianten (Plan-Agent, Zahlen geschätzt)
| Variante | Kern | App-Zeilen | Bewertung |
|---|---|---|---|
| A1 | `execute` async; Fassade `ShoppingItem.move(to:)` in neuer Datei, beide Ansichtswege nutzen sie; `applyPriceEdit` wiederverwendet; Executor auf zwei Dateien | ~190 | empfohlen |
| A2 | wie A1, Fassade nur im Executor, Ansichten je eine Zeile `lastModified` | ~185 | zwei Wege laufen auseinander |
| B | `execute` bleibt synchron, Löschvermerk in `Task` | ~180 | `done` vor der Wirkung, nicht deterministisch testbar — verworfen |
| C | alles in einer Datei | ~190 | Hauptdatei ~290 Zeilen |

**Entscheidung: A1.** Alternative mit gekippter Entscheidung: B würde die A6-Regel „erst speichern, dann Ledger/melden“ brechen.

### Festlegungen
- Prüfreihenfolge exakt nach Vertrag; Vergleich `expectedLastModified` in ganzen Sekunden (Muster Loose Ends `same()`: beide Seiten als `ISO8601Format()`).
- `check_off`/`uncheck`: `markCompleted()`/`markPending()`, kein `Store.recordCheckOff/recordUncheck`, keine Live-Activity; speichern, Abgleich.
- `update_item`: `quantity` → `quantityAmount`, Anzeige `quantity` (ganze Zahl ohne „.0“), `quantitySource = "user"`; `unit` nur aus den Einheiten der Schnell-Eingabe oder leer, Preis bei Einheitwechsel über `EditItemView.applyPriceEdit` (Zweig „Einheit geändert, Preis automatisch“); `note`; `urgent` → `isUrgent`; `lastModified`. Keine tatsächliche Änderung → `invalid`.
- `move_item`: Fassade (Kategorie übernehmen wie `adoptCategory`, Laden, `assignedTo` leeren, wenn das Ziel kein Mitglied kennt, `lastModified`); Löschvermerk im alten geteilten Laden vor dem Schreiben, Abgleich beider Läden; keine gemerkte Korrektur.
- `withdraw_item`: nur offen und in `OrderLedger.addedItems()`; geteilter Laden: erst `await recordLocalDeletion`, dann löschen, speichern, Abgleich.
- Ergebnis immer mit `itemID` (außer bei unlesbarer Form ohne Kennung des Artikels).
- Lücken 3/4: `lastModified` nur bei tatsächlich geänderter Einheit.
- A6-T7c (`order-zusatzschluessel.json` → `.skip`) wird zu `rejected/invalid`; `.skip` entfällt als Ausgang ganz (alle sechs Arten werden ausgeführt).
- Offene Grenze: Zwischen Prüfung und Schreiben liegt bei geteilten Läden ein `await` auf den Löschvermerk (Actor, nur UserDefaults); der Abholer hält seine Sperre, ein Nutzer-Tipp genau in diesem Moment ist theoretisch möglich und wird hingenommen (dokumentiert).
