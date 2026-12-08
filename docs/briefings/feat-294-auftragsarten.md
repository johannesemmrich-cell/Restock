---
spec_file: docs/specs/services/claude-auftraege-ausfuehren.md
spec_sha256: 75fc9c94b2daf38d6760289957eab23a33bdfe9dd587a92881519b336cbb66de
spec_frozen_sha256: fb5883a8d7f0e5fead45d47d5ef2e7752b99d7617d5e5251ead494139412402d
---

# PO-Briefing: feat-294-auftragsarten

- **Spec:** docs/specs/services/claude-auftraege-ausfuehren.md
- **Issue:** #294
- **Erstellt:** 2026-12-08

## Was gebaut wird

Claude kann in der App Artikel abhaken, wieder öffnen, ändern, in einen anderen Laden verschieben und eigene Einträge zurückziehen.

## Definition of Done

Alle fünf Aufträge wirken im Simulator sichtbar, veraltete oder unzulässige Aufträge ändern nichts und werden gemeldet, mit Belegbildern hell und dunkel.

## Wie geprüft wird

Automatische Tests prüfen jede Auftragsart, Ablehnungen und geteilte Läden; ein Simulator-Durchlauf mit echtem Dienst belegt das Zusammenspiel, nicht auf deinen Geräten.

## Kritische Anmerkungen

- Zehn statt höchstens fünf App-Dateien geändert; begründet (vier Einzeiler-Lücken laut Ticket), Zeilengrenze 250 wird gemessen, bei Überschreitung Halt.
- Zwei Änderungen in derselben Sekunde sind nicht unterscheidbar; ein veralteter Auftrag kann dann durchgehen (bekannte Grenze).
- Auf einem zweiten Gerät desselben Kontos kann Claude eigene Einträge nicht zurückziehen.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
