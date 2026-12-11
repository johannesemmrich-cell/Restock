---
spec_file: docs/specs/fast/fix-345-einheit-schreibweise.md
spec_sha256: 5b651dc38c0d52d76bd6bfc25be487dce502deee9b91cc34445dfd8b64eb035b
spec_frozen_sha256: 3c3917de86047c8a68304dd8a800656d165595302410e9f003d301a8d3e37f5a
---

# PO-Briefing: fix-345-einheit-schreibweise

- **Spec:** docs/specs/fast/fix-345-einheit-schreibweise.md
- **Issue:** #345
- **Erstellt:** 2026-12-11

## Was gebaut wird

Einheiten, die Claude ändert, behalten ihre Schreibweise wie bei der Schnell-Eingabe, und gleiche Einheit zählt nicht als Änderung.

## Definition of Done

Ein Auftrag mit derselben Einheit in anderer Schreibweise wird als ungültig abgelehnt, und neue Einheiten erscheinen in der Liste wie eingegeben.

## Wie geprüft wird

Automatische Tests belegen alle vier Kriterien; auf deinem iPhone wird nichts geprüft, laut Spec.

## Kritische Anmerkungen

- Zusatz zum Ticket: Maßkürzel wie kg, g, ml werden immer klein gespeichert, weil die Zeile sonst „g“ nicht erkennt.
- Bekannte Grenze: Ein Altbestand „KG“ lässt sich per Auftrag „kg“ nicht vereinheitlichen.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
