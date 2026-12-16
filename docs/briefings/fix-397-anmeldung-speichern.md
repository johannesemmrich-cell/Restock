---
spec_file: docs/specs/services/claude-anmeldung-speichern.md
spec_sha256: 75981d3812f477937f9d2698ad69824861a665203743fafd594ce98a8bf8cbfa
spec_frozen_sha256: 5ec877e921066edab19bab12a98a1b7a64b1d824aaa33138886d9f916b303275
---

# PO-Briefing: fix-397-anmeldung-speichern

- **Spec:** docs/specs/services/claude-anmeldung-speichern.md
- **Issue:** #397
- **Erstellt:** 2026-12-16

## Was gebaut wird

Scheitert das Speichern einer Claude-Anmeldung, bekommt ein anderes Konto nach Neustart nie die Einträge des früheren Kontos.

## Definition of Done

Nachgestellter Fehlerablauf zeigt nach Neustart und neuer Anmeldung keine fremden Einträge, Zurückziehen wird abgelehnt, und alle bisherigen Tests bleiben grün.

## Wie geprüft wird

Automatische Tests und ein Simulator-Nachweis belegen Fehlerfall, normalen Kontowechsel und gleiche Apple-ID; echte Geräte werden nicht geprüft.

## Kritische Anmerkungen

- Kehrt Konto A nach dem Fehlschlag zurück, verliert es das Zurückziehen durch Claude; bewusst als sichere Seite hingenommen.
- Bereits eingetretene Fehlzustände in bestehenden Beständen werden nicht repariert.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
