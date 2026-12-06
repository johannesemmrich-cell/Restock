---
spec_file: docs/specs/services/claude-dienst-geruest.md
spec_sha256: 2d56ae62f27f3ee97f35f25b09915289ebac940fbd1e9332847e27477d8e66c5
spec_frozen_sha256: 7b642ae950a428ebea5eaf787627f8a38bf22672ed0b8fd9782a8f88b7389002
---

# PO-Briefing: feat-281-dienst-geruest

- **Spec:** docs/specs/services/claude-dienst-geruest.md
- **Issue:** #281
- **Erstellt:** 2026-12-06

## Was gebaut wird

Ein leerer, lauffähiger Server für die Claude-Verbindung mit Datenbank, Gesundheitsabfrage, automatischer Prüfung und Testmodus ohne Apple-Anmeldung.

## Definition of Done

Die neue Server-Prüfung läuft grün, der Server startet nur mit gültiger Adresse, und im ausgelieferten Paket fehlt der Testmodus.

## Wie geprüft wird

Automatische Tests gegen echte Datenbank und Paket-Prüfung belegen alles; der Testmodus auf dem Mac und der Abschnitt in der Projektanleitung bleiben Handprüfung.

## Kritische Anmerkungen

- Testmodus-Lauf auf dem Mac ist nicht automatisch prüfbar; ohne Mac-Lauf bleibt dieser Punkt offen.
- Zusätzlich zum Ticket gibt es eine Probe-Route und zwei Tabellen; bewusst gewählt, für den Testmodus nötig.
- Einreichen erst nach Zusammenführung zweier anderer Änderungen, die dieselbe Projektanleitung berühren.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
