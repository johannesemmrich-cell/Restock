---
spec_file: docs/specs/fast/fix-346-abgleich-erledigt.md
spec_sha256: 6b6ddfa8ded2a677a53d22806d410ad0b633bc1d7e356e907369ae2dd5169d85
spec_frozen_sha256: ad329d59e2458feda52fe63e76b0850bea29330a315d7db01af7979324cda2d5
---

# PO-Briefing: fix-346-abgleich-erledigt

- **Spec:** docs/specs/fast/fix-346-abgleich-erledigt.md
- **Issue:** #346
- **Erstellt:** 2026-12-11

## Was gebaut wird

Von anderen Mitgliedern geteilter Läden abgehakte Artikel erscheinen für Claude unter „kürzlich erledigt“ und lassen sich wieder öffnen.

## Definition of Done

Ein von einem anderen Mitglied abgehakter Artikel steht in Claudes Abschrift, lässt sich wieder öffnen, und die App zeigt nichts Neues.

## Wie geprüft wird

Automatische Tests prüfen die Kette vom Abgleich über die Abschrift bis zum Wiederöffnen; echte iCloud-Konten und Geräte bleiben ungeprüft.

## Kritische Anmerkungen

- Wird ein fremd abgehakter Artikel nachträglich bearbeitet, gilt der Bearbeitungszeitpunkt als Abhakzeit; die Sieben-Tage-Grenze verschiebt sich dann.
- Öffnen und erneutes Abhaken zwischen zwei Abgleichen bleibt unerkannt; ein älteres eigenes Datum bleibt stehen.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
