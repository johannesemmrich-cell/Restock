# PO-Briefing: feat-298-datenschutz-claude

- **Spec:** docs/specs/views/datenschutz-claude-verbindung.md
- **Issue:** #298
- **Erstellt:** 2026-12-09

## Was gebaut wird

Datenschutzerklärung, Manifest und Store-Angaben nennen ehrlich, dass die freiwillige Claude-Verbindung Daten auf unserem Server in Deutschland speichert.

## Definition of Done

Die Datenschutzerklärung in der App zeigt den neuen Claude-Abschnitt, ohne "ausschließlich lokal", und die Fragebogen-Liste sowie der Seitentext stehen am Issue.

## Wie geprüft wird

Automatische Tests prüfen Wortlaut, Manifest, Stand-Datum und Wortgleichheit mit der Datenschutzseite; ob der Text rechtlich stimmt, prüft kein Test.

## Kritische Anmerkungen

- Offen: Wer ist Verantwortlicher (Johannes Emmrich oder HENEMM GmbH)? Hetzner-Vertrag deckt Restock nicht; Rechtsfrage, Wortlaut hängt davon ab.
- Aufträge bleiben bis zur Kontolöschung gespeichert, nicht nur bis zum Trennen der Verbindung; Abweichung vom Hinweis, aber benannt.

## Freigabe-Frage

Wer soll in der Datenschutzerklärung als Verantwortlicher stehen: Johannes Emmrich, die HENEMM GmbH, oder vorerst offen lassen?

## Ampel

Ampel: rot
