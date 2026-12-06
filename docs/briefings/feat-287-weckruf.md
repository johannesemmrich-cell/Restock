---
spec_file: docs/specs/services/claude-dienst-weckruf.md
spec_sha256: 6735e803ed919f75bd76dd183624e091a44adc90e7635ba036e8e4420721ffec
spec_frozen_sha256: f9060739b8d56ee4e78d79359b4612a7c844e4023e575fe875e952cc53ad6fd8
---

# PO-Briefing: feat-287-weckruf

- **Spec:** docs/specs/services/claude-dienst-weckruf.md
- **Issue:** #287
- **Erstellt:** 2026-12-06

## Was gebaut wird

Der Dienst kann die App im Hintergrund per stiller Mitteilung wecken, damit neue Aufträge ohne Öffnen ankommen, sofern iOS es zulässt.

## Definition of Done

Geräte lassen sich registrieren, ungültige werden entfernt, pro Gerät geht höchstens alle 15 Minuten ein Weckruf hinaus, und ohne Apple-Schlüssel läuft der Dienst weiter.

## Wie geprüft wird

Automatische Tests gegen einen Schein-Empfänger belegen alle Kriterien; ob Apple tatsächlich zustellt und iOS die App weckt, bleibt bis zum Gerätetest offen.

## Kritische Anmerkungen

- Echte Zustellung ungeprüft, im Issue als offene Grenze vorgesehen; ohne Weckruf holt die App weiter beim Öffnen ab.
- Der Weckruf wird erst wirksam, wenn der spätere Schritt „Auftrag anlegen“ ihn aufruft; bis dahin sendet der Dienst nie.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
