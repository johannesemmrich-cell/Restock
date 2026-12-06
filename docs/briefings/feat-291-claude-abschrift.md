---
spec_file: docs/specs/services/claude-abschrift.md
spec_sha256: 48680d50cc166f25945b1a1a34962bcddfbf431c7c0a731714fb5ddd0da0d82f
spec_frozen_sha256: ab564944913169d0aabd55a7407d7313679c4e6677776960bd0083341964eb2c
---

# PO-Briefing: feat-291-claude-abschrift

- **Spec:** docs/specs/services/claude-abschrift.md
- **Issue:** #291
- **Erstellt:** 2026-12-06

## Was gebaut wird

Die App berechnet intern aus Listen und Kaufdaten die Übersicht, die Claude später sehen soll; noch nichts Sichtbares.

## Definition of Done

Alle Tests laufen grün, das Nachkauf-Banner zeigt unverändert dieselben Vorschläge, und die Übersicht entspricht dem freigegebenen Vertrag samt dessen Beispielen.

## Wie geprüft wird

Automatische Tests gegen die Vertragsbeispiele, je ausgeschlossenes Feld und die Banner-Regeln; nicht geprüft: Senden, echte Geräte.

## Kritische Anmerkungen

- Die Spec ändert zusätzlich die Startseite (Banner-Filter ausgelagert); im Ticket nicht genannt, aber durch bestehende Tests abgesichert.
- Fällige Nachkäufe aus dem Vertragsbeispiel werden nicht nachgebaut, nur mit eigenem Szenario geprüft.
- Die Veröffentlichung hängt vom Merge des Vertrags (#301) ab.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
