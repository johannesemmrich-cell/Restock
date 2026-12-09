---
spec_file: docs/specs/services/claude-auftraege-ergebnis-ledger.md
spec_sha256: ef1ccd98f3afe006960f88565d3cf6b141f2d835c17fa2f2d54104df6305354f
spec_frozen_sha256: 20fcc21595c04487977fe7a60123f4c88b85e1fce5e3fb02424e0be3968e5338
---

# PO-Briefing: fix-343-ergebnis-ledger

- **Spec:** docs/specs/services/claude-auftraege-ergebnis-ledger.md
- **Issue:** #343
- **Erstellt:** 2026-12-09

## Was gebaut wird

Geht die Rückmeldung eines Auftrags verloren, meldet die App bei erneuter Ausgabe dasselbe Ergebnis statt fälschlich „nicht geklappt“.

## Definition of Done

Im Simulator zeigt Claudes Ergebnisabfrage nach verlorener Rückmeldung und erneuter Ausgabe „erledigt“ statt „veraltet“, der Artikel bleibt abgehakt.

## Wie geprüft wird

Automatische Tests prüfen alle sechs Auftragsarten und Fehlerfälle, ein Simulator-Durchlauf den Ablauf; ein zweites Gerät wird nicht abgedeckt.

## Kritische Anmerkungen

- Zusätzlich zum Ticket werden auch Ablehnungen gemerkt; eine verlorene Ablehnung bleibt endgültig, Claude muss neu lesen und neu beauftragen.
- Restrisiko benannt: Anderes Gerät oder Absturz zwischen Speichern und Merken liefert weiterhin „veraltet“ beziehungsweise „fehlt“.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
