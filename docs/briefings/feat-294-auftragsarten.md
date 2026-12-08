---
spec_file: docs/specs/services/claude-auftraege-ausfuehren.md
spec_sha256: 770de2edd3f6e106ae168846f2cebddda29385d4809010da8cfb1807349cd0cd
spec_frozen_sha256: 0816ffa47c8215f6f63f5922858843a8a3877c1f91074dff21a1c41d71055971
---

# PO-Briefing: feat-294-auftragsarten

- **Spec:** docs/specs/services/claude-auftraege-ausfuehren.md
- **Issue:** #294
- **Erstellt:** 2026-12-08

## Was gebaut wird

Die App führt Claudes Aufträge zum Abhaken, Wiederöffnen, Ändern, Verschieben und Zurückziehen von Artikeln aus und meldet das Ergebnis zurück.

## Definition of Done

Im Simulator wirkt jede der fünf Auftragsarten gegen den lokalen Dienst, belegt mit Bildern in hell und dunkel, und Claude erhält das richtige Ergebnis.

## Wie geprüft wird

Automatische Tests decken alle Kriterien ab, ein Simulator-Durchlauf zeigt echte Aufträge samt Gegenproben; nichts wird auf Hennings Geräten geprüft.

## Kritische Anmerkungen

- Zehn statt höchstens fünf App-Dateien geändert, begründet mit den vier verlangten Lücken; die Zeilenschätzung (190 von 250) steht erst im Code fest.
- Wiederholter Auftrag meldet "veraltet" statt "erledigt"; bewusst, da kein Protokoll geführt wird.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
