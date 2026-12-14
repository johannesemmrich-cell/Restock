---
spec_file: docs/specs/services/claude-abmelden-nachholen.md
spec_sha256: b3108ded85cabd977d4680cb42c91b54c44062f4c47f351066fdbbcac9392204
spec_frozen_sha256: a161510e0da35d33533d0148d5bf9df96549ae1eedb4616ff8b0171305019b46
---

# PO-Briefing: fix-353-abmelden-offline

- **Spec:** docs/specs/services/claude-abmelden-nachholen.md
- **Issue:** #353
- **Erstellt:** 2026-12-14

## Was gebaut wird

Wer sich offline abmeldet, dessen Gerätetoken wird beim nächsten Appstart oder Vordergrundwechsel beim Dienst zuverlässig gelöscht.

## Definition of Done

Dienst stoppen, in der App abmelden, Dienst starten, App öffnen: Die Gerätezeile ist beim Dienst weg, und alle Tests sind grün.

## Wie geprüft wird

Automatische Tests decken jede Anforderung ab; ein Simulator-Durchlauf gegen den lokalen Dienst beweist das Löschen real, nicht aber Fälle über 90 Tage offline.

## Kritische Anmerkungen

- Nachgeholt wird nur bei Start oder Vordergrundwechsel, nicht sofort bei Netzrückkehr; bleibt die App offen, wartet das Löschen.
- Zusätzlich eingebaut, vom Ticket nicht verlangt: höchstens 10 offene Abmeldungen, Verwerfen nach 90 Tagen. Randfälle bleiben offen (#389).

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
