---
spec_file: docs/specs/services/sync-fremde-haken-datum.md
spec_sha256: 20986b32485010bb408efde479ae7effc2825866e75995c7b8e67f053703e021
spec_frozen_sha256: c0be50e30e77b38c00c76639c212346644a9a4cd31cc05404edf12c4489ed844
---

# PO-Briefing: fix-364-fremde-haken-fortschritt

- **Spec:** docs/specs/services/sync-fremde-haken-datum.md
- **Issue:** #364
- **Erstellt:** 2026-12-12

## Was gebaut wird

Haken anderer Mitglieder in geteilten Läden zählen im Fortschritt, in der Live-Anzeige und bei „vor … abgehakt“ mit.

## Definition of Done

Im Simulator zeigt ein geteilter Laden nach einem fremden Haken „1 von 3 erledigt“, und alle Tests laufen grün.

## Wie geprüft wird

Automatische Tests prüfen Datum und Fortschritt nach fremdem Haken; Live-Anzeige und „vor … abgehakt“ werden nicht direkt getestet.

## Kritische Anmerkungen

- Schon vor dem Update fremd abgehakte Artikel zählen weiterhin nicht mit; eine Nachpflege ist nicht vorgesehen.
- Live-Anzeige und „vor … abgehakt“ haben keinen eigenen Test; sie hängen nur am gemeinsamen Datum.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
