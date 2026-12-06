---
spec_file: docs/specs/ci/pfadpruefung-macos-jobs.md
spec_sha256: 4151750341bdc69fbf3691a6eaa85a1381fd31d950f2ddcd1152a2715f8c5699
spec_frozen_sha256: 1cb1abe824c3398defafa2a1ee7f7b88adf624d503101096fa33f3d33fdef45c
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

- Zusätzlich: Änderungen an der Dienst-Schnittstellenbeschreibung lösen wieder die Mac-Prüfung aus, weil die App sie liest.
- Der Nachweis am echten Lauf folgt erst nach dem Einbau, mit einem eigens angelegten Beleg-Vorschlag.
- Aus Bausteinen zusammengesetzte Dateinamen im App-Code erkennt die Überwachung nur teilweise; die Spec nennt das selbst.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
