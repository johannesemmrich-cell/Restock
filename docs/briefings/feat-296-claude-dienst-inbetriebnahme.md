---
spec_file: docs/specs/services/claude-dienst-inbetriebnahme.md
spec_sha256: 801cf5f1301a01d1b2d37e4cdaac89de5f3ac3a44a64c57fd0db43fce54fb247
spec_frozen_sha256: 4005ab1f829a792f5c537a5363bed7199386677b491312696f12c3d23974db66
---

# PO-Briefing: feat-296-claude-dienst-inbetriebnahme

- **Spec:** docs/specs/services/claude-dienst-inbetriebnahme.md
- **Issue:** #296
- **Erstellt:** 2026-12-08

## Was gebaut wird

Der Claude-Dienst geht unter seiner Adresse in Betrieb, und Claude liest nach Hennings Apple-Portal-Klicks die Läden aus der App.

## Definition of Done

In einer frischen Claude-Sitzung liefert der verbundene Konnektor die Läden aus dem Simulator-Stand, und jeder Betriebspunkt der Prüfliste trägt einen Beleg.

## Wie geprüft wird

Automatische Tests sichern Recht, Konfiguration und Geheimnisfreiheit; Portal, Start, Sicherung mit Rückspielprobe, Konnektor und Signatur-Nachweis werden von Hand belegt.

## Kritische Anmerkungen

- Die Fähigkeit an der App-ID ändert die App bei Apple, während 1.0.1 geprüft wird; sie wird nur auf Hennings Wort gesetzt.
- Neu: Der Signatur-Nachweis der App ist nachgelagert (Entscheidung 2026-12-08) und braucht Hennings Freigabe-Klick; ohne ihn übernimmt der Leitstand.
- Zusätzlich zum Ticket: datensparsameres Datenbank-Protokoll und Vermerke in den Tickets #310, #311, #314.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
