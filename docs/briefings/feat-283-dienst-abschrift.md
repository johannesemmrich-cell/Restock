---
spec_file: docs/specs/services/claude-dienst-abschrift.md
spec_sha256: 23d49166e56ee403697739ca329ede6ebfc823e92fe4e1681d74c4d23225b453
spec_frozen_sha256: aa8a19c84a361b94c49e01ba072787a7bf6e6e54cbad8fd1907df92ea47952c0
---

# PO-Briefing: feat-283-dienst-abschrift

- **Spec:** docs/specs/services/claude-dienst-abschrift.md
- **Issue:** #283
- **Erstellt:** 2026-12-06

## Was gebaut wird

Der Dienst nimmt die Einkaufsübersicht der App an, prüft sie streng und behält je Konto nur die neueste.

## Definition of Done

Gültige Beispiele werden angenommen, ungültige abgewiesen, ältere ersetzen nie neuere, alle Tests grün.

## Wie geprüft wird

Automatische Tests mit echter Datenbank prüfen Annahme, Ablehnung, Grenzen und Konten; App und Geräte nicht.

## Kritische Anmerkungen

- Zusätzlich zum Ticket weist der Dienst doppelte Kennungen, unbekannte Läden, unmögliche Daten und Zeitstempel über 15 Minuten Zukunft ab.
- Eigene Folgetickets bleiben offen: gestrichene Apple-Konten (310), App-Seite (311), Härtung ungewöhnlicher Anfragen (314).
- Ablehnungen nennen nie einen Grund und werden nie zwischengespeichert; ab etwa 1400 Artikeln lehnt der Dienst wegen Größe ab.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
