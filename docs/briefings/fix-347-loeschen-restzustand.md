# PO-Briefing: fix-347-loeschen-restzustand

- **Spec:** docs/specs/services/claude-kontowechsel-restzustand.md
- **Issue:** #347
- **Erstellt:** 2026-12-10

## Was gebaut wird

Claude darf nur Artikel zurückziehen, die über dasselbe Konto angelegt wurden; Konto löschen oder anderer Apple-Account leert die Liste.

## Definition of Done

Nach „Konto löschen“ und Anmeldung eines anderen Kontos kann Claude alte Artikel nicht zurückziehen; nach Abmelden und gleicher Anmeldung weiterhin.

## Wie geprüft wird

Automatische Tests und ein Simulator-Durchlauf belegen Löschen, Abmelden und Wechsel; echte Apple-Anmeldung wird im Simulator nur ersetzt nachgestellt.

## Kritische Anmerkungen

- Der Punkt „Liste wird nie gekürzt“ aus dem Ticket bleibt bewusst ungelöst, als offene Grenze dokumentiert.
- Bestehende Verbindungen verlieren einmalig die Liste bei der nächsten Anmeldung; Claude kann ältere Einträge dann nicht mehr zurückziehen.
- Zusätzlich zum Vorschlag leert auch ein Kontowechsel die Liste, nicht nur das Löschen.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
