---
spec_file: docs/specs/ci/testflight-claude-bau.md
spec_sha256: f35e4a3aea596089a90c5b1eb34a7c7bdfe316c9f2db5dd053bd5155c7fdbf82
spec_frozen_sha256: becdbd7fde85cb0843d1b90d85fbcb358949ea5fcea6e1798dccede56fbd69d1
---

# PO-Briefing: feat-344-claude-testflight

- **Spec:** docs/specs/ci/testflight-claude-bau.md
- **Issue:** #344
- **Erstellt:** 2026-12-09

## Was gebaut wird

Jeder Build, auch fürs iPhone-TestFlight, enthält die eingeschaltete Claude-Verbindung; der Ablauf prüft das am fertigen Paket.

## Definition of Done

Der Archiv-Prüfschritt meldet Schalter an und Adresse grün, die Einstellungen zeigen Claude ohne Entwicklermodus, und der Probelauf von main ist grün.

## Wie geprüft wird

Automatische Tests belegen Quelle, Ablaufstruktur, Prüfschritt mit Fehlfällen und sichtbaren Claude-Abschnitt; der Probelauf von main folgt erst nach dem Merge.

## Kritische Anmerkungen

- Ursprungsauftrag verlangte „App Store bleibt aus“; jetzt trägt auch die Store-Fassung Claude, ersetzt durch PO-Entscheidung 18:05 MEZ.
- AC-11 bis 13 sind erst nach dem Merge belegbar; bis dahin ist der Ablauf am echten Archiv ungeprüft.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
