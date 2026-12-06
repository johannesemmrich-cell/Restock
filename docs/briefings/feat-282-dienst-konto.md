---
spec_file: docs/specs/services/claude-dienst-konto.md
spec_sha256: 7a73685f7d6a9f93e89041a4e33d75b6238e547d5cbe273fb3f93bb99275cede
spec_frozen_sha256: a667f77c8d734c49b3b4cce4093e2bd3d03497aa64f9b30e9c2dd5d4c0a2af6f
---

# PO-Briefing: feat-282-dienst-konto

- **Spec:** docs/specs/services/claude-dienst-konto.md
- **Issue:** #282
- **Erstellt:** 2026-12-06

## Was gebaut wird

Der Dienst lässt nur zugelassene Apple-Konten per „Mit Apple anmelden“ hinein, verwaltet Sitzungen und löscht Konten vollständig.

## Definition of Done

Nur gelistete Apple-Konten erhalten eine 90 Tage gleitende Sitzung; Abmelden und Löschen funktionieren; ohne Zugangsliste startet der Dienst nicht.

## Wie geprüft wird

Automatische Tests gegen echtes Postgres mit nachgebautem Apple; echtes Apple wird erst bei der Inbetriebnahme geprüft.

## Kritische Anmerkungen

- Zusatz: Die Tür kennt auch „offen mit Tagesgrenze“, vom Issue nicht verlangt; bleibt ungenutzt.
- Für den Testmodus-Start (AC-9) nennt die Spec keinen eigenen Test.
- Baut auf noch nicht übernommenem Vorschritt (PR #307) auf.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
