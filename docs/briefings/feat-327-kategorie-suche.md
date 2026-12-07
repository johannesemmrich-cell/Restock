---
spec_file: docs/specs/services/assignment-service-keyword-index.md
spec_sha256: 19b70bfc5df99a4517bf883c451a571d101185b1a390ca0dc33f3374ae186be9
spec_frozen_sha256: e6f567316604344d760f0d173810c802964f3b121988fbca769b6492b45a5685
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
- Die Beschleunigung braucht rund 3,5 MB Speicher je Prozess, auch im Widget.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
