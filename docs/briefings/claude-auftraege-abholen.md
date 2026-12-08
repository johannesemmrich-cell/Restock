---
spec_file: docs/specs/services/claude-auftraege-abholen.md
spec_sha256: cda69f30f239b6a39a358247d8a7df7d94c11e0c926391c35580f9b0746f5a81
spec_frozen_sha256: 4485cf70c61866a4a9d88f65e8a5e2a13b4ea92b68e5926ba33a3c2a0c94b399
---

# PO-Briefing: claude-auftraege-abholen

- **Spec:** docs/specs/services/claude-auftraege-abholen.md
- **Issue:** #293
- **Erstellt:** 2026-12-07

## Was gebaut wird

Was Claude als Einkaufsartikel einträgt, holt die App ab und legt es wie eine eigene Eingabe im richtigen Laden an.

## Definition of Done

Ein von Claude angelegter Auftrag erscheint im Simulator mit Menge und Einheit im richtigen Laden, und der Dienst meldet ihn als erledigt.

## Wie geprüft wird

Automatische Tests und ein Simulator-Durchlauf belegen Ausführung, Einmaligkeit, Ablehnungen und geteilte Läden; nichts wird auf deinen Geräten getestet.

## Kritische Anmerkungen

- Ein Beispiel mit fünf Zeilen gibt es nicht; getestet werden zwei Beispiele mit zusammen fünf Zeilen.
- Die fünf anderen Auftragsarten bleiben offen, bis der Folgeschritt sie ausführt; Umfangsschätzung liegt genau an der Grenze.
- Zusätzlich enthalten: Testmodus-Erweiterung des Dienstes und Vertragsergänzungen, für den Durchlauf nötig.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
