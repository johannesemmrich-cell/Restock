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
