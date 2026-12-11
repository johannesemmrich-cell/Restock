---
entity_id: claude-abschrift-grenzen
type: bugfix
created: 2026-12-11
updated: 2026-12-11
status: draft
workflow: fix-311-abschrift-grenzen
tags: [bugfix, claude-verbindung, abschrift, grenzen, truncated, openCount, issue-311, epic-279]
---

# Claude-Verbindung: Die Abschrift scheitert nicht an doppelten Kennungen oder Größe und sagt, wenn sie gekürzt ist (Issue #311)

## Approval

- [ ] Approved

Kein PO-Entwurf nötig: nichts Sichtbares ändert sich (kein Screen, kein Text in der App). Quelle aller Festlegungen:
`docs/context/fix-311-abschrift-grenzen.md` (entschieden, hier nur ausformuliert). Bindend ist der Vertrag
`docs/vertrag/claude-verbindung.md` (Abschnitte „Was das Gerät verlässt“, Dienst-Prüfung, Lesewerkzeuge); er wird nur ergänzt.
Nichts wird auf Hennings Geräten geprüft, Simulator und Rechner sind frei. Issue #311 (Epic #279), Art: Bugfix.

## Purpose

Der Dienst weist heute Abschriften ab, die die App selbst berechnet hat: mit 400 bei doppelter Artikelkennung (zwei lokale Kopien eines
geteilten Ladens tragen dieselben Kennungen), bei einem Zeitpunkt vor 1970 (`.distantPast` aus dem geteilten Record) oder bei U+0000 im
Text, und mit 413 über 256 KiB (ab rund 1000 bis 1400 Artikeln). Danach sieht Claude gar keinen Stand mehr. Neu rechnet die App eindeutig,
klemmt und kürzt in fester Rangfolge, sodass der Dienst sie aus keinem dieser Gründe mehr abweist, und der Dienst meldet Claude über `openCount`, `truncated` und
höhere Gesamtzahlen, dass die Liste unvollständig ist. Der Auftrags-Ausführer wählt dieselbe Kopie wie die Abschrift. Grenzen der
Zusage: Gibt es über rund 1000 offene Artikel nur *ohne Laden*, kann kein Laden die Kürzung anzeigen; eine Geräteuhr mehr als 15 Minuten
vor dem Dienst bleibt 400; zwei Kopien eines geteilten Ladens erscheinen weiter als zwei Läden (siehe „Offene Grenzen“).

## Source

- **File:** `SmartCart/Claude/ClaudeTranscript.swift`
- **Identifier:** `ClaudeTranscript.make` (Auswahl, Klemmen, Kennzeichen) und neu `fitted(to:)` (Kürzen)

Wurzel: `make` filtert nur nach „sichtbar“ (Z. 79 bis 81), nimmt `prefix(2000)` still (Z. 86) und kennt keine Größe; `openCount` zählt nur
`items` (Z. 105). `OrderExecutor+Items.swift:14` nimmt `items.first` mit der Kennung und vergleicht den Stand ungeklemmt (Z. 16).
`server/src/read-tools.ts` rechnet `openTotal`, `total` aus der Länge von `items` (Z. 43, 35).

**Bezeichnung der Tests:** `#311-T1` bis `#311-T15`; Swift-Funktionen `test311T<n>_…`.

## Dependencies

| Entität | Art | Zweck |
|---|---|---|
| `ClaudeTranscript.make` / `encode` (#291) | geändert | eindeutige Auswahl, Klemmen, Kürzen auf 262144 Byte |
| Gemeinsame Auswahlfunktion (neu, in `ClaudeTranscript.swift`) | neu | eine Regel für Abschrift und Ausführer |
| `OrderExecutor.change` (A7, `OrderExecutor+Items.swift`) | geändert | gleiche Kopie, geklemmter `expectedLastModified` |
| `read-tools.ts` (D5), `anleitung.ts` (D5/D6) | geändert | fehlende Zahl aus `openCount`, `truncated`, ein Satz |
| `TranscriptSender` (A5) | nutzt unverändert | ersetzt `generatedAt` (gleich lang), Ablehnungs-Merker bleibt |
| Dienst-Annahme (D3), Schema `contracts/claude/` | Gegenstelle, unverändert | Schema verbietet unbekannte Schlüssel (Migration 003 prüft sie nochmals), deshalb kein neues Feld |
| `server/scripts/dev-up.sh`, `scripts/run-claude-resignin-live.sh` | Muster des Durchlaufs | Live-Test #311-T15 |
| Vertrag, Specs `claude-abschrift.md`, `claude-abschrift-senden.md`, `claude-dienst-abschrift.md`, `claude-oeffnung.md`, `claude-dienst-mcp-lesen.md`, `docs/context/projektwissen.md` | Doku | Bedeutung von `openCount`, Kürzungsregel |

## Lösung

1. **Eindeutig.** Eine Funktion wählt unter den Kopien einer Kennung, die in einem aktiven oder in keinem Laden liegen, die mit dem
   neuesten `lastModified`; bei Gleichstand die offene, dann die im vordersten Laden. Sie gilt über `items` und `recentlyCompleted`
   zusammen und läuft vor dem 7-Tage-Filter (die neuere Kopie verdrängt die ältere, gleich welche von beiden offen oder erledigt ist). Läden: je
   Kennung der vorderste. Der Ausführer ruft dieselbe Funktion; gibt sie nichts zurück, meldet er `missing`.
2. **Größe** (≤ 262144 Byte kodiert). Normalfall: einmal ganz kodieren, passt es, bleibt der Wert unverändert und vollständig, Byte
   für Byte wie heute. Sonst wird nach Abzug der Grundgröße (ohne `items`, `recentlyCompleted`, `dueSoon`) in dieser Rangfolge
   aufgefüllt: Artikel ohne Laden, fällige Nachkäufe, kürzlich Erledigtes (jüngste zuerst), dringende Artikel, übrige Artikel in
   Listenreihenfolge. Je Eintrag zählt seine kodierte Größe plus 1. Beim ersten Eintrag, der nicht passt, endet alles Weitere (auch
   spätere Ränge), damit `openCount` die Lücke immer verrät. Die Reihenfolge in den Listen bleibt. `prefix(2000)` entfällt (2000 Artikel
   à rund 185 Byte überschreiten die Größe immer).
3. **Kennzeichen.** `openCount` ist die wahre Zahl offener (eindeutiger) Artikel des Ladens, auch der weggelassenen. Kein neues Feld, kein
   Schema-Schritt, keine Migration.
4. **Dienst.** Fehlend je Laden = max(0, `openCount` − Artikel des Ladens in `items`); alte App: nie fehlend.

   | Werkzeug | Fehlt etwas | Fehlt nichts |
   |---|---|---|
   | `overview` | `openTotal` inklusive Fehlender, neu `truncated: true` | alle Werte wie bisher, `truncated: false` |
   | `list_items` (ein Laden, alle) | `total` inklusive Fehlender, `truncated: true`; `completedTruncated: true` | wie bisher (200-Zeilen-Grenze) |
   | `list_items` mit `withoutStore: true`, `search_items` | `total` bleibt die gefundene Zahl; `truncated` und `completedTruncated` wahr, sobald irgendwo etwas fehlt (Zahl unbekannt, im Zweifel „unvollständig“) | wie bisher |
   | `due_soon` | neu `truncated: true` | `truncated: false` |

5. **Anleitung.** Ein Satz sagt: `truncated` oder ein höheres `openCount`/`total` heißt, die Liste ist unvollständig; nie als vollständig
   ausgeben. Gesamt höchstens 2048 Byte UTF-8 (heute 1748).
6. **Zeitpunkte und Text.** Alle Zeitfelder (`generatedAt`, `lastModified`, `completedAt`, `dueSince`) auf 1970 bis 9999 geklemmt, U+0000
   aus allen Texten entfernt. Der Ausführer vergleicht `expectedLastModified` mit demselben geklemmten Zeitpunkt (sonst wäre ein
   `.distantPast`-Artikel nie änderbar).

## Scope

### Affected Files
| File | Change Type | Description |
|------|-------------|-------------|
| SmartCart/Claude/ClaudeTranscript.swift | MODIFY | Auswahlfunktion, Klemmen, `fitted(to:)`, `openCount` |
| SmartCart/Claude/OrderExecutor+Items.swift | MODIFY | dieselbe Kopie, geklemmter Stand |
| server/src/read-tools.ts | MODIFY | fehlende Zahl, `truncated`, `total` |
| server/src/anleitung.ts | MODIFY | ein Satz, ≤ 2048 Byte |
| RestockTests/ClaudeTranscriptTests.swift, RestockTests/OrderExecutorItemsTests.swift | MODIFY | Tests #311-T1 bis T8 |
| server/test/mcp-read.test.ts, server/test/mcp-anleitung.test.ts | MODIFY | Tests #311-T9 bis T12; exaktes `deepEqual` in AC-6 angepasst |
| RestockTests/TranscriptLimitsLiveTests.swift | CREATE | Live-Test, übersprungen ohne Umgebungsvariable |
| scripts/run-claude-limits-live.sh | CREATE | Lauf nach dem Muster von `run-claude-resignin-live.sh` |
| docs/vertrag/claude-verbindung.md (Z. 45, 49, 209 bis 211, 231, 521 bis 533) und die fünf genannten Specs | MODIFY | Bedeutung von `openCount`, Kürzungsregel, `truncated` |

### Estimated Changes
- Dateien: 4 Code, dazu Tests, Skript und Doku
- LoC: Code rund +85/-10

## Side-Effects

- Keine Berechtigungen, Entitlements, `Info.plist`, `@AppStorage`-Schlüssel, Audio-Dateien, `@Model`-Felder, kein CloudKit-Schema-Schritt,
  keine neue Abhängigkeit. `MirroredSchemaSnapshotTests` unverändert grün. Nichts Sichtbares in der App.
- Datenschutz unverändert: Die Abschrift enthält nichts Neues, nur weniger oder bereinigt.
- Rechenzeit: im Normalfall ein zusätzliches Kodieren; Einzelkodieren der Einträge nur im Kürzungsfall.
- Gates und Konfiguration bleiben unverändert.

## Test Plan

### Automated Tests (TDD RED)

Auf dem alten Code sind T1, T2, T4 bis T12 und T15 rot (400/413 beim Live-Test, falsche Zahlen, falscher Artikel); T3 ist ein
Wächter und vorher wie nachher grün. Swift im Unit-Job
(`scripts/qa-unit-tests.sh`), Dienst mit `npm test` in `server/`.

`RestockTests/ClaudeTranscriptTests.swift`:

- [ ] #311-T1 (Doppelte Artikel): GIVEN zwei Kopien eines geteilten Ladens mit denselben Artikelkennungen, auch eine Kennung einmal offen und einmal erledigt, Gleichstand und Ungleichstand bei `lastModified` WHEN `make` läuft THEN steht jede Kennung genau einmal über `items` und `recentlyCompleted` zusammen, die neueste Kopie gewinnt, bei Gleichstand die offene, dann die im vordersten Laden; ist die neuere Kopie vor mehr als 7 Tagen erledigt, erscheint auch die ältere offene nicht.
- [ ] #311-T2 (Doppelte Läden): GIVEN zwei aktive Läden mit derselben Kennung WHEN `make` läuft THEN steht der vorderste genau einmal in `stores`.
- [ ] #311-T3 (Normalfall unverändert): GIVEN ein Bestand weit unter der Grenze ohne Doppelte WHEN `make` und `encode` laufen THEN ist das Ergebnis Byte für Byte das des bisherigen Codes (Vergleichsdatei) und `openCount` gleich der Zahl in `items`.
- [ ] #311-T4 (Größe): GIVEN 3000 offene Artikel, auch mit Texten an den Längengrenzen (200, 500 Zeichen) und mit Emoji WHEN `make` und `encode` laufen THEN höchstens 262144 Byte und gültig gegen das Vertragsschema (`schemaViolations` der Testklasse, keine Verstöße).
- [ ] #311-T5 (Rangfolge): GIVEN ein zu großer Bestand mit Artikeln ohne Laden, fälligen Nachkäufen, Erledigtem, dringenden und übrigen Artikeln WHEN gekürzt wird THEN gilt die Rangfolge, die Listenreihenfolge bleibt, und beim ersten nicht passenden Eintrag fehlt alles Weitere, auch spätere Ränge.
- [ ] #311-T6 (`openCount`): GIVEN ein gekürzter Bestand WHEN `make` läuft THEN nennt `openCount` je Laden die wahre Zahl eindeutiger offener Artikel, auch der weggelassenen (größer als seine Artikel in `items`).
- [ ] #311-T7 (Zeitpunkte, U+0000): GIVEN `.distantPast`, ein Zeitpunkt nach Jahr 9999 und Texte mit U+0000 WHEN `make` läuft THEN liegen alle Zeitfelder in 1970 bis 9999 und kein Text enthält U+0000.

`RestockTests/OrderExecutorItemsTests.swift`:

- [ ] #311-T8 (Ausführer): GIVEN zwei Kopien einer Kennung (eine in einem deaktivierten Laden) und ein Artikel mit `.distantPast` WHEN `check_off` mit dem Stand aus der Abschrift läuft THEN trifft der Ausführer dieselbe Kopie wie die Abschrift (`done`, nicht `stale`/`missing`); liegt keine Kopie in einem aktiven oder keinem Laden, `missing`.

`server/test/mcp-read.test.ts`, `server/test/mcp-anleitung.test.ts`:

- [ ] #311-T9 (je Werkzeug): GIVEN eine Abschrift, in der `openCount` eines Ladens über seinen Artikeln in `items` liegt WHEN `overview`, `list_items` (Laden, alle), `due_soon` fragen THEN `openTotal` bzw. `total` inklusive Fehlender und `truncated: true` (`list_items` auch `completedTruncated: true`), `due_soon` mit `truncated`.
- [ ] #311-T10 (Zahl unbekannt): GIVEN dieselbe Abschrift WHEN `list_items` mit `withoutStore: true` und `search_items` fragen THEN bleibt `total` die gefundene Zahl, `truncated` und `completedTruncated` sind wahr.
- [ ] #311-T11 (nichts fehlt): GIVEN eine Abschrift mit `openCount` gleich der Zahl in `items` (auch eine alte App, die so rechnet) WHEN alle vier Werkzeuge fragen THEN sind alle bisherigen Werte unverändert, `truncated` ist false (bzw. nur die 200-Zeilen-Grenze); eine Abschrift der neuen App wird vom alten Dienst angenommen (gleiche Form).
- [ ] #311-T12 (Anleitung): GIVEN `anleitung` WHEN gemessen wird THEN höchstens 2048 Byte UTF-8, sie nennt `truncated`/`openCount`/`total` als „unvollständig“ und nur vorhandene Werkzeuge.

Weitere Tests:

- [ ] #311-T13 (Verträglichkeit): wie #311-T11, geprüft in Swift (Abschrift passt zur Schemaprüfung, kein neuer Schlüssel) und im Dienst.
- [ ] #311-T14 (Umfang und Bestand): GIVEN Bestandssuite (Unit, Dienst-Tests, `MirroredSchemaSnapshotTests`, Strukturtests) WHEN sie läuft THEN grün, „Executed 0 tests“ gilt nicht; App- und Dienst-Code zusammen rund +85 Zeilen; `contracts/claude/` nicht im Diff.

### #311-T15: Live-Durchlauf im Simulator (Pflicht)

`RestockTests/TranscriptLimitsLiveTests.swift` über `scripts/run-claude-limits-live.sh`, eigener Wegwerf-Simulator (nicht
`Restock-Validate-iMac`), Sperren `/tmp/heavy-build.lock` und `/tmp/loose-ends-testlauf.lock` per `mkdir` (fremde nie anfassen),
`server/scripts/dev-up.sh` im Testmodus. Der echte `TranscriptSender` der App sendet (a) einen Bestand mit zwei Kopien eines geteilten
Ladens samt gleichen Artikelkennungen und einem `.distantPast`-Artikel, (b) einen Bestand mit 3000 Artikeln. Erwartung: beide 204 und
Abschrift in der Datenbank; bei (b) melden `overview` und `list_items` `truncated: true` mit der wahren Gesamtzahl. Vorher-Beleg: auf dem
alten Code ist derselbe Test rot (400 bzw. 413). Beleg unter `docs/artifacts/fix-311-abschrift-grenzen/`, Kommentar an #311 und #279.

## Acceptance Criteria

- **AC-1:** Given zwei Kopien eines geteilten Ladens mit gleichen Artikelkennungen, auch eine Kennung einmal offen und einmal erledigt / When die App die Abschrift berechnet / Then steht jede Kennung höchstens einmal über `items` und `recentlyCompleted`, gewählt nach neuestem `lastModified`, dann offen, dann vorderster Laden, vor dem 7-Tage-Filter (#311-T1).
- **AC-2:** Given zwei aktive Läden mit derselben Kennung / When die Abschrift berechnet wird / Then steht der vorderste einmal in `stores` (#311-T2).
- **AC-3:** Given ein Bestand weit unter der Grenze / When die Abschrift berechnet wird / Then ist sie unverändert und vollständig, Byte für Byte wie bisher (#311-T3).
- **AC-4:** Given 3000 Artikel, auch mit langen Texten und Emoji / When die Abschrift kodiert wird / Then höchstens 262144 Byte und gültig gegen die Formprüfung (#311-T4).
- **AC-5:** Given ein zu großer Bestand / When gekürzt wird / Then gilt die Rangfolge Artikel ohne Laden, fällige Nachkäufe, kürzlich Erledigtes, dringende, übrige, die Listenreihenfolge bleibt und beim ersten nicht passenden Eintrag endet alles Weitere (#311-T5).
- **AC-6:** Given ein gekürzter Bestand / When die Abschrift berechnet wird / Then nennt `openCount` je Laden die wahre Zahl offener Artikel, auch der weggelassenen (#311-T6).
- **AC-7:** Given eine gekürzte Abschrift / When Claude `overview`, `list_items`, `search_items` oder `due_soon` fragt / Then melden die Werkzeuge `truncated` und, wo die Zahl bekannt ist, die wahre Gesamtzahl; wo sie unbekannt ist, bleibt `total` und `truncated`/`completedTruncated` sind wahr; fehlt nichts, sind alle Werte wie bisher (#311-T9, #311-T10, #311-T11).
- **AC-8:** Given die Anleitung / When Claude sie liest / Then sagt sie, dass `truncated` bzw. ein höheres `openCount`/`total` „unvollständig“ heißt, und bleibt bei höchstens 2048 Byte UTF-8 (#311-T12).
- **AC-9:** Given `.distantPast`, ein Zeitpunkt nach Jahr 9999 oder U+0000 im Text / When die Abschrift berechnet wird und ein Auftrag auf den Artikel läuft / Then liegen alle Zeitfelder in 1970 bis 9999, kein Text trägt U+0000, und der Ausführer trifft dieselbe Kopie wie die Abschrift und vergleicht mit dem geklemmten Zeitpunkt (#311-T7, #311-T8).
- **AC-10:** Given eine alte App mit neuem Dienst oder eine neue App mit altem Dienst / When die Abschrift gesendet und gelesen wird / Then wird sie angenommen, die alte App führt nie zu `truncated`, die neue zeigt die höhere Zahl schon in der Ladenzeile (#311-T11, #311-T13).
- **AC-11:** Given `server/scripts/dev-up.sh`, ein Wegwerf-Simulator und der echte `TranscriptSender` / When zwei Kopien samt `.distantPast`-Artikel und 3000 Artikel gesendet werden / Then 204, Abschrift in der Datenbank, bei 3000 Artikeln `truncated: true` mit der wahren Gesamtzahl; auf dem alten Code rot (#311-T15).

## Alternativen

| Variante | Bewertung |
|---|---|
| **Gewählt:** `openCount` als wahre Zahl, Dienst leitet `truncated` ab | kein Schema, keine Migration, Reihenfolge der Auslieferung frei |
| Neues Feld `truncated` in der Abschrift | deckt auch „kein Laden-Artikel“ ab, braucht aber Schema, Migration 007 und zwingend zuerst den Dienst; öffnet die Entscheidung „Version 1, feste Schlüssel“ (#280). Erst sinnvoll, wenn es je über rund 1000 Artikel ohne Laden gäbe |
| Grenze im Dienst anheben | löst doppelte Kennungen nicht, verschiebt die Grenze nur |
| Kürzen erst nach 413 | zwei Sendungen statt einer, gleiches Ergebnis |

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine (neue); folgt `docs/adr/0001-claude-verbindung.md`.
- **Rationale:** Das Schema bleibt (feste Schlüssel, #280); gekürzt wird in der App, erkennbar über das schon vorhandene `openCount`. Die
  Alternative „neues Feld“ würde die Vertragsentscheidung öffnen und ist unter „Alternativen“ begründet verworfen.

## Offene Grenzen

- **Artikel ohne Laden über rund 1000:** Gibt es ausschließlich solche, wird gekürzt, ohne dass ein Laden es anzeigen kann (kein Kennzeichen).
- **Geräteuhr mehr als 15 Minuten vor dem Dienst:** weiter 400 (Grenze aus D3); die App versucht es bei jedem Vordergrundwechsel erneut.
- **Zwei Kopien eines geteilten Ladens** erscheinen weiter als zwei Läden; ihre Artikel stehen nur in einem.
- **Zahl bei `withoutStore` und Suche unbekannt:** Claude erfährt nur „unvollständig“.

## Definition of Done

- [ ] Build grün (Debug für den Simulator); #311-T1, T2, T4 bis T12 und T15 erst rot (alter Code), dann grün; T3, T13, T14 und Bestandssuite grün
- [ ] #311-T15 mit Beleg unter `docs/artifacts/fix-311-abschrift-grenzen/`, Kommentar an #311 und #279; Sperren genommen und freigegeben
- [ ] Vertrag und die genannten Specs angepasst, Strukturtests lokal grün
- [ ] Ausrollen des Dienstes erst nach Rückmeldung des Leitstands (Reihenfolge App/Dienst frei); nichts auf Hennings Geräten

## Changelog

- 2026-12-11: Initial spec created
