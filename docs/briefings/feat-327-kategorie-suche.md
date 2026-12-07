---
spec_file: docs/specs/services/assignment-service-keyword-index.md
spec_sha256: aac611789c049355b2c46ed08d2d89f4896e42f824d3f7db1f3a86bbbb807025
spec_frozen_sha256: 69346fa5c93dcd258660f87b55b82b699bf597662ed05999e0a4be16db2e445c
---

# PO-Briefing: feat-327-kategorie-suche

- **Spec:** docs/specs/services/assignment-service-keyword-index.md
- **Issue:** #327
- **Erstellt:** 2026-12-07

## Was gebaut wird

Die Kategorie-Erkennung liefert für jeden Artikelnamen dieselbe Kategorie wie bisher, ist aber deutlich schneller.

## Definition of Done

Vorher-nachher-Messungen belegen den Zeitgewinn, alle Tests sind grün, und 1000 Artikel für die Abschrift an Claude brauchen im Test unter einer Sekunde.

## Wie geprüft wird

Tests vergleichen Tausende Namen mit der alten Suche und messen die Zeit; die Abschrift-Grenze wird nur einmalig in einer Wegwerf-Kopie geprüft.

## Kritische Anmerkungen

- Die Sekunden-Grenze der Abschrift könnte knapp verfehlt werden; ein zweiter Zeitfresser (rund 0,8 s) läge dann außerhalb dieses Tickets.
- Seltene Namen mit Sonderzeichen laufen weiter über die alte, langsame Suche; das Ergebnis bleibt gleich.
- Speicherbedarf je Prozess, auch im Widget: Spec nennt rund 3,5 MB, gemessen rund 2,5 MB.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
