---
spec_file: docs/specs/services/claude-kontozustand.md
spec_sha256: 4844703707184cedf39dfb003a46901cfb7a6f6de92923c8eb02a7da343ced8e
spec_frozen_sha256: 22eb6e53d2df97eac4b309d2e8767a449a330a9296c46833a98e952a91b245c1
---

# PO-Briefing: feat-289-apple-anmeldung

- **Spec:** docs/specs/services/claude-kontozustand.md
- **Issue:** #289
- **Erstellt:** 2026-12-06

## Was gebaut wird

Die App kennt im Hintergrund ihren Anmeldezustand beim Claude-Dienst; sichtbar ändert sich noch nichts.

## Definition of Done

Anmelden, Abmelden und Konto löschen laufen in Tests mit Schein-Dienst durch, das Release-Paket enthält keine Testsitzung, Bestandstests bleiben grün.

## Wie geprüft wird

Automatische Tests mit Schein-Dienst prüfen Erfolg, Abbruch und Ablehnung; echte Apple-Anmeldung und echter Dienst werden nicht geprüft.

## Kritische Anmerkungen

- Abweichung: Die Fähigkeit „Mit Apple anmelden“ wird noch nicht eingetragen; der Signatur-Nachweis wandert zu Schritt B2.
- Abweichung: Testsitzung liegt nur im Speicher, daher kein Aufräum-Argument; ein Test belegt, dass nichts zurückbleibt.
- Abweisung durch den Dienst ist nicht von ungültigem Token unterscheidbar; spätere Oberfläche muss neutral formulieren.

## Freigabe-Frage

Keine – Ampel gruen.

## Ampel

Ampel: gruen
