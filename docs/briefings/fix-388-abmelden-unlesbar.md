---
spec_file: docs/specs/services/claude-abmelden-unlesbar.md
spec_sha256: 4880808a9bdd56a4b9d65165eba802f6d649483292eaeb27f2a269ffc98b3faa
spec_frozen_sha256: 3f91e5255296f29d7358eb6e3633e2a225b0cc9f3f44e634715720950dfe52a7
---

# PO-Briefing: fix-388-abmelden-unlesbar

- **Spec:** docs/specs/services/claude-abmelden-unlesbar.md
- **Issue:** #388
- **Erstellt:** 2026-12-16

## Was gebaut wird

Abmelden und Konto löschen werden bei defekter Sitzungsablage nie mehr still zurückgenommen, sondern gelingen oder melden ehrlich ihr Scheitern.

## Definition of Done

Bei Ablagefehler ist der Nutzer wirklich abgemeldet oder bleibt angemeldet mit dem freigegebenen Hinweis, und der Neustart zeigt denselben Zustand.

## Wie geprüft wird

Automatische Tests samt Neustart und echtem Schlüsselbund belegen das; das Aussehen der Hinweise prüft nur ein manueller Simulator-Durchlauf.

## Kritische Anmerkungen

- Ausnahme von „nie wieder angemeldet“: Kontolöschen erfolgreich, Ablage nicht leerbar, dann zeigt der Neustart angemeldet, bis ein Request 401 erhält.
- Kontolöschen ist zusätzlich zum Abmelden behoben; im Issue nicht verlangt, aber mit eigenem Text von dir freigegeben.
- Bei nicht lesbarem Token erfährt der Dienst vom Abmelden nichts; die Gerätezeile bleibt bis zum täglichen Aufräumen.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
