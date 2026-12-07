# Kontext: Kategorie-Erkennung beschleunigen (Issue #327)

## Auftrag

`AssignmentService.category(for:)` soll für jeden Namen dieselbe Kategorie liefern wie heute, aber so schnell,
dass A5-T18 aus #292 (1000 Artikel laden, Abschrift bilden, kodieren) im Debug-Build unter 1 s bleibt.
Voraussetzung für #292 (Epic #279, A5); die Sitzung dort wartet im Worktree `feat-292-abschrift-senden`.

Hat es bisher funktioniert? Die Erkennung war nie schneller; sie wurde mit der Warenkunde (#221) um rund
5000 Stichwörter größer. Aufgefallen ist es erst durch die Messung in #292.

## Vorgaben des Auftrags (gelten für jede Sitzung an diesem Workflow)

- #327 vollständig durch den Workflow führen, bis es gemergt ist.
- Die Sitzung im herdr-Arbeitsbereich `w10` (#292, Worktree `feat-292-abschrift-senden`) **nicht schließen**;
  sie ist keine Vorgängerin, sie wartet mit dem roten Test A5-T18 auf diesen Merge.
- Schwere Läufe (xcodebuild, Simulator) nur mit den Sperren; auf dem iMac laufen mehrere Sitzungen.
- Nach dem Merge: der Sitzung in `w10` per `SendMessage` melden (Name über `ListAgents`), danach den eigenen Tab schließen.
- Vorgänger-Tab dieses Workflows (Arbeitsbereich `w23`, Tab `w23:t1`) schließen, sobald er nicht mehr gebraucht wird.
- Intake: voller Prozess, Summe 3 (Kundenwirkung im Zweifel Ja). Arbeitskopie: `.claude/worktrees/feat-327-kategorie-suche`.

## Offene Punkte für die Analyse

- Zuerst im Netz nachlesen: welche `contains`-Fassung der Compiler für `String.contains(String)` mit Foundation
  wählt (Foundation `StringProtocol.contains` gegen `Collection.contains` aus `_StringProcessing`) und wie sie
  mit zerlegten Umlauten und Zeichengrenzen umgeht.
- Vorher-Messung je Aufruf in Debug und Release selbst nachstellen (Issue nennt 6,3 ms im Debug).
- Entwurfsidee: Stichwörter einmal vorbereiten (Wörterbuch nach Bytes der NFC-Form bzw. Präfixbaum), im Namen nur
  Kandidaten finden und jeden Kandidaten mit der bisherigen Prüfung `nameLower.contains(keyword)` bestätigen. Damit
  sind falsche Treffer ausgeschlossen; fehlende Treffer deckt der Gleichheitstest gegen die alte Fassung ab, die im
  Testziel bleibt. Gleichstand: früherer Eintrag gewinnt (Listenposition mitführen).
- Alternative: Ergebnis je Name merken (hilft nur bei Wiederholung, A5-T18 bliebe rot) oder beides zusammen.
- A5-T18 auf dem Stand von #292 mit der Änderung in einer Wegwerf-Kopie laufen lassen. Reicht es nicht unter 1 s,
  den Rest in `ClaudeTranscript.category(of:)` messen (Verdacht `Store.isCustomCategory` →
  `customCategoryEmojis` je Aufruf) und der Sitzung in `w10` mitteilen.

## Betroffener Code

| Stelle | Rolle |
|---|---|
| `SmartCart/Services/AssignmentService+Category.swift:478` `category(for:)` | Einstieg: kleinschreiben, dann Stufen |
| `…+Category.swift:525` `bestFoodMatch(forLowercased:)` | längstes Stichwort aus `categoryMap` (Lebensmittel), `String.contains` je Stichwort |
| `…+NonFoodCategories.swift:911` `nonFoodMatch(forLowercased:)` | längstes Stichwort aus `nonFoodCategoryMap` (Warenkunde), `String.contains` je Stichwort |
| `…+Category.swift:493–503` | drei Ladentyp-Mengen (`hardwareStoreKeywords`, `varietyStoreKeywords`, `drugstoreKeywords`) und `nonFoodCompoundEndings` (`hasSuffix`) |
| `…+Category.swift:537–607` `detect…Category` | kleine Listen, laufen nur nach einem Treffer der Ladentyp-Mengen |
| `…+NonFoodCategories.swift:925` `nonFoodCategoryByEnding` | Wortend-Regeln auf dem letzten Wort, letzte Stufe |
| `…+NonFoodCategories.swift:942` `nonFoodStoreGroup` | ruft `nonFoodMatch` und `bestFoodMatch` für `assignDetailed` |
| `SmartCart/Services/AssignmentService.swift:192–203` `assignDetailed` | dieselben Mengen noch einmal für den Ladentyp |

Die drei Dateien `AssignmentService+Category.swift` und `…+NonFoodCategories.swift` liegen in App, Widget und
Teilen-Erweiterung (je drei Einträge in `project.pbxproj`); eine neue Datei für die Suche muss in dieselben drei Ziele.

## Regeln, die gleich bleiben müssen

- Vergleich auf `itemName.lowercased()`; Treffer ist `nameLower.contains(keyword)` (Semantik: siehe Analyse).
- Längstes Stichwort gewinnt, Länge in `Character`s (`keyword.count`); bei gleicher Länge der in der Liste
  frühere Eintrag (strenges `>`), auch bei doppelt geführten Stichwörtern.
- Non-Food gegen Lebensmittel: Lebensmittel nur bei echt längerem Stichwort.
- Reihenfolge der Stufen: Warenkunde → Baumarkt-Menge → Sonderposten-Menge oder Kompositum-Endung →
  Drogerie-Menge → Lebensmittel → Wortend-Regel → „Lebensmittel“.

## Aufrufer

Abschrift (`ClaudeTranscript.category(of:)` → `Store.displayCategory(of:)`), Listen (`ItemRow`, `StoreDetailView`,
`HomeView`, `AllItemsView`), Anlegen/Bearbeiten (`AddItemView`, `EditItemView`), Menüplan, Rezeptimport, Siri
(`AddItemIntent`), Nachkauf (`HabitService`), Gänge (`StoreCategories`), Widget (`Store.pendingItems`).

## Bestehende Tests

`AssignmentServiceTests`, `NonFoodCategoryTests`, `PriceCatalogTests`, `PriceCatalogExpansionTests`,
`StoreCategoriesTests`, `StoreStationsTests`, `ClaudeTranscriptTests`.

## Namensbestand für den Gleichheitsbeweis

- `data/price-catalog/catalog.json` (`groups[].entries[].names`)
- alle Stichwörter und Endungen selbst, dazu zusammengesetzte Namen (Stichwort + Stichwort, Vorsilbe, Menge)
- Namen aus den bestehenden Kategorie-Tests
- Sonderfälle: Umlaute zerlegt (NFD), Emoji, Groß-/Kleinschreibung, „ß“/„ẞ“, türkisches „İ“, leerer Name

## Risiken

- Die alte Suche vergleicht `String`-weise; eine Suche auf Bytes kann an Zeichengrenzen (Kombinationszeichen,
  Emoji-Folgen) anders treffen. In der Analyse klären, welche `contains`-Fassung der Compiler wählt.
- A5-T18 enthält neben `category(for:)` rund 0,8 s weiteren Aufwand in `ClaudeTranscript.category(of:)`
  (laut Messung im Issue). Ob die Grenze allein mit #327 hält, zeigt erst der Lauf auf dem Stand von #292.
- Schwere Läufe nur mit den Sperren `/tmp/heavy-build.lock` und `/tmp/loose-ends-testlauf.lock`, Gerät
  `Restock-Validate-iMac`.

## Analysis

Stand 2026-12-07. Art: Leistungsverbesserung ohne sichtbare Änderung (keine Entwurfsvorschau nötig).

### Recherche (vor der Messung)

- `String.contains(String)` hat zwei Fassungen: Foundation (`StringProtocol.contains`, über `NSString.range(of:)` /
  `CFStringFindWithOptionsAndLocale`, mit Bridging) und `_StringProcessing` (über `firstMatch(of:)`, das Stichwort wird
  zu einem Regex). Mit `import Foundation` gewinnt Foundation. Keine der beiden bereitet das Suchmuster vor (kein
  Boyer-Moore, kein Rabin-Karp); empfohlen wird für viele Suchen ein eigener Vergleich auf UTF-8-Bytes.
  Quellen: <https://forums.swift.org/t/what-is-the-runtime-performance-of-string-contains/87343>,
  <https://forums.swift.org/t/why-is-regex-slower-than-using-a-bunch-of-string-contains/66247>,
  <https://github.com/apple/swift-experimental-string-processing/pull/330/files>.
- Am Binärbild bestätigt (`nm` + `swift-demangle`): Der Compiler wählt hier
  `(extension in Foundation):Swift.StringProtocol.contains<A: StringProtocol>(A) -> Bool`.

### Nachgestellt: Vorher-Messung

Wegwerf-Programm aus den beiden unveränderten Quelldateien (`swiftc`, Mac, 200 Aufrufe je Zeile).

| Messung je Aufruf | ohne Optimierung (wie Debug) | mit Optimierung (wie Release) |
|---|---|---|
| `category(for:)`, Name ohne Treffer | 6,96 ms | 3,34 ms |
| `category(for:)`, Name mit Treffer | 4,16 ms | 3,45 ms |
| nur `nonFoodMatch` (4425 Stichwörter) | 3,37 ms | 3,31 ms |
| nur `bestFoodMatch` (565) | 0,40 ms | 0,32 ms |
| nur drei Ladentyp-Mengen (587) | 0,41 ms | 0,34 ms |
| nur Wortend-Regel (195) | 0,002 ms | 0,004 ms |

Der Wert aus dem Issue (6,3 ms im Debug) ist bestätigt. Neu: **Der Release-Bau ist kaum schneller (3,3 ms)**, weil die
Zeit in Foundation liegt, nicht im eigenen Code. Betroffen sind also auch ausgelieferte Fassungen: eine Liste mit
200 Artikeln kostet je Neuzeichnen rund 0,7 s nur für die Kategorien.

### Semantik der heutigen Prüfung (gemessen, muss gleich bleiben)

- Zerlegte und zusammengesetzte Umlaute gelten als gleich (`"ka\u{308}se".contains("käse")` ist wahr, beide Richtungen).
- Treffer nur an Zeichengrenzen: `"milch\u{301}"` und `"milch\u{FE0F}"` enthalten „milch“ nicht, `"a\u{308}"` enthält „a“ nicht.
- Leeres Stichwort trifft nie (kommt im Bestand nicht vor).
- Bestand: 5200 verschiedene Stichwörter (565 Lebensmittel, 4425 Warenkunde, 165/322/100 Ladentyp-Mengen), alle
  kleingeschrieben, alle in NFC, ein Skalar je Zeichen, 981 mit Nicht-ASCII, höchstens 27 Zeichen.

### Varianten (Prototyp im Scratchpad, je Name)

| Variante | Debug | Release | Gleichheit | Bemerkung |
|---|---|---|---|---|
| heute: jedes Stichwort einzeln suchen | 7,0 ms | 3,3 ms | Bezug | |
| **A: Präfixbaum über UTF-8-Bytes der NFC-Form, Kandidaten mit der alten Prüfung bestätigt** | **0,0054 ms** | **0,0014 ms** | 0 Abweichungen bei 21 852 Namen | einmalig 56 ms (Debug) / 5,7 ms (Release) und rund 3,5 MB für den Index |
| B: Wörterbuch aller Stichwörter, jede Teilfolge des Namens nachschlagen | 0,011–0,036 ms | 0,003–0,009 ms | nicht geprüft | einfacher, aber 2–7× langsamer als A und abhängig von der Namenslänge |
| C: nur Ergebnis je Name merken | erster Durchgang 7,0 ms | 3,3 ms | trivial | A5-T18 bliebe rot; als Zusatz zu A ohne messbaren Nutzen |

Gleichheitsprobe für A: Preiskatalog (1647 Namen), alle Stichwörter, 6000 Stichwort-Paare mit Füllseln, 5000 Namen mit
eingestreuten Sonderzeichen (U+0308, U+0301, U+00AD, U+200B/C/D, U+FE0F, Emoji, İ, ẞ, ﬁ, ſ, ı), 2500 in NFD,
1500 in Großschreibung; verglichen auf `bestFoodMatch`, `nonFoodMatch` (Stichwort, Kategorie, Ladentyp) und die drei
Mengen-Treffer.

### Empfehlung: Variante A, ohne Zwischenspeicher

- Neue Datei `SmartCart/Services/KeywordIndex.swift` (rund 90 Zeilen, in App, Widget und Teilen-Erweiterung): baut
  einmal je Prozess (`static let`) den Baum; je Endknoten vorberechnet: frühester Lebensmittel-Eintrag, frühester
  Warenkunde-Eintrag (Länge in Zeichen, Listenposition, Kategorie, Ladentyp) und drei Merker für die Ladentyp-Mengen.
- Suche: Name einmal in NFC, von jeder Byteposition durch den Baum, jeden Kandidaten mit `nameLower.contains(keyword)`
  bestätigen (falsche Treffer damit ausgeschlossen), längstes gewinnt, bei gleicher Länge die frühere Listenposition.
- `bestFoodMatch`/`nonFoodMatch` behalten Signatur und Ergebnis, lesen aber aus dem Index; `category(for:)`,
  `nonFoodStoreGroup` und `assignDetailed` holen ein Suchergebnis statt fünf Durchläufen. Die kleinen
  `detect…Category`-Listen, `nonFoodCompoundEndings` und die Wortend-Regel bleiben, wie sie sind.
- Die alte lineare Fassung zieht als Referenz ins Testziel; Gleichheitstest über den festen Namensbestand, dazu ein
  Zeittest (1000 Namen) und der Lauf von A5-T18 auf dem Stand von #292 in einer Wegwerf-Kopie.
- Umfang: 4 Quelldateien + `project.pbxproj`, geschätzt 130–160 Zeilen App-Code; innerhalb der Grenzen.

Alternative zum bisherigen Weg (würde keine ADR kippen, aber die Spec `docs/specs/models/non-food-categories.md`
ändern): die Suche auf ganze Wörter und Wortenden umstellen, wie es die Gänge (`store-stations.md`) schon tun. Das wäre
schneller und einfacher, ändert aber Ergebnisse („Salatgurke“ träfe „salat“ nicht mehr) und ist damit ein Produktthema,
nicht Teil von #327.

### Risiken

- **A5-T18 reicht womöglich nicht allein:** Laut Messung im Issue liegen neben `category(for:)` rund 0,8 s in
  `ClaudeTranscript.category(of:)` und 0,3 s davor; ohne die Suche bliebe der Test bei rund 1,1 s. Nach der Umsetzung
  auf dem Stand von #292 messen und der Sitzung in `w10` das Ergebnis melden (Verdacht: `Store.customCategoryEmojis`
  wird je Aufruf aus dem Speicher gelesen).
- Falsch-negative Kandidaten bei exotischen Zeichen sind theoretisch möglich, in der Probe nicht aufgetreten; der
  Gleichheitstest bleibt dauerhaft in der Suite.
- Index kostet rund 3,5 MB je Prozess, auch im Widget (Grenze dort rund 30 MB).

### Ergebnis der Gegenprüfung (Plan-Agent, 2026-12-07), in die Spec zu übernehmen

- **Rückfallregel statt Vertrauen auf die Probe:** Der Index gilt nur für Namen, die schon in NFC stehen und keine
  Kombinations-, Format- oder Hangul-Jamo-Zeichen enthalten (Klassen Mn, Mc, Me, Cf); alle anderen Namen laufen durch
  die bisherige lineare Suche. Damit sind fehlende Treffer konstruktiv ausgeschlossen, der langsame Weg trifft nur
  seltene Eingaben. Die Bestätigung jedes Kandidaten mit `contains` bleibt.
- **Bestandstest für die Stichwörter:** nicht leer, kleingeschrieben, NFC, ein Skalar je Zeichen, höchstens 27 Zeichen;
  der Index normalisiert beim Aufbau zusätzlich selbst. Ein von Hand in NFD eingetipptes „ä“ fällt so im Test auf.
- **Gleichheitstest läuft im Simulator** (Testziel der App), nicht nur auf dem Mac: Foundation kann dort in
  Randfällen anders vergleichen. Zusätzliche Zeichen im Bestand: U+212A (Kelvin), U+212B, U+2126, U+0340/0341/0344,
  U+FEFF, U+2060, U+034F, U+3164, ǅ, Vollbreite, alle 981 Nicht-ASCII-Stichwörter in NFD.
- **Kleinster Schnitt:** Listen bleiben `static let` mit gleichem Typ und gleicher Sichtbarkeit; `bestFoodMatch` und
  `nonFoodMatch` behalten Signatur und lesen aus dem Index, die drei Mengen-Prüfungen bekommen je einen Index-Aufruf.
  Der Aufbau des Index liest nur die Listen (kein Zyklus), der Typ ist `Sendable`.
- **Reihenfolge:** Referenzfassung und Gleichheitstest zuerst (grün gegen alt), Zeittest rot (1000 verschiedene Namen
  unter 1 s im Debug, feste Schwelle, kein Verhältnis), dann Index, dann Umschalten, dann Bestandssuite und A5-T18.
- Verworfen bleibt der Zwischenspeicher (braucht Sperre, wächst, spart nur Mikrosekunden).
