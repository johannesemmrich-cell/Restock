---
spec_file: docs/specs/views/ki-texte-claude-chatgpt.md
spec_sha256: c7408287c7847b258a8fedfc20e63ef6bbe7793cac88629ff51e04a688ae3dd9
spec_frozen_sha256: cda0233b553a3eb2d127313269f7ad1571cbf55e0069afe37f7c5ffbd4303054
---

# PO-Briefing: feat-377-ki-texte-offen

- **Spec:** docs/specs/views/ki-texte-claude-chatgpt.md
- **Issue:** #377
- **Erstellt:** 2026-12-13

## Was gebaut wird

Der Einstellungsabschnitt nennt Claude und ChatGPT und beschreibt den Verbindungsweg allgemein, ohne Menünamen oder Abo-Hinweis.

## Definition of Done

Einstellungen zeigen hell, dunkel und in größter Schrift die neuen Texte vollständig lesbar, in Deutsch und Englisch, ohne weitere KI-Namen.

## Wie geprüft wird

Automatische Tests prüfen Wortlaut und Schlüssel beider Sprachen sowie die Anleitung; Lesbarkeit belegen Simulator-Bilder, nichts wurde auf echten Geräten geprüft.

## Kritische Anmerkungen

- Die Anleitung für die KI bleibt unverändert, da sie bereits keine KI nennt; ein neuer Test sichert das ab.
- Business-/Enterprise-Einschränkung von ChatGPT steht nicht in der App (deine Entscheidung); Nutzer ohne passendes Konto scheitern ohne Hinweis.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
