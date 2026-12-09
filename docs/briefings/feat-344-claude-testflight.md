---
spec_file: docs/specs/ci/testflight-claude-bau.md
spec_sha256: 69cc2fb57a633c68718cb3ecac2ae7fee49532fcc75503bfbed739c8790c4550
spec_frozen_sha256: 5e000878bf88ec2ed2ddd02891788c1de1dd403443c2ccaf308f0dc5f6e395cb
---

# PO-Briefing: feat-344-claude-testflight

- **Spec:** docs/specs/ci/testflight-claude-bau.md
- **Issue:** #344
- **Erstellt:** 2026-12-09

## Was gebaut wird

Der TestFlight-Ablauf bekommt eine Option, die für Testbauten die Claude-Verbindung samt Dienstadresse einschaltet, sonst bleibt sie aus.

## Definition of Done

Zwei Probeläufe ohne Upload (mit und ohne Option) sind grün, und das fertige Paket zeigt jeweils den gewählten Zustand.

## Wie geprüft wird

Automatische Tests prüfen Ablaufstruktur und Prüflogik an Beispieldaten; die echten Pakete und die Textänderung in #297 prüft nur eine manuelle Abnahme.

## Kritische Anmerkungen

- Keine Store-Sperre, wie von dir entschieden: Ein Claude-Bau könnte versehentlich eingereicht werden, nichts im Ablauf verhindert das.
- Doku-Abschnitt, Diff-Umfang und #297-Text haben keinen automatischen Test, nur Sichtprüfung.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
