---
spec_file: docs/specs/services/claude-geraet-weckruf.md
spec_sha256: 1817b2565f0445d1c1aa7ed0032c08c0fc71e51b547a9d97769a871e02846b21
spec_frozen_sha256: 452101eaa565f6851f0b2092283859708a4e7659767a99f43d2daf4255933bac
---

# PO-Briefing: feat-295-geraet-weckruf

- **Spec:** docs/specs/services/claude-geraet-weckruf.md
- **Issue:** #295
- **Erstellt:** 2026-12-08

## Was gebaut wird

Die App meldet ihr Gerät beim Dienst an und ab und holt Aufträge auch im Hintergrund ab.

## Definition of Done

Nach dem Anmelden steht genau eine Gerätezeile beim Dienst, nach dem Abmelden keine, und ein Testauslöser holt im Simulator einen Auftrag ab.

## Wie geprüft wird

Automatische Tests und ein Simulator-Durchlauf belegen alles; echte Zustellung durch iOS wird nicht geprüft, sondern erst im späteren Gerätetest.

## Kritische Anmerkungen

- Sechs statt höchstens fünf App-Dateien; Umfang geschätzt 175 bis 200 von erlaubten 250 Zeilen.
- Echtes Wecken durch iOS bleibt offen; CloudKit-Mitteilungen geteilter Läden wecken die App erstmals im Hintergrund.

## Freigabe-Frage

Darf die Änderung mit sechs statt höchstens fünf App-Dateien umgesetzt werden?

## Ampel

Ampel: rot
