---
spec_file: docs/specs/ci/pfadpruefung-macos-jobs.md
spec_sha256: 5b7102a7a824a77bc5cbb2103c473d670fb2ce844026cb38d12960b46657b5e9
spec_frozen_sha256: b4756ef45b2487a7bbf0d2ad9f95f04f803653f830a9227ba523e2644c354a99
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
