---
spec_file: docs/specs/services/claude-dienst-konto.md
spec_sha256: 5cb40936cc39b034d9cd13d0b511b4eeb5d39b109800b296ffb8f537d2af7729
spec_frozen_sha256: ac3a6a59a88881587f7b174ca17d0ce338b90d5113e037ee35a908392375e84f
---

# PO-Briefing: feat-282-dienst-konto

- **Spec:** docs/specs/services/claude-dienst-konto.md
- **Issue:** #282
- **Erstellt:** 2026-12-06

## Was gebaut wird

Der Dienst lässt nur zugelassene Apple-Konten per „Mit Apple anmelden“ ein und kann Sitzungen beenden und Konten komplett löschen.

## Definition of Done

Alle Dienst-Tests laufen grün gegen echtes Postgres, Anmelden, Abmelden und Löschen verhalten sich wie beschrieben, und der Dienst startet ohne Zulassungsliste nicht.

## Wie geprüft wird

Automatische Tests mit einem Schein-Apple; echtes Apple, echte Schlüssel und der Betrieb auf einem Server sind damit nicht geprüft.

## Kritische Anmerkungen

- Das Ticket nennt eine Tür mit Tagesgrenze; die Spec baut nur die feste Liste, die offene Form kommt erst mit der Öffnung.
- Die Spec baut auf einem noch nicht übernommenen Vorgänger-Schritt auf und kann erst danach eingereicht werden.
- AC-9 (Testmodus startet) wird nur im Validierungslauf belegt, nicht durch einen dauerhaften Test.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
