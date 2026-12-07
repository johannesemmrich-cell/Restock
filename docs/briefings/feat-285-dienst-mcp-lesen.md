---
spec_file: docs/specs/services/claude-dienst-mcp-lesen.md
spec_sha256: 75f534f620218cbaf78f5e5fc1fbbd34a462a09f2b7f48586be2e4129ae770ac
spec_frozen_sha256: 97693ba92f9763eabd0e81a5434ecf8ba1178ebc0256c81f9e5b902aaace3de7
---

# PO-Briefing: feat-285-dienst-mcp-lesen

- **Spec:** docs/specs/services/claude-dienst-mcp-lesen.md
- **Issue:** #285
- **Erstellt:** 2026-12-07

## Was gebaut wird

Claude kann deine Läden, Listen, Suchtreffer und fälligen Nachkäufe lesen, aber noch nichts eintragen.

## Definition of Done

Ein Testlauf mit zwei Konten zeigt: jedes Konto sieht nur seine Daten, jede Antwort nennt den Stand, ohne Daten kommt der Öffnen-Hinweis.

## Wie geprüft wird

Automatische Tests fahren eine Claude-Sitzung über den echten Zugang durch; die Verbindung mit dem echten claude.ai wird erst später geprüft.

## Kritische Anmerkungen

- Listen sind auf 200 Zeilen begrenzt, ohne Blättern; das hat niemand verlangt, ist aber in der Spec offengelegt.
- Die Anleitung nennt die Eintrage-Regeln schon, obwohl Eintragen erst im nächsten Schritt kommt.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
