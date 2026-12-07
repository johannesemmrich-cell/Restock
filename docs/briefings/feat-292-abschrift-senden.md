# PO-Briefing: feat-292-abschrift-senden

- **Spec:** docs/specs/services/claude-abschrift-senden.md
- **Issue:** #292
- **Erstellt:** 2026-12-07

## Was gebaut wird

Die App legt die Einkaufsliste von selbst beim Dienst ab, sobald sich etwas ändert.

## Definition of Done

Ein in der App angelegter Artikel erscheint nach 15 bis 17 Sekunden im lokalen Dienst; ohne Anmeldung oder Schalter fließen keine Daten.

## Wie geprüft wird

Automatische Tests prüfen Auslöser, Fehlerfälle und Sperren, dazu ein Simulator-Durchlauf; echte Anmeldung, echten Dienst und Hennings Geräte prüfen sie nicht.

## Kritische Anmerkungen

- Trotz Ihrer Entscheidung sendet TestFlight nach diesem Schritt noch nichts: Schalter aus, Dienst-Adresse und Anmeldung fehlen.
- Neue Artikel erscheinen erst nach 15 bis 17 Sekunden beim Dienst statt nach etwa 3; schneller bräuchte eine eigene Änderung.
- Listen ab etwa 1000 Artikeln werden nicht abgelegt; Lösung folgt in eigenem Ticket, vor Öffnung Pflicht.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
