---
spec_file: docs/specs/services/claude-dienst-bibliotheken.md
spec_sha256: 9679cde1f0a332a71b5619e2373b2c3c07538bf5b4cad776b7b486f12d0effdc
spec_frozen_sha256: 911a0e68498329563668a0d3a4b397063687a0fc995334471d2df00c9f25c2e6
---

# PO-Briefing: chore-315-bibliotheken

- **Spec:** docs/specs/services/claude-dienst-bibliotheken.md
- **Issue:** #315
- **Erstellt:** 2026-12-15

## Was gebaut wird

Der Claude-Dienst läuft auf der neuesten Anmelde-Bibliothek und den neuesten MCP-Paketen, ohne dass sich für Nutzer etwas ändert.

## Definition of Done

Alle Dienst-Tests sind grün, der Dienst ist auf dem Server ausgerollt, und die Anmeldung bei Claude und ChatGPT ist live bestätigt.

## Wie geprüft wird

Automatische Tests belegen Versionen, Anmeldung und MCP-Revision; die Live-Anmeldung und die Token-Wanderung prüft nur eine manuelle Messung nach dem Ausrollen.

## Kritische Anmerkungen

- Statt der verlangten Fassung 9.16.0 wird 9.16.1 gebaut; das entspricht der Vorgabe des Leitstands.
- Zwei Verschärfungen und eine Lockerung (fehlende Rücksprung-Adresse bei Token-Abruf) entstehen durch die Bibliothek; Claude und ChatGPT sind laut Spec nicht betroffen.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
