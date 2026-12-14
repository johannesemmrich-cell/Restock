---
spec_file: docs/specs/services/claude-dienst-bruecke-haerten.md
spec_sha256: 83e12a4a56fe8524ee739c2e59fd90f1bc26c57445ae3847f4d8fc082e501c9a
spec_frozen_sha256: e9a41c712d8fed4237f845ccef32a9cc4f6988149f876234535a0d2652f7cf95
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

Automatische Tests mit rohen Verbindungen belegen jede Anforderung; das Ausrollen und die Anmeldungen werden nur live von Hand geprüft.

## Kritische Anmerkungen

- Zusätzlich zum Ticket: Auch Discovery und Schlüsselliste des Anmeldedienstes werden nicht mehr zwischenspeicherbar; das gilt als bewusst akzeptiert.
- Die Doku-Anpassung wird nur durch Durchsicht geprüft, nicht durch einen eigenen Test.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
