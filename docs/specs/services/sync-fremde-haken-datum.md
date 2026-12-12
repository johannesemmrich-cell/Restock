---
entity_id: sync-fremde-haken-datum
type: bugfix
created: 2026-12-12
updated: 2026-12-12
status: draft
workflow: fix-364-fremde-haken-fortschritt
tags: [bugfix, sync, shared-store, completed-date, progress]
---

# Geteilte Läden: Haken anderer Mitglieder zählen im Fortschritt (Issue #364)

## Approval

- [ ] Approved

Offenlegung für die Freigabe:

1. **PO-Entscheidung 2026-12-12 (Kommentar am Issue #364):** Haken anderer Mitglieder eines geteilten Ladens zählen im
   Fortschritt „x von y erledigt“ und in der Live-Anzeige mit und bekommen beim Preis-Eintragen „vor … abgehakt“.
2. **Gewählt ist Variante C** (Absenderzeit, eingeklemmt). Die Alternativen A, B, D stehen im Abschnitt „Alternativen“.
3. **Keine Schemaänderung, keine neuen Texte, keine neuen Berechtigungen, keine Umgestaltung.** Es ändern sich nur Zahlen in
   bestehenden Anzeigen. Eine Entwurfsvorschau entfällt.
4. **Altbestand bleibt wie er ist.** Schon vor dem Update fremd abgehakte Artikel ohne Datum werden nicht nachträglich datiert.

## Purpose

Wer in einem geteilten Laden einkauft, sieht heute nur die eigenen Haken im Fortschritt „x von y erledigt“, in der
Live-Anzeige und im „vor … abgehakt“ der Preiseingabe. Haken anderer Mitglieder kommen zwar an (der Artikel ist
abgehakt), tragen aber kein `completedDate` und werden deshalb nicht mitgezählt. Nach dieser Spec setzt der Abgleich beim
Übernehmen eines fremden Abhakens ein Datum, ohne eigene Kaufdatensätze zu gefährden und ohne Daten in der Zukunft zu
erzeugen.

## Source

- **File:** `SmartCart/Services/SyncCoordinator.swift`
- **Identifier:** `SyncCoordinator.apply(items:members:deletedIDs:prices:priceDates:priceUnits:categories:assignments:stations:modifiedAt:to:)`
  (Item-Schleife Z. 305-348; Kommentar Z. 311-313 verweist bewusst auf #364), neue private Hilfsfunktion
  `remoteCompletionDate(remote:local:now:)`

Leser von `completedDate` (unverändert, nur andere Zahlen): `Store.recentlyCompletedItems` (`Store.swift:742`, Fenster
`recentCompletionWindow` = 3600 s), `StoreDetailView.completionProgress`, `LiveActivityService.makeState`,
`ActualPriceEntryView` („vor …“), `ReceiptScannerView.matchedItem`, `ClaudeTranscript.selection` (Ersatzregel
`completedDate ?? lastModified` aus #346 bleibt für Altbestand).

## Dependencies

| Entity | Type | Purpose |
|--------|------|---------|
| `ShoppingItem` (`completedDate`, `purchaseRecords`, `markPending`) | model | Ziel des Datums; `markPending` löscht eigene `PurchaseRecord`s mit `date >= completedDate` ohne Bon-Preis (`ShoppingItem.swift:437-458`) |
| `PurchaseRecord` | model | Eigene Kaufdatensätze, entstehen nur bei eigenem `markCompleted`, nie im Abgleich; Untergrenze für das Datum |
| `Store.recentlyCompletedItems` | model | Filter, der das Datum braucht |
| `SharedItemData` | model | Absenderstand mit `lastModified`, `isCompleted` |
| `SharedStoreMergeTests` | test | Bestehende Helfer `remoteItem`, `makeStore`, `makeItem`, `transcript(of:now:)`, In-Memory-Container |
| `docs/specs/ui-tests/test-98-durchgang-4-sync-merge.md` | spec | Beschreibt die Merge-Logik; bleibt unverändert |
| #346 (`ClaudeTranscript`-Ersatzregel, `completedDate = nil` beim fremden Wiederöffnen) | issue | Bleibt in Kraft |

## Scope

### Affected Files
| File | Change Type | Description |
|------|-------------|-------------|
| SmartCart/Services/SyncCoordinator.swift | MODIFY | `apply` bekommt als letzten Parameter `now: Date = Date()`; Datum beim Übergang und bei Neuanlage; Hilfsfunktion |
| SmartCart/SmartCartApp.swift | MODIFY | DEBUG-Seed `-seedRemoteCheckOffForUITests` und Aufräumer `-clearRemoteCheckOffSeedForUITests` |
| RestockTests/SharedStoreMergeTests.swift | MODIFY | `testRemoteCheckOffReachesClaudeTranscript` umdrehen; sieben neue Unit-Tests |
| RestockUITests/RemoteCheckOffProgressUITests.swift | CREATE | UI-Nachweis Fortschritt nach fremdem Abhaken |

### Estimated Changes
- Files: 4 (davon 2 App-Dateien)
- LoC: App-Code +45/-3 (Grenze 250), Tests +190/-10

## Implementation Details

**Aufrufform von `now`.** `apply` wird an drei Stellen aufgerufen (`SyncCoordinator.swift:105`, `:128`,
`StoreShareSheet.swift:408`), alle mit Standardwerten für die hinteren Parameter. Kleinste Form: ein weiterer
Parameter `now: Date = Date()` hinter `modifiedAt` (vor `to:`), die Aufrufer bleiben unverändert, Tests übergeben eine feste Zeit.

**Regel im Abgleich (Item-Schleife, bekannter Artikel).** Vor der Zuweisung `local.isCompleted = remote.isCompleted`
wird der Übergang geprüft: `let becameCompleted = !local.isCompleted && remote.isCompleted`. Danach:

1. Übergang offen → abgehakt: `local.completedDate = remoteCompletionDate(remote:local:now:)`.
2. Fremdes Wiederöffnen (`!remote.isCompleted`): `local.completedDate = nil` (unverändert, #346).
3. Alle anderen Fälle (Echo, Notiz-/Mengenänderung an einem schon abgehakten Artikel): Datum bleibt, auch ein fehlendes.

**Datum (Variante C).** `completedDate = max(min(remote.lastModified, now), latestOwnPurchase + 1 ms)`, wobei
`latestOwnPurchase` das jüngste `date` der eigenen `PurchaseRecord`s des Artikels ist; ohne Datensätze entfällt die zweite
Seite. Neu angelegter, schon abgehakter fremder Artikel: `completedDate = min(remote.lastModified, now)` (keine Datensätze).
Neu angelegte offene Artikel bekommen kein Datum.

**Begründung der Klemmen.**
- Obere Klemme `min(…, now)`: Eine vorgehende Absenderuhr darf kein Datum in der Zukunft erzeugen, das dauerhaft als
  „gerade erledigt“ zählt.
- Untere Klemme `+ 1 ms` über dem jüngsten eigenen Kaufdatensatz: `markPending` löscht eigene Datensätze mit
  `date >= completedDate` ohne Bon-Preis. Eine nachgehende Absenderuhr würde sonst beim späteren Zurücknehmen auf diesem
  Gerät echte eigene Kaufdatensätze treffen. Mit der Klemme löscht `markPending` nach einem fremden Haken nie etwas.
- Rest-Abweichung: Der Haken eines Fremden mit nachgehender Uhr erscheint „gerade eben“. Das tritt nur bei Uhrabweichung auf
  und ist unkritisch.

**Alt- und Randfälle.** Altbestand ohne Datum bleibt ohne (keine Migration; die `ClaudeTranscript`-Ersatzregel greift weiter).
`ReceiptScannerView.matchedItem` wird genauer (Datum statt `addedDate`). Die Live-Anzeige rechnet wie bisher über
`onChange(pending.count)` nach dem Speichern neu.

**Umfang pro Funktion.** Die Hilfsfunktion hat höchstens 12 Zeilen; `apply` wächst um etwa 6 Zeilen. Keine Funktion über 50 Zeilen neu.

**UI-Nachweis (Seed über den echten Abgleich-Weg).** Es gibt heute kein DEBUG-Startargument, das den Abgleich ausführt
(`SmartCartApp.swift` kennt nur Seeds, die direkt in den Container schreiben; `-skipCloudKitForScreenshots` schützt den Pull).
Neu: `-seedRemoteCheckOffForUITests` legt den Laden „Fremdladen“ mit `shareID` „UITEST-NOSHARE“ und drei offenen Artikeln
an (löscht vorher alle Läden) und ruft danach in einem `Task` `SyncCoordinator.shared.apply(…)` mit einem fremden Haken
(`isCompleted: true`, `completedBy: "Ben"`, `lastModified` = jetzt minus 60 s) auf einen davon auf. Aufräumer
`-clearRemoteCheckOffSeedForUITests` (löscht alle Läden, setzt `shareID` zurück) wird im `tearDown()` des UI-Tests gestartet.
Der Test startet zusätzlich mit `-skipCloudKitForScreenshots`, damit beim Öffnen der Liste kein Pull gegen CloudKit läuft.

## Alternativen

- **A, Absenderzeit ungeklemmt:** Abgelehnt. Nachgehende Absenderuhr lässt `markPending` eigene ältere echte
  Kaufdatensätze löschen; vorgehende Uhr erzeugt ein Datum in der Zukunft, das dauerhaft als „gerade erledigt“ zählt.
- **B, Empfangszeit `Date()`:** Abgelehnt. Der erste Abgleich nach Beitritt oder Offline-Phase gibt dem ganzen abgehakten
  Bestand „jetzt“ (Fortschritt „40 von 45“), das widerspricht der PO-Entscheidung in sinnvoller Form.
- **D, Absenderzeit und `markPending` nur bei eigenem `completedBy`:** Abgelehnt. Der Anzeigename ist nicht eindeutig oder
  leer, und die Kernlogik des Zurücknehmens würde geändert.

## Test Plan

### Automated Tests (TDD RED)

Unit-Tests in `RestockTests/SharedStoreMergeTests.swift` (feste Zeit `now`, übergeben an `apply(…, now:)`):

- [ ] T1 (`testRemoteCheckOffReachesClaudeTranscript`, umgedreht): GIVEN ein bekannter offener Artikel „Milch“ und ein neuer schon abgehakter „Brot“, fremd abgehakt mit Absenderzeiten `now - 3000 s` bzw. `now - 1800 s` WHEN `apply` sie übernimmt THEN steht `store.recentlyCompletedItems` mit Brot und Milch, die `completedAt` der Abschrift sind gleich den Absenderzeiten, und die Abschrift verschiebt sich nicht. Hinweis: `recentlyCompletedItems` rechnet mit der echten Uhr (`Date()`, Fenster 3600 s); die Testzeiten bleiben deshalb deutlich innerhalb des Fensters, nie auf der Grenze.
- [ ] T2: GIVEN ein lokal offener Artikel WHEN ein Fremder ihn mit `lastModified = now - 600 s` abhakt THEN ist `completedDate == now - 600 s`.
- [ ] T3: GIVEN ein unbekannter, schon abgehakter fremder Artikel WHEN `apply` ihn anlegt THEN ist `completedDate == min(lastModified, now)`; ein neuer offener Artikel hat kein Datum.
- [ ] T4: GIVEN ein fremder Haken mit `lastModified = now + 7200 s` (vorgehende Uhr) WHEN `apply` läuft THEN ist `completedDate == now`.
- [ ] T5: GIVEN ein eigener `PurchaseRecord` mit Datum `now - 300 s` ohne Bon-Preis und ein fremdes Abhaken mit `lastModified = now - 3600 s` WHEN der Artikel danach auf diesem Gerät mit `markPending` zurückgenommen wird THEN bleibt der eigene Kaufdatensatz erhalten (`completedDate == Datensatz + 1 ms`).
- [ ] T6: GIVEN ein fremd abgehakter Artikel mit Datum WHEN danach nur die Notiz geändert wird (Stand neuer, weiter abgehakt) THEN bleibt `completedDate` unverändert; dasselbe gilt für das Echo des eigenen Abhakens (`testRemoteEchoKeepsOwnCheckOffDate` bleibt grün).
- [ ] T7: GIVEN ein fremd abgehakter Artikel mit Datum WHEN ein Fremder ihn wieder öffnet THEN ist `completedDate == nil` (`testRemoteReopenForgetsOwnCheckOffDate` bleibt grün).
- [ ] T8: GIVEN ein schon abgehakter Artikel ohne Datum (Altbestand) WHEN eine Folgeänderung des Fremden ankommt THEN bleibt `completedDate == nil` und die Abschrift nutzt weiter `lastModified`.

UI-Test `RestockUITests/RemoteCheckOffProgressUITests.swift`:

- [ ] Y1: GIVEN der Laden „Fremdladen“ ist über `-seedRemoteCheckOffForUITests` (echter Abgleich) mit drei Artikeln und einem fremden Haken gesät WHEN die Ladenliste geöffnet wird THEN zeigt der Fortschritt „1 von 3 erledigt“ (vor der Korrektur: kein Haken gezählt).

## Acceptance Criteria

- **AC-1:** Hakt ein anderes Mitglied einen lokal offenen Artikel ab, setzt der Abgleich `completedDate` auf die Absenderzeit des Hakens (wenn sie nicht in der Zukunft und nicht vor dem jüngsten eigenen Kaufdatensatz liegt), und der Artikel steht in `Store.recentlyCompletedItems`.
- **AC-2:** Ein neu angelegter, schon abgehakter fremder Artikel bekommt `completedDate = min(lastModified, jetzt)`; ein neu angelegter offener Artikel bekommt kein Datum.
- **AC-3:** Liegt die Absenderzeit eines fremden Hakens in der Zukunft, ist `completedDate` höchstens die aktuelle Zeit (`now`), nie ein späteres Datum.
- **AC-4:** Nach einem fremden Haken mit älterer Absenderuhr löscht `ShoppingItem.markPending` auf diesem Gerät keinen eigenen `PurchaseRecord`, weil `completedDate` mindestens 1 ms nach dem jüngsten eigenen Kaufdatensatz liegt.
- **AC-5:** Echo und Folgeänderungen (Notiz, Menge, Kategorie) an einem schon abgehakten Artikel lassen `completedDate` unverändert, ein vorhandenes ebenso wie ein fehlendes.
- **AC-6:** Öffnet ein anderes Mitglied einen abgehakten Artikel wieder, ist `completedDate` danach `nil` (Verhalten aus #346 bleibt).
- **AC-7:** Der Fortschritt „x von y erledigt“ in der Ladenliste eines geteilten Ladens steigt nach einem fremden Abhaken, das über den echten Abgleich-Weg ankommt (UI-Test Y1), ohne neuen Text und ohne neue Berechtigung.
- **AC-8:** Altbestand ohne `completedDate` wird nicht migriert; `ClaudeTranscript` nutzt dafür weiter `completedDate ?? lastModified`, und die Bestandstests `SharedStoreMergeTests` und `ClaudeTranscript*Tests` bleiben bis auf `testRemoteCheckOffReachesClaudeTranscript` unverändert grün.

## Definition of Done

- Alle AC-1 bis AC-8 durch die Tests T1 bis T8 und Y1 belegt, Tests vorher rot (TDD), danach grün.
- Unit-Suite und UI-Suite grün (Testzahl geprüft, kein Null-Test-Lauf), Simulator-Build grün, `release-build` grün (DEBUG-Seed nicht im Release-Binary, Nachweis per `strings`).
- Durchlauf im Simulator: Laden mit fremdem Haken über den Seed geöffnet, Fortschritt „1 von 3 erledigt“ sichtbar, Bildschirmfoto als Nachweis.
- Keine Schemaänderung, keine neuen Texte, keine neuen Berechtigungen; App-Code ≤ 250 Zeilen.
- `docs/context/projektwissen.md` um einen Absatz mit Verweis auf diese Spec ergänzt, Issue #364 mit Ergebnis kommentiert.

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine
- **Rationale:** Lokale Korrektur einer Merge-Regel ohne Schema-, Schnittstellen- oder Berechtigungsänderung; die Wahl zwischen den Datums-Varianten ist in dieser Spec begründet und nicht dauerhaft architekturprägend.

## Changelog

- 2026-12-12: Initial spec created (Variante C nach PO-Entscheidung zu #364)
