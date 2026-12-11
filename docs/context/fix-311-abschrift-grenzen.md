# Context: fix-311-abschrift-grenzen (Issue #311)

## Request Summary
Die Abschrift der App wird vom Dienst immer angenommen: keine doppelten Kennungen (400), nie über 256 KiB (413). Wird
gekürzt, darf Claude die Liste nicht für vollständig halten.

## Stand im heutigen Code (a61102f)
| Fall | Stand |
|---|---|
| Doppelte Artikelkennung | offen: `ClaudeTranscript.make` filtert nur nach sichtbar, zwei lokale Kopien eines geteilten Ladens tragen dieselben Artikelkennungen (`SyncCoordinator.apply` übernimmt `remote.id`) |
| Doppelte Ladenkennung | offen, nur theoretisch (`rank` fängt sie ab, `stores` nicht) |
| Größe | offen: nur die Mengengrenzen 2000/500/200/100 des Schemas, ein Artikel braucht rund 185 Byte |
| Dauerschleife | erledigt mit A5: Ablehnungs-Merker, je Vordergrundwechsel ein Versuch |
| **Neu gefunden:** Zeitpunkt vor 1970 | offen: `SharedStoreService` setzt bei fehlendem `lastModified` im geteilten Record `.distantPast`; die App übernimmt es, der Dienst weist Jahr 1 mit 400 ab |
| **Neu gefunden:** U+0000 in einem Text | offen, theoretisch; der Dienst weist ihn mit 400 ab |
| 400 wegen mehr als 15 min vorgehender Geräteuhr | bewusst bestehen geblieben (Grenze aus D3), erneuter Versuch bei jedem Vordergrundwechsel |

## Was Vertrag und Werkzeuge hergeben
- `truncated` gibt es in den Antworten von `list_items` und `search_items`, meint aber nur die 200-Zeilen-Grenze.
- Die Abschrift selbst hat kein Kennzeichen. Jeder Laden trägt aber `openCount` (heute: Zahl der Artikel *in `items`*), der
  Dienst rechnet es nicht nach und reicht es in `overview` und `list_items` durch.
- Schema verbietet unbekannte Schlüssel, Migration 003 prüft die Schlüssel ein zweites Mal.

## Related Files
| File | Relevance |
|------|-----------|
| SmartCart/Claude/ClaudeTranscript.swift | Berechnung, hier wird eindeutig gemacht und gekürzt |
| server/src/read-tools.ts, server/src/anleitung.ts | Antworten an Claude |
| docs/vertrag/claude-verbindung.md | Bedeutung von `openCount`, Kürzungsregel |
| RestockTests/ClaudeTranscriptTests.swift, server/test/mcp-read.test.ts | Tests |

Loose Ends und Healthy Habits kürzen ihre Abschrift nicht (keine Fundstelle); es gibt keine Vorlage.

## Analysis

### Type
Bug (bekannte Grenze, Pflicht vor der Öffnung)

### Technical Approach (Empfehlung)
1. **Eindeutig:** Je Kennung zählt die Kopie mit dem neuesten `lastModified` (wie der Abgleich selbst, „neueste Änderung
   gewinnt“), bei Gleichstand die offene. Läden ebenso eindeutig.
2. **Größe:** Passt die kodierte Abschrift nicht in 262144 Byte, wird in fester Rangfolge aufgefüllt: Artikel ohne Laden,
   fällige Nachkäufe, kürzlich Erledigtes (jüngste zuerst), dringende Artikel, übrige Artikel in Listenreihenfolge. Sobald
   etwas nicht passt, endet das Auffüllen. Es fehlen also immer zuerst gewöhnliche Artikel der hintersten Läden.
3. **Kennzeichen:** `openCount` nennt die wahre Zahl offener Artikel des Ladens, auch der weggelassenen. Ist sie größer als
   die Zahl seiner Artikel in `items`, ist die Abschrift gekürzt. Der Dienst macht daraus `truncated: true` und richtige
   Gesamtzahlen; die Anleitung sagt Claude, was das heißt. Kein neues Feld, kein Schema-Schritt, keine Migration.
4. Zeitpunkte auf 1970 bis 9999 geklemmt, U+0000 entfernt.
5. **Aufträge passen zur Abschrift** (Befund beim Gegenlesen, 2026-12-11): `OrderExecutor.change` nimmt heute den ersten
   Artikel mit der Kennung (`items.first`). Bei zwei Kopien kann das eine andere sein als die der Abschrift; Folge wäre
   `stale` oder, wenn die Kopie in einem deaktivierten Laden liegt, dauerhaft `missing`. Er wählt deshalb dieselbe Kopie
   nach derselben Regel. Ebenso vergleicht er den erwarteten Stand mit dem geklemmten Zeitpunkt, sonst wäre ein Artikel mit
   `.distantPast` für Claude nie änderbar.

Reihenfolge der Auslieferung ist frei: Alte App + neuer Dienst: `openCount` = Zahl in `items`, also nie `truncated`.
Neue App + alter Dienst: angenommen, Claude sieht die höhere Zahl schon in der Ladenzeile.

### Alternativen
- **Neues Feld `truncated` in der Abschrift:** deckt auch den Fall ohne einen einzigen Laden-Artikel ab, braucht aber Schema,
  Migration 007 und zwingend zuerst den Dienst. Würde die Vertragsentscheidung „Version 1, feste Schlüssel“ (#280) öffnen.
  Erst sinnvoll, wenn es je über rund 1000 Artikel *ohne Laden* gäbe.
- **Grenze im Dienst anheben:** löst doppelte Kennungen nicht und verschiebt die Grenze nur.
- **Kürzen erst nach einer 413:** zwei Sendungen statt einer, gleiches Ergebnis; verworfen.

### Scope
Dateien: 4 Code (2 App: `ClaudeTranscript.swift`, `OrderExecutor+Items.swift`; 2 Dienst: `read-tools.ts`, `anleitung.ts`),
dazu Tests und Doku. App- und Dienst-Code rund +85 Zeilen. Risiko niedrig.

### Risks
- Offene Grenze: Über rund 1000 offene Artikel *ohne Laden* werden gekürzt, ohne dass ein Laden es anzeigen kann.
- Die Anleitung an Claude hat höchstens 2048 Byte, heute rund 1750; der neue Satz muss hineinpassen.
- Rechenzeit nur im Kürzungsfall (Einträge einzeln kodieren); im Normalfall genau ein zusätzliches Kodieren.
- Ausrollen des Dienstes erst nach Rückmeldung des Leitstands.

### Open Questions
Keine.

### Umsetzungshinweise (aus der Analyse, für Spec und Umsetzung)
- `make` baut alle Einträge ungekürzt und ruft am Ende `fitted(to:)` auf dem fertigen Wert: zuerst einmal ganz kodieren, passt es,
  unverändert zurück. Sonst Grundgröße (ohne `items`, `recentlyCompleted`, `dueSoon`) und je Eintrag kodierte Größe + 1 vom
  Budget abziehen; beim ersten Eintrag, der nicht passt, Budget auf 0 (auch alle späteren Ränge entfallen, damit `openCount`
  es immer verrät). Reihenfolge in `items` bleibt die Listenreihenfolge. Die Mengengrenze 2000 ist durch die Größe immer eingehalten
  (2000 × 185 Byte > 262144), `prefix(2000)` (kürzt heute Artikel ohne Laden zuerst und still) entfällt.
- Der `TranscriptSender` ersetzt `generatedAt`; die Länge ist konstant (20 Zeichen), die Größe bleibt gleich.
- Dienst: fehlend = Summe über Läden von max(0, `openCount` − Artikel des Ladens in `items`). `overview`: `openTotal` plus fehlend,
  neu `truncated`; `list_items`: `total` plus fehlend im gewählten Umfang, `truncated`; `completedTruncated` ebenfalls wahr, wenn
  irgendwo etwas fehlt; `search_items`: `truncated`/`completedTruncated` wahr, wenn irgendwo etwas fehlt (Gesamtzahl unbekannt);
  `due_soon`: `truncated`. Anleitung: ein Satz, heute 1748 von 2048 Byte. Exakte `deepEqual` in `mcp-read.test.ts` AC-6 anpassen.
- Offene Grenze: Gibt es ausschließlich Artikel ohne Laden (über rund 1000), fehlt das Kennzeichen. Geräteuhr mehr als 15 min vor
  bleibt 400. (Der Auftrags-Ausführer wählt seit Punkt 5 dieselbe Kopie wie die Abschrift und vergleicht den geklemmten Zeitpunkt.)
- Dieselbe Auswahlregel für Abschrift und Ausführer als eine gemeinsame Funktion: unter den Kopien in aktivem oder ohne Laden die mit
  dem neuesten `lastModified`, bei Gleichstand die offene, dann die im vordersten Laden. Sonst `missing`.
- `list_items` mit `withoutStore: true` und `search_items`: Anzahl des Fehlenden unbekannt, also nur `truncated` wahr, `total` bleibt.
- Vertragsstellen: `openCount` (Zeile 49), „Höchstens 256 KiB“ (45), „Die Mengengrenze von 2000 …“ (210), Tabelle „nichts wird gekürzt“
  (231), Lesewerkzeuge (521 bis 533). Specs: `claude-abschrift.md`, Known Limitations in `claude-abschrift-senden.md`,
  `claude-dienst-abschrift.md`, `claude-oeffnung.md` (216), `claude-dienst-mcp-lesen.md`; `docs/context/projektwissen.md`.

### Auftrag des Leitstands (gilt für #311 und danach #310)
#310 erst nach Auslieferung von #311, eigener Worktree ab dem aktuellen Hauptstand. #310: Die Tür steht heute auf offen. Klären, wie ein
einzelnes Konto gesperrt wird (App-Sitzung und Claude-Token) und was mit bestehenden Sitzungen passiert, wenn die Tür wieder auf eine
Liste gestellt wird; zuerst nachsehen, wie Loose Ends und Healthy Habits es lösen; ist die ehrliche Antwort kleiner als das Issue, das
Kleinere umsetzen und am Issue begründen. Nichts auf Hennings Geräten, kein Upload, nichts in App Store Connect, keine sichtbaren
App-Änderungen. Ausrollen des Dienstes (#310 und der Dienst-Teil von #311) erst nach Rückmeldung des Leitstands; die Tür bleibt, wie
sie ist. Schwere Läufe nur mit /tmp/heavy-build.lock und /tmp/loose-ends-testlauf.lock (per mkdir, fremde nie anfassen). Vor dem
Hochladen alle Strukturtests aus „Strukturtests (Python)“ lokal. Erst mergen, wenn alle Jobs am aktuellen Commit sichtbar und grün
sind; abgebrochen ohne Schritte = neu anstoßen, rot = erst Log lesen. Freigaben tippt Henning selbst; technische Fragen entscheidet
die Sitzung. Jedes Ergebnis oder Hindernis in zwei Sätzen an den Leitstand: `herdr agent prompt w2A:p1 "…"`. Nach dem letzten Issue
Worktree wegräumen und den eigenen Arbeitsbereich mit `herdr workspace close` schließen. Jede Nachfolgesitzung schließt die Vorgängerin.

**Nachtrag für jede Übergabe (2026-12-11):** Beides (#311, #310) muss vor dem Einreichen von 1.1 fertig sein. Die Nachfolgerin liest zuerst
diesen Abschnitt, schließt ihre Vorgängerin mit `herdr workspace close`, sobald diese ruht, und gibt den Nachtrag weiter. Die Spec ist am
2026-12-11 automatisch freigegeben (Ampel grün), nicht von Henning getippt.

### Stand nach den roten Tests (2026-12-11, für die Umsetzung)
- Tests, Live-Test, `scripts/run-claude-limits-live.sh` und die Vergleichsdatei `RestockTests/Fixtures/abschrift-vor-311.json` (aus dem
  alten Code, nie nachziehen) sind committet; roter Beleg `docs/artifacts/fix-311-abschrift-grenzen/test-red-output.txt`.
- Der Vorher-Beleg zu #311-T15 und der Wächter T3 laufen abgekoppelt auf einer Kopie des alten Codes und warten auf die Sperren:
  Ausgabe `/private/tmp/claude-501/-Users-hem-Developer-Restock--claude-worktrees-fix-311-abschrift-grenzen/38d3e3f5-d46c-48cf-bf7c-a70f20dab992/scratchpad/alt-ausgabe.txt`. Danach Protokoll aus `/private/tmp/claude-501/-Users-hem-Developer-Restock--claude-worktrees-fix-311-abschrift-grenzen/38d3e3f5-d46c-48cf-bf7c-a70f20dab992/scratchpad/live-red/lauf-protokoll.txt` nach
  `docs/artifacts/fix-311-abschrift-grenzen/durchlauf-vorher/` kopieren (erwartet: 400 bzw. 413, FAILED=1; T3 grün) und die Kopie mit
  `git worktree remove --force /private/tmp/claude-501/-Users-hem-Developer-Restock--claude-worktrees-fix-311-abschrift-grenzen/38d3e3f5-d46c-48cf-bf7c-a70f20dab992/scratchpad/alt` entfernen.
- Einzelne Swift-Tests mit Sperren: `/private/tmp/claude-501/-Users-hem-Developer-Restock--claude-worktrees-fix-311-abschrift-grenzen/38d3e3f5-d46c-48cf-bf7c-a70f20dab992/scratchpad/run311.sh <Logdatei> -only-testing:RestockTests/…` (als Hintergrundlauf).

### Stand nach der Umsetzung (2026-12-11, 17:05 MEZ, für `/60-validate`)
- Umsetzung, Doku (Vertrag, Specs, `CLAUDE.md`) und Belege sind committet. Zieltests, Dienst-Tests (457), volle Unit-Suite (1202, 0 Fehlschläge),
  Strukturtests grün; Gegenprüfung VERIFIED mit zwei Hinweisen LOW (gekürzt ohne offenen Laden-Artikel bleibt ohne Kennzeichen, steht im
  Vertrag; Kopie in einem Laden jenseits Platz 100). Durchlauf vorher/nachher: `docs/artifacts/fix-311-abschrift-grenzen/durchlauf-vorher/` und `durchlauf/`.
- Das Qualitätstor war zweimal rot (Wartezeit auf die Sperren; veraltete Erwartung in A5-T18), Henning hat `override` geschrieben.
- Wegen der belegten Sperren das Qualitätstor mit `--timeout 14400` starten. Einzelne Swift-Tests: `run311.sh` (Pfad siehe oben).
- Offen: Abschlusskommentare mit Durchlauf-Beleg an #311 und #279, Meldung an den Leitstand (w2A:p1), Ausrollen des Dienstes erst nach dessen Rückmeldung.
