# Kontext: feat-291-claude-abschrift (Issue #291, Epic #279 Schritt A4)

## Auftrag
Reine Funktion `ClaudeTranscript.make(stores:items:records:now:)` in `SmartCart/Claude/`, die aus den App-Daten die
Abschrift nach `docs/vertrag/claude-verbindung.md` (Version 1, PR #301, Zweig `claude/280-vertrag-claude-verbindung`)
erzeugt. Kein Senden (A5), kein Auftrags-Ledger (A6). Höchstens 250 Zeilen App-Code.

## Vertrag (maßgeblich, nicht abweichen)
- Schlüssel sortiert, Zeitpunkte ISO 8601 UTC ganze Sekunden, UUIDs groß, fehlende Optionale fehlen (nie `null`).
- `stores`: aktive Läden in Startseiten-Reihenfolge (`isActive`, `sortIndex`), `id`, `name`, `emoji`, `shared`
  (`shareID != nil`), `openCount` (offene Artikel dieses Ladens in `items`).
- `items`: offene Artikel aktiver Läden plus Artikel ohne Laden; `quantity` = `quantityAmount`, `category` = Gang bzw.
  „Sonstiges“ in Läden mit Gängen, sonst angezeigte Kategorie; `note` fehlt, wenn leer; `addedByClaude` aus lokaler
  Kennungsliste (entsteht erst in A6, hier Parameter).
- `recentlyCompleted`: in den letzten 7 Tagen abgehakt, jüngste zuerst (`completedDate`).
- `dueSoon`: genau das Banner „Bald nachkaufen“; `storeID` = `AssignmentService.assign` wie beim Übernehmen aus dem
  Banner; `dueSince` = Tag, ab dem fällig.
- Nie: Fotos, Mitgliedernamen, Preise, Bons, Kaufhistorie, Menüplan, Entwicklerdaten, Einstellungen.

## Betroffene Stellen
- `SmartCart/Views/Home/HomeView.swift` `refreshDueSoon()` (≈ Z. 1642): Banner = `HabitService.dueSoonItems(from:
  snoozes:blocked:)` minus Artikel, die schon offen auf einer Liste stehen (`ReplenishmentItemIdentity.key`), minus
  ✕-Verwerfungen (`ReplenishmentKeyMigration.dismissedKey`, `[itemKey: purchaseKey]`). Der Rest der Funktion hat
  Nebenwirkungen (Migration, prune, Metriken, Mitteilungen) und gehört nicht in die Abschrift.
- `SmartCart/Services/HabitService.swift` `dueSoonItems` (Z. 125–153).
- `SmartCart/Models/Store.swift`: `displayCategory(of:)` (Z. 248), `hasStations`, `stationName(of:)` (Z. 334).
- `SmartCart/Views/Components/ItemRow.swift` Z. 36: angezeigte Kategorie je Zeile (Gang, sonst „Sonstiges“ lokalisiert,
  sonst Kategorie); `StoreDetailView.categoryTitle`/`sectionTitle` lokalisieren feste Kategorien über
  `AssignmentService.displayCategory`.
- `ConsumptionPattern` (`SmartCart/Models/PurchaseRecord.swift`): `estimatedNextPurchaseDate` (mit „Hab noch“
  verschoben), `itemKey`, `purchaseKey`.

## Muster / Vorlage
Loose Ends `Shared/Services/TranscriptCodec.swift` (Stand e2635519): `Codable`-Struktur, `JSONEncoder` mit
`.iso8601` und `.sortedKeys`, Decoder spiegelbildlich.

## Analyse und Entscheidungen
- **Gleiche Filter wie das Banner:** Die Filterkette wird als reine Funktion `HabitService.bannerItems(…)` aus
  `refreshDueSoon()` herausgelöst; Banner und Abschrift rufen dieselbe Funktion. Alternative: Filter in der Abschrift
  nachbauen; verworfen, weil zwei Kopien auseinanderlaufen.
- **Reinheit:** `make` liest nichts aus `UserDefaults`; Filterzustand (Hab noch, ausgeblendet, ✕), `addedByClaude` und
  Kalender kommen als Parameter mit Standardwerten. Eine kleine Hilfe `BannerFilters.current` liest den Zustand wie das
  Banner. `AssignmentService.assign` liest Korrekturen/Standardläden aus `UserDefaults`; das ist dieselbe Entscheidung
  wie im Banner und wird bewusst nicht nachgebaut.
- **Zeit:** Zeitpunkte werden auf ganze Sekunden abgeschnitten, damit Lesen und Wiederschreiben gleich ist.
  `dueSince` = Tagesbeginn des fälligen Tags im übergebenen Kalender (App: `Calendar.current`).
- **Kategorie lokalisiert** wie in der Liste; die Tests laufen mit `de` (Scheme), Beispiele sind deutsch.
- **Reihenfolge:** Läden nach `sortIndex`, bei Gleichstand nach Name (Startseite hat keinen festen Gleichstand-Bruch);
  Artikel nach Laden-Reihenfolge, dann Name, dann Kennung (Vertrag schreibt keine vor; deterministisch für Tests).

## Risiken
- Vertrag noch nicht auf `main` (PR #301): eigener PR erst nach dessen Merge.
- `lastModified`-Lücken (Vertrag, Abschnitt Befund) gehören zu A6, nicht hierher.
- Englische Oberfläche: `category` ist dann englisch (wie angezeigt).
