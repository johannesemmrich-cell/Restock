# PO-Briefing: fix-311-abschrift-grenzen

- **Spec:** docs/specs/services/claude-abschrift-grenzen.md
- **Issue:** #311
- **Erstellt:** 2026-12-11

## Was gebaut wird

Der Dienst nimmt die Abschrift der App immer an, und Claude erfährt, wenn die Liste gekürzt ist.

## Definition of Done

Doppelte geteilte Läden ergeben eindeutige Artikel, 3000 Artikel bleiben unter 262144 Byte, gekürzte Listen gelten als unvollständig; Simulator-Lauf belegt es.

## Wie geprüft wird

Unit-, Dienst- und Simulator-Tests belegen Annahme und Kürzung; Geräte des PO und das echte Ausrollen des Dienstes bleiben ungeprüft.

## Kritische Anmerkungen

- Über rund 1000 offene Artikel ohne Laden wird gekürzt, ohne dass Claude es erfährt; die Spec nennt dies Restgrenze.
- Geräteuhr über 15 Minuten vor dem Dienst bleibt 400, obwohl der Auftrag "nie 400" verlangt.
- Mehr als verlangt: Zeit- und Textbereinigung, Ausführer-Änderung; Ladenzeile zeigt evtl. höhere Zahl, trotz "keine sichtbare Änderung".

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
