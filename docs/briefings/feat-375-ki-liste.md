---
spec_file: docs/specs/services/claude-dienst-ki-liste.md
spec_sha256: f79e61fb538e3e2032b75d1ec5d3df99da7567b7312dd0d19293ea177c68f9c0
spec_frozen_sha256: fed3964db2c82c1670d0bc521a5a650b97687c7d199cd10e093b7a3b688e3f4c
---

# PO-Briefing: feat-375-ki-liste

- **Spec:** docs/specs/services/claude-dienst-ki-liste.md
- **Issue:** #375
- **Erstellt:** 2026-12-12

## Was gebaut wird

ChatGPT kann sich neben Claude am Dienst anmelden; jedes andere KI-Programm wird weiterhin abgewiesen.

## Definition of Done

ChatGPT erreicht im Test die Zustimmungsseite und erhält Zugangsschlüssel, fremde Programme werden abgewiesen, und der Vertrag nennt die Liste.

## Wie geprüft wird

Automatische Tests mit Schein-Gegenstellen belegen Ablauf und Abweisungen; ein echter Lauf mit ChatGPT fehlt bis zum Kontotest (#376).

## Kritische Anmerkungen

- Ob ChatGPT mit der festen Kennung wirklich funktioniert, ist ungeprüft; ändert ChatGPT sein Dokument, ist es ausgesperrt (in Spec benannt).
- Kimi ist laut Ihrer Entscheidung zurückgestellt; die Spec setzt das korrekt um.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
