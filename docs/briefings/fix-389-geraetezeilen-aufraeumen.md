---
spec_file: docs/specs/services/claude-dienst-geraete-aufraeumen.md
spec_sha256: 520701a30a9dc445d12b070b9281f359f51310326b4f794ce6459726e12a1a4c
spec_frozen_sha256: c175a159a7bd3fd1746f61d0b77342c2c3ed5cab0c667822a3f554efdf5a1b45
---

# PO-Briefing: fix-389-geraetezeilen-aufraeumen

- **Spec:** docs/specs/services/claude-dienst-geraete-aufraeumen.md
- **Issue:** #389
- **Erstellt:** 2026-12-16

## Was gebaut wird

Der Claude-Dienst löscht täglich automatisch Weckadressen von Geräten, deren Konto keine gültige Sitzung mehr hat oder die sich 90 Tage nicht meldeten.

## Definition of Done

Alle Tests und CI-Prüfungen sind grün, der Dienst ist ausgerollt, und die Logzeile des ersten Aufräumlaufs zeigt die gelöschte Anzahl.

## Wie geprüft wird

Automatische Tests gegen echtes Postgres belegen Löschen, Behalten, Wettlauf und Fehlerfall; der Live-Nachweis auf dem Server erfolgt nur manuell.

## Kritische Anmerkungen

- Zusätzlich zum Ticket löscht der Dienst auch Geräte aktiver Konten nach 90 Tagen ohne Meldung; das deckt das Ticketziel ab.
- Die Datenschutzerklärung nennt den früheren Löschgrund nicht; der Leitstand entscheidet getrennt, in diesem Ticket nicht geändert.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
