---
spec_file: docs/specs/ci/testflight-claude-bau.md
spec_sha256: e40a7f73575c249f39c1d20eac2c90f51ee3aa712a93823f4a9a1455f439447d
spec_frozen_sha256: 4c86f8f41b8b03c7458fa2abfc494678b64dc0ac7afb46650378850ade2833f1
---

# PO-Briefing: feat-344-claude-testflight

- **Spec:** docs/specs/ci/testflight-claude-bau.md
- **Issue:** #344
- **Erstellt:** 2026-12-09

## Was gebaut wird

Jede Version der App, auch für TestFlight, hat die Claude-Verbindung fest eingeschaltet, ohne Schalter.

## Definition of Done

Das Archiv jedes TestFlight-Laufs belegt "Claude an, Adresse gesetzt", sonst bricht der Lauf ab; die Einstellungen zeigen den Abschnitt "Claude".

## Wie geprüft wird

Automatische Tests prüfen Einstellung, Prüfschritt und Oberfläche; der echte Probelauf auf main folgt erst nach dem Merge, ohne Upload.

## Kritische Anmerkungen

- Weil kein Schalter existiert, trägt auch eine spätere App-Store-Version Claude; das entspricht deiner Entscheidung, ist aber unumkehrbar ohne neuen Umbau.
- Der Probelauf mit echtem Archiv (AC-12) ist erst nach dem Merge möglich, nicht vorher.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
