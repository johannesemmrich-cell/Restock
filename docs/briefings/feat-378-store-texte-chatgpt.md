---
spec_file: docs/specs/fast/feat-378-store-texte-chatgpt.md
spec_sha256: 7ec32c3009e1f28a5cd199fb7b9b854632bf8af76b8e68cc510d66ebd832169f
spec_frozen_sha256: 8eb196ac7a5396e4ee6abc14f4a04c0be0467e14a15eb51007e2ed6d3411d72f
---

# PO-Briefing: feat-378-store-texte-chatgpt

- **Spec:** docs/specs/fast/feat-378-store-texte-chatgpt.md
- **Issue:** #378
- **Erstellt:** 2026-12-13

## Was gebaut wird

Store-Beschreibung, Werbetext, „Was ist neu“ und Prüfnotizen nennen neben Claude auch ChatGPT, nur im Repository vorbereitet.

## Definition of Done

Der Textprüf-Test ist lokal und in der CI grün, die Wortlaute liegen dir zur Freigabe vor, und nichts wurde in App Store Connect eingetragen.

## Wie geprüft wird

Ein Test prüft Wortlaut, beide KI-Namen und verbotene Begriffe; nicht geprüft werden unberührte Datenschutztexte und Code, das bleibt Sichtprüfung des Diffs.

## Kritische Anmerkungen

- Prüfnotizen nennen OpenAI als Datenempfänger, die Datenschutztexte bleiben unverändert (deine Entscheidung zu #379); die Aufnahme zeigt nur Claude.
- Keine Test-Automatik für „Datenschutz, Code und App Store Connect unberührt“ (AC-7); nur manuelle Sichtprüfung.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
