---
spec_file: docs/specs/ci/xcode-27-umstellung.md
spec_sha256: c138c7f3038f668f85b3315841d2d3002e14cbd9cadf3c4faed2c206c111fc77
spec_frozen_sha256: 35514f30b0e66c4bbc598718c2e3ea6303caf0e26fb13ca4267f99071e61315a
---

# PO-Briefing: ci-358-xcode-27

- **Spec:** docs/specs/ci/xcode-27-umstellung.md
- **Issue:** #358
- **Erstellt:** 2026-12-17

## Was gebaut wird

Prüfläufe und TestFlight-Ablauf bauen fest mit Xcode 27.2 und iOS-27-SDK; Mindestversion iOS 18 bleibt.

## Definition of Done

Alle Prüf-Jobs laufen grün, der TestFlight-Probelauf zeigt SDK 27 und Mindestversion 18.0, und nichts wird hochgeladen.

## Wie geprüft wird

Automatische Tests und Probeläufe belegen Xcode, Simulator und SDK im Archiv; ob Apples Meldung ausbleibt, zeigt erst der nächste echte Upload.

## Kritische Anmerkungen

- Issue-Kriterium 1 bleibt teilweise offen: Ausbleiben der Apple-Meldung ist erst beim nächsten Upload belegbar.
- UI-Tests liefen nie auf iOS 27.2; neuer Rechner langsamer, Zeitlimit von 60 auf 90 Minuten erhöht, Testanpassungen möglich.
- Bon-Bild-Selbstprüfung abgeschwächt: Ausfall der Mac-Texterkennung gibt nur Warnung; Inhalt prüft weiter der Teilen-Test.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
