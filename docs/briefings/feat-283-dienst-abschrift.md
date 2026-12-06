---
spec_file: docs/specs/services/claude-dienst-abschrift.md
spec_sha256: e8b082d364284d8bbdfb182d021912c44caf8b6aa84e4fa2fa35e4bd2c195e97
spec_frozen_sha256: 8212ab411d008bf57543a69d6776b2e02d61092649023b23341eb54044266719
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
- Gestrichenen Apple-Konten wird der Zugang sofort entzogen; nicht im Ticket verlangt.
- Ab etwa 1400 Artikeln lehnt der Dienst wegen Größe ab; die Grenze 2000 greift praktisch nie.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
