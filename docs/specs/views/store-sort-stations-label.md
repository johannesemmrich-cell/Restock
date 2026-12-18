---
entity_id: store-sort-stations-label
type: bugfix
created: 2026-12-18
updated: 2026-12-18
status: draft
workflow: fix-407-sortieren-nach-gaengen
tags: [bugfix, store, stations, sorting, label, menu]
---

# Sortiermodus „Gänge“ in Läden mit Gängen (Issue #407)

## Approval

- [ ] Approved

## Purpose

Gänge lassen sich je Laden einrichten, das Sortier-Menü nennt sie aber nie: Der Modus, der nach Gängen
gruppiert, heißt dort weiter „Kategorie“, und nach dem Einrichten ändert sich die Liste in den Modi
„Einkaufsweg“ und „Hinzugefügt“ kaum sichtbar. Diese Spec benennt den Modus `.category` in Läden mit
Gängen „Gänge“ und schaltet ihn beim ersten lokalen Einrichten von Gängen ein.

Es ist ein Beschriftungs- und Übergangsfehler, kein Logikfehler: Die Gruppierung nach Gängen (store-stations.md,
AC-2, AC-7, AC-10) arbeitet bereits richtig (Reproduktion im Simulator am 2026-12-18).

## Source

- **File:** `SmartCart/Models/ShoppingRoute.swift`, `SmartCart/Models/Store.swift`,
  `SmartCart/Views/Store/StoreDetailView.swift`, `SmartCart/Resources/{de,en}.lproj/Localizable.strings`
- **Identifier:** `StoreSortMode.label(hasStations:)`, `StoreSortMode.systemImage(hasStations:)`,
  `Store.applyStationConfig(_:)`, `StoreDetailView` (Sortier-Picker im ···-Menü)

## Dependencies

| Entity | Type | Purpose |
|--------|------|---------|
| store-stations (`docs/specs/models/store-stations.md`) | spec | Beschluss aus #234: Gänge = Modus „Kategorie“, kein vierter Modus; bleibt gültig |
| `Store.hasStations` | property | Unterscheidet Läden mit und ohne Gänge für Beschriftung und Übergang |
| `Store.sortMode` | property | Pro Laden gespeicherter Modus (UserDefaults, Issue #79); wird beim Übergang gesetzt |
| `Store.adoptRemoteStationConfig(_:)` | function | Abgleich geteilter Läden; stellt bewusst nichts um |
| `LocalizationKeyParityTests` | test | Schlüssel `store.sort.stations` muss in de und en vorhanden sein |

## PO-Entscheidung (2026-12-18, Variante B, Issue-Kommentar 7834091355)

1. In Läden mit Gängen heißt `.category` im Menü „Gänge“, der Menütitel „Sortieren: Gänge“
   (en „Aisles“ / „Sort: Aisles“). Läden ohne Gänge zeigen unverändert „Kategorie“.
2. Der Übergang „keine Gänge → Gänge“ über die eigene Einrichtung stellt `sortMode` auf `.category`,
   aus jedem vorherigen Modus. Der Abgleich geteilter Läden stellt nichts um.

Verworfene Alternativen:
- **A** (nur umbenennen): vom PO verworfen, die Gänge blieben nach dem Einrichten in „Einkaufsweg“/„Hinzugefügt“ unsichtbar.
- **C** (eigener Modus `.stations`): würde den #234-Beschluss „Gänge = Modus Kategorie“ kippen; verworfen.

## Scope

### Affected Files
| File | Change Type | Description |
|------|-------------|-------------|
| `SmartCart/Models/ShoppingRoute.swift` | MODIFY | `label` und `systemImage` werden zu `label(hasStations:)` und `systemImage(hasStations:)` |
| `SmartCart/Models/Store.swift` | MODIFY | `applyStationConfig` merkt `hasStations` vorher und setzt bei false→true `sortMode = .category` |
| `SmartCart/Views/Store/StoreDetailView.swift` | MODIFY | Picker und Menütitel mit `store.hasStations`; `@State sortMode` folgt Änderungen |
| `SmartCart/Resources/de.lproj/Localizable.strings` | MODIFY | `store.sort.stations` = „Gänge“ |
| `SmartCart/Resources/en.lproj/Localizable.strings` | MODIFY | `store.sort.stations` = „Aisles“ |
| `RestockTests/StoreStationsTests.swift` | MODIFY | Unit-Tests für Label und Übergang |
| `RestockUITests/StoreStationsUITests.swift` | MODIFY | „Kategorie“ → „Gänge“ im Stationsladen; neuer UI-Test |
| `RestockUITests/StationSetupExtrasUITests.swift` | MODIFY | `chooseCategoryMode` (Zeilen 54-68) wählt im Stationsladen „Gänge“ |

### Estimated Changes
- Files: 8 (4 App-Code, 3 Test-Dateien; die zwei Strings-Dateien zählen als eine Gruppe)
- LoC: App-Code etwa +30/-8, Tests etwa +90/-20

## Implementation Details

**Beschriftung (`ShoppingRoute.swift`).** `label(hasStations:)` liefert für `.category` bei `hasStations == true`
`String(localized: "store.sort.stations")`, sonst `store.sort.category`; `.route` und `.added` bleiben
unverändert. `systemImage(hasStations:)` liefert für `.category` bei `hasStations == true`
`square.stack.3d.up` (dasselbe Symbol wie der Menüeintrag „Kategorien einrichten“, `StoreDetailView.stationMenuItem`),
sonst `square.grid.3x1.below.line.grid.1x2`. Die einzigen Aufrufer der bisherigen Eigenschaften stehen in
`StoreDetailView` (Zeilen 563 und 566); sie werden angepasst, die Eigenschaften `label` und `systemImage`
entfallen, damit keine Stelle den ladenunabhängigen Text versehentlich weiter nutzt.

**Übergang (`Store.applyStationConfig`).** Vor dem Schreiben `let hadStations = hasStations` merken; nach
dem Schreiben von `stationConfig` und `ensureCustomCategory`: `if !hadStations && hasStations { sortMode = .category }`.
Der `sortMode`-Setter erhöht die Weg-Version selbst. Alle lokalen Wege laufen durch `applyStationConfig`
(Vorlage, Gang anlegen, Übernahme früherer Kategorien, `updateStationConfig`). Bei bereits vorhandenen Gängen
bleibt die Nutzerwahl unberührt. `removeStations()` ändert `sortMode` nicht: der gespeicherte Modus `.category`
bleibt, das Label fällt im Laden ohne Gänge auf „Kategorie“ zurück.
`adoptRemoteStationConfig` bleibt unverändert und stellt nichts um. Die Seeds in `SmartCartApp.swift`
(Zeilen 462/472, 485/502) setzen `sortMode` nach `applyStationConfig` selbst und behalten damit ihren Wert.

**Ansicht (`StoreDetailView`).** Die Picker-Beschriftung nutzt `mode.label(hasStations: store.hasStations)` und
`mode.systemImage(hasStations:)`, der Menütitel `sortMode.label(hasStations: store.hasStations)`. Weil
`store.sortMode` in UserDefaults liegt und `sortMode` eine lokale `@State`-Kopie ist, folgt die Kopie
Änderungen mit `.onChange(of: store.stationConfigJSON) { sortMode = store.sortMode }` (neben dem bestehenden
`onChange(of: store.id)`, Zeile 227). So ist die Umstellung nach Rückkehr aus „Kategorien einrichten“ sofort sichtbar.

**Nicht Teil dieser Änderung:** kein neuer gespeicherter Wert, keine Schema- oder CloudKit-Änderung, kein
vierter Modus, keine Änderung der Gruppierungs- und Sortierlogik (`groupedRegularItems`, `sortedIndices`).

## Test Plan

### Automated Tests (TDD RED)

Unit (`RestockTests/StoreStationsTests.swift`):
- [ ] Test 1: GIVEN `StoreSortMode.category` WHEN `label(hasStations: true)` und `label(hasStations: false)` THEN „Gänge“ bzw. „Kategorie“; `.route` und `.added` sind in beiden Fällen gleich. Ebenso liefert `systemImage(hasStations: true)` für `.category` `square.stack.3d.up`, `systemImage(hasStations: false)` `square.grid.3x1.below.line.grid.1x2`.
- [ ] Test 2: GIVEN Laden ohne Gänge im Modus `.route` WHEN `applyStationConfig` mit mindestens einem Gang THEN `sortMode == .category`.
- [ ] Test 3: GIVEN Laden ohne Gänge im Modus `.added` WHEN `applyStationConfig` mit mindestens einem Gang THEN `sortMode == .category`.
- [ ] Test 4: GIVEN Laden mit Gängen im Modus `.route` WHEN `applyStationConfig` erneut (andere Gänge) THEN `sortMode` bleibt `.route`.
- [ ] Test 5: GIVEN Laden ohne Gänge im Modus `.added` WHEN `adoptRemoteStationConfig` mit Gängen THEN `hasStations == true` und `sortMode` bleibt `.added`.
- [ ] Test 6: GIVEN Laden mit Gängen im Modus `.category` WHEN `removeStations()` THEN `hasStations == false` und `StoreSortMode.category.label(hasStations: store.hasStations)` ist „Kategorie“.
- [ ] Test 7: `LocalizationKeyParityTests` bleibt grün, `store.sort.stations` steht in de und en.

UI (`RestockUITests/StoreStationsUITests.swift`, `StationSetupExtrasUITests.swift`):
- [ ] Test 8: GIVEN Seed-Stationsladen WHEN ··· → Sortieren THEN die Option heißt „Gänge“ (nicht „Kategorie“); die bestehenden Aufrufe `choose("Kategorie", …)`/`pickSort("Kategorie", …)` im Stationsladen und `chooseCategoryMode` in `StationSetupExtrasUITests` wählen „Gänge“.
- [ ] Test 9 (neu): GIVEN Laden ohne Gänge im Modus „Hinzugefügt“ WHEN Gänge über „Kategorien einrichten“ mit Vorlage angelegt und zurückgekehrt THEN zeigt der Menütitel „Sortieren: Gänge“ und die Liste Gang-Abschnitte.
- [ ] Test 10 (neu oder ergänzt): GIVEN Laden ohne Gänge WHEN ··· → Sortieren THEN steht dort weiter „Kategorie“ und nicht „Gänge“.

## Acceptance Criteria

- **AC-1:** Given ein Laden mit mindestens einem Gang / When das ···-Menü → Sortieren geöffnet wird / Then heißen die drei Einträge „Einkaufsweg“, „Gänge“, „Hinzugefügt“ und „Kategorie“ kommt nicht vor (en: „Shopping route“, „Aisles“, „Date added“).
- **AC-2:** Given ein Laden mit Gängen im Modus „Gänge“ / When das ···-Menü betrachtet wird / Then lautet der Menütitel „Sortieren: Gänge“ (en „Sort: Aisles“) und der Modus zeigt unverändert einen Abschnitt je Gang.
- **AC-3:** Given ein Laden ohne Gänge / When das ···-Menü → Sortieren geöffnet wird / Then heißt der mittlere Eintrag unverändert „Kategorie“ und der Menütitel im Modus `.category` „Sortieren: Kategorie“.
- **AC-4:** Given ein Laden ohne Gänge im Modus „Einkaufsweg“ oder „Hinzugefügt“ / When über „Kategorien einrichten“ (Vorlage, neuer Gang oder Übernahme) erstmals Gänge angelegt werden / Then steht `sortMode` auf `.category` und die Liste zeigt nach der Rückkehr Gang-Abschnitte unter dem Titel „Sortieren: Gänge“.
- **AC-5:** Given ein Laden, der schon Gänge hat, im Modus „Einkaufsweg“ / When die Gänge geändert werden (umbenennen, ergänzen, andere Vorlage) / Then bleibt der gewählte Modus „Einkaufsweg“ unverändert.
- **AC-6:** Given ein geteilter Laden ohne Gänge im Modus „Hinzugefügt“ / When der Abgleich (`adoptRemoteStationConfig`) Gänge von einem anderen Gerät übernimmt / Then bleibt der Modus „Hinzugefügt“, nur die Beschriftung von `.category` wechselt auf „Gänge“.
- **AC-7:** Given ein Laden mit Gängen im Modus „Gänge“ / When alle Gänge entfernt werden / Then bleibt der gespeicherte Modus `.category` und das Menü nennt ihn wieder „Kategorie“.
- **AC-8:** Given die Änderung / When die Lokalisierungs-Tests laufen / Then besitzen de und en den Schlüssel `store.sort.stations` (de „Gänge“, en „Aisles“), `LocalizationKeyParityTests` ist grün, und der Eintrag „Gänge“ trägt das Symbol `square.stack.3d.up`.

## Definition of Done

- [ ] Build erfolgreich, alle Unit- und UI-Tests grün (neue Tests waren vor der Umsetzung rot)
- [ ] Echter Durchlauf im Simulator: Laden ohne Gänge in „Hinzugefügt“, Gänge per Vorlage einrichten, Liste steht auf „Sortieren: Gänge“ mit Gang-Abschnitten; Belegbilder registriert
- [ ] `docs/specs/models/store-stations.md` verweist in einem Satz auf diese Spec, `docs/context/projektwissen.md` um einen Absatz ergänzt
- [ ] Issue #407 mit Ergebnis kommentiert und geschlossen
- [ ] Keine Schema- oder CloudKit-Änderung (kein neuer gespeicherter Wert)

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine
- **Rationale:** Reine Beschriftung und ein einzelner Moduswechsel innerhalb des bestehenden Beschlusses aus #234 („Gänge = Modus Kategorie“, kein vierter Modus); kein neuer gespeicherter Wert, keine Schema-/CloudKit-Änderung. Die verworfene Variante C (eigener Modus) hätte diesen Beschluss gekippt und wäre ADR-pflichtig gewesen.

## Changelog

- 2026-12-18: Initial spec created (Issue #407, PO-Entscheidung Variante B)
