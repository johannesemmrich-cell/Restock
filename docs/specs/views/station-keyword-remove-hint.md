---
entity_id: station-keyword-remove-hint
type: bugfix
created: 2026-12-18
updated: 2026-12-18
status: draft
workflow: fix-406-stichwort-entfernen
tags: [bugfix, store, stations, settings-ui, keywords, discoverability]
---

# Gang-Detail: Hinweis zum Entfernen von Stichwörtern (Issue #406)

## Approval

- [ ] Approved

Offenlegung für die Freigabe:

1. **Entscheidung des PO (Issue-Kommentar vom 2026-12-18): Variante C.** Nur ein Hinweistext, kein Knopf, Wischen nach
   links bleibt der einzige Weg. Die Varianten A (`xmark.circle.fill` je Zeile) und B („Bearbeiten“-Modus im
   Abschnittskopf) sind verworfen und werden hier nicht spezifiziert.
2. **Kein Funktionsfehler.** Das Entfernen per Wischen funktioniert und ist getestet (X3 in
   `RestockUITests/StationSetupExtrasUITests.swift`, K5 in `RestockTests/StoreStationsTests.swift`). Der Fehler
   ist die Auffindbarkeit: Es gibt kein sichtbares Bedienelement, der PO hielt das Entfernen für unmöglich.
3. **Sehr kleiner Zuschnitt:** 1 Ansichtsdatei (~5 Zeilen), 2 Strings-Dateien (je 1 Zeile), 1 UI-Testdatei.
   Kein Modell, keine Logik, kein CloudKit, keine neue Abhängigkeit.
4. **Entwurfsvorschau:** `docs/artifacts/fix-406-stichwort-entfernen/entwurf.html` (hell und dunkel gerendert als
   `entwurf-hell.png`, `entwurf-dunkel.png`, Variante C ist dort die Nulllinie).

## Purpose

Im Gang-Detail (Einrichtung eines Ladens) lässt sich ein Stichwort nur per Wischen nach links und „Löschen“
entfernen, ohne dass die Oberfläche das verrät. Diese Spec ergänzt unter den Stichwörtern eine kurze Fußzeile
„Zum Entfernen nach links wischen.“, damit Nutzer den Weg ohne Vorwissen finden.

## Source

- **File:** `SmartCart/Views/Store/StationSetupView.swift`
- **Identifier:** `private struct StationKeywordSection` (`Section` im Körper, ab ca. Zeile 628)

## Dependencies

| Entity | Type | Purpose |
|--------|------|---------|
| `StationKeywordSection` (Spec `docs/specs/views/station-templates-keywords.md`, 2b-1) | view | Abschnitt mit Stichwort-Zeilen, Wisch-Löschen, Eingabefeld und Meldungszeile; bleibt funktional unverändert |
| `LocalizationKeyParityTests` | test | prüft gleiche Schlüssel und Platzhalter in de und en |
| `UITestLaunch`, `UITestWait`, Seed `-seedStationStoreForUITests`, Aufräumer `-clearStationStoreForUITests`, Hilfen `openStation`, `keywordRow`, `swipeDeleteKeyword` in `StationSetupExtrasUITests` | test helper | wiederverwendet, keine Änderung am Seed |
| `docs/artifacts/fix-406-stichwort-entfernen/entwurf.html` | doc | Entwurfsvorschau (PO-Wahl C am 2026-12-18) |

Keine neuen Abhängigkeiten.

## Scope

### Affected Files

| File | Change Type | Description |
|------|-------------|-------------|
| `SmartCart/Views/Store/StationSetupView.swift` | MODIFY | `Section` in `StationKeywordSection` bekommt `footer:` mit dem Hinweistext, nur bei nicht leerer Stichwortliste (~+5) |
| `SmartCart/Resources/de.lproj/Localizable.strings` | MODIFY | Schlüssel `station.setup.keyword.removeHint` (+1) |
| `SmartCart/Resources/en.lproj/Localizable.strings` | MODIFY | Schlüssel `station.setup.keyword.removeHint` (+1) |
| `RestockUITests/StationSetupExtrasUITests.swift` | MODIFY | neuer UI-Test (siehe Test Plan); bestehende Tests unverändert (~+30) |

Nicht berührt: `StoreCategories`, `Store`, `Station`/`StationConfig`, Schema, `project.pbxproj` (keine neue Datei),
CI-Matrix, `CLAUDE.md`.

### Estimated Changes

- Files: 4
- LoC: ca. +40/−0 (Produktiv ~+7, Test ~+30, Strings +2 in Summe)

## Implementation Details

In `StationKeywordSection.body` erhält die bestehende `Section { … } header: { … }` zusätzlich einen `footer:`:

- Inhalt: `Text(String(localized: "station.setup.keyword.removeHint"))`, Schrift `.footnote`, Vordergrund
  `.secondary` (die übliche Darstellung eines Section-Footers; keine neue Farbe, keine neue Design-Konstante).
- Accessibility-ID: `stationSetup.keyword.removeHint`.
- Sichtbarkeit: nur, wenn `station.keywords` nicht leer ist. Bei leerer Liste steht weiter nur die Zeile „noch leer“
  (`station.setup.row.empty`), und es gibt keine Fußzeile (es gäbe nichts zu entfernen). Umsetzung als Bedingung
  innerhalb des Footer-Closures (leere Ansicht, wenn die Liste leer ist), damit die Struktur der Section gleich bleibt.
- Die Meldungen der Eingabe (Hinweis „steht auch in …“, Doppelt, Ungültig; `messageRow`, ID `stationSetup.keyword.notice`,
  `.duplicate`, `.invalid`) bleiben unverändert und erscheinen weiter als Zeile **innerhalb** der Section. Der
  Hinweis zum Entfernen steht als Fußzeile darunter und bleibt stehen, auch wenn eine Meldung sichtbar ist.
- Keine Änderung an `remove(_:)`, an den Swipe-Aktionen, an den IDs `stationSetup.keyword.row.<wort>`,
  `stationSetup.keyword.delete.<wort>`, `.field`, `.add`.

Texte (wörtlich, `Localizable.strings`):

| Schlüssel | de | en |
|-----------|----|----|
| `station.setup.keyword.removeHint` | Zum Entfernen nach links wischen. | Swipe left to remove. |

Beide Dateien liegen unter `SmartCart/Resources/de.lproj/` und `SmartCart/Resources/en.lproj/`; der Schlüssel kommt
nach `station.setup.keyword.delete` (Zeile 475), kein Platzhalter. Die Parität prüft `LocalizationKeyParityTests`.

## Test Plan

Der UI-Test wird vor der Umsetzung geschrieben und muss rot sein (Identifier `stationSetup.keyword.removeHint`
existiert noch nicht), danach grün. Das Scheme läuft auf Deutsch, deshalb prüft der Test den deutschen Text
„Zum Entfernen nach links wischen.“. Start wie die übrigen Tests der Klasse: `UITestLaunch.start` mit
`-hasCompletedOnboarding YES -seedStationStoreForUITests`, `tearDown` räumt mit `-clearStationStoreForUITests`;
nie `-developerMode`. Nichts auf Hennings Geräten, nur Simulator.

### Automated Tests (TDD RED)

UI, `RestockUITests/StationSetupExtrasUITests.swift` (Name: `testKeywordRemoveHintVisibility`, X4):

- [ ] X4a GIVEN Seed (Lidl-Vorlage) WHEN Gang „Käse“ (hat Stichwörter) geöffnet THEN ist das Element
  `stationSetup.keyword.removeHint` sichtbar und trägt den Text „Zum Entfernen nach links wischen.“
- [ ] X4b GIVEN ein Gang ohne Stichwörter (Seed-Gang „Obst & Gemüse“ der Lidl-Vorlage) WHEN geöffnet THEN existiert
  das Element `stationSetup.keyword.removeHint` nicht, und „noch leer“ steht weiter da
- [ ] X4c GIVEN Gang mit genau einem Stichwort (im Test hergestellt: im Gang „Obst & Gemüse“ per Eingabefeld
  „tomate“ hinzufügen) THEN ist der Hinweis sichtbar; WHEN dieses letzte Stichwort per Wischen und „Löschen“
  entfernt wird (`swipeDeleteKeyword`) THEN verschwindet der Hinweis (`waitForGone`) und „noch leer“ erscheint
- [ ] X4d GIVEN Gang „Käse“ mit sichtbarer Meldung (Stichwort „wurst“ hinzugefügt, `stationSetup.keyword.notice`
  sichtbar) THEN steht der Hinweis `stationSetup.keyword.removeHint` zugleich weiter sichtbar da

Bestehende Tests bleiben unverändert und grün: insbesondere X3 `testDeleteKeywordMovesItemOut` (Wisch-Löschen und
Wiedereinfügen), X2 `testAddKeywordMovesItemIntoStation`, `LocalizationKeyParityTests`, S13 (feste
Schlüsselliste, kennt den neuen Schlüssel nicht und bleibt gültig, weil sie nur auf die genannten Schlüssel prüft;
der Implementierer bestätigt das beim Lauf).

Sichtprüfung (Pflicht, Simulator): Gang-Detail hell und dunkel, mit Stichwörtern, ohne Stichwörter und mit Meldung;
Bildschirmfotos unter `docs/artifacts/fix-406-stichwort-entfernen/`. Englische Oberfläche einmal prüfen
(„Swipe left to remove.“), da das UI-Test-Scheme nur Deutsch läuft.

## Acceptance Criteria

- **AC-1:** Given ein Gang mit mindestens einem Stichwort / When die Gang-Detailansicht geöffnet wird / Then steht
  unter den Stichwörtern die Fußzeile „Zum Entfernen nach links wischen.“ mit der Accessibility-ID
  `stationSetup.keyword.removeHint`. (X4a)
- **AC-2:** Given ein Gang ohne Stichwörter / When die Gang-Detailansicht geöffnet wird / Then ist die Fußzeile
  nicht vorhanden, und die Zeile „noch leer“ steht wie bisher da. (X4b)
- **AC-3:** Given ein Gang mit genau einem Stichwort / When dieses Stichwort per Wischen nach links und „Löschen“
  entfernt wird / Then verschwindet die Fußzeile, sobald die Liste leer ist. (X4c)
- **AC-4:** Given eine sichtbare Eingabemeldung (Hinweis, Doppelt oder Ungültig) in der Stichwort-Section / When die
  Meldung angezeigt wird / Then bleibt die Fußzeile zugleich sichtbar, und die Meldungszeile behält ihre bisherigen
  IDs und Texte. (X4d)
- **AC-5:** Given die deutsche und die englische Oberfläche / When der Schlüssel `station.setup.keyword.removeHint`
  aufgelöst wird / Then lautet er „Zum Entfernen nach links wischen.“ bzw. „Swipe left to remove.“ ohne Platzhalter,
  und `LocalizationKeyParityTests` bleibt grün.
- **AC-6:** Given ein Stichwort in einem Gang / When es wie bisher per Wischen nach links und „Löschen“ entfernt wird /
  Then funktioniert das unverändert ohne Rückfrage; der bestehende Test X3 bleibt grün, und es gibt keinen
  zusätzlichen Knopf oder Modus zum Entfernen.
- **AC-7:** Given die Änderung / When Modell, Logik und Speicherung betrachtet werden / Then sind `StoreCategories`,
  `Store`, `StationConfig`, Schema und CloudKit unberührt, und alle Bestandstests bleiben grün.

## Abgrenzung

- **Kein Knopf, kein Modus:** Kein `xmark`-Knopf je Zeile (Variante A) und kein „Bearbeiten“-Modus (Variante B);
  beides vom PO am 2026-12-18 verworfen. Wischen bleibt der einzige Weg zum Entfernen.
- **Umbenennen eines Stichworts** bleibt Restgrenze von Issue #252 und gehört nicht zu diesem Fehler.
- **Keine Rückfrage und kein „Rückgängig“** beim Löschen (wie in 2b-1).
- **Andere Listen** (Gangliste, Kategorie-Auswahl) bekommen keinen Hinweistext; nur der Stichwort-Abschnitt im Gang-Detail.

## Risiken

- **Auffindbarkeit nur teilweise gelöst:** Ein Text wird leichter übersehen als ein Knopf (deshalb war C im Entwurf
  die Nulllinie). Der PO hat das bewusst gewählt; zeigt sich in der Nutzung, dass es nicht reicht, ist A der Ausweg
  (eigenes Issue).
- **Sichtbarkeit unter der Tastatur:** Bei offener Tastatur und Meldung kann die Fußzeile unter dem sichtbaren Rand
  liegen; das bestehende `scrollTo` der Meldung zielt auf die Meldungszeile, nicht auf die Fußzeile (akzeptiert).
- **Fußzeile in einer `List` mit `listRowBackground`:** Das Aussehen (Abstand, Farbe) folgt dem System-Footer; die
  Sichtprüfung hell/dunkel deckt Abweichungen auf.
- **Bedienhilfen und lange Schrift:** Der Text umbricht in großen Schriftgrößen; nur in Standardschrift geprüft,
  nicht in AccessibilityXXXL (wie 2b-1). VoiceOver liest die Fußzeile als Text der Section.
- **Strings-Parität:** Fehlt der Schlüssel in einer Sprache, schlägt `LocalizationKeyParityTests` fehl; der
  Schlüssel kommt deshalb in beiden Dateien im selben Schritt.
- **Einzige Testgrenze:** Das Scheme läuft auf Deutsch, die englische Fassung ist nur per Parität und Sichtprüfung
  belegt, nicht per UI-Test.

## Definition of Done

- [ ] Build erfolgreich, alle Unit- und UI-Tests grün (neue UI-Tests X4a–X4d waren vor der Umsetzung rot)
- [ ] Bestehender Wisch-Löschtest X3 und `LocalizationKeyParityTests` grün
- [ ] Echter Durchlauf im Simulator mit Belegbildern (Hinweis sichtbar, nach Löschen des letzten Stichworts weg)
- [ ] Kein CloudKit-Schritt nötig (keine Modell- oder Schemaänderung)
- [ ] Issue #406 mit Ergebnis kommentiert und geschlossen

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine
- **Rationale:** Reiner Hinweistext in einer bestehenden `Section` über einen Standard-`footer:`; keine neue
  Schicht, kein neues Muster, keine neue Abhängigkeit. Die Wahl der Variante ist eine Produktentscheidung des PO
  (Issue-Kommentar 2026-12-18), keine Architekturentscheidung.

## Changelog

- 2026-12-18: Initial spec created (Issue #406, PO-Entscheidung Variante C).
