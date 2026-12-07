---
spec_file: docs/specs/services/claude-dienst-auftraege.md
spec_sha256: f752080ced418e9f82cfe44867df6d484c948b7175bcc9ffb8907978d55ae4cf
spec_frozen_sha256: c7ee7ceca9e9e66d0a2d67df8dd3a6e660e94f32c9e40cec9a9b464c05636201
---

# PO-Briefing: feat-286-dienst-auftraege

- **Spec:** docs/specs/services/claude-dienst-auftraege.md
- **Issue:** #286
- **Erstellt:** 2026-12-07

## Was gebaut wird

Claude kann Artikel eintragen, abhaken, ändern, verschieben und zurückziehen; der Dienst hält die Aufträge für die App bereit.

## Definition of Done

Ein Auftrag von Claude wird von der App abgeholt, sein Ergebnis ist abfragbar, und unbeantwortete Aufträge kehren nach zehn Minuten zurück.

## Wie geprüft wird

Automatische Tests gegen echte Datenbank belegen jede Anforderung samt Kontentrennung; die App selbst führt noch nichts aus, das folgt später.

## Kritische Anmerkungen

- Texte und Notizen von Claude liegen beim Dienst, bis das Konto gelöscht wird; eine Löschfrist folgt erst später.
- Meldet ein Gerät nach Neuvergabe, geht sein Ergebnis verloren; ein Auftrag kann dadurch zweimal laufen.
- Umfang rund 390 Zeilen in zehn Dateien, über den üblichen Grenzen; reiner Dienstcode, offengelegt.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
