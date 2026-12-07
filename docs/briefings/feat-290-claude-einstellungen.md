---
spec_file: docs/specs/views/claude-einstellungen.md
spec_sha256: 5a1185f89e89b90fc867ac600d1d16fd1b33da0be68f17d96e7a9a4cf83937d4
spec_frozen_sha256: 59b20a280125f0dc0e38340c9743e59ee2e82cecb499a4da6019377fb1fc05e9
---

# PO-Briefing: feat-290-claude-einstellungen

- **Spec:** docs/specs/views/claude-einstellungen.md
- **Issue:** #290
- **Erstellt:** 2026-12-07

## Was gebaut wird

In den Einstellungen gibt es einen Abschnitt „Claude“ zum Anmelden mit Apple, Abmelden und Konto löschen.

## Definition of Done

Der Abschnitt erscheint in den Einstellungen, zeigt je Zustand die richtigen Texte auf Deutsch und Englisch und lässt sich abmelden und löschen.

## Wie geprüft wird

Automatische Tests prüfen Zustände, Texte und größte Schrift; ein Durchlauf gegen den Testdienst im Simulator belegt Abmelden und Löschen, aber keine echte Apple-Anmeldung.

## Kritische Anmerkungen

- Echte Apple-Anmeldung funktioniert erst nach einem späteren Schritt (Apple-Freigabe); in TestFlight endet der Knopf vorerst mit „nicht verbunden“.
- „Letzter Abgleich“ zeigt vorerst immer „noch keiner“, bis das Senden der Listen gebaut ist.
- Sichtbarkeit ohne Entwicklermodus ersetzt bewusst das ursprüngliche Kriterium; vom PO so entschieden.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
