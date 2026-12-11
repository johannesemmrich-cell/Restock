---
spec_file: docs/specs/services/claude-kontowechsel-restzustand.md
spec_sha256: b445c9bc5379fcb7502af7ee2d92db3f550435dc583a9677d6b384b45a56c441
spec_frozen_sha256: 1bcbd2e21847a5b8db1d8c320a21498187b3dc75d4bbaf0892a5f106731a9217
---

# PO-Briefing: fix-347-loeschen-restzustand

- **Spec:** docs/specs/services/claude-kontowechsel-restzustand.md
- **Issue:** #347
- **Erstellt:** 2026-12-10

## Was gebaut wird

Beim Löschen des Kontos oder Wechsel der Apple-ID vergisst die App, welche Artikel Claude angelegt hat.

## Definition of Done

Nach Konto löschen oder Apple-ID-Wechsel kann Claude alte Artikel nicht zurückziehen; nach Abmelden mit derselben Apple-ID weiterhin.

## Wie geprüft wird

Automatische Tests und ein Simulator-Durchlauf belegen Löschen, Abmelden und Wechsel; die echte Apple-Anmeldung wird ersetzt, nicht geprüft.

## Kritische Anmerkungen

- Über den Issue-Vorschlag hinaus leert auch ein Apple-ID-Wechsel die Liste; Bestandsnutzer verlieren einmalig Claudes Rückzugsrecht für ältere Einträge.
- Kontowechsel ist nur mit ersetztem Apple-Schritt prüfbar, da der Simulator keine Apple-Anmeldung kann.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
