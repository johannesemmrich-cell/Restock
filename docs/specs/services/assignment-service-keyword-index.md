---
entity_id: assignment-service-keyword-index
type: refactor
created: 2026-12-07
updated: 2026-12-07
status: draft
workflow: feat-327-kategorie-suche
tags: [refactor, performance, category, assignment, keyword-index, issue-327, epic-279]
---

# Stichwort-Index für die Kategorie-Erkennung (Issue #327)

## Approval

- [ ] Approved (automatisch per Ampel oder „approved“ des PO)

## Purpose

`AssignmentService.category(for:)` und die Ladentyp-Zuordnung in `assignDetailed` suchen heute jedes der rund 5200
Stichwörter einzeln im Namen; das kostet je Aufruf 3,3 ms (Release) bis 7,0 ms (Debug), fast alles in Foundation. Die
Änderung liefert für jeden Namen dasselbe Ergebnis wie heute, je Aufruf aber um Größenordnungen schneller (Prototyp:
0,0014 ms Release, 0,0054 ms Debug). Sie ist Voraussetzung für A5 (#292, Test A5-T18: 1000 Artikel unter 1 s im Debug).
Es ändert sich nichts Sichtbares: keine Textänderung, keine neue Abhängigkeit, kein Zwischenspeicher.

Hat es bisher funktioniert? Die Erkennung war nie schneller; sie wurde mit der Warenkunde (#221) um rund 5000
Stichwörter größer. Aufgefallen ist es erst durch die Messung in #292.

## Source

- **Neu:** `SmartCart/Services/KeywordIndex.swift` — Typ `KeywordIndex` (`Sendable`), Präfixbaum über die UTF-8-Bytes
  der NFC-Form, einmal je Prozess als `static let`. Liegt in App-, Widget- und Teilen-Ziel.
- **Geändert:** `SmartCart/Services/AssignmentService+Category.swift` — `bestFoodMatch(forLowercased:)` liest aus dem
  Index; in `category(for:)` lesen die drei Mengen-Prüfungen (`hardwareStoreKeywords`, `varietyStoreKeywords`,
  `drugstoreKeywords`) die Merker aus einem Suchergebnis.
- **Geändert:** `SmartCart/Services/AssignmentService+NonFoodCategories.swift` — `nonFoodMatch(forLowercased:)` liest aus
  dem Index.
- **Geändert:** `SmartCart/Services/AssignmentService.swift` — `assignDetailed` ersetzt die drei Mengen-Prüfungen
  (Zeilen 197, 199, 202) durch Index-Aufrufe.
  Beide Stellen (`category(for:)` und `assignDetailed`) lesen die drei Merker über die gemeinsame Hilfsfunktion
  `AssignmentService.storeTypeFlags(forLowercased:)` in `AssignmentService+Category.swift`; sie verzweigt auf Index
  oder `linearContainsAny`. Wer die Mengen ändert, prüft diese Funktion mit.
- **Geändert:** `Restock.xcodeproj/project.pbxproj` — neue Datei in den vier Abschnitten `PBXBuildFile`,
  `PBXFileReference`, `PBXGroup`, `PBXSourcesBuildPhase`, und zwar für alle drei Ziele (App, Widget,
  Teilen-Erweiterung); dazu die neuen Testdateien im Testziel.
- **Tests:** `RestockTests/KeywordReference.swift` (Referenzfassung), `RestockTests/KeywordIndexEqualityTests.swift`,
  `RestockTests/KeywordIndexTests.swift` (Bestand, Zeit), `RestockTests/KeywordIndexLookupTests.swift` (Rückfall, Suche,
  Aufbau; eigene Datei, damit sich die Tests ohne `KeywordIndex` gegen die alte Fassung übersetzen lassen).

## Dependencies

| Abhängigkeit | Art | Zweck |
|---|---|---|
| `AssignmentService.categoryMap` (565 Lebensmittel-Stichwörter) | liest | Quelle des Index, Liste und Typ bleiben unverändert |
| `AssignmentService.nonFoodCategoryMap` (4425 Stichwörter, Kategorie, Ladentyp) | liest | Quelle des Index, Liste und Typ bleiben unverändert |
| `hardwareStoreKeywords` (165), `varietyStoreKeywords` (322), `drugstoreKeywords` (100) | liest | drei Merker je Endknoten |
| `nonFoodCompoundEndings`, `nonFoodCategoryByEnding`, `detectHardwareCategory`, `detectVarietyCategory`, `detectDrugstoreCategory` | unverändert | laufen wie bisher (kleine Listen, `hasSuffix`) |
| `AssignmentService.nonFoodStoreGroup(forLowercased:)` | Aufrufer | ruft `nonFoodMatch` und `bestFoodMatch`, Signatur unverändert |
| `data/price-catalog/catalog.json` | Testdaten | Namensbestand für den Gleichheitsbeweis |
| Foundation `StringProtocol.contains` | Referenz | Der Compiler wählt hier die Foundation-Fassung (am Binärbild bestätigt); sie bleibt die Bestätigungsprüfung |
| A5-T18 aus #292 (Zweig `feat-292-abschrift-senden`) | Abnahme | Nachweis in einer Wegwerf-Kopie |

Keine neue Fremdabhängigkeit.

## Regeln, die gleich bleiben müssen

- Vergleich auf `itemName.lowercased()`; Treffer ist `nameLower.contains(keyword)`.
- Längstes Stichwort gewinnt, Länge in `Character`s (`keyword.count`); bei gleicher Länge der in der Liste frühere
  Eintrag (strenges `>`), auch bei doppelt geführten Stichwörtern.
- Non-Food gegen Lebensmittel: Lebensmittel nur bei echt längerem Stichwort.
- Reihenfolge der Stufen in `category(for:)`: Warenkunde → Baumarkt-Menge → Sonderposten-Menge oder
  Kompositum-Endung → Drogerie-Menge → Lebensmittel → Wortend-Regel → „Lebensmittel“.
- Ergebnis von `nonFoodStoreGroup` und `assignDetailed`: wie bisher, der Ladentyp aus der Warenkunde hat Vorrang vor
  den drei Mengen.

### Semantik der heutigen Prüfung (gemessen)

- Zerlegte und zusammengesetzte Umlaute gelten als gleich (`"ka\u{308}se".contains("käse")` ist wahr, beide Richtungen).
- Treffer nur an Zeichengrenzen: `"milch\u{301}"` und `"milch\u{FE0F}"` enthalten „milch“ nicht, `"a\u{308}"` enthält „a“
  nicht.
- Leeres Stichwort trifft nie (kommt im Bestand nicht vor).
- Bestand: 5200 verschiedene Stichwörter (die Listen zusammen haben 5577 Einträge, manche Stichwörter stehen in
  mehreren Listen), alle kleingeschrieben, alle in NFC, ein Skalar je Zeichen, 981 mit
  Nicht-ASCII, höchstens 27 Zeichen.

## Implementation Details

**Index.** `KeywordIndex` baut beim ersten Zugriff einen Präfixbaum über die UTF-8-Bytes der NFC-Form aller Stichwörter
(der Aufbau normalisiert selbst zusätzlich, auch wenn der Bestandstest NFC verlangt). Je Endknoten vorberechnet: der
früheste Lebensmittel-Eintrag und der früheste Warenkunde-Eintrag (Länge in Zeichen, Listenposition, Kategorie,
Ladentyp) sowie drei Merker für die Ladentyp-Mengen. Der Aufbau liest nur die bestehenden Listen (kein Zyklus).
`KeywordIndex` ist ein `struct` (`Sendable`, nur unveränderliche Felder) mit `private init`; der einzige Zugang ist
`static let shared`. Damit baut Swift den Index genau einmal je Prozess (Messung im Prototyp: 56 ms Debug / 5,7 ms
Release, rund 3,5 MB). Es gibt keinen Zähler und keine DEBUG-Testhilfe im App-Code.

**Suche.** Es gibt genau eine Suchfunktion, `KeywordIndex.shared.lookup(_ nameLower: String)`. Sie bekommt den
kleingeschriebenen Namen unverändert (keine Normalisierung zur Suchzeit; dass er in NFC steht, stellt `isIndexable`
vorher sicher) und läuft von jeder Byteposition aus durch den Baum. Jeder Kandidat wird mit
`nameLower.contains(keyword)` bestätigt, falsche Treffer sind damit ausgeschlossen. Längstes Stichwort gewinnt, bei
gleicher Länge die frühere Listenposition. Ein Durchlauf liefert ein Ergebnis mit fünf Teilen: Lebensmittel-Treffer,
Warenkunde-Treffer und die drei Mengen-Merker.

**Anzahl der Durchläufe je Name.** `bestFoodMatch` und `nonFoodMatch` behalten ihre Signatur und machen je einen
Durchlauf, aus dem sie ihren Teil lesen. Die drei Mengen-Prüfungen in `category(for:)` und in `assignDetailed` teilen
sich je Funktion einen Durchlauf (statt drei Listen einzeln). Je Name sind es damit höchstens drei bis vier Durchläufe
statt fünf Listensuchen; der Prototypwert (0,0054 ms Debug, 0,0014 ms Release) gilt für einen Durchlauf. Ein
Zusammenlegen auf genau einen Durchlauf je Name würde Signaturen ändern und ist nicht nötig.

**Rückfallregel.** Der Index gilt nur für Namen, die schon in NFC stehen und kein Zeichen der Klassen Mn, Mc, Me (Marken),
Cf (Format) und keine Hangul-Jamo enthalten. Die Entscheidung trifft die reine Funktion
`KeywordIndex.isIndexable(_ nameLower: String) -> Bool` (nicht privat, direkt testbar). Sie prüft den übergebenen
Namen selbst, nicht eine normalisierte Kopie: „in NFC“ heißt, die Skalare des Namens sind gleich denen seiner
NFC-Form. Hangul-Jamo sind die Bereiche U+1100–U+11FF, U+3130–U+318F (darin U+3164), U+A960–U+A97F, U+D7B0–U+D7FF und
U+FFA0–U+FFDC. Der leere Name ist indexierbar und liefert keinen Treffer. Alle anderen Namen laufen durch
die bisherige lineare Suche. Sie bleibt dort, wo sie heute steht: die Schleifen in `bestFoodMatch` und `nonFoodMatch`
werden an Ort und Stelle zu `linearFoodMatch(forLowercased:)` und `linearNonFoodMatch(forLowercased:)` (gleiche Datei,
gleicher Rumpf), die Mengen-Prüfung zu einer kleinen Hilfe `linearContainsAny(_:in:)`. `bestFoodMatch`, `nonFoodMatch`
und die Mengen-Prüfungen verzweigen nur noch: indexierbar → Index, sonst → lineare Fassung. Der Testcode vergleicht
gegen eine eigene, unabhängige Kopie der alten Fassung (`KeywordReference.swift`), nicht gegen den Rückfallweg der App.
Damit sind fehlende Treffer konstruktiv ausgeschlossen; der langsame Weg trifft nur seltene Eingaben.

**Kleinster Schnitt.** Die Listen bleiben `static let` mit gleichem Typ und gleicher Sichtbarkeit. `bestFoodMatch` und
`nonFoodMatch` behalten Signatur und Rückgabetyp. `detect…Category`, `nonFoodCompoundEndings` und die Wortend-Regel
bleiben unverändert. Jede Funktion bleibt unter 50 Zeilen.

**Zwischenspeicher.** Verworfen (braucht eine Sperre, wächst, spart nur Mikrosekunden).

## Scope

### Affected Files

| Datei | Änderung | Beschreibung |
|---|---|---|
| `SmartCart/Services/KeywordIndex.swift` | CREATE | Präfixbaum, Suche, `isIndexable` (rund 90 Zeilen) |
| `SmartCart/Services/AssignmentService+Category.swift` | MODIFY | `bestFoodMatch` verzweigt, alte Schleife bleibt als `linearFoodMatch`; drei Mengen-Prüfungen über den Index, `linearContainsAny` |
| `SmartCart/Services/AssignmentService+NonFoodCategories.swift` | MODIFY | `nonFoodMatch` verzweigt, alte Schleife bleibt als `linearNonFoodMatch` |
| `SmartCart/Services/AssignmentService.swift` | MODIFY | `assignDetailed`: Mengen-Prüfungen über den Index |
| `Restock.xcodeproj/project.pbxproj` | MODIFY | neue Dateien, vier Abschnitte, drei App-Ziele |
| `RestockTests/KeywordReference.swift` | CREATE | alte lineare Fassung als Referenz (Testcode) |
| `RestockTests/KeywordIndexEqualityTests.swift` | CREATE | Gleichheitsbeweis (Testcode) |
| `RestockTests/KeywordIndexTests.swift` | CREATE | Bestand, Zeit (Testcode) |
| `RestockTests/KeywordIndexLookupTests.swift` | CREATE | Rückfall, Suche mit Mengen-Merkern, Aufbau (Testcode) |

### Estimated Changes

- App-Dateien: 5 (davon 1 neu, inklusive `project.pbxproj`); Grenze 4–5.
- App-Code: +130 bis +160 Zeilen (Grenze ±250; Testcode zählt nicht mit, wird aber voll geprüft).

## Test Plan

### Automated Tests (TDD RED)

Neue Testdateien in `RestockTests/`; In-Memory-Container werden nicht gebraucht. Gleichheits- und Rückfalltests laufen
im Simulator (Testziel der App), weil Foundation dort in Randfällen anders vergleichen kann als auf dem Mac.

Namensbestand `KeywordReference.names`: Preiskatalog (`catalog.json`, `groups[].entries[].names`), alle Stichwörter
und Endungen, Stichwort-Paare mit Füllseln, Namen der bestehenden Kategorie-Tests, Sonderzeichen aus Analyse und
Gegenprüfung (U+0308, U+0301, U+00AD, U+200B/C/D, U+FE0F, U+FEFF, U+2060, U+034F, U+3164, U+0340/0341/0344, U+212A,
U+212B, U+2126, Emoji, İ, ß, ẞ, ﬁ, ſ, ı, ǅ, Vollbreite), alle 981 Nicht-ASCII-Stichwörter in NFD, NFD-Namen, Großschreibung,
leerer Name.

- [ ] **KI-T1 Gleichheit Katalog und Stichwörter:** GIVEN der Namensbestand aus Preiskatalog, Stichwörtern, Endungen und
  Stichwort-Paaren WHEN Referenz und Index je Name suchen THEN sind `bestFoodMatch`, `nonFoodMatch` (Stichwort,
  Kategorie, Ladentyp), die drei Mengen-Treffer, `category(for:)` und der Ladentyp aus `assignDetailed` gleich.
- [ ] **KI-T2 Gleichheit Sonderzeichen:** GIVEN Namen mit den genannten Sonderzeichen (darunter „ß“ und „ẞ“), NFD, Großschreibung und der leere
  Name WHEN Referenz und Index suchen THEN gleiche Ergebnisse auf denselben Größen wie KI-T1.
- [ ] **KI-T3 Gleichheit Bestandstests:** GIVEN alle Namen aus `AssignmentServiceTests`, `NonFoodCategoryTests`,
  `PriceCatalogTests`, `PriceCatalogExpansionTests`, `StoreCategoriesTests`, `StoreStationsTests`,
  `ClaudeTranscriptTests` WHEN Referenz und
  Index suchen THEN gleiche Ergebnisse.
- [ ] **KI-T4 Bestand der Stichwörter:** GIVEN alle Stichwörter aus `categoryMap`, `nonFoodCategoryMap` und den drei
  Mengen WHEN sie geprüft werden THEN ist jedes nicht leer, kleingeschrieben, in NFC, hat ein Skalar je Zeichen und
  höchstens 27 Zeichen.
- [ ] **KI-T5 Zeit:** GIVEN 1000 verschiedene Namen WHEN `category(for:)` für alle läuft THEN dauert es im Debug unter 1 s
  (feste Schwelle, kein Verhältnis).
- [ ] **KI-T6 Rückfallweg:** GIVEN Namen mit Mn-, Mc-, Me-, Cf-Zeichen, Hangul-Jamo und Namen in NFD WHEN der Index
  befragt wird THEN ist `KeywordIndex.isIndexable` für sie falsch, und `bestFoodMatch`, `nonFoodMatch` und
  `category(for:)` liefern das Ergebnis der Referenz; für Namen in NFC ohne diese Zeichen (auch mit Umlauten, „ß“,
  Emoji ohne Variantenwähler, leerer Name) ist `isIndexable` wahr; U+3164 zählt zu den Hangul-Jamo und läuft linear.
  U+212A (Kelvin) ist nur in der ungekleinerten Form nicht indexierbar, weil `lowercased()` es zu „k“ macht; der
  kleingeschriebene Name läuft über den Index und wird dort gegen die Referenz geprüft.
- [ ] **KI-T7 Aufbau einmal je Prozess:** GIVEN der Index wurde einmal benutzt WHEN danach 1000 verschiedene Namen über
  `KeywordIndex.shared` gesucht werden THEN dauert das im Debug unter 1 s. Ein Aufbau je Aufruf (56 ms) läge bei rund
  56 s; der Test schlägt also an, sobald der Index nicht mehr einmalig gebaut wird.
- [ ] **KI-T8 Gleichstand:** GIVEN doppelt geführte Stichwörter und Stichwörter gleicher Länge in verschiedenen
  Kategorien WHEN ein Name beide enthält THEN gewinnt der frühere Listeneintrag wie in der Referenz.

### Reihenfolge (TDD)

1. `KeywordReference.swift` und Gleichheitstests KI-T1 bis KI-T3, KI-T8: grün gegen die alte Fassung (Referenz gegen
   sich selbst, Nachweis, dass der Bestand zusammenpasst); KI-T4 grün.
2. Zeittest KI-T5: rot (alte Fassung braucht rund 7 s je 1000 Namen im Debug).
3. `KeywordIndex.swift` und Rückfallregel; KI-T6, KI-T7 rot, dann grün.
4. Umschalten von `bestFoodMatch`, `nonFoodMatch`, den drei Mengen und `assignDetailed`; KI-T1 bis KI-T8 grün.
5. Bestandssuite (Unit-Tests über `scripts/qa-unit-tests.sh`), Release-Bau.
6. A5-T18 auf dem Stand des Zweigs `feat-292-abschrift-senden` in einer Wegwerf-Kopie.

## Acceptance Criteria

- **AC-1:** Given der feste Namensbestand (Preiskatalog, alle Stichwörter und Endungen, Stichwort-Paare, Namen der
  bestehenden Kategorie-Tests, Sonderzeichen, NFD, Großschreibung, leerer Name) / When Referenzfassung im Testziel und
  Index im Simulator laufen / Then sind `bestFoodMatch`, `nonFoodMatch` (Stichwort, Kategorie, Ladentyp), die drei
  Mengen-Treffer, `category(for:)` und der Ladentyp aus `assignDetailed` für jeden Namen gleich (KI-T1 bis KI-T3, KI-T8).
- **AC-2:** Given alle Stichwörter und Mengen / When der Bestandstest läuft / Then ist jedes Stichwort nicht leer,
  kleingeschrieben, in NFC, ein Skalar je Zeichen und höchstens 27 Zeichen lang (KI-T4).
- **AC-3:** Given 1000 verschiedene Namen / When `category(for:)` für alle läuft / Then dauert es im Debug-Build unter
  1 s, feste Schwelle (KI-T5).
- **AC-4:** Given Namen mit Zeichen der Klassen Mn, Mc, Me, Cf, Hangul-Jamo oder nicht in NFC / When der Index befragt
  wird / Then wird der lineare Rückfallweg genommen und liefert das alte Ergebnis (KI-T6).
- **AC-5:** Given die unveränderte und die geänderte Fassung / When je Aufruf in Debug und Release gemessen wird /
  Then stehen Vorher- und Nachher-Werte im Beleg; Ausgangswerte: 7,0 ms Debug und 3,3 ms Release je Aufruf.
- **AC-6:** Given der Stand des Zweigs `feat-292-abschrift-senden` mit dieser Änderung in einer Wegwerf-Kopie / When
  A5-T18 läuft / Then steht das Ergebnis im Beleg und ist der Sitzung von #292 gemeldet; Test und Grenze (1 s) bleiben
  unverändert. Reicht es nicht unter 1 s, wird der Rest in `ClaudeTranscript.category(of:)` gemessen und gemeldet; er ist
  nicht Teil von #327.
- **AC-7:** Given die gesamte Bestandssuite und der Release-Bau / When sie laufen / Then sind alle Tests grün (Testzahl
  und Fehlschläge geprüft, nicht nur „TEST SUCCEEDED“) und der Release-Bau ist grün; Signaturen, Typen und
  Sichtbarkeit der Listen sind unverändert.
- **AC-8:** Given ein Prozess (App, Widget, Teilen-Erweiterung) / When mehrfach kategorisiert wird / Then baut sich der
  Index genau einmal auf (`static let shared`, `private init`; KI-T7 schlägt bei Aufbau je Aufruf an); Aufbauzeit und Speicher (Erwartung rund 3,5 MB, Grenze im Widget rund 30 MB) stehen
  als Messwert im Beleg.

**Ablage der Belege (AC-5 bis AC-8):** als Kommentar am Issue #327 (Messwerte vorher/nachher in Debug und Release,
Aufbauzeit, Speicher, Ergebnis von A5-T18, Testzahl und Fehlschläge der Bestandssuite) und gleichlautend in der
Beschreibung des Pull Requests. Messweg wie in der Analyse: Wegwerf-Programm aus den Quelldateien, 200 Aufrufe je Zeile.

## Nicht im Umfang

- Umstellung der Suche auf ganze Wörter und Wortenden, wie es die Gänge (`store-stations.md`) tun: schneller und
  einfacher, ändert aber Ergebnisse („Salatgurke“ träfe „salat“ nicht mehr) und ist ein Produktthema. Würde keine ADR
  kippen, aber `docs/specs/models/non-food-categories.md` ändern.
- Zwischenspeicher je Name (A5-T18 bliebe rot, kein messbarer Nutzen zusätzlich zum Index).
- Änderungen an der Warenkunde (Stichwörter, Kategorien), an `ClaudeTranscript` und an `Store.customCategoryEmojis`.
- Jede sichtbare Änderung, jede Textänderung.

## Alternativen

- **B: Wörterbuch aller Stichwörter, jede Teilfolge des Namens nachschlagen:** einfacher, aber 2–7 mal langsamer als der
  Präfixbaum und abhängig von der Namenslänge (Debug 0,011–0,036 ms), Gleichheit nicht geprüft; verworfen.
- **C: nur Ergebnis je Name merken:** erster Durchgang bleibt 7,0 ms, A5-T18 bliebe rot; verworfen.

## Risiken und Seiteneffekte

- Eine Suche auf Bytes kann an Zeichengrenzen anders treffen als die Zeichen-Suche von Foundation. Gegenmaßnahme:
  Rückfallregel (Namen mit Kombinations-, Format- und Hangul-Jamo-Zeichen oder nicht in NFC laufen linear), Bestätigung
  jedes Kandidaten mit `contains`, dauerhafter Gleichheitstest im Simulator.
- Falsch-negative Kandidaten bei exotischen Zeichen waren in der Prototyp-Probe (21 852 Namen) nicht aufgetreten.
- A5-T18 reicht womöglich nicht allein: laut Messung im Issue liegen neben `category(for:)` rund 0,8 s in
  `ClaudeTranscript.category(of:)` (Verdacht: `Store.customCategoryEmojis` je Aufruf aus dem Speicher gelesen). Das
  zeigt erst der Lauf auf dem Stand von #292 (AC-6).
- Speicher: rund 3,5 MB je Prozess, auch im Widget.
- Neue Datei muss in alle drei Ziele (App, Widget, Teilen-Erweiterung), sonst bricht das Widget- oder
  Teilen-Ziel beim Bauen (Fehler fällt im Release-Bau und im CI auf).
- Keine neuen Berechtigungen (Info.plist unverändert), keine AppStorage-Schlüssel, kein CloudKit-Schema, keine Texte
  (`de.lproj`/`en.lproj` unverändert), keine Audio-Dateien, kein neues `@Model`.

## Definition of Done

- [ ] Build grün (Debug und Release für den Simulator)
- [ ] Alle Unit-Tests grün, darunter `KeywordIndexEqualityTests` und `KeywordIndexTests` (AC-1 bis AC-4, AC-8)
- [ ] Alle UI-Tests grün (CI)
- [ ] Messung Vorher/Nachher (Debug, Release), Indexaufbau und Speicher im Beleg (AC-5, AC-8)
- [ ] A5-T18 in Wegwerf-Kopie gelaufen, Ergebnis an die Sitzung von #292 gemeldet (AC-6)
- [ ] App-Code ≤ 250 Zeilen, höchstens 5 App-Dateien
- [ ] Issue #327 mit Ergebnis kommentiert und geschlossen; `docs/context/projektwissen.md` um einen Absatz mit Verweis
  ergänzt

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine
- **Rationale:** Reine Leistungsänderung mit gleichem Ergebnis, kein Eingriff in Datenmodell, Schnittstellen oder
  Produktverhalten; die Ganzwort-Suche als echte Alternative würde eine Produktentscheidung verlangen und ist
  ausdrücklich nicht Teil dieser Spec.

## Changelog

- 2026-12-07: Aus der Gegenprüfung (F002): Hilfsfunktion `storeTypeFlags(forLowercased:)` unter Source benannt.
- 2026-12-07: KI-T6 berichtigt: U+212A (Kelvin) wird durch `lowercased()` zu „k“, der kleingeschriebene Name ist
  indexierbar; eigener Test statt Eintrag in der Liste der nicht indexierbaren Namen.
- 2026-12-07: TDD RED: Tests, die `KeywordIndex` brauchen, in eigener Datei `KeywordIndexLookupTests.swift`; Vertrag der
  Suche aus den Tests: `lookup(_:)` liefert `food` (`keyword`, `category`), `nonFood` (`keyword`, `category`,
  `storeGroup`), `isHardware`, `isVariety`, `isDrugstore`.
- 2026-12-07: Nach zweiter Prüfung geklärt: eine Suchfunktion `lookup` und Zahl der Durchläufe je Name, `isIndexable`
  prüft den Namen selbst, Codepunkt-Bereiche für Hangul-Jamo, leerer Name.
- 2026-12-07: Nach Prüfung ergänzt: „ß“ im Namensbestand, `isIndexable` als Beobachtungspunkt, Ort des linearen
  Rückfallwegs, `ClaudeTranscriptTests` im Bestand, Ablage der Belege.
- 2026-12-07: Erstfassung, Rückfallregel und Gleichheitstest im Simulator aus der Gegenprüfung übernommen.
