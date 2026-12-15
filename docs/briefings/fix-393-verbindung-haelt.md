---
spec_file: docs/specs/services/claude-dienst-verbindungsdauer.md
spec_sha256: 578b21da33f2eeeb0666c58cc94e50a99653360cffaa10c7639bfccc17e24ba3
spec_frozen_sha256: 0fd1b818db8cfde14ec7728570e1d5fd6e7a8a820ff0e99b232a95bd800e6c30
---

# PO-Briefing: fix-393-verbindung-haelt

- **Spec:** docs/specs/services/claude-dienst-verbindungsdauer.md
- **Issue:** #393
- **Erstellt:** 2026-12-15

## Was gebaut wird

Eine mit Claude oder ChatGPT verbundene Restock-Verbindung bleibt bestehen, solange sie genutzt wird, unabhängig von der Browser-Anmeldung.

## Definition of Done

Beide bestehenden Verbindungen laufen nach dem 2026-12-27 ohne neues Verbinden weiter, und der Vertrag nennt die geltende Dauer.

## Wie geprüft wird

Automatische Tests belegen Laufzeit, Verlängerung, sofortiges Ende bei Sperre, Löschung und Widerruf sowie die Umstellung bestehender Verbindungen; das Ausrollen wird manuell nachgewiesen.

## Kritische Anmerkungen

- Wer dasselbe Programm neu verbindet, dessen alte Verbindung bleibt bis zu 30 Tage ohne Nutzung bestehen (dokumentiert).
- Eine Höchstdauer gibt es nicht; einzelne Verbindungen kann der Nutzer nicht in Restock beenden.
- Healthy Habits und Loose Ends haben denselben Fehler; sie sind bewusst nicht Teil dieser Änderung.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
