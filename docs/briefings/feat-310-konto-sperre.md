---
spec_file: docs/specs/services/claude-dienst-kontosperre.md
spec_sha256: 6e5156d08099c85c01b20fb3c5f0b4d91ce23986483e82c20ed3a2eac47fe9dd
spec_frozen_sha256: b1fabaf8f6e240e4f8e6914e4552cae9b8587f2194ffa25af31acd8d5e405027
---

# PO-Briefing: feat-310-konto-sperre

- **Spec:** docs/specs/services/claude-dienst-kontosperre.md
- **Issue:** #310
- **Erstellt:** 2026-12-11

## Was gebaut wird

Der Betreiber kann ein einzelnes Konto sperren und freigeben; App und Claude verlieren sofort den Zugang, Abmelden und Löschen bleiben.

## Definition of Done

Ein gesperrtes Konto bekommt in App und Claude keine Daten mehr, kann sich abmelden und löschen, und nach Freigabe geht alles weiter.

## Wie geprüft wird

Automatische Tests gegen echte Datenbank und Dienst sowie ein Simulator-Durchlauf; die echte Claude-Verbindung und Hennings Geräte werden nicht geprüft.

## Kritische Anmerkungen

- Abweichung vom Issue: gesperrte Konten bekommen 403 statt 401, sonst verlöre die App die Sitzung und das Löschen; deckt der Nachtrag.
- Löscht ein gesperrter Nutzer sein Konto, ist die Sperre weg und er kann sich bei offener Tür neu anmelden.
- Bei einer Liste statt offener Tür bleiben bestehende Sitzungen gültig, bis der Betreiber sie per Befehl sperrt.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
