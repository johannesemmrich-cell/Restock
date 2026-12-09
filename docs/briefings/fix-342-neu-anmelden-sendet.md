---
spec_file: docs/specs/services/claude-abschrift-neue-sitzung.md
spec_sha256: b256894f91e2477713fd95a597dfd77a7333491751840b1eac2c9b30c6466ed1
spec_frozen_sha256: 340ef99717b1f3f261038c47b7f7dc84c44e12ae32475324c3d5b0762c9c6ec6
---

# PO-Briefing: fix-342-neu-anmelden-sendet

- **Spec:** docs/specs/services/claude-abschrift-neue-sitzung.md
- **Issue:** #342
- **Erstellt:** 2026-12-09

## Was gebaut wird

Nach Konto löschen oder abgelaufener Sitzung und neuer Anmeldung sendet die App ihre Abschrift wieder, auch bei unveränderter Liste.

## Definition of Done

Im Simulator liegt nach Konto löschen bzw. abgelaufener Sitzung und neuer Anmeldung die Abschrift im lokalen Dienst, ohne Listenänderung.

## Wie geprüft wird

Automatische Tests und ein Simulator-Lauf gegen den lokalen Dienst belegen das; die Anmeldung bei Apple selbst wird dort nur ersetzt, nicht geprüft.

## Kritische Anmerkungen

- Gesendet wird erst beim nächsten Auslöser (z. B. Vordergrund), nicht direkt bei der Anmeldung; Claude kann kurz noch "missing" sehen.
- Gelöst über Sitzungszähler statt Merker-Leeren wie im Ticket vorgeschlagen; Wirkung gleich, Ticketziel erfüllt.
- Vertrags-, Spec- und Projektwissen-Ergänzung (AC-7) hat keinen automatischen Test, nur Sichtprüfung.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
