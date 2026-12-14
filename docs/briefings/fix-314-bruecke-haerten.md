---
spec_file: docs/specs/services/claude-dienst-bruecke-haerten.md
spec_sha256: 91fa36cab86cc5c64fd915dbb84eec808a95d79bef3389c632a727c3de7fd3a9
spec_frozen_sha256: 0ad910a9703b94cda802738d6ecf7ca5473eb372a789b67d119e9c09a77b1c88
---

# PO-Briefing: fix-314-bruecke-haerten

- **Spec:** docs/specs/services/claude-dienst-bruecke-haerten.md
- **Issue:** #314
- **Erstellt:** 2026-12-14

## Was gebaut wird

Der Claude-Dienst weist kaputte Adressangaben ab und beantwortet jede Anfrage eindeutig, nie zwischenspeicherbar.

## Definition of Done

Alle Tests sind grün, die Doku ist angepasst, der Dienst läuft auf dem Server, und Anmeldung mit Claude und ChatGPT klappt.

## Wie geprüft wird

Automatische Tests mit rohen Verbindungen belegen die Dienst-Anforderungen; Ausrollen und Anmeldungen werden erst danach live von Hand geprüft.

## Kritische Anmerkungen

- Zusätzlich zum Ticket: Auch Discovery und Schlüsselliste des Anmeldedienstes werden nicht mehr zwischenspeicherbar; das gilt als bewusst akzeptiert.
- Live-Prüfung (Anforderung 13) ist nachgelagert und hat keinen automatischen Test; Doku-Anpassung wird nur durch Durchsicht geprüft.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
