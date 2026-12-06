---
spec_file: docs/specs/services/claude-service-client.md
spec_sha256: fc75e2ed2f2dbd27e4f96df2b9aa36ad8593db1d09059d189ea75b26d62b7447
spec_frozen_sha256: eebfe5dd15c6309902bcba23b8fe1335fe40ed0e5b8e5cfd7da27df0e1446de6
---

# PO-Briefing: feat-288-claude-client

- **Spec:** docs/specs/services/claude-service-client.md
- **Issue:** #288
- **Erstellt:** 2026-12-06

## Was gebaut wird

Die App bekommt unsichtbar die Grundlage, den Claude-Dienst anzusprechen und eine Anmeldung sicher zu speichern.

## Definition of Done

Bei ausgeschaltetem Schalter fließt kein Netzverkehr, die Sitzung liegt nur im Schlüsselbund, Widget und Teilen-Erweiterung enthalten den Code nicht.

## Wie geprüft wird

Tests mit Ersatz-Netz und Ersatz-Schlüsselbund belegen Fehlerarten, Schalter und Zielzuordnung; ein echter Dienst wird nie angesprochen.

## Kritische Anmerkungen

- Test mit echtem Schlüsselbund überspringt sich in der CI vermutlich; Nachweis nur lokal.
- Umfang 235–250 Zeilen, knapp am Limit von 250.
- Bewusst keine Ersatz-Adresse bei fehlender Konfiguration; zusätzlich Strukturtest und CI-Eintrag.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
