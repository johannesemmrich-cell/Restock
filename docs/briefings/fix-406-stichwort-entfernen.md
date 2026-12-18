---
spec_file: docs/specs/views/station-keyword-remove-hint.md
spec_sha256: 6cf2eb5b8a6c5e610ced6a2c5f263872cafaf982e5cdfd6df24d2d6c67346d5b
spec_frozen_sha256: 6bc6d51b8f49cc2178aa1842bc85076ca61f1226c1d9f919e56ba81570198551
---

# PO-Briefing: fix-406-stichwort-entfernen

- **Spec:** docs/specs/views/station-keyword-remove-hint.md
- **Issue:** #406
- **Erstellt:** 2026-12-18

## Was gebaut wird

Im Gang-Detail steht unter den Stichwörtern der Hinweis „Zum Entfernen nach links wischen.“, ohne Knopf und ohne neuen Modus.

## Definition of Done

Ein Gang mit Stichwörtern zeigt den Hinweis, ein Gang ohne nicht, und Wischen zum Löschen funktioniert unverändert, belegt durch Simulator-Bildschirmfotos.

## Wie geprüft wird

Vier automatische Oberflächentests prüfen den Hinweis mit, ohne, nach dem letzten Löschen und bei Meldung; die englische Fassung bleibt ungetestet.

## Kritische Anmerkungen

- Ein Text wird leichter übersehen als ein Knopf; von dir bewusst gewählt, ein Knopf wäre ein eigenes Ticket.
- Englischer Text nur per Sichtprüfung belegt, nicht per automatischem Test.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
