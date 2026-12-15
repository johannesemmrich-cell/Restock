---
spec_file: docs/specs/services/claude-dienst-verbindungsdauer.md
spec_sha256: f97144e3ffb024978892eb0eabeecd8d3ec253d7cc501f3c4c34eddd15f23b3e
spec_frozen_sha256: 4a68a0b98ba3b8a24c2726494862acce4e893dfe2c9b3c40743172ba921f9aa7
---

# PO-Briefing: fix-393-verbindung-haelt

- **Spec:** docs/specs/services/claude-dienst-verbindungsdauer.md
- **Issue:** #393
- **Erstellt:** 2026-12-15

## Was gebaut wird

Eine mit Claude oder ChatGPT verbundene Restock-Verbindung bleibt bestehen, solange sie genutzt wird, unabhängig von der Browser-Anmeldung.

## Definition of Done

Beide bestehenden Verbindungen laufen nach dem Ausrollen vor dem 2026-12-26 ohne neues Verbinden weiter, und der Vertrag nennt die Dauer.

## Wie geprüft wird

Automatische Tests belegen Laufzeit, Verlängerung, sofortiges Ende bei Sperre, Löschung, Widerruf und Umstellung; das Ausrollen wird nur manuell live nachgewiesen.

## Kritische Anmerkungen

- Das Ausrollen (AC-8) ist erst nach dem Ausrollen belegbar; ohne Live-Nachweis vor dem 2026-12-26 bleibt die Frist offen.
- Es gibt keine Höchstdauer; einzelne Verbindungen kann der Nutzer nicht in Restock beenden.
- Wer dasselbe Programm neu verbindet, dessen alte Verbindung bleibt bis zu 30 Tage ohne Nutzung bestehen.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
