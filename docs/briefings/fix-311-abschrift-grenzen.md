---
spec_file: docs/specs/services/claude-abschrift-grenzen.md
spec_sha256: 392f5788fbf9dc7e88bc3f76589c5ba5024b2a760a43d70c9c3cdf3903500d3e
spec_frozen_sha256: d631af20a7197ef85214fb584ce839d557d146111e240a94c16e1aaeaee45efe
---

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
