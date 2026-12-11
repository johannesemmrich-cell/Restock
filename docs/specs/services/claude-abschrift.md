---
entity_id: claude-abschrift
type: feature
created: 2026-12-06
updated: 2026-12-06
status: draft
workflow: feat-291-claude-abschrift
tags: [feature, claude-verbindung, abschrift, issue-291, epic-279]
---

# Claude-Verbindung A4: Abschrift erzeugen (Issue #291)

## Approval

- [ ] Approved (automatisch per Ampel oder „approved“ des PO)

## Purpose

Damit Claude später sehen kann, was auf den Einkaufslisten steht, übersetzt die App ihre Daten in das Dokument
„Abschrift“ aus dem freigegebenen Vertrag `docs/vertrag/claude-verbindung.md` (Version 1, Schema
`contracts/claude/schema/transcript-v1.schema.json`). Dieser Schritt baut nur die Berechnung als reine Funktion; Senden
ist A5 (#292), die Kennungsliste „über Claude hinzugefügt“ entsteht in A6 (#293). Nichts davon ist für Nutzer sichtbar.

## Source

- **Neu:** `SmartCart/Claude/ClaudeTranscript.swift` — Typ `ClaudeTranscript` (Codable, Form des Vertrags) mit
  `make(stores:items:records:now:banner:addedByClaude:calendar:)`, `encode`, `decode`, `BannerState`.
  Erste Zeile nennt die Vorlage: Loose Ends `Shared/Services/TranscriptCodec.swift` (Stand e2635519), angepasst an Restock.
- **Geändert:** `SmartCart/Services/HabitService.swift` — neue reine Funktion
  `bannerItems(from:pendingKeys:dismissed:)`: die Filter „schon offen auf einer Liste“ und „✕ in diesem Kaufzyklus“, die
  heute in `HomeView.refreshDueSoon()` inline stehen.
- **Geändert:** `SmartCart/Views/Home/HomeView.swift` — `refreshDueSoon()` ruft `bannerItems` statt des Inline-Filters
  (Verhalten unverändert).
- **Geändert:** `Restock.xcodeproj/project.pbxproj` — neue Datei und neue Testdatei registrieren.
- **Tests:** `RestockTests/ClaudeTranscriptTests.swift`.

## Dependencies

| Abhängigkeit | Art | Zweck |
|---|---|---|
| Vertrag D0 (#280, PR #301): `contracts/claude/schema/transcript-v1.schema.json`, `contracts/claude/valid/transcript*.json`, `contracts/claude/invalid/transcript-*.json` | Vorbedingung | Form und Testfälle; dieser PR geht erst nach dem Merge von #301 hinaus |
| `HabitService.patterns`, `HabitService.dueSoonItems(from:now:snoozes:blocked:)`, `ReplenishmentItemIdentity`, `ReplenishmentSnoozes`, `ReplenishmentBlocklist`, `ReplenishmentKeyMigration.dismissedKey` | nutzt | fällige Nachkäufe wie im Banner |
| `AssignmentService.assign(itemName:to:purchaseRecords:)` | nutzt | Laden, den das Banner beim Übernehmen wählt |
| `Store.hasStations`, `Store.stationName(of:)`, `Store.displayCategory(of:)`, `Store.isCustomCategory`, `AssignmentService.displayCategory`, Text `station.other` | nutzt | Gang bzw. Kategorie wie in der Liste |
| `HomeView.refreshDueSoon()` | wird angepasst | ruft die herausgelöste Banner-Regel |

## Lösung

**Form.** `ClaudeTranscript` mit `version` (immer 1), `generatedAt`, `stores`, `items`, `recentlyCompleted`, `dueSoon`;
Unterstrukturen `Store`, `Item`, `CompletedItem`, `DueItem` mit genau den Schlüsseln des Schemas. Optionale Werte
(`storeID`, `note`) sind Swift-Optionale und werden bei `nil` weggelassen (Standardverhalten von `encodeIfPresent`).
UUIDs als `uuidString` (Großbuchstaben). `encode`: `JSONEncoder` mit `.sortedKeys` und `.iso8601`; `decode` spiegelbildlich.

**Berechnung `make`:**
1. Läden: `isActive`, sortiert nach `sortIndex`, bei Gleichstand nach Name. `shared` = `shareID != nil`.
2. Offene Artikel: `!isCompleted` und (Laden aktiv oder kein Laden). Reihenfolge: Laden-Reihenfolge (ohne Laden zuletzt),
   dann Name, dann Kennung. `openCount` je Laden = wahre Zahl seiner
   offenen Artikel, auch der bei einer Kürzung weggelassenen (#311). Je Kennung zählt nur eine Kopie (Auswahlregel und
   Kürzung auf 262144 Byte: `claude-abschrift-grenzen.md`).
3. `category` (wie die Listenzeile): Laden mit Gängen → Gang-Name über `AssignmentService.displayCategory`, ohne Gang
   der Text `station.other` („Sonstiges“); Laden ohne Gänge → `Store.displayCategory(of:)`, eigene Kategorie unverändert,
   feste über `AssignmentService.displayCategory`; ohne Laden ebenso ohne Eigen-Prüfung.
4. `recentlyCompleted`: abgehakt (`isCompleted`), Zeitpunkt in `[now − 7 Tage, now]`, Laden aktiv oder kein Laden; jüngste
   zuerst (Gleichstand: Kennung). Zeitpunkt = `completedDate`, ohne diesen Wert (von einem anderen Mitglied eines geteilten
   Ladens abgehakt) `lastModified` (Issue #346, `docs/specs/fast/fix-346-abgleich-erledigt.md`).
   Grenze: Jede spätere Änderung eines solchen Artikels verschiebt den Zeitpunkt, auch Umbenennen oder Löschen seiner
   Kategorie; ein älterer Eintrag kann dadurch noch einmal als kürzlich erledigt erscheinen (Wiederöffnen geht trotzdem).
5. `dueSoon`: `HabitService.patterns(allRecords:)` → `dueSoonItems(from:now:snoozes:blocked:)` →
   `bannerItems(from:pendingKeys:dismissed:)` mit den Schlüsseln (`ReplenishmentItemIdentity.current.key`) der offenen
   Artikel aus Schritt 2 — dieselbe Kette wie `HomeView.refreshDueSoon()`. Je Eintrag `name` = `itemName`,
   `storeID` = `AssignmentService.assign(itemName:to: aktive Läden, purchaseRecords: records)?.id`,
   `dueSince` = Tagesbeginn von `estimatedNextPurchaseDate` im übergebenen Kalender. Reihenfolge wie das Banner.
6. Zeitpunkte (`generatedAt`, `lastModified`, `completedAt`, `dueSince`) auf ganze Sekunden abgeschnitten.
7. Schema-Grenzen werden eingehalten, damit der Dienst die Abschrift nie wegen App-Daten abweist: Artikel mit leerem
   (nur Leerzeichen) Namen fehlen; `name` auf 200, `unit` auf 20, `category` auf 100, `note` auf 500, `emoji` auf 16
   Unicode-Zeichen gekürzt; leere oder nur aus Leerzeichen bestehende Notiz fehlt; `quantity` ≤ 0 wird 1 (wie die App
   sonst zählt), > 9999 wird 9999.

**Filterzustand.** `BannerState` (`snoozes`, `blocked`, `dismissed`) kommt als Parameter; `BannerState.current()` liest
ihn wie das Banner (`ReplenishmentSnoozes().entries()`, `ReplenishmentBlocklist().keys`, `dismissedReplenishments` aus
`UserDefaults.standard`). `make` schreibt nichts (kein Prune, keine Metrik, keine Migration).

## Scope

App-Code geschätzt ≈ 190 Zeilen (neue Datei ≈ 170, HabitService ≈ +12, HomeView ≈ ±5), Projektdatei ≈ 10. Grenze 250.

## Expected Behavior

- Eingabe: Läden, alle Artikel, alle Kaufdatensätze, Zeitpunkt; optional Filterzustand, Kennungen „über Claude“, Kalender.
- Ausgabe: `ClaudeTranscript`; `encode` liefert JSON mit sortierten Schlüsseln, das dem Schema entspricht.
- Nebenwirkungen: keine. Das Banner zeigt dieselben Vorschläge wie vorher.

## Nicht im Umfang

Senden und 256-KiB-Grenze (A5), Kennungsliste „über Claude hinzugefügt“ und `lastModified`-Lücken (A6), Aufträge,
Ergebnis, Werkzeuge, Einstellungen, jede sichtbare Änderung.

## Alternativen

- **Filter in der Abschrift nachbauen statt herauslösen:** spart die Änderung an `HomeView`, aber zwei Kopien der Regel
  laufen auseinander; verworfen.
- **Kategorie als interner, unübersetzter Name** (stabil für Claude, unabhängig von der Sprache): widerspricht „angezeigte
  Kategorie“ im Vertrag; Restock 1.0 ist deutsch, die Beispiele auch. Bei einer englischen Oberfläche wäre die Kategorie
  englisch; das ist so gewollt (Claude sieht, was der Nutzer sieht).
- **Ungültige App-Daten durchreichen** und den Dienst abweisen lassen: eine einzige überlange Notiz würde die ganze
  Abschrift blockieren; verworfen zugunsten Kürzen/Klemmen (Punkt 7).

## Test Plan

`RestockTests/ClaudeTranscriptTests.swift`, In-Memory-Container mit `cloudKitDatabase: .none`, Kalender UTC, Sprache de
(Scheme). Beispiele und Schema werden aus dem Repo gelesen (`#filePath`).

1. **Beispiele lesen und schreiben:** Jedes `contracts/claude/valid/transcript*.json` wird mit `decode` gelesen und mit
   `encode` wieder geschrieben; das Ergebnis ist als JSON-Wert gleich der Datei.
2. **Beispiel aus App-Daten erzeugen:** Läden Lidl (mit Gängen „Kühlregal“, „Fleisch & Wurst“) und dm (geteilt, ohne
   Gänge), die Artikel und das abgehakte „Butter“ aus `transcript.json` → `make` liefert `stores`, `items`,
   `recentlyCompleted` und `generatedAt` gleich dem Beispiel (`addedByClaude` über den Parameter).
3. **Leere App:** keine Daten → gleich `transcript-leer.json`.
4. **Schema-Treue:** Für ein volles Szenario hat jedes Objekt nur erlaubte und alle Pflicht-Schlüssel des Schemas
   (gelesen aus `transcript-v1.schema.json`), Zeitpunkte und Kennungen passen auf die Muster des Schemas.
5. **Ausgeschlossene Felder:** Artikel mit Foto, `addedBy`/`completedBy`/`assignedTo` (Mitgliedernamen), Bon-Preis
   (`estimatedPrice`, `priceSource = receipt`); das erzeugte JSON enthält weder die Werte noch Schlüssel wie `photo`,
   `price`, `addedBy`, `completedBy`, `assignedTo`, `members`. Je Feld ein eigener Test.
6. **Banner-Filter:** Kaufdatensätze machen „Kaffee“, „Tee“, „Saft“, „Reis“ und „Mehl“ fällig; „Tee“ ist ausgeblendet,
   „Saft“ mit „Hab noch“ verschoben, „Reis“ steht offen auf einer Liste, „Mehl“ ist per ✕ im aktuellen Zyklus verworfen
   → `dueSoon` enthält nur „Kaffee“ mit dem Laden aus `AssignmentService.assign`; `dueSince` = Tagesbeginn.
7. **Gleiche Regel wie das Banner:** `bannerItems` filtert offene und verworfene Muster; ein ✕ aus einem früheren
   Kaufzyklus filtert nicht.
8. **Gang und Kategorie:** Artikel in einem Laden mit Gängen → Gang bzw. „Sonstiges“, gleich `ItemRow`; in einem Laden
   ohne Gänge → angezeigte Kategorie, eigene Kategorie unverändert, manuell gesetzte bleibt.
9. **Deaktivierte Läden** fehlen samt offenen und abgehakten Artikeln; Artikel ohne Laden haben kein `storeID`.
10. **recentlyCompleted:** 8 Tage alt fehlt, jüngste zuerst.
11. **Grenzen:** leerer Name fehlt, überlange Texte gekürzt, Menge 0 → 1, 20000 → 9999, Notiz nur Leerzeichen fehlt,
    Zeitpunkte mit Bruchteilen werden auf ganze Sekunden geschrieben.

## Acceptance Criteria

- **AC-1:** Given App-Daten mit Läden, offenen, abgehakten und fälligen Artikeln / When `make` die Abschrift erzeugt und `encode` sie schreibt / Then hat jedes Objekt alle Pflicht- und nur erlaubte Schlüssel des Schemas, Zeitpunkte und Kennungen passen auf dessen Muster und die Schlüssel sind sortiert (Tests 4, 11).
- **AC-2:** Given die gültigen Beispiele `contracts/claude/valid/transcript*.json` / When sie mit `decode` gelesen und mit `encode` geschrieben werden, und When `make` aus passenden App-Daten rechnet / Then entsteht dasselbe JSON, und `transcript.json` (ohne `dueSoon`) sowie `transcript-leer.json` entstehen aus den App-Daten (Tests 1–3).
- **AC-3:** Given Kaufdatensätze mit fälligen Artikeln, davon einer ausgeblendet, einer mit „Hab noch“ verschoben, einer schon offen auf einer Liste und einer per ✕ verworfen / When `make` rechnet / Then enthält `dueSoon` nur die übrigen, aus `HabitService.dueSoonItems` und derselben Filterfunktion `bannerItems`, die auch das Banner nutzt (Tests 6, 7).
- **AC-4:** Given Artikel mit Foto, Mitgliedernamen (`addedBy`, `completedBy`, `assignedTo`) und Bon-Preis / When die Abschrift geschrieben wird / Then enthält das JSON keinen dieser Werte und keinen passenden Schlüssel, je Feld ein eigener Test (Test 5).
- **AC-5:** Given Artikel in einem Laden mit Gängen und in einem Laden ohne Gänge / When `make` rechnet / Then ist `category` der Gang bzw. „Sonstiges“ bzw. die angezeigte Kategorie, gleich der Anzeige in der Liste (Test 8).
- **AC-6:** Given ein deaktivierter Laden mit Artikeln und abgehakte Artikel innerhalb und außerhalb von 7 Tagen / When `make` rechnet / Then fehlt der Laden samt Artikeln und `recentlyCompleted` enthält nur die Artikel der letzten 7 Tage, jüngste zuerst (Tests 9, 10).
- **AC-7:** Given die Startseite mit Nachkauf-Banner / When `refreshDueSoon` die herausgelöste Regel nutzt / Then zeigt das Banner dieselben Vorschläge wie vorher (bestehende `ReplenishmentUITests` grün).

## Known Limitations (offene Grenzen)

- `dueSoon` aus dem Beispiel `transcript.json` wird nicht aus Kaufdatensätzen nachgebaut (die Zuordnung „Duschgel ohne
  Laden“ hängt an der Ladenauswahl); die Regel ist mit eigenem Szenario geprüft.
- `addedByClaude` ist bis A6 immer `false` (Parameter leer).
- Die 256-KiB-Grenze prüft A5 beim Senden.
- `AssignmentService.assign` liest Korrekturen und Standardläden aus `UserDefaults`; die Abschrift folgt dem bewusst.
- Nichts auf Hennings Geräten geprüft.

## Risiken / Grenzfälle

- Zwei Läden mit gleichem `sortIndex`: Reihenfolge nach Name, die Startseite selbst hat dafür keine feste Regel.
- Kürzen kann ein zusammengesetztes Emoji zerschneiden (nur bei > 16 Unicode-Zeichen).

## Definition of Done

- [ ] Build grün (Debug und Release für den Simulator)
- [ ] Alle Unit-Tests grün, darunter `ClaudeTranscriptTests` (AC-1 bis AC-6)
- [ ] Alle UI-Tests grün (CI), insbesondere `ReplenishmentUITests` (AC-7)
- [ ] App-Code ≤ 250 Zeilen
- [ ] CLAUDE.md um einen Absatz zur Abschrift ergänzt
- [ ] Issue #291 mit Ergebnis kommentiert und geschlossen

## Architektur-Entscheidung (ADR)

**ADR-Nr.:** keine (neue); folgt ADR `docs/adr/0001-claude-verbindung.md` (Abschrift statt direktem iCloud-Zugriff).

## Changelog

- 2026-12-06: Erstfassung.
- 2026-12-11: Eindeutige Kennungen, Kürzung, geklemmte Zeitpunkte, Bedeutung von `openCount` (#311, `claude-abschrift-grenzen.md`).
