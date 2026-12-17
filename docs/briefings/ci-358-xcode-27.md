---
spec_file: docs/specs/ci/xcode-27-umstellung.md
spec_sha256: 14c11ff609b5a2824fcde645dd4a3f48f4606428d548712a8e4559aafff30a75
spec_frozen_sha256: 3dadd51201692e4925fe4da03262d3d6d05b9acb29861cb17a96fafce56eb76b
---

# PO-Briefing: ci-358-xcode-27

- **Spec:** docs/specs/ci/xcode-27-umstellung.md
- **Issue:** #358
- **Erstellt:** 2026-12-17

## Was gebaut wird

Prüfläufe und TestFlight-Bau nutzen künftig fest Xcode 27.2 und das iOS-27-SDK; Mindestversion iOS 18 bleibt.

## Definition of Done

Alle Prüf-Jobs laufen grün, der TestFlight-Probelauf zeigt SDK 27 und Mindestversion 18.0 an, und es wurde nichts hochgeladen.

## Wie geprüft wird

Automatische Tests und Probeläufe belegen Xcode, Simulator und Archiv-SDK; ob Apples Meldung ausbleibt, zeigt erst der nächste echte Upload.

## Kritische Anmerkungen

- Issue-Kriterium 1 bleibt teilweise offen: Das Ausbleiben der Apple-Meldung ist erst beim nächsten echten Upload belegbar.
- Zusatz zum Ticket: neue Archivprüfung; Xcode ist fest auf 27.2 gesetzt statt „27 oder neuer“.
- UI-Tests liefen nie auf iOS 27.2; Testanpassungen oder Zeitüberschreitung möglich.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
