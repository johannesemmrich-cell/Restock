# Messwerte #327 Stichwort-Index (2026-12-07)

Beleg zu AC-5, AC-6 und AC-8 der Spec `docs/specs/services/assignment-service-keyword-index.md`.

## AC-5: Zeit je Aufruf von `category(for:)`, vorher und nachher

Wegwerf-Programm (mit `swiftc` auf dem iMac gebaut), 200 Aufrufe je Zeile. „Vorher“ sind die Quelldateien aus Commit
b9089bf (lineare Suche), „nachher“ der Stand dieser Änderung.

| Name | vorher Debug (-Onone) | nachher Debug | vorher Release (-O) | nachher Release |
|---|---|---|---|---|
| ohne Treffer | 2,0005 ms | 0,0348 ms | 1,5166 ms | 0,0022 ms |
| mit Treffer | 2,1560 ms | 0,0253 ms | 1,7713 ms | 0,0035 ms |
| Umlaut zerlegt (Rückfallweg) | 3,5368 ms | 2,2896 ms | 2,0687 ms | 2,0434 ms |

- Die Vorher-Werte liegen unter den Ausgangswerten der Spec (7,0 ms Debug, 3,3 ms Release). Ob das an anderen Namen
  oder an der Rechnerlast der früheren Messung liegt, ist nicht geklärt.
- Der Rückfallweg (Namen mit Marken, Formatzeichen, Jamo oder nicht in NFC) bleibt so langsam wie bisher; das ist gewollt.
- Im Simulator (Debug, `Restock-Validate-iMac`): KI-T5 brauchte vorher 1,376 s für 1000 Namen (RED-Ausgabe
  `test-red-output.txt`), nachher läuft der ganze Testfall in 0,041 s.

## AC-8: Aufbau des Index, einmal je Prozess

Erster Zugriff auf `KeywordIndex.shared`, nachdem die Stichwortlisten schon geladen waren; Speicher ist der Zuwachs
von `phys_footprint`. Gemessen auf dem Mac, nicht im Widget-Prozess.

| | Debug (-Onone) | Release (-O) |
|---|---|---|
| Aufbauzeit | 17,52 ms | 3,46 ms |
| Speicherzuwachs | +2,59 MB (1,91 → 4,50) | +2,48 MB (1,75 → 4,23) |

Die Schätzung aus Spec und Briefing (rund 3,5 MB, Aufbau 56 ms / 5,7 ms im Prototyp) ist damit nach unten korrigiert:
rund 2,5 MB je Prozess.

## AC-6: A5-T18 auf dem Stand von #292

- Ergebnis: **grün**. `A5-T18 Messwert: 1000 Artikel, 291432 Byte, laden+make+encode 0.345 s`, Grenze 1 s. Test und
  Grenze unverändert.
- Aufbau: temporärer Worktree vom Zweig `feat-292-abschrift-senden` (9a2bb8a) plus diese Änderung. Der committete Zweig
  ist im RED-Stand und baut allein nicht (`TranscriptSender`, `TranscriptTrigger` fehlen), deshalb wurde zusätzlich der
  noch nicht committete Arbeitsstand jener Sitzung von etwa 08:40 Uhr MEZ übernommen (nur gelesen). Der Arbeitsordner
  von #292 blieb unberührt, die Wegwerf-Kopie ist entfernt.
- Weil der Test grün ist, entfiel die Messung des Rests in `ClaudeTranscript.category(of:)`.

## Testläufe

- Gesamtlauf Unit-Tests (Debug, Simulator): 953 Tests, 0 Fehlschläge, 1 übersprungen
  (`AccountLiveServiceTests.testT20`, `XCTSkip` ohne die Umgebungsvariablen des lokalen Dienstes; von dieser Änderung
  unberührt). Ausgabe: `test-run-output.txt`.
- Release-Bau Simulator: `BUILD SUCCEEDED`.
