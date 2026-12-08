---
spec_file: docs/specs/services/claude-dienst-inbetriebnahme.md
spec_sha256: ec3d7083b5790fc3226bd369d4fcc9f3d74b33519ae6d5a0a50cc4f20ddafda0
spec_frozen_sha256: 60d2c433d876a4e461652886a03fb8750fb9796dd033be850a8391c7b3b71f02
---

# PO-Briefing: feat-296-claude-dienst-inbetriebnahme

- **Spec:** docs/specs/services/claude-dienst-inbetriebnahme.md
- **Issue:** #296
- **Erstellt:** 2026-12-07

## Was gebaut wird

Der Claude-Dienst läuft unter seiner Adresse, und Claude kann nach Hennings Apple-Portal-Klicks die Läden aus der App lesen.

## Definition of Done

In einer frischen Claude-Sitzung liefert der verbundene Konnektor die Läden aus dem Simulator-Stand, und jeder Betriebspunkt der Prüfliste trägt einen Beleg.

## Wie geprüft wird

Automatische Prüfungen sichern Recht, Konfiguration und Geheimnisfreiheit; Portal, Start, Sicherung mit Rückspielprobe und Konnektor werden von Hand belegt, nicht automatisch.

## Kritische Anmerkungen

- Die Fähigkeit an der App-ID ändert die App bei Apple, während 1.0.1 geprüft wird; sie setzt nur auf Hennings Wort.
- Zusätzlich zum Ticket: Datenbank-Protokoll wird datensparsamer eingestellt, und Vermerke in drei Nachbar-Tickets (#310, #311, #314) entstehen.
- Abnahme hängt am Simulator des Leitstands und an Henning; ohne beide bleibt das Ticket offen.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
