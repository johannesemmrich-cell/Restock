---
spec_file: docs/specs/ci/pfadpruefung-macos-jobs.md
spec_sha256: edc9e760cc3326d157d8a39974d1d7609be52013a8e1920e42a8c43ae6b443dd
spec_frozen_sha256: 2a357a11cb40133ffacb9cb861f0356224e62aeee9851ca95ba4b3c290d09fb3
---

# PO-Briefing: ci-114-pfadpruefung

- **Spec:** docs/specs/ci/pfadpruefung-macos-jobs.md
- **Issue:** #114
- **Erstellt:** 2026-12-06

## Was gebaut wird

Reine Doku-, Ablauf-, Server- und Vertragsänderungen starten die 40-Minuten-App-Prüfung nicht mehr; App-Änderungen werden weiter voll geprüft.

## Definition of Done

Ein reiner Doku-Änderungsvorschlag meldet alle bisherigen Prüfungen nach Sekunden grün, einer mit App-Code durchläuft unverändert die volle Prüfung.

## Wie geprüft wird

Automatische Tests prüfen Pfadregel und Aufbau; das Verhalten im echten Lauf zeigt erst dieser und ein folgender Doku-Vorschlag.

## Kritische Anmerkungen

- Ob die UI-Prüfung im Branch-Schutz Pflicht ist, bleibt unlesbar; der Aufbau meldet trotzdem immer ein Ergebnis.
- Zusätzlich übersprungen werden Python-Testdateien und App-Store-Skripte; Strukturtests laufen aber bei jedem Lauf.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
