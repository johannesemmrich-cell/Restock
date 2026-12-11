---
entity_id: fix-345-einheit-schreibweise
type: bugfix
created: 2026-12-11
updated: 2026-12-11
status: draft
version: "1.0"
tags: [claude-verbindung, auftraege]
---

# Mini-Spec: Einheit bei `update_item` in der Schreibweise der Schnell-Eingabe (Issue #345)

## Purpose

`update_item` schreibt die Einheit heute immer klein. Aus „EL“ wird „el“, und dieselbe Einheit in anderer Schreibweise
gilt als Änderung (`done`, neues `lastModified`), obwohl der Vertrag `invalid` verlangt.

## Source

- **File:** `SmartCart/Claude/OrderExecutor+Items.swift`
- **Identifier:** `OrderExecutor.update(_:_:at:)`

## Änderung

1. Verglichen wird ohne Rücksicht auf Groß- und Kleinschreibung. Ist die Einheit dieselbe, bleibt sie geschrieben, wie sie ist,
   auch wenn der Auftrag zugleich ein anderes Feld ändert.
2. Eine andere Einheit wird geschrieben, wie der Auftrag sie nennt (wie `QuickAddParser.parse`: „EL“, „Dosen“).
3. Ausnahme Maßkürzel `kg g mg l ml cl dl`: immer klein, weil `ItemRow` die Einheit exakt mit „g“ vergleicht (Adversary-Befund F002
   aus #294).

Alternative (verworfen): weiter alles klein schreiben und nur den Vergleich ändern. Dann stünde nach einem Auftrag „el“ oder
„dosen“ in der Liste, anders als nach der Schnell-Eingabe.

## Expected Behavior

- **Input:** Auftrag `update_item` mit `fields.unit` in beliebiger Schreibweise.
- **Output:** `done` nur bei wirklicher Änderung, sonst `rejected`/`invalid`.
- **Side effects:** keine neuen; kein neues Feld, kein Schema-Schritt, keine Änderung an Dienst oder Oberfläche.

## Acceptance Criteria

- **AC-1:** Given ein Artikel mit Einheit „EL“ / When ein Auftrag `unit: "EL"` oder `unit: "el"` ausgeführt wird / Then ist das Ergebnis `invalid`, und Einheit und `lastModified` bleiben unverändert
- **AC-2:** Given ein Artikel ohne Einheit / When ein Auftrag `unit: "EL"` bzw. `unit: "Dosen"` ausgeführt wird / Then steht die Einheit genau so am Artikel, wie die Schnell-Eingabe sie behält
- **AC-3:** Given ein Artikel mit Einheit „EL“ / When ein Auftrag `unit: "el"` und eine neue Menge nennt / Then ändert sich nur die Menge, und die Einheit bleibt „EL“
- **AC-4:** Given ein Artikel mit anderer Einheit / When ein Auftrag `unit: "G"` oder `unit: "KG"` ausgeführt wird / Then wird das Maßkürzel klein gespeichert („g“, „kg“), damit der Vergleich in der Zeile weiter greift

## Scope

- `SmartCart/Claude/OrderExecutor+Items.swift` (eine Funktion, etwa 10 Zeilen)
- `RestockTests/OrderExecutorItemsTests.swift` (Tests)
- `docs/vertrag/claude-verbindung.md` und die Spec der Auftragsausführung: ein klärender Halbsatz

## Test Plan

- Neuer Unit-Test für AC-1 bis AC-3 in `OrderExecutorItemsTests`, zuerst rot gegen den heutigen Stand.
- `testA7F002` (AC-4) bleibt unverändert grün.
- `testA7T12b`: die Erwartung „dose“ wird „Dose“ (folgt aus AC-2).

## Definition of Done

- [ ] Alle Acceptance Criteria durch Tests belegt, volle Unit-Suite grün
- [ ] CI am letzten Stand vollständig grün, ausgeliefert, Issue #345 geschlossen

## Known Limitations

- Ein Altbestand „KG“ wird durch einen Auftrag `unit: "kg"` nicht mehr vereinheitlicht (keine Änderung laut Vertrag).
- Einzahl und Mehrzahl („Dose“/„Dosen“) sowie Kurz- und Langform („g“/„Gramm“) bleiben verschiedene Einheiten.
- Nichts auf Hennings Geräten geprüft.

## Changelog

- 2026-12-11: angelegt (Issue #345).
