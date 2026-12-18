# Kontext: fix-406-stichwort-entfernen (Issue #406)

## Problem in zwei Sätzen

In der Gang-Einrichtung eines Ladens (Detailansicht eines Gangs) lässt sich ein Stichwort nur per Wischen nach links entfernen; ein sichtbares Bedienelement gibt es nicht. Der PO hat diesen Weg nicht gefunden und hielt das Entfernen deshalb für unmöglich (Root Cause: Auffindbarkeit, kein Funktionsfehler).

## Befund (Intake, t5m, 2026-12-18)

- Nachgestellt im Wegwerf-Simulator `Restock-406` (UDID 53A25138-461A-4E85-A103-D9198C3631C9): Wischen → „Löschen“ funktioniert für neu hinzugefügte (Return, Knopf) und Vorlagen-Stichwörter.
- Heute-Bilder: `docs/artifacts/fix-406-stichwort-entfernen/heute-nach-hinzufuegen.png`, `heute-wischen.png`.
- PO-Vorgabe (Issue-Kommentar 2026-12-18): Entfernen ohne Vorwissen erkennbar, Wischen bleibt; Entwurfsvorschau hell/dunkel mit Alternative vor der Spec, Wahl per AskUserQuestion.

## Betroffene Stellen

- `SmartCart/Views/Store/StationSetupView.swift`
  - `StationKeywordSection` (Z. 628–735): `ForEach(station.keywords)` mit `Text(keyword)` + `.swipeActions` (Löschen, `trash`), darunter Eingabefeld + Knopf „Hinzufügen“, Hinweiszeile. `remove(_:)` (Z. 727) ruft `StoreCategories.removingKeyword` und `store.updateStationConfig` mit `.smooth`, `Haptics.impact(.light)`, `onChange()`.
  - Accessibility-IDs: `stationSetup.keyword.row.<wort>`, `stationSetup.keyword.delete.<wort>` (Swipe-Knopf), `stationSetup.keyword.field`, `stationSetup.keyword.add`.
  - `StationDetailView` (ab Z. 453) enthält den Abschnitt; dort auch Kategorien mit Häkchen (Z. 571) und „Gang löschen“ unten (Z. 594).
  - Ähnliches Muster in derselben Datei: Gangliste (`stationSection`, Z. 98ff.) mit Wischen + eigenem Toolbar-Knopf „Sortieren“, der `editMode` umschaltet (Z. 170ff.); `.environment(\.editMode, $editMode)` an der Liste.
- Logik: `StoreCategories.removingKeyword(_:fromStation:in:)` korrekt und getestet (`RestockTests/StoreStationsTests.swift`, X3 `testDeleteKeywordMovesItemOut`). Keine Logikänderung nötig.
- Texte: `station.setup.keyword.delete` (de/en) existiert schon; neue Texte nur, falls ein Bearbeiten-Knopf oder Bedienhilfe-Label nötig wird (Parität de/en, `LocalizationKeyParityTests`).

## Ähnliche Lösungen in der App

- Sichtbares Entfernen per `xmark.circle.fill`-Knopf: `HomeView.swift:534`, `StoreDetailView.swift:365`, `BrowseStoresView.swift:39`, `MenuPlanView.swift:843`, `ItemPhotoPicker.swift:76` (Muster `.symbolRenderingMode(.hierarchical)`, `Color.textSecondary`).
- iOS-Bearbeiten-Modus (rote Minus-Kreise links) über `editMode`: in der Gangliste bereits verwendet.

## Kandidaten für den Entwurf (für /20-analyse)

1. **Sichtbarer Entfernen-Knopf je Zeile** (z. B. `minus.circle.fill` rot links oder `xmark.circle.fill` rechts), Wischen bleibt. Ein Tipp, keine Modusumschaltung.
2. **Bearbeiten-Knopf im Abschnittskopf** („Bearbeiten“ → rote Minus-Kreise, iOS-Standard); Wischen bleibt. Ein Tipp mehr, aber reines iOS-Muster.
3. (Optional) Hinweiszeile „Zum Entfernen nach links wischen“ — schwächste Lösung, nur als Nulllinie.

## Tests / Risiken

- UI-Tests `RestockUITests/StationSetupExtrasUITests.swift` (Z. 153–165 Hilfe `keywordRow`/Swipe-Löschen über `stationSetup.keyword.delete.<wort>`): Swipe-Weg muss weiter grün bleiben; neuer sichtbarer Weg braucht eigenen UI-Test (TDD rot→grün).
- Bei Variante 1: versehentliches Löschen durch Tippen – Rückgängig fehlt heute; zu bewerten (Stichwort ist leicht wieder hinzuzufügen, kein Datenverlust an Artikeln außer Neuzuordnung).
- `editMode` in `StationDetailView` darf nicht mit Namensfeld/Kategorien-Häkchen kollidieren (Variante 2).
- Bedienhilfe: sichtbarer Knopf braucht `accessibilityLabel` „<Wort> entfernen“.
- Sichtbare Änderung → Entwurfsvorschau Pflicht (`docs/artifacts/fix-406-stichwort-entfernen/`), Farben über `DesignSystem.swift`-Tokens.
- Umfang klein: 1 View-Datei, ggf. 2 Strings-Dateien, 1 UI-Testdatei.

## Specs

- `docs/specs/views/station-templates-keywords.md` (Stichwort-Abschnitt, 2b-1), `docs/specs/views/station-setup.md`.
- Abgrenzung: Umbenennen von Stichwörtern ist Restgrenze in #252.

## Analysis

- **Art:** Bugfix (Auffindbarkeit). Bug-Intake bestätigt: Logik und Wischen funktionieren, kein Gesten-Konflikt, kein `editMode` in der Detailansicht. Einzige Ursache: kein sichtbares Bedienelement.
- **Entwurfsvorschau:** `docs/artifacts/fix-406-stichwort-entfernen/entwurf.html`, gerendert `entwurf-hell.png`/`entwurf-dunkel.png`, ins Issue gestellt (Kommentar 2026-12-18).
- **Varianten:**
  - A (Empfehlung): `xmark.circle.fill` rechts je Zeile, `.symbolRenderingMode(.hierarchical)`, `Color.textSecondary`, `.buttonStyle(.borderless)`, Accessibility-ID `stationSetup.keyword.remove.<wort>`, Label „<Wort> entfernen“ (neuer Schlüssel de/en). Ruft dasselbe `remove(_:)`. ~15 Zeilen.
  - B: „Bearbeiten/Fertig“ im Abschnittskopf, lokaler `editMode` nur für die Stichwort-Section, `.onDelete`. ~30 Zeilen, Risiko Kollision mit Namensfeld/Häkchen.
  - C: Hinweiszeile, Nulllinie.
- **Umfang A:** `StationSetupView.swift`, `de.lproj`/`en.lproj` Localizable.strings, UI-Test in `StationSetupExtrasUITests.swift` (neuer Weg rot→grün, Wischtest bleibt). Kein Modell, keine Logik, kein CloudKit.
- **Risiko:** niedrig. Versehentliches Antippen bei A: Stichwort sofort neu hinzufügbar; Artikel ordnen sich beim Wiederhinzufügen wieder zu (X3 belegt).
- **Offen:** PO-Wahl der Variante.
- **PO-Entscheidung 2026-12-18:** Variante C (nur Hinweistext). Text de „Zum Entfernen nach links wischen.“, en „Swipe left to remove.“; A und B verworfen (Issue-Kommentar).
