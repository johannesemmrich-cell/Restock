---
entity_id: claude-auftraege-ausfuehren
type: feature
created: 2026-12-08
updated: 2026-12-11
status: draft
workflow: feat-294-auftragsarten
tags: [feature, claude-verbindung, auftraege, check_off, uncheck, update_item, move_item, withdraw_item, lastModified, issue-294, epic-279]
---

# Claude-Verbindung A7: abhaken, wieder öffnen, ändern, verschieben, zurückziehen (Issue #294)

## Approval

- [ ] Approved

Kein PO-Entwurf nötig: nichts Sichtbares ändert sich (kein Screen, keine Zeile, kein Sheet, kein Banner, kein neuer Text). Die Artikel
ändern sich in der Oberfläche nur dadurch, dass ein Auftrag von außen sie ändert; die Ansichten selbst bleiben unverändert. Die zwei
Schnell-Eingabe-Wege (Lücken 1 und 2) schreiben über die Fassade `move(to:)` dasselbe wie heute (`adoptCategory` riefen sie schon; ein frisch
erfasster Artikel hat kein `assignedTo`), neu ist nur `lastModified`; das bestätigen die drei UI-Tests der Schnell-Eingabe. Quelle aller
Festlegungen: `docs/context/feat-294-auftragsarten.md` (Abschnitte „Betroffene Stellen“, „Vertrag“, „Vorlage Loose Ends“ und „Analysis“
mit Entscheidung A1 und den Festlegungen). Sie sind entschieden und werden hier nur ausformuliert. Bindend ist der Vertrag
`docs/vertrag/claude-verbindung.md` samt `contracts/claude/`. Aufgesetzt auf A6 (#293, Spec `docs/specs/services/claude-auftraege-abholen.md`,
dort stehen Abholer, Ledger, Kennungsliste und die Formprüfung von `add_items`).

PO-Vorgabe vom 2026-12-07 (gilt wie bei A5 und A6): kein Entwicklermodus-Tor. Schranken sind nur `RSClaudeEnabled` samt Adresse und die
angemeldete Sitzung. Nichts wird auf Hennings Geräten geprüft; Simulator und Rechner sind frei.

## Purpose

Die App führt jetzt alle sechs Auftragsarten aus: zusätzlich zu `add_items` (A6) `check_off` und `uncheck` (abhaken, wieder öffnen),
`update_item` (Menge, Einheit, Notiz, dringend), `move_item` (anderer aktiver Laden) und `withdraw_item` (eigenen, noch offenen
Eintrag von Claude entfernen). Jeder Auftrag trägt einen erwarteten Stand; passt er nicht mehr, ändert sich nichts und Claude erfährt
`stale`. Damit dieser Stand trägt, schließt der Schritt die vier Stellen, an denen die App einen Artikel änderte, ohne `lastModified`
zu setzen (Befund im Vertrag).

## Source

Vorlage ist `henemm/loose-ends`, Stand `df675ef` (`Shared/Services/OrderExecutor.swift`, lokal abrufbar mit
`git -C /Users/hem/Developer/Loose_Ends show df675ef:Shared/Services/OrderExecutor.swift`). Übernommen wird das Muster: je Art eine
Funktion, alle Prüfungen vor dem ersten Schreiben, ein gemeinsames `commit` mit Rollback, Vergleich des erwarteten Stands in ganzen
Sekunden (`same()` über `ISO8601Format`), `refuse(order, reason, …)` mit Kennung. **Nicht übernommen:** die Revisions-Logik (gibt es in
Restock nicht), die Arten und Felder von Loose Ends (Aufgaben, Fälligkeit), das Wort „Aufgabe“. Zeile 1 jeder übernommenen App-Datei
nennt `loose-ends`, `df675ef` und die Anpassung; die Zeile 1 der geänderten Dateien nennt #294.

**Bezeichnung der Tests:** `A7-T1` bis `A7-T40`; im Swift-Code Funktionsname `testA7T<n>_…` (Teilfälle `testA7T7b_…`). Bestandstests
werden mit Datei und echtem Namen genannt (`testA6T…` in `OrderExecutorTests.swift` und `OrderPullerTests.swift`); die Nummern
kollidieren nie mit A6.

### Schnitt der App-Dateien

| Datei | Änderung | Inhalt | App-Zeilen (geschätzt) |
|---|---|---|---|
| `SmartCart/Claude/OrderExecutor.swift` | MODIFY | `execute` wird `async`; `OrderExecution` ohne `.skip`; Formprüfung aller sechs Arten (Schlüssel, Werte); Verteiler auf die fünf Arten; gemeinsame Prüfreihenfolge und Ergebnis mit `itemID`; `otherKinds` entfällt | +45 / -10 |
| `SmartCart/Claude/OrderExecutor+Items.swift` | CREATE | die fünf Ausführungen, `same()`, `commit` mit Rollback, `refuse` | ~95 |
| `SmartCart/Claude/ShoppingItem+Move.swift` | CREATE | Fassade `move(to:)`: Kategorie übernehmen wie `adoptCategory(of:from:)`, Laden setzen, `assignedTo` leeren, wenn das Ziel das Mitglied nicht kennt, `lastModified` | ~20 |
| `SmartCart/Claude/OrderPuller.swift` | MODIFY | `execute` als `@MainActor (Data) async -> OrderExecution`, Aufruf mit `await`, Zweig `.skip` entfällt | +3 / -4 |
| `SmartCart/Services/QuickAddParser.swift` | MODIFY | `knownUnits` als `static func isKnownUnit(_:)` nach außen (die Liste bleibt privat) | +4 |
| `SmartCart/Views/Home/QuickAddTargetViews.swift` | MODIFY | `assign(_:to:remember:)` schreibt über `move(to:)` (Lücke 1) | +2 / -4 |
| `SmartCart/Views/Home/HomeView.swift` | MODIFY | `correctQuickAddStore(to:)` schreibt über `move(to:)` (Lücke 2) | +2 / -4 |
| `SmartCart/Views/Prices/ReceiptScannerView.swift` | MODIFY | Fall `.rateOnly`: `lastModified` nur bei tatsächlich geänderter Einheit (Lücke 3) | +3 |
| `SmartCart/Services/CommunityPriceService.swift` | MODIFY | `unitOverride`: `lastModified` nur bei tatsächlich geänderter Einheit (Lücke 4) | +3 |

`Restock.xcodeproj/project.pbxproj` bekommt die zwei neuen App-Dateien nur im Ziel `Restock` (PBXBuildFile, PBXFileReference, PBXGroup,
PBXSourcesBuildPhase) und die neue Testdatei nur in `RestockTests`. Die Fassade wird weder im Widget- noch im Teilen-Ziel gebraucht
(beide rufen weder `move(to:)` noch die Ansichten); `ShoppingItem.swift` selbst bleibt unverändert.

## Dependencies

| Entität | Art | Zweck |
|---|---|---|
| `OrderExecutor`, `OrderExecution`, `OrderLedger` (A6) | erweitert | Verteiler, Formprüfung, Ergebnisse; Zeilen-Ledger und Kennungsliste bleiben unberührt, neu das Ergebnis-Ledger je Auftrag (#343, Spec `claude-auftraege-ergebnis-ledger.md`; siehe „Ledger und Kennungsliste“) |
| `OrderPuller` (A6), `TranscriptTrigger.startForApp` (A5) | angepasst | `execute` wird `async`; `TranscriptTrigger` baut den Puller weiter mit `OrderExecutor(container:, ledger:).execute` |
| `ShoppingItem.markCompleted()`, `markPending()` | nutzt | setzen `lastModified`, Kaufdatensatz, Widget-Reload; wie der Tipp auf die Zeile |
| `ShoppingItem` (`quantity`, `quantityAmount`, `quantitySource`, `unit`, `note`, `isUrgent`, `store`, `assignedTo`, `lastModified`) | nutzt | Felder von `update_item` und `move_item` |
| `EditItemView.applyPriceEdit` (statisch) | nutzt | Preis bei Einheitwechsel, Zweig „Einheit geändert, Preis automatisch“ |
| `adoptCategory(of:from:)` | nutzt | Kategorie beim Laden wechseln |
| `QuickAddParser` (`knownUnits` → `isKnownUnit`) | erweitert | erlaubte Einheiten von `update_item` (die der Schnell-Eingabe) |
| `Store` (`id`, `isActive`, `shareID`, Mitglieder), `Store.recordCheckOff/recordUncheck` | nutzt bzw. ausdrücklich **nicht** | Aufträge lernen den Einkaufsweg nicht |
| `SharedStoreService.shared.recordLocalDeletion` (Actor), `SyncCoordinator.shared.pushInBackground(_:)` | nutzt | Löschvermerk vor Löschen und Verschieben aus einem geteilten Laden; Abgleich nach dem Speichern |
| `OrderLedger.addedItems()` (App-Gruppe) | nutzt | Menge der Artikelkennungen, die Claude angelegt hat (`addedByClaude`); geprüft mit #343, bleibt (die Kennungsliste ändert sich nicht) |
| `StoreAssignmentOverrideService` | nutzt **nicht** | `move_item` merkt keine Korrektur |
| `QuickAddTargetViews.assign`, `HomeView.correctQuickAddStore`, `ReceiptScannerView.apply`, `CommunityPriceService.apply` | geändert | die vier `lastModified`-Lücken |
| Vertrag Abschnitte „Aufträge“, „Aufträge auf vorhandene Artikel“, „Ergebnis“, „Zustellung“, „Verhalten der App beim Abholen“, „Befund `lastModified`“; Schemata `order-v1.schema.json`, `result-v1.schema.json` | Gegenstelle | Form, Prüfreihenfolge, Ergebnisse |
| Dienst D4/D5/D6 (`/mcp`, `get_order_result`, `/app/orders/*`), `server/scripts/dev-up.sh` (A6, mit `MCP_TOKEN`) | Gegenstelle des Durchlaufs | echter `tools/call` für alle fünf Arten |
| A8 (#295) | Downstream | Weckruf ruft denselben Abholer |

## Vertragsänderungen in diesem Schritt

Sie stehen zuerst im Vertrag (nur Nachführung dessen, was A6 ankündigte) und werden von A7-T37 maschinell geprüft.

- **Abschnitt „Verhalten der App beim Abholen“:** „Ausgeführt wird in dieser Version nur `add_items`.“ lautet künftig „Ausgeführt werden
  alle sechs Arten.“ Die Tabellenzeile „Art, die diese App-Version noch nicht ausführt“ entfällt. Neu: Zeile „Auftrag auf einen
  Artikel, dessen erwarteter Stand nicht mehr stimmt / den es nicht gibt / dessen Zustand nicht zur Art passt“ mit `rejected`
  (`stale` / `missing` / `invalid`), nichts geändert.
- **Abschnitt „Zustellung“:** Der Absatz „Eine App-Version, die eine Art noch nicht ausführt, meldet kein Ergebnis für sie; der Auftrag
  bleibt offen.“ bleibt als Regel für künftige Arten stehen (Satz mit „künftige Version“ ergänzt), nichts anderes ändert sich.
- **Abschnitt „Befund `lastModified`“:** Die vier Lücken stehen künftig als „geschlossen mit Issue #294“ mit je einem Satz Wirkung;
  die Grenze „zwei Änderungen in derselben Sekunde“ bleibt.
- Keine Änderung an Schemata, Beispielen, Ergebnisformen oder Dienst.

## Lösung

### Verteiler und Prüfreihenfolge (`OrderExecutor.swift`)

`execute(_ body: Data) async -> OrderExecution`, weiter `@MainActor`, mit den Nähten `now`, `save`, `push`. Das Ergebnis ist `.report(Data)`
oder `.stopped(Reason)`; `.skip` entfällt, alle sechs Arten werden ausgeführt. Der Puller ruft schon in `async`-Kontext und wartet mit
`await` (eine Änderung in `OrderPuller.swift`, kein neues Verhalten).

Reihenfolge, je Art gleich, **genau nach Vertrag**:

1. **Form (`invalid`):** Körper ist ein JSON-Objekt, `id` eine UUID in Großbuchstaben (sonst `stopped(.unreadableOrder)` wie A6),
   `version` 1, `kind` eine der sechs. Nur die Schlüssel der Art (`additionalProperties: false`), alle Pflichtschlüssel vorhanden:
   - `check_off`, `uncheck`, `withdraw_item`: `itemID` (UUID, Großbuchstaben), `expectedLastModified` (Muster
     `YYYY-MM-DDTHH:MM:SSZ`, kein Bruchteil, gültiges Datum).
   - `move_item`: dazu `storeID` (UUID).
   - `update_item`: dazu `fields` als Objekt mit mindestens einem und nur den Schlüsseln `quantity` (Zahl, >0, höchstens 9999), `unit`
     (Text bis 20 Zeichen, eine bekannte Einheit der Schnell-Eingabe oder leer), `note` (Text bis 500 Zeichen, leer entfernt), `urgent`
     (Bool). Die Zahl `quantity` ist kein Bool und kein Text; `0`, negativ, über 9999 sind `invalid`.
   Eine Formverletzung wird `rejected/invalid` gemeldet; die Meldung trägt die `orderID` und, wenn die `itemID` als UUID in
   Großbuchstaben lesbar ist, auch sie.
2. **Vorhanden und aktiv (`missing`):** Der Artikel mit `itemID` existiert auf dem Gerät, auch der Laden des Artikels ist aktiv (ein Artikel ohne Laden zählt als vorhanden); bei `move_item` ist der Ziel-Laden vorhanden
   und aktiv (`Store.isActive`). Fehlt etwas, `rejected/missing` mit `itemID`.
3. **Erwarteter Stand (`stale`):** `expectedLastModified` und `item.lastModified` werden **in ganzen Sekunden** verglichen, beide Seiten
   über `ISO8601Format()` als Text (Muster `same()` der Vorlage). Ein Bruchteil auf dem Gerät (`18:12:40.7`) verfälscht den Vergleich
   nie; ein anderer Sekundenwert ist `stale`.
4. **Zustand passt zur Art (`invalid`):** `check_off`, `update_item`, `move_item`, `withdraw_item` nur an offenen Artikeln, `uncheck`
   nur an abgehakten; `move_item` nicht in den Laden, in dem der Artikel schon steht; `withdraw_item` nur an Artikeln, deren Kennung
   in `OrderLedger.addedItems()` steht; `update_item` nur, wenn mindestens ein Feld sich tatsächlich ändert (Menge, Einheit, Notiz oder
   Dringend unterscheiden sich vom aktuellen Wert).
5. **Danach ein Schreiben** (siehe „Schreiben“). Vor Schritt 5 wird nichts am Container, am Zeilen-Ledger, an der Kennungsliste, am
   Abgleich und an den `UserDefaults` verändert; bei jeder Ablehnung steht `context.hasChanges` auf `false`. Das Ergebnis-Ledger (#343)
   wird erst nach der Entscheidung geschrieben, auch bei einer Ablehnung.

Das Ergebnis trägt in allen Ausgängen `orderID`; wo ein Artikel betroffen ist (alle fünf Arten, jede Ablehnung nach Schritt 1 und jede
Ablehnung in Schritt 1 mit lesbarer `itemID`) auch `itemID`, kodiert mit sortierten Schlüsseln, UUIDs in Großbuchstaben, nach
`result-v1.schema.json`. Bei `done` ohne Zeilen: `{outcome: done, orderID, itemID}`; `lines` gibt es nur bei `add_items`.

### Ausführung der fünf Arten (`OrderExecutor+Items.swift`)

Alle auf dem Hauptkontext (`container.mainContext`), nach den Prüfungen in einem Zug.

- **`check_off` / `uncheck`:** `item.markCompleted()` bzw. `item.markPending()`. Aufträge rufen **nicht** `Store.recordCheckOff` und
  `Store.recordUncheck` (der Einkaufsweg lernt nur aus Tipps der Nutzer), keine Live-Activity. `lastModified` setzt `markCompleted`
  bzw. `markPending` selbst; der Kaufdatensatz und der Widget-Reload entstehen dort wie beim Tipp auf die Zeile. Speichern, Abgleich
  des Ladens.
- **`update_item`:** `quantity` → `quantityAmount`; die Anzeige `quantity` ist die Zahl als Text, ganzzahlig ohne „.0“ (`3`, sonst `1,5`
  in der Schreibweise der Schnell-Eingabe); `quantitySource = "user"`. `unit`: gesetzt oder (leer) entfernt
  (Schreibweise wie genannt, Maßkürzel klein; nur andere Groß-/Kleinschreibung ist keine Änderung, Issue #345); ändert sich die Einheit und
  ist der Preis automatisch hergeleitet, rechnet `EditItemView.applyPriceEdit` im Zweig „Einheit geändert, Preis automatisch“. `note`:
  gesetzt, leer entfernt (`""`, das Feld ist nicht optional). `urgent` → `isUrgent`. `lastModified = now()`. Nicht genannte Felder bleiben; Name, Kategorie,
  Laden, Preis ändern sich nie (Preis nur über `applyPriceEdit`).
- **`move_item`:** über die Fassade `ShoppingItem.move(to:)`: Kategorie wie `adoptCategory(of:from:)`, `store` setzen, `assignedTo` leeren,
  wenn das Ziel das Mitglied nicht kennt, `lastModified = now()`. **Keine** gemerkte Korrektur (`StoreAssignmentOverrideService`
  unverändert). Liegt der Artikel in einem geteilten Laden (`shareID`), wird **vor** dem Schreiben im alten Laden der Löschvermerk
  gesetzt (`await SharedStoreService.shared.recordLocalDeletion`, Muster `EditItemView`), sonst käme der Artikel aus dem alten Laden
  wieder; nach dem Speichern wird der Abgleich **beider** Läden angestoßen.
- **`withdraw_item`:** Artikel löschen wie `StoreDetailView.deleteItem`: in einem geteilten Laden erst `await recordLocalDeletion`, dann
  `context.delete`, sonst nur `context.delete`; speichern, Abgleich des Ladens. Nur offene Artikel mit Kennung in `addedItems()`;
  alles andere ist `rejected/invalid` (der Artikel des Nutzers, der abgehakte, der von einem anderen Mitglied eingetragene).

**Schreiben (`commit`):** Prüfungen, danach (nur bei geteiltem Laden) der Löschvermerk, dann Änderung am Container, `save(context)`.
Scheitert das Speichern: `context.rollback()`, ein in diesem Auftrag gesetzter Löschvermerk wird zurückgenommen
(`await SharedStoreService.shared.discardLocalDeletion(shareID:itemID:)`, neue Gegenfunktion zu `recordLocalDeletion`, entfernt genau
diese Kennung; ein stehen gebliebener Vermerk würde den lokal noch vorhandenen Artikel beim nächsten Abgleich bei den anderen
Mitgliedern entfernen), **nichts melden**, Ausgang `stopped(.executionFailed)`, der Auftrag kommt nach 10 Minuten wieder (Muster A6).
Die Löschvermerk-Naht des Executors hat deshalb zwei Richtungen (setzen, zurücknehmen). Nach erfolgreichem Speichern: `push` einmal mit den betroffenen Läden (alter und neuer Laden bei `move_item`, ein
Laden sonst; Läden ohne `shareID` ignoriert der Koordinator wie bisher), dann das Ergebnis `done`.

### Ledger und Kennungsliste

Das Zeilen-Ledger gilt nur für Zeilen von `add_items`. Die fünf Arten schreiben kein Zeilen-Ledger und keine Kennungsliste, aber seit #343
das Ergebnis-Ledger je Auftrag (`claudeOrderResultLedger`, Spec `claude-auftraege-ergebnis-ledger.md`): Wiederholt sich ein entschiedener
Auftrag (die Rückmeldung ging verloren), liefert die App das gemerkte Ergebnis, ohne zu prüfen, zu speichern oder abzugleichen. Nur auf einem
anderen Gerät oder nach 60 Tagen prüft die Wiederholung neu und meldet `stale` (`check_off`, `uncheck`, `update_item`, `move_item`:
`lastModified` ist weitergerückt) oder `missing` (`withdraw_item`: der Artikel ist weg). Eine Kennung bleibt nach `withdraw_item` in der Kennungsliste stehen
(harmlos: es gibt den Artikel nicht mehr).

### Offene Lücken (`lastModified`)

1. **`QuickAddTargetViews.assign(_:to:remember:)`:** schreibt über `move(to:)`; das „Merken“ (`remember`) bleibt in der Ansicht.
2. **`HomeView.correctQuickAddStore(to:)`:** schreibt über `move(to:)`; die gemerkte Korrektur bleibt in der Ansicht.
3. **`ReceiptScannerView.apply`, Fall `.rateOnly`:** `lastModified = Date()` nur, wenn `item.unit` vor dem Setzen nicht schon `"g"` war.
4. **`CommunityPriceService.apply`, `unitOverride`:** `lastModified = Date()` nur, wenn `unitOverride` sich vom aktuellen `item.unit`
   unterscheidet. Reine Preisänderungen ohne Einheitwechsel setzen `lastModified` weiterhin nicht (Preise stehen nicht in der Abschrift).

## Scope

### Affected Files

| Datei | Änderung | Beschreibung |
|---|---|---|
| `SmartCart/Claude/OrderExecutor.swift` | MODIFY | async, Formprüfung der sechs Arten, Verteiler, Ergebnis mit `itemID`; `.skip` entfällt |
| `SmartCart/Claude/OrderExecutor+Items.swift` | CREATE | die fünf Ausführungen, `same()`, `commit`, `refuse` |
| `SmartCart/Claude/ShoppingItem+Move.swift` | CREATE | Fassade `move(to:)` |
| `SmartCart/Claude/OrderPuller.swift` | MODIFY | `await`, kein `.skip` |
| `SmartCart/Services/QuickAddParser.swift` | MODIFY | `isKnownUnit` |
| `SmartCart/Views/Home/QuickAddTargetViews.swift` | MODIFY | Lücke 1 |
| `SmartCart/Views/Home/HomeView.swift` | MODIFY | Lücke 2 |
| `SmartCart/Views/Prices/ReceiptScannerView.swift` | MODIFY | Lücke 3 |
| `SmartCart/Services/CommunityPriceService.swift` | MODIFY | Lücke 4 |
| `SmartCart/Services/SharedStoreService.swift` | MODIFY | `discardLocalDeletion(shareID:itemID:)` (Rücknahme eines Löschvermerks bei Speicherfehler, ~5 Zeilen) |
| `Restock.xcodeproj/project.pbxproj` | MODIFY | zwei App-Dateien (Ziel `Restock`), eine Testdatei (`RestockTests`) |
| `scripts/test_claude_folder_targets.py` | MODIFY | neue Dateien, Zeile 1, Doku-Greps, Wächter „kein `.skip`“ |
| `RestockTests/OrderExecutorTests.swift` | MODIFY | A6-T7c wird `rejected/invalid`; Aufrufe mit `await` |
| `RestockTests/OrderExecutorItemsTests.swift` | CREATE | A7-T1 bis A7-T31 |
| `RestockTests/OrderPullerTests.swift` | MODIFY | `await`; A6-T32/T32b an die neue Lage angepasst; `.skip`-Fake ersetzt |
| `RestockTests/CommunityPriceTests.swift`, `RestockTests/ReceiptLearningTests.swift` | MODIFY | Tests der Lücken 3 und 4 |
| `docs/vertrag/claude-verbindung.md` | MODIFY | Nachführung (siehe oben) |
| `docs/context/projektwissen.md` | MODIFY | ein Absatz mit Verweis auf diese Spec |
| `docs/artifacts/claude-auftraege-ausfuehren/` | CREATE | Durchlauf-Beleg: Protokoll, Belegbilder hell und dunkel je Art |

`CLAUDE.md` bleibt unverändert (keine neue dauerhafte Regel oder Stolperfalle).

### Estimated Changes

- App-Dateien: **10** (zwei neu, acht geändert); Grenze der globalen Regeln: 4 bis 5. **Begründung der Überschreitung:** Fünf Dateien tragen die
  Funktion (`OrderExecutor`, `OrderExecutor+Items`, `ShoppingItem+Move`, `OrderPuller`, `QuickAddParser`); die vier weiteren sind
  Einzeiler-Änderungen (2 bis 4 Zeilen), die das Issue ausdrücklich als Akzeptanzkriterium verlangt (die vier `lastModified`-Lücken, ohne
  die der erwartete Stand nicht trägt) und die an `ShoppingItem+Move` bzw. `ShoppingItem.unit` hängen. Die Alternative „zwei Schritte“
  steht unter „Alternativen“ (Variante D). Die zehnte Datei (`SharedStoreService`, ~5 Zeilen) ist die Rücknahme des Löschvermerks,
  ohne die ein Speicherfehler einen Artikel bei anderen Mitgliedern entfernen könnte.
- Zeilen App-Code: geschätzt **~190** (45 + 95 + 20 + 3 + 4 + 2 + 2 + 3 + 3 + 5 = 182, aufgerundet ~190), Grenze 250. Gezählt mit
  `git diff --numstat origin/main -- SmartCart/`, Testcode zählt nicht. **Wird die Grenze überschritten, hält die Sitzung an und meldet
  die Zahl.** Funktionen höchstens 50 Zeilen (`OrderExecutor+Items.swift` ist deshalb je Art eine Funktion).
- Tests: 40 Fälle (A7-T1 bis A7-T40), davon 31 in `OrderExecutorItemsTests.swift`.

## Side-Effects

- **Geändert:** siehe Affected Files. **Neu:** `OrderExecutor+Items.swift`, `ShoppingItem+Move.swift`, `OrderExecutorItemsTests.swift`,
  Beleg unter `docs/artifacts/claude-auftraege-ausfuehren/`.
- **Datenänderungen von außen:** Aufträge ändern und löschen Nutzerdaten, auch in geteilten Läden (Risiko mittel bis hoch). Schutz: erwarteter
  Stand, Prüfreihenfolge vor dem Schreiben, `withdraw_item` nur für eigene offene Einträge, Rollback, Löschvermerk vor Löschen und Verschieben.
- **Geänderte Bestandsverhalten:** `HomeView.correctQuickAddStore` und `QuickAddTargetViews.assign` setzen jetzt `lastModified` (gewollt, Lücken
  1 und 2); schreiben sie über `move(to:)`, übernimmt die Fassade die Kategorie wie `adoptCategory` und leert `assignedTo` bei einem Ziel, das das
  Mitglied nicht kennt. Die Wirkung auf die drei UI-Tests der Schnell-Eingabe (`QuickAddAssignmentUITests`: `testChangeStoreMovesItemAndRemembersCorrection`,
  `testAcceptAllAssignsEverythingAndRemovesCard`, `testChoosingStoreForOneItemLeavesTheOtherOpen`) wird durch deren Lauf belegt, sie dürfen nicht brechen.
- **Abgleich last-write-wins:** Lücken 3 und 4 setzen `lastModified` nur bei tatsächlicher Einheitänderung, damit ein unveränderter Artikel nicht
  den Abgleich mit anderen Mitgliedern überstimmt.
- **Keine neuen** Schlüssel in App-Gruppen-`UserDefaults`, `@AppStorage`-Schlüssel, Berechtigungen, Entitlements, `Info.plist`, `PrivacyInfo.xcprivacy`,
  Launch-Argumente, `@Model`, gespiegelten Felder (`MirroredSchemaSnapshotTests` unverändert grün), **kein CloudKit-Schema-Schritt**. Keine neuen Texte
  (`String(localized:)` entfällt), keine Audio- oder Textdateien, keine neue Abhängigkeit.
- Ein ausgeführter Auftrag speichert selbst und löst darüber genau eine weitere Sendung der Abschrift aus (A6-Verhalten), aber kein Abholen.
- Die Verbindung bleibt im ausgelieferten Stand aus (`RSClaudeEnabled` Standard `false`); A7 schaltet nichts ein.

## Implementation Details

`OrderExecutor` bleibt der zustandslose `@MainActor`-Typ aus A6 mit eingespeisten Nähten (Container, Ledger, Uhr, Speichern, Abgleich), damit alle
Tests ohne App-Gruppe und ohne CloudKit laufen (In-Memory-Container mit `cloudKitDatabase: .none`). Die Löschvermerk-Naht ist ein weiterer Parameter
(Vorgabe: `SharedStoreService.shared.recordLocalDeletion`), damit Tests die Reihenfolge Vermerk, Löschen, Speichern aufzeichnen können. Der Hauptkontext ist der einzige
Ort, an dem geschrieben wird. Texte (Namen, Notizen) gehen nie ins Protokoll; Protokollzeilen enthalten nur feste Fallnamen oder Fehlertypen. Die Reihenfolge der
Tests unter „Test Plan“ ist die Reihenfolge der Umsetzung (TDD): A7-T1 ist der erste rote Test und nimmt den Auftrag aus `contracts/claude/valid/order-check_off.json`.

## Test Plan

### Automated Tests (TDD RED)

Alle Swift-Tests laufen im Unit-Job (`scripts/qa-unit-tests.sh`, Sperren `/tmp/heavy-build.lock` und `/tmp/loose-ends-testlauf.lock` per `mkdir`). Beispiele
werden über `#filePath` aus `contracts/claude/` gelesen. Der Artikel der Beispiele hat die Kennung `1E7E0000-0000-4000-8000-000000000001`, der Stand
`2026-12-05T18:12:40Z`. Keine UI-Testklasse entsteht: nichts Sichtbares ändert sich; wäre eine nötig, käme sie in CI-Teil E, nie in einen vollen Teil.
„Nichts ändert sich“ heißt in jedem Test: Artikel und Läden im Container gleich, `context.hasChanges == false`, Zeilen-Ledger und Kennungsliste gleich, kein Aufruf der
Abgleich-Naht, kein Löschvermerk.

`RestockTests/OrderExecutorItemsTests.swift` (In-Memory-Container, eigene `UserDefaults`-Suite, Uhr als Schein, Nähte als Aufzeichnung):

- [ ] A7-T1 (erster roter Test, `check_off`): GIVEN ein offener Artikel mit Kennung und Stand aus dem Beispiel und `valid/order-check_off.json` WHEN ausgeführt THEN `done` mit `orderID` und `itemID`, der Artikel ist abgehakt (`isCompleted`), `lastModified` ist die Uhrzeit des Tests, der Kaufdatensatz wie beim Tipp (`markCompleted`), ein Abgleich für den Laden angestoßen.
- [ ] A7-T2 (kein Einkaufsweg, AC Issue): GIVEN derselbe Auftrag WHEN ausgeführt (und danach `uncheck`) THEN sind die Felder, die `Store.recordCheckOff` und `recordUncheck` schreiben, unverändert; GIVEN die Quelltextdatei `OrderExecutor+Items.swift` THEN kommen `recordCheckOff`, `recordUncheck` und `StoreAssignmentOverrideService` nicht vor.
- [ ] A7-T3 (`uncheck`): GIVEN ein abgehakter Artikel (Stand wie im Beispiel `valid/order-uncheck.json`, Artikelkennung aus dem Beispiel) WHEN ausgeführt THEN `done` mit `itemID`, Artikel offen, `lastModified` gesetzt (`markPending`), Einkaufsweg unverändert.
- [ ] A7-T4 (`update_item`, Beispiel): GIVEN ein offener Artikel mit anderer Menge, Einheit, Notiz und `isUrgent == false` und `valid/order-update_item.json` (`quantity` 3, `unit` `l`, `note` leer, `urgent` true) WHEN ausgeführt THEN `done`, `quantityAmount == 3`, Anzeige `quantity == "3"`, `quantitySource == "user"`, `unit == "l"`, `note == nil`, `isUrgent == true`, `lastModified` gesetzt; Name, Kategorie, Laden unverändert.
- [ ] A7-T5 (`update_item`, einzelne Felder und Einheit): GIVEN je ein Auftrag mit nur `quantity` (1,5), nur `unit` (leer), nur `note`, nur `urgent` WHEN ausgeführt THEN nur dieses Feld ändert sich, die anderen bleiben; die Anzeige von 1,5 ist `1,5` (kein „1.5“), die von 2 ist `2`; eine Einheit wechselt bei automatisch hergeleitetem Preis den Preis über `applyPriceEdit`, bei gesetztem eigenem Preis nicht.
- [ ] A7-T6 (`update_item` ohne Änderung): GIVEN ein Auftrag, dessen Felder dem Artikel schon entsprechen WHEN ausgeführt THEN `rejected/invalid` mit `itemID`, nichts ändert sich (auch `lastModified` nicht).
- [ ] A7-T7 (`move_item`, Beispiel): GIVEN ein offener Artikel in Laden A und `valid/order-move_item.json` mit Laden B (aktiv, andere Kategorien) WHEN ausgeführt THEN `done` mit `itemID`, `store` ist B, die Kategorie wurde wie bei `adoptCategory` übernommen, `lastModified` gesetzt, **keine** gemerkte Korrektur (`StoreAssignmentOverrideService` unverändert), Abgleich angestoßen.
- [ ] A7-T7b (`move_item`, Mitglied): GIVEN `assignedTo` ist ein Mitglied, das Laden B nicht kennt WHEN verschoben THEN ist `assignedTo` leer; kennt B das Mitglied, bleibt es.
- [ ] A7-T8 (`move_item`, Ziel): GIVEN ein unbekannter oder deaktivierter Ziel-Laden THEN `rejected/missing` mit `itemID`; GIVEN der Laden, in dem der Artikel schon steht THEN `rejected/invalid`; GIVEN ein Artikel ohne Laden und ein aktiver Laden THEN `done`.
- [ ] A7-T9 (`withdraw_item`, Beispiel): GIVEN ein offener Artikel, dessen Kennung in `OrderLedger.addedItems()` steht, und `valid/order-withdraw_item.json` WHEN ausgeführt THEN `done` mit `itemID`, der Artikel ist gelöscht, Abgleich des Ladens angestoßen.
- [ ] A7-T10 (`withdraw_item`, nur eigene offene, AC Issue): GIVEN ein offener Artikel des Nutzers (nicht in der Kennungsliste), ein abgehakter Artikel von Claude und ein Artikel, den ein anderes Mitglied eingetragen hat WHEN je `withdraw_item` mit richtigem Stand THEN je `rejected/invalid` mit `itemID`, alle drei Artikel bestehen unverändert weiter.
- [ ] A7-T11 (Form, Beispiele): GIVEN alle `invalid/order-*.json` der fünf Arten (`order-check_off-ohne-stand`, `order-move_item-ohne-laden`, `order-uncheck-kleine-kennung`, `order-update_item-leere-felder`, `-menge-null`, `-name`, `-preis`, `order-withdraw_item-version-2`) sowie `order-zusatzschluessel`, `order-delete_item`, `order-create_store` WHEN ausgeführt THEN je `rejected/invalid` mit `orderID` (und `itemID`, wenn lesbar), nichts ändert sich; `order-uncheck-kleine-kennung` trägt keine `itemID` im Ergebnis (nicht in Großbuchstaben).
- [ ] A7-T12 (Form, je Art): GIVEN je Art ein Zusatzschlüssel, ein fehlender Pflichtschlüssel, `expectedLastModified` mit Millisekunden, als Zahl oder ohne `Z`, `itemID`/`storeID` klein geschrieben, `fields` als Liste, `quantity` als Text oder Bool, `unit` mit mehr als 20 Zeichen oder unbekannter Einheit (`parsec`), `note` mit 501 Zeichen, `urgent` als Zahl WHEN ausgeführt THEN je `rejected/invalid`, nichts ändert sich; `unit: ""` und `note: ""` sind gültig.
- [ ] A7-T13 (Prüfreihenfolge): GIVEN (a) Formfehler und unbekannter Artikel THEN `invalid`; (b) unbekannter Artikel und falscher Stand THEN `missing`; (c) unbekannter Ziel-Laden und falscher Stand THEN `missing`; (d) falscher Stand und falscher Zustand (`check_off` an abgehaktem Artikel) THEN `stale`; (e) richtiger Stand und falscher Zustand THEN `invalid`; je Fall nichts geändert und `itemID` im Ergebnis.
- [ ] A7-T14 (`stale`, Beispiel `valid/result-stale.json`): GIVEN `lastModified` des Artikels ist später als der erwartete Stand WHEN je Art ausgeführt THEN `rejected/stale` mit `itemID`, nichts ändert sich; das Ergebnis entspricht der Form von `valid/result-stale.json`.
- [ ] A7-T15 (ganze Sekunden): GIVEN `lastModified == 18:12:40.700` und erwartet `18:12:40Z` THEN `done`; GIVEN `18:12:41.200` und erwartet `18:12:40Z` THEN `stale`; GIVEN `18:12:39.999` und erwartet `18:12:40Z` THEN `stale`.
- [ ] A7-T16 (Zustand, alle Arten): GIVEN `check_off` an abgehaktem, `uncheck` an offenem, `update_item`, `move_item` und `withdraw_item` an abgehaktem Artikel (jeweils richtiger Stand) THEN je `rejected/invalid` mit `itemID`, nichts ändert sich.
- [ ] A7-T17 (Ergebnisform): GIVEN jedes `done` und jede Ablehnung der fünf Arten WHEN das Ergebnis kodiert ist THEN trägt es `orderID` und (wo ein Artikel betroffen ist) `itemID`, kein `lines`, UUIDs in Großbuchstaben, sortierte Schlüssel; es entspricht `valid/result-check_off.json`, `result-stale.json`, `result-missing.json`, `result-invalid.json`.
- [ ] A7-T18 (nichts ändert sich bei Ablehnung, gesammelt): GIVEN alle Ablehnungen aus A7-T6, T8, T10 bis T16 WHEN ausgeführt THEN Container, `hasChanges`, Zeilen-Ledger, Kennungsliste, Abgleich-Naht und Löschvermerk-Naht unverändert; kein Artikel wird gelöscht; das Ergebnis-Ledger enthält danach genau den abgelehnten Auftrag (#343).
- [ ] A7-T19 (geteilter Laden, `withdraw_item`): GIVEN ein Laden mit `shareID` und `SharedStoreService(database: FakeSharedStoreDatabase(…))` wie in `SharedStoreSchemaTests` WHEN `withdraw_item` ausgeführt wird THEN steht der Löschvermerk **vor** dem Löschen (aufgezeichnete Reihenfolge: Vermerk, Löschen, Speichern, Abgleich), genau ein Abgleich für diesen Laden, der Artikel erscheint nach dem Abgleich nicht wieder.
- [ ] A7-T20 (geteilter Laden, `move_item`): GIVEN ein Artikel in einem geteilten Laden und ein Auftrag in einen anderen Laden WHEN ausgeführt THEN Löschvermerk im alten Laden vor dem Verschieben, danach Abgleich **beider** Läden (genau ein Aufruf mit beiden); GIVEN der Artikel kommt aus einem nicht geteilten Laden THEN kein Löschvermerk, Abgleich nur für den Ziel-Laden, wenn er geteilt ist.
- [ ] A7-T21 (geteilter Laden, Rest): GIVEN `check_off`, `uncheck` und `update_item` in einem geteilten Laden WHEN ausgeführt THEN je ein Abgleich dieses Ladens, kein Löschvermerk; GIVEN ein nicht geteilter Laden THEN der Abgleich ändert dort nichts (wie bisher).
- [ ] A7-T22 (Speichern scheitert): GIVEN die Speicher-Naht wirft WHEN je Art ausgeführt THEN `rollback`, Artikel wie vorher, Ausgang `stopped(.executionFailed)`, kein Ergebnis, Zeilen-Ledger, Kennungsliste, Ergebnis-Ledger (nicht gemerkt, #343) und Abgleich unverändert; bei `withdraw_item` und `move_item` in einem geteilten Laden ist der Löschvermerk danach wieder entfernt (`pendingDeletions` wie vor dem Auftrag); GIVEN die Wiederholung mit funktionierendem Speichern THEN wird der Auftrag `done`.
- [ ] A7-T23 (Wiederholung nach `done`): GIVEN derselbe Auftrag nach erfolgreicher Ausführung ein zweites Mal WHEN ausgeführt THEN liefert die App dasselbe `done`-JSON aus dem Ergebnis-Ledger (#343), nichts wird ein zweites Mal wirksam; `rejected/stale` bei `check_off`, `uncheck`, `update_item`, `move_item` bzw. `rejected/missing` bei `withdraw_item` nur bei leerem Ergebnis-Ledger (der Artikel bleibt, wie die erste Ausführung ihn ließ).
- [ ] A7-T24 (Schreibreihenfolge): GIVEN aufzeichnende Nähte WHEN `withdraw_item` und `move_item` im geteilten Laden ausgeführt werden THEN ist die Reihenfolge Löschvermerk, Änderung, Speichern, Abgleich; bei `check_off` Speichern, Abgleich; Zeilen-Ledger und Kennungsliste werden von den fünf Arten nie geschrieben, das Ergebnis-Ledger (#343) nach Speichern und Abgleich.
- [ ] A7-T25 (Ledger unberührt): GIVEN ein Zeilen-Ledger mit Zeilen aus `add_items` und eine Kennungsliste WHEN die fünf Arten (erfolgreich und abgelehnt) laufen THEN sind Zeilen-Ledger und Kennungsliste byteweise unverändert, das Ergebnis-Ledger (#343) darf wachsen; `addedItems()` enthält die Kennung eines zurückgezogenen Artikels weiter.
- [ ] A7-T26 (kein `.skip`, A6-T7c, AC Issue): GIVEN `order-zusatzschluessel.json` (ein `check_off` mit Zusatzschlüssel) WHEN ausgeführt THEN `rejected/invalid` (in A6 war das `.skip`); GIVEN der Quelltext THEN kommt `case skip`, `.skip` und `otherKinds` nicht mehr vor.
- [ ] A7-T27 (Quelltextprüfung): GIVEN `OrderExecutor.swift`, `OrderExecutor+Items.swift`, `ShoppingItem+Move.swift` WHEN durchsucht THEN nutzt jede Protokollzeile nur feste Fallnamen oder Fehlertypen; `developerMode`, `CommandLine`, `launchArguments`, `@Model`, `import SwiftUI`, `Task {` und `recordCheckOff` kommen nicht vor; `execute` ist `async`.
- [ ] A7-T28 (Fassade): GIVEN ein Artikel ohne Laden und ein Artikel in einem Laden WHEN `move(to:)` aufgerufen wird THEN setzen beide `store`, übernehmen die Kategorie wie `adoptCategory`, leeren `assignedTo` bei unbekanntem Mitglied und setzen `lastModified` (Lücken 1 und 2 belegt auf der Datenebene).
- [ ] A7-T29 (Lücke 1 und 2, Verdrahtung): GIVEN `QuickAddTargetViews.swift` und `HomeView.swift` WHEN durchsucht THEN rufen `assign(_:to:remember:)` und `correctQuickAddStore(to:)` `move(to:)` auf und weisen `item.store` nicht mehr selbst zu; die drei UI-Tests der Schnell-Eingabe (siehe Side-Effects) bleiben grün.
- [ ] A7-T30 (Lücke 3, `ReceiptScannerView.apply`): GIVEN ein Plan mit Rate pro Gramm und ein Artikel ohne Einheit (Fall `.rateOnly`) WHEN `apply` THEN `unit == "g"` und `lastModified` gesetzt; GIVEN der Artikel hat schon `"g"` THEN bleibt `lastModified` gleich; Fälle `.apply` und `.reject` ändern `lastModified` nicht (Preise stehen nicht in der Abschrift).
- [ ] A7-T31 (Lücke 4, `CommunityPriceService.apply`): GIVEN ein automatisch hergeleiteter Artikel und ein Aggregat mit `unitOverride` ungleich der Einheit des Artikels WHEN `apply` THEN neue Einheit und `lastModified` gesetzt; GIVEN `unitOverride` gleich der vorhandenen Einheit oder `nil` (nur Preis ändert sich) THEN `lastModified` unverändert.

Weitere Tests:

- [ ] A7-T32 (Parser): GIVEN `QuickAddParser.isKnownUnit` WHEN mit `g`, `l`, `Dose`, `parsec` und `""` geprüft THEN `true`, `true`, `true` (gleiche Schreibweise wie die Schnell-Eingabe), `false`, `true` (leer ist für `update_item` erlaubt, die Entscheidung trifft der Aufrufer); die Liste `knownUnits` bleibt privat.
- [ ] A7-T33 (`RestockTests/OrderPullerTests.swift`, Bestandstest A6-T32 angepasst): GIVEN die fünf gültigen Beispiele und danach ein `add_items` WHEN `pull()` THEN wird für jedes ein `result` gesendet (hier `rejected/missing`, weil der Container leer ist), `add_items` wird ausgeführt und gemeldet, Ende `done`; A6-T32b (Obergrenze) und A6-T32c (Art außerhalb der sechs → `rejected/invalid`) laufen unverändert.
- [ ] A7-T34 (Kette über den Puller): GIVEN der Fake-Dienst gibt je ein Beispiel der fünf Arten aus und die Artikel dazu existieren WHEN `pull()` THEN stehen alle Änderungen im Container, es gehen fünf `result`-Aufrufe hinaus (`done`), das Ende ist `done`; GIVEN der Puller wartet auf einen `await` des Executors (Löschvermerk) THEN nimmt er den nächsten Auftrag erst nach dem Speichern.
- [ ] A7-T35 (Puller, `executionFailed`): GIVEN die Speicher-Naht scheitert bei `withdraw_item` WHEN `pull()` THEN `stopped(.executionFailed)`, kein `result`, die folgenden Aufträge werden in diesem Durchgang nicht abgeholt.
- [ ] A7-T36 (A6-Regressionen): GIVEN die A6-Tests `testA6T1_…` bis `testA6T43` WHEN der Unit-Job läuft THEN alle grün (außer A6-T7c, der nach A7-T26 `rejected/invalid` erwartet), „Executed 0 tests“ gilt nicht als Grün.
- [ ] A7-T37 (Strukturtest `scripts/test_claude_folder_targets.py`): GIVEN `project.pbxproj` WHEN geparst THEN stehen `OrderExecutor+Items.swift` und `ShoppingItem+Move.swift` an den vier Stellen nur im Ziel `Restock` und in der Gruppe `Claude`, `OrderExecutorItemsTests.swift` nur in `RestockTests`; Zeile 1 von `OrderExecutor+Items.swift` enthält `loose-ends`, `df675ef`, „angepasst“ und eine Anpassung von mehr als 20 Zeichen, die Zeile 1 aller geänderten und von `ShoppingItem+Move.swift` nennt „#294“; die neuen App-Dateien enthalten kein `import SwiftUI`; der Vertrag enthält nicht mehr „Ausgeführt wird in dieser Version nur `add_items`“ und nicht mehr die Tabellenzeile „Art, die diese App-Version noch nicht ausführt“, und `projektwissen.md` verweist auf diese Spec; `SmartCartApp.swift`, `AccountWiring.swift` und `SmartCart/Models/` sind nicht Teil des Diffs gegen `main`.
- [ ] A7-T38 (Umfang): GIVEN der Diff WHEN `git diff --numstat origin/main -- SmartCart/` gezählt wird THEN höchstens 250 Zeilen App-Code und keine Funktion über 50 Zeilen; wird die Zahl überschritten, hält die Sitzung an und meldet sie.
- [ ] A7-T39 (Bestand): GIVEN die Bestandssuite (Unit, `MirroredSchemaSnapshotTests`, `LocalizationKeyParityTests`, `ClaudeTranscriptTests`, Strukturtests, UI-Tests der Schnell-Eingabe, `ReceiptLearningTests`, `PriceSourceTests`, `CommunityPriceTests`) WHEN sie läuft THEN grün, „Executed 0 tests“ gilt nicht.

### A7-T40: Durchlauf im Simulator (Pflicht)

Dienst und Simulator laufen auf demselben Rechner (iMac), weil `dev-up.sh` an `127.0.0.1` bindet. Nichts auf Hennings Geräten. Muster A6-T44.

1. Sperren per `mkdir` nehmen: `/tmp/heavy-build.lock`, dann `/tmp/loose-ends-testlauf.lock` (belegt heißt warten, fremde nie anfassen).
2. `server/scripts/dev-up.sh` (Testmodus) starten; `SERVICE_URL`, `SESSION_TOKEN`, `MCP_TOKEN`, `DATABASE_URL` aus der Zustandsdatei lesen.
3. Unveränderten Debug-Build auf `Restock-Validate-iMac` (UDID `9F67DB93-8079-4721-961D-CCB2905564DB`) installieren, mit `-claudeDebugServiceForUITests <SERVICE_URL> -claudeDebugSessionForUITests <SESSION_TOKEN>` starten. Zwei aktive Läden, darin ein Artikel des Nutzers und ein per `add_items` von Claude angelegter, damit `addedByClaude` stimmt.
4. Aus der Abschrift (`select doc from transcripts`) `itemID`, `lastModified` und `storeID` lesen. Je Art ein **echter MCP-Aufruf** `tools/call` an `<SERVICE_URL>/mcp` mit `Authorization: Bearer <MCP_TOKEN>` (derselbe SDK-Client wie in `server/test/anmeldung.test.ts`, als Einzeiler, kein neues Skript im Repo): `check_off`, `uncheck`, `update_item`, `move_item`, `withdraw_item`. App in den Vordergrund holen; jeweils Belegbild **vorher und nachher, hell und dunkel** (`xcrun simctl ui … appearance light|dark`, `xcrun simctl io … screenshot`), je Art vier Bilder.
5. Der Dienst-Beleg je Art: `select id, kind, result from orders` und `get_order_result` (per MCP) zeigen `done` mit `itemID`.
6. **Gegenproben, Pflicht:** (a) `check_off` mit einem veralteten `expectedLastModified` → `get_order_result` meldet `rejected/stale`, der Artikel bleibt offen; (b) `withdraw_item` auf einen Artikel des Nutzers → `rejected/invalid`, der Artikel steht noch; (c) `update_item` mit unbekannter Einheit oder `move_item` auf einen unbekannten Artikel → `rejected/invalid` bzw. `rejected/missing`; (d) derselbe `check_off` ein zweites Mal nach `done` → `stale`. Zu (a) bis (d) je ein Belegbild und die Dienst-Antwort im Protokoll.
7. Aufräumen: `dev-up.sh` beenden, Sperren freigeben. Beleg unter `docs/artifacts/claude-auftraege-ausfuehren/` (Protokoll mit Befehlen, Zeitstempeln, Commit-Kennung; Bilder `<art>-vor|nach-hell|dunkel.png`), als Kommentar an #294 und #279. Im Beleg steht, dass die Oberfläche selbst nicht verändert wird.

## Acceptance Criteria

Die Akzeptanzkriterien des Issues #294 sind AC-1 bis AC-8, unverändert übernommen und geschärft, keines gestrichen. AC-9 bis AC-16 ergänzen sie aus den Festlegungen.

- **AC-1 (`check_off`, `uncheck`, Einkaufsweg):** Given ein offener bzw. abgehakter Artikel mit passendem Stand / When der Auftrag ausgeführt wird / Then läuft er über `markCompleted()` bzw. `markPending()`, der Einkaufsweg wird nicht gelernt (kein `Store.recordCheckOff`, kein `recordUncheck`) und der Auftrag ist `done` mit `itemID` (A7-T1 bis A7-T3).
- **AC-2 (`update_item`, `move_item`, `lastModified`):** Given ein Artikel / When `update_item` oder `move_item` ausgeführt wird / Then ist `lastModified` gesetzt; Given der erwartete Stand weicht ab / Then `stale` und nichts ändert sich (A7-T4 bis A7-T8, A7-T14, A7-T15).
- **AC-3 (`withdraw_item`):** Given ein Auftrag `withdraw_item` / When ausgeführt / Then entfernt er nur offene Artikel, die Claude angelegt hat (`addedByClaude`); jeden anderen Fall lehnt die App ab (A7-T9, A7-T10).
- **AC-4 (Beispiele als Testfälle):** Given je Art ein Beispiel aus `contracts/claude/valid/` / When es ausgeführt wird / Then ist es ein eigener Testfall (A7-T1, A7-T3, A7-T4, A7-T7, A7-T9), dazu ein Durchlauf im Simulator je Art (A7-T40); der erste rote Test ist `order-check_off.json` (A7-T1).
- **AC-5 (vier Lücken):** Given die vier Stellen ohne `lastModified` / When der Schritt fertig ist / Then setzen `QuickAddTargetViews.assign` und `HomeView.correctQuickAddStore` (über `move(to:)`) `lastModified`, `ReceiptScannerView` (`.rateOnly`) und `CommunityPriceService.apply` (`unitOverride`) nur bei tatsächlich geänderter Einheit; je Lücke ein Test (A7-T28 bis A7-T31).
- **AC-6 (Formprüfung):** Given jede der fünf Arten / When Schlüssel oder Werte verletzt sind / Then `rejected/invalid` und nichts ändert sich; `.skip` entfällt, A6-T7c wird `rejected/invalid` (A7-T11, A7-T12, A7-T26).
- **AC-7 (Prüfreihenfolge):** Given mehrere Verletzungen zugleich / When geprüft wird / Then gilt Form (`invalid`), vorhanden und aktiv (`missing`), Stand (`stale`), Zustand (`invalid`) in dieser Reihenfolge; erst danach wird einmal geschrieben (A7-T13, A7-T16).
- **AC-8 (Durchlauf):** Given `server/scripts/dev-up.sh` im Testmodus und der Simulator `Restock-Validate-iMac` / When je Art ein echter `tools/call` (`check_off`, `uncheck`, `update_item`, `move_item`, `withdraw_item`) angelegt und die App geöffnet wird / Then ist die Wirkung sichtbar und beim Dienst `done`, Belegbilder hell und dunkel je Art unter `docs/artifacts/claude-auftraege-ausfuehren/`, und mindestens ein `stale` und ein `rejected` (`withdraw_item` auf einen Artikel des Nutzers) werden herbeigeführt und stimmen (A7-T40).
- **AC-9 (ganze Sekunden):** Given ein Stand auf dem Gerät mit Bruchteil / When verglichen wird / Then entscheidet nur die ganze Sekunde (A7-T15).
- **AC-10 (Ergebnis mit `itemID`):** Given jeder Auftrag auf einen Artikel / When er endet / Then trägt das Ergebnis `orderID` und, wo ein Artikel betroffen ist, `itemID`; es entspricht den Schemata und Beispielen (A7-T11, A7-T17).
- **AC-11 (nichts ändert sich bei Ablehnung):** Given jede Ablehnung / When gemeldet / Then sind Container, Zeilen-Ledger, Kennungsliste, Abgleich und Löschvermerke unverändert; das Ergebnis-Ledger enthält danach genau den abgelehnten Auftrag (#343) (A7-T18).
- **AC-12 (geteilte Läden):** Given ein Artikel in einem geteilten Laden / When er gelöscht oder verschoben wird / Then steht der Löschvermerk vor dem Löschen oder Verschieben, danach folgt der Abgleich beider betroffenen Läden (A7-T19 bis A7-T21, A7-T24).
- **AC-13 (Speichern scheitert):** Given die Speicher-Naht wirft / When ausgeführt wird / Then Rollback samt Rücknahme eines gesetzten Löschvermerks, kein Ergebnis, `stopped(.executionFailed)`, Wiederholung nach 10 Minuten möglich (A7-T22, A7-T35).
- **AC-14 (Wiederholung):** Given derselbe Auftrag ein zweites Mal / When ausgeführt / Then liefert die App das gemerkte Ergebnis aus dem Ergebnis-Ledger (#343, Spec `claude-auftraege-ergebnis-ledger.md`); nichts wird zweimal wirksam; nur bei leerem Ergebnis-Ledger `stale` (`lastModified` weitergerückt) bzw. bei `withdraw_item` `missing` (A7-T23).
- **AC-15 (Umfang, Herkunft, Projektdatei):** Given der Diff / When gezählt wird / Then höchstens 250 Zeilen App-Code (Schätzung ~190), Funktionen höchstens 50 Zeilen, Zeile 1 der übernommenen Datei nennt `loose-ends`, `df675ef` und die Anpassung, die neuen Dateien stehen an den vier Stellen der Projektdatei nur im richtigen Ziel (A7-T37, A7-T38).
- **AC-16 (Vertrag und Bestand):** Given der Vertrag, `projektwissen.md` und die Bestandssuite / When A7 fertig ist / Then sind „Ausgeführt wird in dieser Version nur `add_items`“ und die Tabellenzeile „Art, die diese App-Version noch nicht ausführt“ aktualisiert, die Lücken im Befund als geschlossen vermerkt, `projektwissen.md` verweist auf diese Spec, und die Bestandssuite ist grün (A7-T36, A7-T37, A7-T39).

## Nicht in diesem Schritt

- Weckruf und Geräte-Anmeldung (A8, #295); Einstellungen und Anzeige in der Oberfläche (A3, #290).
- Neue Auftragsarten (Löschen fremder Artikel, Läden anlegen, Preise, Namen, Kategorien ändern): gibt es laut Vertrag nicht.
- Ergebnis-Ledger: Issue #343, Spec `claude-auftraege-ergebnis-ledger.md`.
- Eine neue UI-Testklasse (nichts Sichtbares ändert sich; wäre eine nötig, käme sie in CI-Teil E).
- Einschalten von `RSClaudeEnabled` und alles, was zur Öffnung der Verbindung gehört (B1/B2).

## Alternativen

| Variante | Kern | App-Zeilen (geschätzt) | Bewertung |
|---|---|---|---|
| **A1 (gewählt)** | `execute` async; Fassade `ShoppingItem.move(to:)` in neuer Datei, beide Ansichtswege nutzen sie; `applyPriceEdit` wiederverwendet; Executor auf zwei Dateien | ~190 | empfohlen: ein Weg für „Laden ändern“, Auftrag und Ansicht gleich |
| A2 | wie A1, Fassade nur im Executor, die Ansichten setzen je eine Zeile `lastModified` | ~185 | zwei Wege laufen auseinander (Kategorie, `assignedTo`) |
| B | `execute` bleibt synchron, Löschvermerk in `Task` | ~180 | verworfen: `done` käme vor der Wirkung, nicht deterministisch testbar; bricht die A6-Regel „erst speichern, dann Ledger und melden“ |
| C | alles in einer Datei | ~190 | verworfen: Hauptdatei ~290 Zeilen |
| D | zwei Schritte: A7a die fünf Arten (5 Dateien), A7b die vier Lücken (4 Dateien) | ~190 | Rückfall, falls die Dateigrenze zählt; verworfen als Regel, weil das Issue die Lücken als Teil derselben Akzeptanz führt und `move(to:)` an beiden hängt; die Einzeiler sind kein Risiko |

Gekippte Entscheidung: B würde die A6-Regel „erst speichern, dann Ledger und Melden“ brechen (A6-Spec, Abschnitt „Ledger und Kennungsliste“). Eine ADR gibt
es dazu nicht. **Modell statt Regeln:** nicht gebraucht; Zerlegung, Prüfung und Vergleich sind Regeln (Einheitenliste, `ISO8601Format`, Sekunden).
Ohne ein Sprachmodell geht es, weil der Vertrag feste Regeln verlangt.

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine (neue); folgt `docs/adr/0001-claude-verbindung.md` und dem Vertrag.
- **Rationale:** A7 setzt Vertrag und Muster aus Loose Ends um; es entsteht keine neue Grundsatzentscheidung. Die Wahl A1 ist eine Umsetzungsfrage innerhalb
  der Vorgaben und in „Alternativen“ begründet; keine frühere ADR wird gekippt.

## Offene Grenzen

- **Fenster beim `await`:** Bei geteilten Läden liegt zwischen Prüfung und Schreiben ein `await` auf den Löschvermerk (Actor, nur `UserDefaults`). Der Abholer hält
  seine Sperre; ein Tipp des Nutzers genau in diesem Moment ist theoretisch möglich (zum Beispiel ändert er den Artikel, während der Vermerk läuft) und wird
  hingenommen. Nach dem `await` wird der Zustand nicht noch einmal vollständig geprüft; ist der Artikel in der Zwischenzeit gelöscht, ist `withdraw_item`
  ohne Wirkung und das Speichern bleibt unproblematisch.
- **Zweites Gerät:** Auf einem zweiten Gerät desselben Kontos ist `addedByClaude` (lokale Kennungsliste) falsch; `withdraw_item` ist dort `invalid`
  (Vertrag „Absender“, Version 1 hingenommen). Ein Absturz zwischen Speichern und Kennungsliste bei `add_items` (A6) lässt `addedByClaude` für diese Artikel
  dauerhaft fehlen; Claude kann sie dann nicht zurückziehen.
- **Gleiche Sekunde:** Zwei Änderungen in derselben Sekunde sind nicht unterscheidbar (Genauigkeit der Abschrift, Befund im Vertrag); ein Auftrag mit dem Stand
  vor einer solchen zweiten Änderung geht durch.
- **Die zwei Ansichtswege:** Schreiben `assign` und `correctQuickAddStore` künftig über `move(to:)`, kann sich das Verhalten in einem Randfall ändern (Kategorie
  oder `assignedTo`). Die drei UI-Tests der Schnell-Eingabe fangen das; eine Abweichung wird im Changelog festgehalten, nicht stillschweigend übernommen.
- **Dateigrenze:** 10 statt höchstens 5 App-Dateien, begründet unter „Estimated Changes“; die Zeilenzahl steht erst im Code fest (Schätzung ~190, Grenze 250).
- **Widget:** Es wird wie bei der Schnell-Eingabe über `markCompleted` und beim Wechsel in den Hintergrund neu geladen; für den Weckruf im Hintergrund (A8) ist das dort zu prüfen.
- Nichts auf Hennings Geräten geprüft; Simulator und Rechner sind frei.

## Definition of Done

- [ ] Build grün (Debug und Release für den Simulator)
- [ ] A7-T1 bis A7-T39 grün (Swift, Strukturtest), Bestandssuite grün (auch die drei UI-Tests der Schnell-Eingabe), „Executed 0 tests“ gilt nicht
- [ ] A7-T40: Durchlauf im Simulator `Restock-Validate-iMac` gegen `server/scripts/dev-up.sh`: alle fünf Arten per echtem `tools/call` über `MCP_TOKEN`, `get_order_result` stimmt (`done`, `rejected` mit `invalid` und `missing`, `stale`), mindestens ein `stale` und ein `rejected` (`withdraw_item` auf einen Artikel des Nutzers) herbeigeführt, Belegbilder hell und dunkel je Art unter `docs/artifacts/claude-auftraege-ausfuehren/`, Kommentar an #294 und #279
- [ ] App-Code gezählt (`git diff --numstat origin/main -- SmartCart/`, höchstens 250), Zahl im PR genannt; Zeile 1 der übernommenen Datei nennt Herkunft
- [ ] Vertrag, `docs/context/projektwissen.md` ergänzt; `scripts/test_claude_folder_targets.py` grün
- [ ] Sperren `/tmp/heavy-build.lock` und `/tmp/loose-ends-testlauf.lock` genommen und freigegeben, fremde nie angefasst
- [ ] Issue #294 kommentiert, Epic #279 aktualisiert

## Changelog

- 2026-12-08: Erstfassung (Issue #294, Epic #279 A7) nach `docs/context/feat-294-auftragsarten.md` (Entscheidung A1). Gegenüber der Analyse geschärft: die fünf Arten
  schreiben weder Ledger noch Kennungsliste (Schutz allein über den erwarteten Stand), Ergebnis immer mit `itemID` bei lesbarer Kennung, Wiederholung nach `done` ergibt
  `stale` bzw. `missing`, Löschvermerk-Naht als Parameter, A6-T32/T32b an die neue Lage angepasst, Dateizahl (9) begründet.
- 2026-12-08: Validierung: Rücknahme des Löschvermerks bei Speicherfehler (`discardLocalDeletion`, zehnte App-Datei), Notiz leer = `""`, Schnell-Eingabe-Wege ohne sichtbare Änderung begründet.
- 2026-12-08: Adversary-Befunde: Auftrags-`id` nur in Großbuchstaben (sonst `stopped(.unreadableOrder)`, auch `add_items`), `version: true` ist `invalid`, Einheit kleingeschrieben gespeichert, Preisneuberechnung mit der Kategorie-Regel der Bearbeiten-Ansicht, Artikel in einem deaktivierten Laden ist `missing`.
- 2026-12-09: Korrektur nach Issue #343 (Spec `claude-auftraege-ergebnis-ledger.md`): Die fünf Arten schreiben das Ergebnis-Ledger je Auftrag
  (`claudeOrderResultLedger`); die Wiederholung nach `done` liefert das gemerkte Ergebnis statt `stale` bzw. `missing`. Zeilen-Ledger und Kennungsliste
  bleiben unberührt; angepasst: Dependencies, Prüfreihenfolge Schritt 5, „Ledger und Kennungsliste“, Test Plan (A7-T18, T22 bis T25), AC-11, AC-14, „Nicht in diesem Schritt“.
- 2026-12-11: Korrektur nach Issue #345 (Spec `docs/specs/fast/fix-345-einheit-schreibweise.md`): Einheit in der genannten Schreibweise gespeichert, nur Maßkürzel klein; dieselbe Einheit in anderer Groß-/Kleinschreibung ist keine Änderung.
