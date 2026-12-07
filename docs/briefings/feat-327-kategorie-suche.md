---
spec_file: docs/specs/services/assignment-service-keyword-index.md
spec_sha256: 7d95e0d667ba7274a6820f4f4bca633f79b338be10b5890fad57c99987c05a1b
spec_frozen_sha256: 471a0c02e74bb7e7d4466cbdd3cd0a763882d0f26c28d3945e43660c5c99bab7
---

# PO-Briefing: feat-327-kategorie-suche

- **Spec:** docs/specs/services/assignment-service-keyword-index.md
- **Issue:** #327
- **Erstellt:** 2026-12-07

## Was gebaut wird

Die App erkennt die Kategorie eines Artikels aus dem Namen sehr viel schneller, mit exakt denselben Ergebnissen wie bisher.

## Definition of Done

Vorher-nachher-Messungen zeigen den Zeitgewinn, alle Tests sind grün, und 1000 Artikel für die Abschrift an Claude brauchen im Test unter einer Sekunde.

## Wie geprüft wird

Tests vergleichen Zehntausende Namen mit der alten Suche und messen die Zeit; die Abschrift-Grenze wird nur einmalig in einer Wegwerf-Kopie geprüft.

## Kritische Anmerkungen

- Die Sekunden-Grenze der Abschrift könnte knapp verfehlt werden; ein zweiter Zeitfresser (rund 0,8 s) läge dann außerhalb dieses Tickets.
- Seltene Namen mit Sonderzeichen laufen weiterhin über die alte, langsame Suche; Ergebnis bleibt gleich.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
