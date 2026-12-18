# Kontext: fix-407-sortieren-nach-gaengen (Issue #407)

## Meldung (PO, 2026-12-18)
Gänge lassen sich je Laden anlegen, im ···-Menü unter „Sortieren“ stehen aber nur „Einkaufsweg“,
„Kategorie“, „Hinzugefügt“. „Nach Gängen“ ist nicht wählbar; die Gänge wirken für die Liste nicht sichtbar.

## Wie #234 es gedacht hat
- Spec `docs/specs/models/store-stations.md` (D1) und PO-Beschluss in #234 (Kommentar 1): „Sortierung nach
  Gängen in ‚Einkaufsweg‘ und ‚Kategorie‘, gelernt wird nur innerhalb eines Gangs; Kategorie-Modus mit
  Gang-Abschnitten und ‚Sonstiges‘ zuletzt; Einkaufsweg flach mit Gang als Untertitel.“
- Es gibt bewusst **keinen** vierten Modus. In einem Laden mit Gängen IST „Kategorie“ die Gruppierung
  nach Gängen (AC-2), „Einkaufsweg“ sortiert in Gang-Reihenfolge (AC-7, AC-10).

## Code
- `SmartCart/Models/ShoppingRoute.swift:11` `StoreSortMode` (route/category/added), `label` liest
  `store.sort.route|category|added`, unabhängig vom Laden.
- `SmartCart/Views/Store/StoreDetailView.swift:553-567` Picker im ···-Menü, Titel
  `store.sort.menu` („Sortieren: %@“) mit `sortMode.label`.
- `StoreDetailView.swift:203-218` `groupedRegularItems`: mit `store.hasStations` ein Abschnitt je Gang.
- `StoreDetailView.swift:569-572` „Reihenfolge anpassen“ fehlt im Modus Kategorie mit Gängen.
- Texte: `SmartCart/Resources/{de,en}.lproj/Localizable.strings:394-397`.

## Befund (vorläufig, vor Reproduktion)
Funktion vorhanden, aber die Bezeichnung verschweigt sie: Im Menü steht in einem Laden mit Gängen
„Kategorie“, obwohl nach Gängen gruppiert wird. Wer seine Liste in „Hinzugefügt“ hat, sieht von den
Gängen gar nichts. Zu prüfen per Simulator-Durchlauf, ob die Gruppierung in der echten App greift.

## Abhängige Tests
UI-Tests wählen den Modus über den Text „Kategorie“/„Einkaufsweg“/„Hinzugefügt“:
`StoreStationsUITests` (viele Stellen), `ShoppingRouteUITests`, `StationSetupExtrasUITests:61`.
Eine Umbenennung nur in Läden mit Gängen betrifft `StoreStationsUITests` und `StationSetupExtrasUITests`.

## Risiken
- Textänderung bricht UI-Tests, die auf deutschen Text schauen.
- Vokabular: Menüeintrag heißt „Kategorien einrichten“, die Elemente heißen „Gänge“.

## Analysis

**Reproduktion (2026-12-18, Simulator Restock-Validate-272, iOS 27.2):** Wegwerf-UI-Test mit
`-seedStationStoreForUITests`, ··· → Sortieren: drei Einträge „Einkaufsweg“, „Kategorie“, „Hinzugefügt“
(`docs/artifacts/fix-407-sortieren-nach-gaengen/heute/3-sortieren.png`). „Kategorie“ zeigt Abschnitte je
Gang (`4-kategorie.png`), „Einkaufsweg“ Gang-Untertitel (`1-liste-einkaufsweg.png`).

**Root Cause:** Beschriftung, nicht Logik. `StoreSortMode.label` (`ShoppingRoute.swift:19-25`) ist
ladenunabhängig; der Picker (`StoreDetailView.swift:562-566`) nennt die Gänge nie. Zusätzlich wirken Gänge
im voreingestellten Modus „Einkaufsweg“ nur als Untertitel und in „Hinzugefügt“ gar nicht; nach dem
Einrichten ändert sich die Liste darum kaum sichtbar.

**PO-Entscheidung (2026-12-18, Variante B, Issue-Kommentar 7834091355):**
1. In Läden mit Gängen heißt `.category` im Menü „Gänge“ / „Sortieren: Gänge“ (en „Aisles“).
2. Übergang „keine Gänge → Gänge“ über die eigene Einrichtung stellt `sortMode` auf `.category`, aus jedem
   vorherigen Modus. Abgleich geteilter Läden (`adoptRemoteStationConfig`) stellt nichts um.

**Ansatz:**
- `StoreSortMode.label(hasStations:)` / `systemImage(hasStations:)`; neuer Schlüssel `store.sort.stations`.
- `Store.applyStationConfig`: vorher `hasStations` merken, nach dem Schreiben bei Übergang `sortMode = .category`.
  Alle lokalen Wege (Vorlage, Gang anlegen, Übernahme, `updateStationConfig`) laufen hier durch;
  `adoptRemoteStationConfig` nicht.
- `StoreDetailView`: Picker/Titel mit `store.hasStations`; `@State sortMode` folgt `store.stationConfigJSON`.
- Dateien App-Code: `ShoppingRoute.swift`, `Store.swift`, `StoreDetailView.swift`, `Localizable.strings` de/en
  (~30 Zeilen). Tests: `StoreStationsTests` (Unit), `StoreStationsUITests` (Text „Kategorie“ → „Gänge“ im
  Stationsladen), `StationSetupExtrasUITests:61` prüfen.

**Risiko:** niedrig. Kein neuer gespeicherter Wert. Seeds setzen `sortMode` nach `applyStationConfig`
selbst (SmartCartApp.swift:462/472, 485/502).

**Alternative und kippende Entscheidung:** C (eigener Modus `.stations`) würde den #234-Beschluss
„Gänge = Modus Kategorie“ kippen; verworfen.

## Schwachstellen-Runden (Leitstand-Auftrag 2026-12-18)

PO-Beobachtung „Fischtheke erscheint nicht“ widerlegt die Analyse „nur Beschriftung“. Entscheidung B gilt als
vorläufig, bis die Lösung nach frischer Gegenprüfung ohne neue Schwachstelle bleibt; dann Entwurfsvorschau und
AskUserQuestion an den PO, Abschluss per `hc send t5c`. Runden als Issue-Kommentare in #407 (Runde 1: Nachstellung,
Bilder `docs/artifacts/fix-407-sortieren-nach-gaengen/repro-fischtheke/`; Runde 2: v2 → v3; Runde 3: v3 → v4; Runde 4: v4 → v5; Runde 5: v5 → v6; Runde 6: v6 → v7, Vereinfachung; Runde 7: v7 → v8).
Aktueller Vorschlag v8: `docs/context/fix-407-runde7-vorschlag-v8.md` (frühere: `fix-407-runde6-vorschlag-v7.md`, `fix-407-runde5-vorschlag-v6.md`, `fix-407-runde4-vorschlag-v5.md`, `fix-407-runde3-vorschlag-v4.md`). Die Spec `docs/specs/views/store-sort-stations-label.md`
deckt nur K1 ab.
