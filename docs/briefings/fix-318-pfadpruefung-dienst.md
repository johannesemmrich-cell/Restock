---
spec_file: docs/specs/ci/pfadpruefung-macos-jobs.md
spec_sha256: 6b0bf577c272ffc7fb5e50aa541e2b31f9f79669a901b2b66b31e216eb8127a6
spec_frozen_sha256: 47089ff5fc3eb35435d460f3d273e4383a259736ddbbce6ef2ac57f97d6daf43
---

# PO-Briefing: fix-318-pfadpruefung-dienst

- **Spec:** docs/specs/ci/pfadpruefung-macos-jobs.md
- **Issue:** #318
- **Erstellt:** 2026-12-06

## Was gebaut wird

Änderungen nur am Online-Dienst oder an Claude-Arbeitsdateien lösen künftig nicht mehr die stundenlange Mac-Prüfung aus.

## Definition of Done

Ein echter Dienst-Vorschlag mit solchen Dateien läuft ohne Mac-Prüfung grün durch, und das Ticket nennt diesen Beleglauf.

## Wie geprüft wird

Automatische Prüfungen belegen die Regel und schlagen an, sobald App-Code oder Mac-Hilfsskripte eine ausgenommene Datei lesen.

## Kritische Anmerkungen

- Zusätzlich verschärft: Schnittstellenbeschreibung und Übersetzungsdateien an jedem Ort lösen wieder die Mac-Prüfung aus, weil App-Tests sie lesen.
- Der Nachweis am echten Lauf folgt erst nach dem Einbau, mit einem eigens angelegten Beleg-Vorschlag.
- Einige seltene Schreibweisen von Dateinamen im App-Code erkennt die Überwachung nicht; heute kommt keine vor.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
