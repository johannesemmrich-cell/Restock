---
spec_file: docs/specs/services/claude-abschrift-senden.md
spec_sha256: aa0459eab4e38db7c3d0767f191fed50a9dcb8cafa06e5cf186763785eaa145f
spec_frozen_sha256: 0e18171420d39a82b516757797a541dcc07a1e2312ddf16951ca9892afe631e5
---

# PO-Briefing: feat-292-abschrift-senden

- **Spec:** docs/specs/services/claude-abschrift-senden.md
- **Issue:** #292
- **Erstellt:** 2026-12-07

## Was gebaut wird

Die App legt die Einkaufsliste von selbst beim Dienst ab, sobald sich etwas ändert.

## Definition of Done

Ein in der App angelegter Artikel erscheint nach wenigen Sekunden im lokalen Dienst; ohne Anmeldung oder Schalter fließen keine Daten.

## Wie geprüft wird

Automatische Tests prüfen Auslöser, Fehlerfälle und Sperren, dazu ein Simulator-Durchlauf; echte Anmeldung, echten Dienst und Hennings Geräte prüfen sie nicht.

## Kritische Anmerkungen

- Trotz Ihrer Entscheidung sendet TestFlight nach diesem Schritt noch nichts: Schalter bleibt aus, Dienst-Adresse und Anmeldung fehlen bis später.
- Listen ab etwa 1000 Artikeln werden nicht abgelegt; Lösung steht aus (eigenes Ticket, vor der Öffnung Pflicht).
- Start und Vordergrundwechsel senden sofort statt entprellt; nur Speichern und Import warten zwei Sekunden.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
