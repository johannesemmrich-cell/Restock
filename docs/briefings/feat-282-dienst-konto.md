# PO-Briefing: feat-282-dienst-konto

- **Spec:** docs/specs/services/claude-dienst-konto.md
- **Issue:** #282
- **Erstellt:** 2026-12-06

## Was gebaut wird

Die App kann sich per „Mit Apple anmelden“ beim Dienst anmelden, abmelden und ihr Konto löschen; nur zugelassene Konten kommen hinein.

## Definition of Done

Anmeldung, Abmelden und Löschen funktionieren gegen eine echte Datenbank mit nachgebildetem Apple, und der Dienst startet nur mit gesetzter Zugangsliste.

## Wie geprüft wird

Automatische Tests gegen echte Datenbank und Schein-Apple; echtes Apple wird nicht geprüft, das geschieht erst bei der Inbetriebnahme.

## Kritische Anmerkungen

- Zusatz: Neben der Liste gibt es eine „offen mit Tagesgrenze“-Tür (`*`), die das Issue nicht verlangt und der Epic erst später vorsieht.
- Echte Apple-Anbindung bleibt ungeprüft; ein Fehler dort zeigt sich erst bei der Inbetriebnahme.

## Freigabe-Frage

Soll die Tür-Form „offen mit Tagesgrenze“ schon jetzt mitgebaut werden, oder nur die Zugangsliste, wie im Issue verlangt?

## Ampel

Ampel: rot
