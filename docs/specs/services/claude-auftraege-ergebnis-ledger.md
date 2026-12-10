---
entity_id: claude-auftraege-ergebnis-ledger
type: bugfix
created: 2026-12-09
updated: 2026-12-09
status: draft
workflow: fix-343-ergebnis-ledger
tags: [bugfix, claude-verbindung, auftraege, ledger, zustellung, stale, missing, issue-343, epic-279]
---

# Claude-Verbindung: Ergebnis-Ledger je Auftrag, damit eine erneute Ausgabe dasselbe Ergebnis liefert (Issue #343)

## Approval

- [ ] Approved

Kein PO-Entwurf nötig: nichts Sichtbares ändert sich (kein Screen, keine Zeile, kein Sheet, kein Banner, kein neuer Text). Geändert wird nur,
was die App dem Dienst nach einer erneuten Ausgabe meldet; die Oberfläche bleibt Byte für Byte dieselbe, deshalb keine Entwurfsvorschau
und keine UI-Testklasse. Quelle aller Festlegungen: `docs/context/fix-343-ergebnis-ledger.md` (Abschnitte „Problem“, „Betroffene Stellen“
und „Analysis“ mit Variante A und den Festlegungen des Tech Leads). Sie sind entschieden und werden hier nur ausformuliert. Bindend ist der
Vertrag `docs/vertrag/claude-verbindung.md`; er sagt in der Tabelle „Verhalten der App beim Abholen“ schon zu, die erneute Ausgabe liefere
„dasselbe Ergebnis aus dem Ledger“. Aufgesetzt auf A6 (#293, `docs/specs/services/claude-auftraege-abholen.md`: Abholer, Zeilen-Ledger) und
A7 (#294, `docs/specs/services/claude-auftraege-ausfuehren.md`: die fünf Arten auf Artikeln).

PO-Vorgabe vom 2026-12-07 (gilt wie bei A5 bis A7): kein Entwicklermodus-Tor; Nichts wird auf Hennings Geräten geprüft, Simulator und Rechner
sind frei.

## GitHub Issue

- **Issue:** #343 (Epic #279), Art: Bugfix. Abweichung der Spec A7 vom Vertrag.

## Purpose

Geht die Rückmeldung eines ausgeführten Auftrags verloren (503, Netzfehler, App beendet nach dem Speichern), gibt der Dienst ihn nach
10 Minuten erneut aus. Heute prüft die App dann neu und meldet `stale` (`check_off`, `uncheck`, `update_item`, `move_item`, weil die erste
Ausführung `lastModified` weitergesetzt hat) oder `missing` (`withdraw_item`, der Artikel ist weg); Claude sagt dem Nutzer „hat nicht
geklappt“, obwohl die Änderung wirkt. Ein Ergebnis-Ledger je Auftragskennung macht die erneute Ausgabe aller sechs Arten zu einem Treffer:
die App meldet exakt das gemerkte Ergebnis, ohne Prüfung, Schreiben und Abgleich.

## Source

- **File:** `SmartCart/Claude/OrderExecutor.swift`
- **Identifier:** `struct OrderLedger` (neuer Schlüssel, Lesen, Merken) und `OrderExecutor.execute` (Lookup, ein Schreibpunkt)

Wurzel (aus der Analyse): `OrderExecutor+Items.swift:9-35` (`change`) kennt keinen Lookup und merkt nichts; sein einziger Schutz gegen
Wiederholung ist der erwartete Stand, den die erste Ausführung selbst weiterrückt (Z. 16 → `stale`; `withdraw_item` entfernt den Artikel,
Z. 15 → `missing`). `OrderExecutor.swift:46-64` (`execute`) hat keinen Lookup je `orderID`; nur `add()` schreibt ein (Zeilen-)Ledger (Z. 142).
`OrderPuller.swift:65-71` ist korrekt und bleibt unverändert (der Durchgang endet bei einem Fehler, ein 409 wird geschluckt).
Der Dienst (`server/src/orders.ts:88-103`) bleibt unverändert: ein zweites Ergebnis vom selben Gerät ist 204 ohne Wirkung, vom anderen 409.

**Bezeichnung der Tests:** `#343-T1` bis `#343-T19`; im Swift-Code Funktionsname `test343T<n>_…` (Teilfälle `test343T7b_…`). Bestandstests
werden mit Datei und echtem Namen genannt (`testA7T23_…` in `OrderExecutorItemsTests.swift`, `testA6T26b_…` in `OrderPullerTests.swift`).

## Dependencies

| Entität | Art | Zweck |
|---|---|---|
| `OrderLedger` (A6, `OrderExecutor.swift`) | erweitert | zweiter Schlüssel `claudeOrderResultLedger`, Lesen mit Frist, Merken; gemeinsamer Filter `keepDays` mit dem Zeilen-Ledger |
| `OrderExecutor.execute` (A6/A7) | geändert | Lookup nach der Formprüfung, ein Schreibpunkt vor dem Melden |
| `OrderExecutor.change` (A7, `OrderExecutor+Items.swift`) | nutzt unverändert | liefert die Ergebnisse der fünf Arten; bleibt Quelle von `done`, `stale`, `missing`, `invalid` |
| `OrderExecutor.add` (A6) | nutzt unverändert | Zeilen-Ledger `claudeOrderLineLedger` und Kennungsliste `claudeAddedItemIDs` bleiben wie sie sind |
| `OrderPuller` (A6) | nutzt unverändert | Fehler beim Melden beendet den Durchgang; die zweite Ausgabe ruft `execute` erneut |
| `UserDefaults(suiteName: SharedModelContainer.appGroupID)` | nutzt | Ort des Ergebnis-Ledgers (Muster Zeilen-Ledger) |
| Vertrag Abschnitte „Zustellung“, „Verhalten der App beim Abholen“ (Tabelle und Absatz „Jede Zeile von `add_items` …“) | Gegenstelle, nur ergänzt | Zusage „dasselbe Ergebnis aus dem Ledger“ |
| Dienst D4/D5/D6 (`/mcp`, `get_order_result`, `/app/orders/*`), `server/scripts/dev-up.sh` | Gegenstelle des Durchlaufs | echte Aufträge, `claimed_at` per SQL, `get_order_result` |
| `henemm/loose-ends` @ `e263551` | Vergleich, nicht Vorlage | hat kein Ergebnis-Ledger und nimmt das falsche `stale` bewusst hin (`docs/reference/claude-abschrift-vertrag.md`, „Rückholen“ (c)); Restock folgt seinem eigenen Vertrag |

## Lösung

Gewählt ist Variante A der Analyse: ein Auftrags-Ledger je `orderID` für alle sechs Arten.

### Ergebnis-Ledger (`OrderLedger`)

- **Ort und Schlüssel:** App-Gruppen-`UserDefaults`, Schlüssel `claudeOrderResultLedger`: JSON, `orderID` (Großbuchstaben) → Ergebnis-JSON
  ohne `orderID` und `itemID` plus `at` (Sekunden seit 1970). Bei `add_items` gehört `lines` zum gemerkten Ergebnis.
- **Frist:** 60 Tage über denselben Filter `keepDays` wie das Zeilen-Ledger (Vertrag: mindestens 30); beim Schreiben werden ältere Einträge
  verworfen. Kein Fingerabdruck des Auftragsinhalts: die Kennung ist Primärschlüssel, der Inhalt ist laut Vertrag unveränderlich.
- **Abmeldung** löscht keines der Ledger und nicht die Kennungsliste (wie heute). Das bestätigte Löschen des Kontos leert alles; die
  Anmeldung eines anderen Kontos leert nur die Kennungsliste (#347, Spec `claude-kontowechsel-restzustand.md`).
- **Zwei kleine Funktionen:** Lesen (gültiger Eintrag für eine `orderID` oder `nil`) und Merken (Eintrag schreiben, alte entfernen).

### Lookup und Schreibpunkt (`execute`)

1. **Form zuerst:** Die Formprüfung ändert sich nicht. `stopped(.unreadableOrder)` (Körper unlesbar, `id` keine UUID in Großbuchstaben)
   und Form-`invalid` bleiben, wie sie sind, und werden **nie** gemerkt und **nie** aus dem Ledger beantwortet.
2. **Lookup nach der Formprüfung:** Ist der Auftrag formgültig und steht seine `orderID` im Ergebnis-Ledger (und ist nicht verfallen), meldet
   `execute` das gemerkte Ergebnis (mit `orderID` und, wo vorhanden, `itemID` wie bisher aufgebaut, sortierte Schlüssel, also dasselbe JSON).
   Kein Prüfen, kein Speichern, kein Abgleich, kein Löschvermerk, kein Eintrag ins Zeilen-Ledger.
3. **Sonst** wie bisher: `add` bzw. `change`.
4. **Gemerkt wird:** `done` und jede Ablehnung aus der Zustandsprüfung: `stale`, `missing` (Artikel oder Ziel-Laden fehlt, bei `add_items`
   auch ein fehlender oder deaktivierter Laden), `invalid` aus der Zustandsprüfung (`fits`). **Nicht gemerkt wird:** Form-`invalid` und `nil`
   (Lese- oder Speicherfehler, Ausgang `stopped(.executionFailed)`); dort ist nichts geschrieben und der Auftrag muss wieder laufen können.
5. **Ein Schreibpunkt:** in `execute`, nachdem `add`/`change` zurückgekehrt sind, also nach dem Speichern und dem Anstoß des Abgleichs
   (`push`), vor dem Melden. Bei `add_items` zusätzlich zum Zeilen-Ledger, das bleibt unverändert, samt Reihenfolge Speichern, Kennungsliste,
   Zeilen-Ledger, Abgleich (A6).

Warum auch Ablehnungen gemerkt werden: Eine abgelehnte Meldung ist ebenso eine Antwort an Claude; ginge sie verloren, würde eine erneute
Ausgabe neu geprüft und könnte, weil sich der Artikel inzwischen geändert hat, ein anderes Ergebnis liefern (zum Beispiel `done` auf einen
Stand, den Claude gar nicht mehr meinte). Der Auftrag soll genau einmal entschieden sein.

### Vertrag (nur ergänzen, nie umdeuten)

Der Wortlaut ist hier vorgegeben und kommt in der Umsetzungsphase genau so in `docs/vertrag/claude-verbindung.md`:

- **Abschnitt „Zustellung“**, Halbsatz in der Klammer: aus „(Zeilen-Ledger bei `add_items`, erwarteter Stand bei allen anderen)“ wird
  „(Zeilen-Ledger bei `add_items`, erwarteter Stand bei allen anderen, zusätzlich ein Ergebnis-Ledger je Auftragskennung bei allen sechs Arten)“.
- **Neuer Absatz** direkt nach dem Absatz „Jede Zeile von `add_items` wirkt höchstens einmal …“ (endet dort mit „… keiner hält die App auf.“):

  „Jeder ausgeführte Auftrag wirkt höchstens einmal, auch für die fünf Arten auf Artikeln: Die App merkt sich je Auftragskennung das
  gemeldete Ergebnis samt Datum in einem Ergebnis-Ledger (App-Gruppe, in der App 60 Tage, der Vertrag verlangt mindestens 30), nach dem
  Speichern und vor dem Melden. Gemerkt werden `done` und jede Ablehnung aus der Prüfung des Zustands (`stale`, `missing`, `invalid`),
  nicht eine verletzte Form und nicht ein Lese- oder Speicherfehler. Kommt der Auftrag noch einmal (die Rückmeldung ging verloren), liefert
  die App nach der Formprüfung das gemerkte Ergebnis, ohne erneut zu prüfen, zu speichern oder abzugleichen. Restrisiken: Ein anderes
  Gerät hat das Ledger nicht und prüft neu (dort bleibt es bei `stale` bzw. `missing`); stürzt die App zwischen dem Speichern und dem
  Schreiben des Ledgers ab, ergibt die Wiederholung `stale` (bei `add_items` greift das Zeilen-Ledger wie beschrieben).“

Keine Änderung an Schemata, Beispielen, Ergebnisformen oder Dienst. `contracts/claude/` bleibt unverändert.

### Absturzfenster (hingenommen)

| Absturz zwischen | Folge bei der Wiederholung |
|---|---|
| vor dem Speichern | nichts geändert; der Auftrag wird vollständig ausgeführt |
| Speichern und Schreiben des Ergebnis-Ledgers | Wiederholung prüft neu: `stale`/`missing` wie heute (bei `add_items` meldet das Zeilen-Ledger weiter das richtige Ergebnis, sofern es schon geschrieben war) |
| Schreiben des Ergebnis-Ledgers und Melden | Wiederholung liefert das gemerkte Ergebnis (der Hauptweg der Korrektur) |

Das Fenster zwischen Speichern und Ledger ist klein und wird wie bei `add_items` (A6) hingenommen; die Alternative C (siehe „Alternativen“)
würde es schließen, ist aber unverhältnismäßig.

## Scope

### Affected Files

| Datei | Änderung | Beschreibung |
|---|---|---|
| `SmartCart/Claude/OrderExecutor.swift` | MODIFY | `claudeOrderResultLedger`, Lesen und Merken in `OrderLedger`; Lookup und Schreibpunkt in `execute` (~30 bis 40 Zeilen); Zeile 1 nennt zusätzlich #343 |
| `RestockTests/OrderExecutorItemsTests.swift` | MODIFY | #343-T1 bis #343-T14 neu; `testA7T23`, `testA7T24`, `testA7T25` und der Teil „Ledger unverändert“ von `testA7T18`/`testA7T22` an die neue Lage angepasst |
| `RestockTests/OrderExecutorTests.swift` | MODIFY | #343-T12 (`add_items` mit leerem Zeilen-, aber gefülltem Auftrags-Ledger und umgekehrt); Zeilen-Ledger-Tests A6 bleiben gültig |
| `RestockTests/OrderPullerTests.swift` | MODIFY | #343-T15: je Art ein Test nach dem Muster `testA6T26b_…` |
| `scripts/test_claude_folder_targets.py` | MODIFY | Strukturprüfung #343-T17 (Vertragswortlaut, Zeile 1, Spec-Stellen) |
| `docs/vertrag/claude-verbindung.md` | MODIFY | Halbsatz in „Zustellung“ und neuer Absatz (Wortlaut oben), nur Ergänzung |
| `docs/specs/services/claude-auftraege-ausfuehren.md` | MODIFY | Korrektur aller Stellen, die „kein Ledger für die fünf Arten“ festlegen (Liste unten) |
| `docs/specs/services/claude-auftraege-abholen.md` | MODIFY | der Satz zum Auftrags-Ledger (Liste unten) |
| `docs/artifacts/fix-343-ergebnis-ledger/` | CREATE | Durchlauf-Beleg #343-T19: Protokoll mit Befehlen, Zeitstempeln, Commit-Kennung |

Nicht geändert: `OrderExecutor+Items.swift`, `OrderPuller.swift`, der Dienst unter `server/`, `contracts/claude/`, `Restock.xcodeproj/project.pbxproj`
(keine neue Datei), `CLAUDE.md`, alle Modelle (`@Model`), Oberfläche.

**Stellen in `docs/specs/services/claude-auftraege-ausfuehren.md`** (per Suche nach „Ledger“, „weder“, „fünf Arten“, „Wiederholung“ gefunden;
Zeilen beziehen sich auf den Stand dieses Zweigs vor der Korrektur; sie werden in der Umsetzungsphase eingepflegt, nicht jetzt):

| Zeile | Stelle | Korrektur |
|---|---|---|
| 72 | Tabelle Dependencies: „das Ledger bleibt unberührt“ | Zeilen-Ledger und Kennungsliste bleiben unberührt; neu das Ergebnis-Ledger (Verweis auf diese Spec) |
| 81 | Tabelle, `OrderLedger.addedItems()` | geprüft, bleibt (die Kennungsliste ändert sich nicht) |
| 131 | Prüfreihenfolge Schritt 5: „nichts am Ledger, an der Kennungsliste …“ | „Zeilen-Ledger und Kennungsliste“; das Ergebnis-Ledger wird erst nach der Entscheidung geschrieben, auch bei einer Ablehnung |
| 168 bis 174 | Abschnitt „Ledger und Kennungsliste“: „schreiben weder Ledger noch Kennungsliste … `stale` bzw. `missing`“ | neu: die fünf Arten schreiben kein Zeilen-Ledger und keine Kennungsliste, aber das Ergebnis-Ledger; die Wiederholung liefert das gemerkte Ergebnis (nur auf einem anderen Gerät oder nach 60 Tagen `stale`/`missing`) |
| 258 | Test Plan, Vorspann: „Ledger und Kennungsliste gleich“ | „Zeilen-Ledger und Kennungsliste gleich“ |
| 281 | A7-T18 (nichts ändert sich bei Ablehnung) | „Zeilen-Ledger, Kennungsliste, Abgleich, Löschvermerk unverändert; das Ergebnis-Ledger enthält danach genau den abgelehnten Auftrag“ |
| 285 | A7-T22 (Speichern scheitert): „Ledger … unverändert“ | gilt auch für das Ergebnis-Ledger (nicht gemerkt); Wortlaut präzisieren |
| 286 | A7-T23 (Wiederholung nach `done`) | Wiederholung liefert dasselbe `done`-JSON, kein zweites Wirken; `stale`/`missing` nur bei leerem Ergebnis-Ledger |
| 287 | A7-T24 (Schreibreihenfolge): „Ledger und Kennungsliste … nie geschrieben“ | Zeilen-Ledger und Kennungsliste nie; Ergebnis-Ledger nach Speichern und Abgleich |
| 288 | A7-T25 (Ledger unberührt) | Zeilen-Ledger und Kennungsliste byteweise unverändert; das Ergebnis-Ledger darf wachsen |
| 333 | AC-11 (nichts ändert sich bei Ablehnung) | wie A7-T18 |
| 336 | AC-14 (Wiederholung): „`stale` … bzw. `missing`“ | Wiederholung liefert das gemerkte Ergebnis; Verweis auf #343 |
| 344 | „Nicht in diesem Schritt“: „Ein Ledger für die fünf Arten (der erwartete Stand ersetzt es)“ | streichen, ersetzt durch „Ergebnis-Ledger: Issue #343, Spec `claude-auftraege-ergebnis-ledger.md`“ |
| 397 bis 399 | Changelog (Erstfassung nennt „weder Ledger noch Kennungsliste“) | bleibt als Verlauf; neuer Eintrag mit Datum und Verweis auf #343 |

Eine Überschrift „Zusammenfassung“ gibt es in dieser Spec nicht; das, was die Analyse so nannte, ist der Absatz „Purpose“ (Z. 29 bis 35)
und die Beschreibung in „Lösung“. Beide behaupten nichts über das Ledger und bleiben; siehe „Offene Punkte“.

**Stellen in `docs/specs/services/claude-auftraege-abholen.md`:**

| Zeile | Stelle | Korrektur |
|---|---|---|
| 41 | „**Neu gegenüber Loose Ends:** das Zeilen-Ledger (verlangt der Vertrag; Loose Ends hat keines …)“ | Satz: ab #343 gibt es zusätzlich das Ergebnis-Ledger je Auftrag (`claudeOrderResultLedger`, Spec `claude-auftraege-ergebnis-ledger.md`); das Zeilen-Ledger von `add_items` bleibt |
| 191 bis 195 | Abschnitt „Ledger und Kennungsliste (App-Gruppe)“ | ein Verweis-Satz auf das Ergebnis-Ledger; die Absturz-Tabelle und A6-T17/T18/T20 bleiben gültig |

### Estimated Changes

- App-Dateien: **1** (`OrderExecutor.swift`); Grenze der globalen Regeln: 4 bis 5.
- Zeilen App-Code: geschätzt **~30 bis 40**, Grenze 250. Gezählt mit `git diff --numstat origin/main -- SmartCart/`, Testcode zählt nicht.
  Wird die Grenze überschritten, hält die Sitzung an und meldet die Zahl. Funktionen höchstens 50 Zeilen (`execute` bleibt darunter; sonst
  wird der Lookup in eine eigene Funktion gezogen).
- Tests: 19 Fälle (#343-T1 bis #343-T19), dazu die angepassten Bestandstests.
- Spezifikations- und Vertragsänderungen: 3 Dokumente (Vertrag, A6, A7), nur Ergänzungen und Korrekturen der genannten Stellen.

## Side-Effects

- **Neuer Schlüssel** in den App-Gruppen-`UserDefaults`: `claudeOrderResultLedger` (60 Tage). Sonst keine neuen `@AppStorage`-Schlüssel,
  Berechtigungen, Entitlements, `Info.plist`, `PrivacyInfo.xcprivacy`, Launch-Argumente, `@Model`, gespiegelte Felder, **kein CloudKit-Schema-
  Schritt**, keine neuen Texte, keine neue Abhängigkeit. `MirroredSchemaSnapshotTests` unverändert grün.
- **Verhalten:** Die erneute Ausgabe eines schon entschiedenen Auftrags ändert nichts mehr am Container und löst keinen Abgleich aus
  (heute: `stale`/`missing` ohne Wirkung; neu: gemerktes Ergebnis ohne Wirkung). Für Claude ändert sich: statt „hat nicht geklappt“ erfährt es
  `done`.
- **Datenschutz:** Das Ledger enthält Ergebnisse (`outcome`, `reason`, bei `add_items` Zeilenergebnisse mit Artikelkennungen), keine Namen oder
  Notizen; wie das Zeilen-Ledger lokal in der App-Gruppe. Protokollzeilen enthalten nur feste Fallnamen.
- **Anderes Gerät:** Das Ledger ist gerätelokal. Eine Rückholung an ein zweites Gerät findet es nicht (Restrisiko, im Vertrag benannt).
- Ein erneut ausgegebener Auftrag speichert nicht und löst daher keine weitere Sendung der Abschrift aus.
- Der Dienst, die Schemata und die Verbindung im ausgelieferten Stand (`RSClaudeEnabled` Standard `false`) bleiben unverändert.

## Implementation Details

`OrderExecutor` bleibt der `@MainActor`-Typ mit eingespeisten Nähten; das Ergebnis-Ledger nutzt die vorhandene `ledger`-Naht
(`OrderLedger(defaults:)`), damit alle Tests ohne App-Gruppe laufen. Der Lookup steht in `execute` zwischen der Formprüfung und dem Aufruf von
`add`/`change`; die Formprüfung selbst (`version`, `kind`, Schlüssel, Werte, Zeilen) bleibt Zeile für Zeile erhalten, damit Form-`invalid`
nie einen Treffer erzeugt (auch nicht mit bekannter Kennung). Gemerkt wird das Ergebnis-Dictionary vor dem Anhängen von `orderID` und `itemID`;
beide hängt `execute` wie bisher an, auch beim Treffer, sodass das Ergebnis Byte für Byte dasselbe ist. `nil` aus `add`/`change` wird nicht
gemerkt und wie bisher zu `stopped(.executionFailed)`. Die Reihenfolge der Tests unter „Test Plan“ ist die Reihenfolge der Umsetzung (TDD):
`#343-T1` (`check_off`) ist der erste rote Test.

## Test Plan

### Automated Tests (TDD RED)

Alle Swift-Tests laufen im Unit-Job (`scripts/qa-unit-tests.sh`, Sperren `/tmp/heavy-build.lock` und `/tmp/loose-ends-testlauf.lock` per
`mkdir`). Die Tests #343-T1 bis #343-T6 sind der Kern „Rückmeldung verloren, erneut ausgegeben, dasselbe Ergebnis“, je Auftragsart einer; sie
werden **erst rot** (Stand vor der Korrektur liefert `stale`/`missing`) und dann grün. „Nichts ändert sich“ heißt: Artikel und Läden im
Container gleich, `context.hasChanges == false`, kein Aufruf der Speicher-, Abgleich- und Löschvermerk-Naht, Zeilen-Ledger und Kennungsliste gleich.

`RestockTests/OrderExecutorItemsTests.swift` und `RestockTests/OrderExecutorTests.swift` (In-Memory-Container, eigene `UserDefaults`-Suite,
Uhr als Schein, Nähte als Aufzeichnung):

- [ ] #343-T1 (erster roter Test, `check_off`): GIVEN ein offener Artikel und `valid/order-check_off.json`, einmal als `done` ausgeführt (Rückmeldung als verloren gedacht) WHEN derselbe Auftrag erneut ausgegeben wird THEN ist das Ergebnis Byte für Byte das erste (`done`, `orderID`, `itemID`), nichts wird gespeichert, kein Abgleich, kein Löschvermerk, der Artikel bleibt abgehakt.
- [ ] #343-T2 (`uncheck`): GIVEN ein abgehakter Artikel und `valid/order-uncheck.json`, ausgeführt WHEN derselbe Auftrag erneut ausgegeben wird THEN dasselbe `done`-Ergebnis, nichts ändert sich (der Artikel bleibt offen).
- [ ] #343-T3 (`update_item`): GIVEN ein Artikel und `valid/order-update_item.json`, ausgeführt WHEN erneut ausgegeben THEN dasselbe `done`-Ergebnis, die Felder bleiben, wie die erste Ausführung sie setzte, `lastModified` bleibt.
- [ ] #343-T4 (`move_item`): GIVEN ein Artikel in Laden A und `valid/order-move_item.json` auf Laden B, ausgeführt WHEN erneut ausgegeben THEN dasselbe `done`-Ergebnis, der Artikel steht weiter in B, kein Abgleich.
- [ ] #343-T5 (`withdraw_item`): GIVEN ein von Claude angelegter, offener Artikel und `valid/order-withdraw_item.json`, ausgeführt (Artikel gelöscht) WHEN erneut ausgegeben THEN dasselbe `done`-Ergebnis statt `missing`, nichts ändert sich, kein Löschvermerk.
- [ ] #343-T6 (`add_items`): GIVEN ein `add_items` mit zwei Zeilen, ausgeführt WHEN erneut ausgegeben THEN dasselbe Ergebnis mit `lines` (`added`), kein zweiter Artikel, kein zweites Speichern.
- [ ] #343-T7 (Ablehnung gemerkt): GIVEN je Auftrag mit falschem Stand (`stale`), unbekanntem Artikel (`missing`), falschem Zustand (`invalid` aus `fits`) und `add_items` auf einen unbekannten Laden (`missing`) WHEN ausgeführt und danach der Artikel so geändert, dass der Auftrag jetzt `done` wäre (Stand angeglichen, Artikel angelegt, Laden angelegt), und erneut ausgegeben THEN bleibt das gemerkte Ablehnungs-Ergebnis, der Artikel bleibt unverändert.
- [ ] #343-T8 (Form-`invalid` kein Treffer): GIVEN eine `orderID` mit gemerktem `done` WHEN ein Körper mit derselben `id`, aber verletzter Form (Zusatzschlüssel, fehlender Pflichtschlüssel, `version: 2`) ausgeführt wird THEN `rejected/invalid`, nicht das gemerkte `done`, und das Ergebnis-Ledger ist unverändert; GIVEN ein formverletzter Auftrag mit neuer `id` THEN steht danach kein Eintrag im Ledger.
- [ ] #343-T9 (Speicherfehler nicht gemerkt): GIVEN die Speicher-Naht wirft WHEN je Art ausgeführt THEN `stopped(.executionFailed)`, kein Eintrag im Ergebnis-Ledger; GIVEN die Wiederholung mit funktionierendem Speichern THEN `done` und danach ein Eintrag. GIVEN ein Lesefehler (`nil`) THEN ebenfalls kein Eintrag.
- [ ] #343-T10 (Frist 60 Tage): GIVEN ein Eintrag von vor 59 Tagen THEN liefert die erneute Ausgabe das gemerkte Ergebnis; GIVEN einer von vor 61 Tagen THEN wird neu geprüft (`stale`/`missing`) und der alte Eintrag beim nächsten Schreiben entfernt; die Kennungsliste behält ihre Einträge.
- [ ] #343-T11 (anderes Gerät): GIVEN ein leeres Ergebnis-Ledger und der Artikel nach der ersten Ausführung auf einem ersten Gerät WHEN der Auftrag ausgeführt wird THEN `stale` (`check_off`, `uncheck`, `update_item`, `move_item`) bzw. `missing` (`withdraw_item`) wie heute, nichts ändert sich.
- [ ] #343-T12 (`add_items`, zwei Ledger): GIVEN ein leeres Zeilen-Ledger, aber ein Eintrag im Auftrags-Ledger WHEN der Auftrag ausgeführt wird THEN meldet die App das gemerkte Ergebnis und legt nichts an; GIVEN ein gefülltes Zeilen-Ledger und ein leeres Auftrags-Ledger THEN wie A6 (Zeilenergebnisse aus dem Zeilen-Ledger) und danach steht der Auftrag im Auftrags-Ledger.
- [ ] #343-T13 (Ort, Schreibzeit, Abmeldung): GIVEN `UserDefaults(suiteName:)` der App-Gruppe als Vorgabewert THEN heißt der Schlüssel `claudeOrderResultLedger`; GIVEN aufzeichnende Nähte WHEN eine Art ausgeführt wird THEN ist die Reihenfolge Speichern, Abgleich, Ergebnis-Ledger, danach Melden; GIVEN eine Abmeldung THEN bleiben beide Ledger und die Kennungsliste erhalten; der gemerkte Wert enthält weder `orderID` noch `itemID` und keinen Namen oder Fingerabdruck.
- [ ] #343-T14 (Bestandstests angepasst): GIVEN die geänderten `testA7T23`, `testA7T24`, `testA7T25`, `testA7T18` und `testA7T22` WHEN der Unit-Job läuft THEN grün: Wiederholung nach `done` liefert dasselbe Ergebnis; Zeilen-Ledger und Kennungsliste bleiben von den fünf Arten unberührt, das Ergebnis-Ledger wächst; die A6-Tests zum Zeilen-Ledger (`testA6T17`, `testA6T18`, `testA6T20`) laufen unverändert grün.

`RestockTests/OrderPullerTests.swift` (Fake-Dienst, wie `testA6T26b_…`):

- [ ] #343-T15 (Puller je Art, A6-T26b): GIVEN je Art (`add_items`, `check_off`, `uncheck`, `update_item`, `move_item`, `withdraw_item`) ein Fake-Dienst, der den Auftrag zweimal ausgibt und dessen erstes `result` offline ist WHEN `pull()` zweimal läuft THEN endet das erste mit `stopped(.unavailable)`, das zweite mit `done`, der Container ist nach beiden Durchgängen gleich dem nach dem ersten, die zwei gesendeten Körper sind gleich und enthalten `done`.

Weitere Tests:

- [ ] #343-T16 (Quelltext und Umfang): GIVEN `OrderExecutor.swift` WHEN durchsucht THEN nennt Zeile 1 zusätzlich „#343“, jede Protokollzeile nutzt nur feste Fallnamen oder Fehlertypen, `developerMode`, `CommandLine`, `import SwiftUI` kommen nicht vor; GIVEN der Diff WHEN `git diff --numstat origin/main -- SmartCart/` gezählt wird THEN höchstens 250 Zeilen App-Code (Schätzung ~30 bis 40) und keine Funktion über 50 Zeilen; wird die Zahl überschritten, hält die Sitzung an und meldet sie.
- [ ] #343-T17 (Strukturtest `scripts/test_claude_folder_targets.py`): GIVEN der Vertrag WHEN geprüft wird THEN enthält er den Halbsatz „zusätzlich ein Ergebnis-Ledger je Auftragskennung bei allen sechs Arten“ und den neuen Absatz nach „Jede Zeile von `add_items` wirkt höchstens einmal“, und alle bisherigen Sätze (Tabellenzeile „429, 5xx …“, „Jede Zeile …“) stehen unverändert; GIVEN die Spec `claude-auftraege-ausfuehren.md` THEN steht dort nicht mehr „Ein Ledger für die fünf Arten (der erwartete Stand ersetzt es)“ und nicht mehr „schreiben **weder Ledger noch Kennungsliste**“; GIVEN `contracts/claude/` und `server/` THEN nicht Teil des Diffs gegen `main`.
- [ ] #343-T18 (Bestand): GIVEN die Bestandssuite (Unit mit `OrderExecutorTests`, `OrderExecutorItemsTests`, `OrderPullerTests`, `MirroredSchemaSnapshotTests`, `LocalizationKeyParityTests`, `ClaudeTranscriptTests`, Strukturtests) WHEN sie läuft THEN grün, „Executed 0 tests“ gilt nicht als Grün.

### #343-T19: Durchlauf im Simulator (Pflicht)

Dienst und Simulator laufen auf demselben Rechner, weil `dev-up.sh` an `127.0.0.1` bindet. Nichts auf Hennings Geräten. Vorlage:
`docs/artifacts/claude-auftraege-ausfuehren/durchlauf-simulator.txt` (#294). **Eigener Wegwerf-Simulator**, nicht `Restock-Validate-iMac`.

1. Sperren per `mkdir` nehmen: `/tmp/heavy-build.lock`, dann `/tmp/loose-ends-testlauf.lock` (belegt heißt warten, fremde nie anfassen).
2. Eigenen Simulator anlegen (`xcrun simctl create` mit einem Namen wie `Restock-343-Wegwerf`), starten, den Debug-Build installieren.
3. `server/scripts/dev-up.sh` (Testmodus) starten; `SERVICE_URL`, `SESSION_TOKEN`, `MCP_TOKEN`, `DATABASE_URL` aus der Zustandsdatei lesen.
4. **Wegwerf-Vorschaltdienst** (Einzeiler im Scratchpad der Sitzung, nicht im Repo): leitet alles an `SERVICE_URL` weiter, beantwortet aber das
   **erste** `POST /app/orders/result` mit 503, ohne es weiterzureichen.
5. App mit `-claudeDebugServiceForUITests <Vorschalt-URL> -claudeDebugSessionForUITests <SESSION_TOKEN>` starten; einen offenen Artikel anlegen
   (Name und `lastModified` aus der Abschrift lesen). Per echtem MCP-Aufruf `tools/call check_off` mit diesem Stand an den Dienst, App in den
   Vordergrund holen. Erwartung: Artikel abgehakt, `select result from orders` ist leer (Meldung scheiterte).
6. `claimed_at` per SQL um 11 Minuten zurückstellen (`update orders set claimed_at = claimed_at - interval '11 minutes' where …`), App in den
   Hintergrund und wieder in den Vordergrund holen. Erwartung: zweite Ausgabe, die App meldet das gemerkte Ergebnis, der Vorschaltdienst reicht
   es durch; `get_order_result` (per MCP) zeigt **`done`** (nicht `stale`); der Artikel bleibt abgehakt.
7. Beleg: Dienst-Antworten und `select id, kind, result, claimed_at from orders` vor und nach Schritt 6 im Protokoll; je ein Belegbild nach
   Schritt 5 und nach Schritt 6 (hell). Im Beleg steht, dass die Oberfläche selbst nicht verändert wird.
8. Aufräumen: Vorschaltdienst und `dev-up.sh` beenden, Wegwerf-Simulator löschen, Sperren freigeben. Beleg unter
   `docs/artifacts/fix-343-ergebnis-ledger/`, als Kommentar an #343 und #279.

## Acceptance Criteria

- **AC-1 (Kern, fünf Arten auf Artikeln):** Given ein ausgeführter `check_off`, `uncheck`, `update_item`, `move_item` oder `withdraw_item`, dessen Rückmeldung verloren ging / When der Dienst denselben Auftrag erneut ausgibt / Then meldet die App Byte für Byte dasselbe Ergebnis (`done`) statt `stale` oder `missing`, ohne zu speichern oder abzugleichen (#343-T1 bis #343-T5).
- **AC-2 (`add_items`):** Given ein ausgeführter `add_items`, dessen Rückmeldung verloren ging / When der Auftrag erneut ausgegeben wird / Then meldet die App dasselbe Ergebnis mit `lines`, legt keinen zweiten Artikel an und schreibt das Zeilen-Ledger weiter wie in A6 (#343-T6, #343-T12).
- **AC-3 (Ablehnungen gemerkt):** Given eine Ablehnung aus der Zustandsprüfung (`stale`, `missing`, `invalid` aus `fits`, `missing` des Ladens bei `add_items`) / When der Auftrag erneut ausgegeben wird, auch nachdem sich der Artikel so geändert hat, dass er jetzt `done` wäre / Then bleibt das gemerkte Ergebnis (#343-T7).
- **AC-4 (Form zuerst):** Given eine bekannte `orderID` / When ein Körper mit derselben `id` und verletzter Form ankommt / Then lautet das Ergebnis `rejected/invalid` und nicht das gemerkte; Form-`invalid` wird nie gemerkt (#343-T8).
- **AC-5 (Fehler nicht gemerkt):** Given ein Lese- oder Speicherfehler (`stopped(.executionFailed)`) / When der Auftrag nach 10 Minuten wiederkommt / Then ist kein Eintrag im Ergebnis-Ledger und die Ausführung läuft vollständig (#343-T9).
- **AC-6 (Ort, Frist, Abmeldung, Inhalt):** Given das Ergebnis-Ledger / When es geschrieben und gelesen wird / Then liegt es unter `claudeOrderResultLedger` in der App-Gruppe, gilt 60 Tage (59 Treffer, 61 Tage kein Treffer, alte Einträge beim Schreiben entfernt), wird von einer Abmeldung nicht gelöscht, enthält keinen Fingerabdruck und wird erst nach Speichern und Abgleich-Anstoß, vor dem Melden geschrieben (#343-T10, #343-T13).
- **AC-7 (anderes Gerät, Restrisiko):** Given ein leeres Ergebnis-Ledger (Rückholung an ein anderes Gerät) / When der Auftrag ausgeführt wird / Then gilt weiter `stale` bzw. `missing`; das Restrisiko steht im Vertrag (#343-T11, #343-T17).
- **AC-8 (Puller, je Art):** Given je Art eine erste Meldung, die offline scheitert / When der Dienst den Auftrag erneut ausgibt und `pull()` läuft / Then ist das zweite Ende `done`, der Container verändert sich nicht ein zweites Mal und der gesendete Körper entspricht dem ersten (#343-T15).
- **AC-9 (Vertrag, nur ergänzt):** Given `docs/vertrag/claude-verbindung.md` / When die Korrektur fertig ist / Then enthält „Zustellung“ den Halbsatz und folgt dem Absatz „Jede Zeile von `add_items` …“ der neue Absatz im vorgegebenen Wortlaut; kein bestehender Satz ist geändert oder entfernt (#343-T17).
- **AC-10 (Spec-Korrekturen):** Given die Specs A7 und A6 / When die Korrektur fertig ist / Then sind alle in „Scope“ aufgeführten Stellen (A7: Z. 72, 131, 168 bis 174, 258, 281, 285, 286, 287, 288, 333, 336, 344; A6: Z. 41 und 191 bis 195) angepasst und kein Satz mehr verlangt „kein Ledger für die fünf Arten“ (#343-T17).
- **AC-11 (Umfang und Bestand):** Given der Diff und die Bestandssuite / When gezählt und gelaufen wird / Then höchstens 250 Zeilen App-Code in höchstens einer App-Datei, keine Funktion über 50 Zeilen, die angepassten A7-Tests (T18, T22, T23, T24, T25) und alle A6-Tests zum Zeilen-Ledger grün (#343-T14, #343-T16, #343-T18).
- **AC-12 (Durchlauf):** Given `server/scripts/dev-up.sh`, ein Wegwerf-Vorschaltdienst, der das erste `POST /app/orders/result` mit 503 beantwortet, und ein eigener Wegwerf-Simulator / When ein `check_off` ausgeführt, `claimed_at` um 11 Minuten zurückgestellt und die App in den Vordergrund geholt wird / Then zeigt `get_order_result` `done` (nicht `stale`) und der Artikel bleibt abgehakt (#343-T19).

## Nicht in diesem Schritt

- Änderungen am Dienst (`server/`), an Schemata oder Beispielen unter `contracts/claude/`: der Dienst behandelt das zweite Ergebnis schon richtig.
- Ein gerätübergreifendes Ledger (Rückholung an ein zweites Gerät): nicht lokal lösbar, Restrisiko im Vertrag.
- Schließen des Absturzfensters zwischen Speichern und Ledger (Variante C, „pending“ vor dem Speichern).
- Änderung am Zeilen-Ledger von `add_items` (`claudeOrderLineLedger`) und an der Kennungsliste: bleiben.
- Ein Fingerabdruck des Auftragsinhalts und ein Löschen der Ledger bei der Abmeldung.
- Änderungen in Loose Ends (`henemm/loose-ends`): das Projekt nimmt das falsche `stale` bewusst hin; nicht Teil dieses Auftrags.
- Eine Oberfläche, UI-Tests oder Entwurfsvorschau: nichts Sichtbares ändert sich.

## Alternativen

| Variante | Kern | App-Zeilen (geschätzt) | Bewertung |
|---|---|---|---|
| **A (gewählt)** | Auftrags-Ledger je `orderID` für alle sechs Arten, ein Lookup nach der Formprüfung, ein Schreibpunkt | ~30 bis 35 | empfohlen und PO-Vorgabe: gering im Risiko, exakt dasselbe JSON bei Wiederholung |
| B | Ergebnis-Ledger nur für die fünf Arten, `add_items` bleibt beim Zeilen-Ledger | ~26 bis 32 | verworfen: zwei Mechanismen; wäre nur richtig, wenn das Zeilen-Ledger (A6) als alleiniger Schutz gewollt wäre |
| C | „pending“ vor dem Speichern und Zielzustand nach der Wiederholung prüfen | ~90 bis 120 | verworfen: hohes Risiko, `update_item` und `move_item` sind nicht von einer Nutzeränderung zu unterscheiden; das Absturzfenster ist klein und bei `add_items` schon hingenommen |
| Loose-Ends-Stand | kein Ergebnis-Ledger, `stale` hinnehmen | 0 | verworfen: Restocks Vertrag sagt „dasselbe Ergebnis aus dem Ledger“ zu; der PO verlangt, dem Vertrag zu folgen |

**Modell statt Regeln:** nicht gebraucht; Lookup, Frist und Merken sind feste Regeln.

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine (neue); folgt `docs/adr/0001-claude-verbindung.md` und dem Vertrag.
- **Rationale:** Der Schritt setzt eine Zusage um, die der Vertrag schon macht („dasselbe Ergebnis aus dem Ledger“), und folgt dem Muster des
  Zeilen-Ledgers. Es entsteht keine neue Grundsatzentscheidung; die Wahl von Variante A ist eine Umsetzungsfrage innerhalb der Vorgaben und
  unter „Alternativen“ begründet. Keine frühere ADR wird gekippt; die Spec A7 wird korrigiert, weil sie dem Vertrag widersprach.

## Offene Grenzen

- **Anderes Gerät:** Das Ledger ist gerätelokal; eine Rückholung an ein zweites Gerät prüft neu und meldet `stale`/`missing`. Im Vertrag benannt.
- **Absturz zwischen Speichern und Ledger:** Die Wiederholung ergibt `stale`/`missing` (wie heute bei `add_items`, dort mildert das Zeilen-Ledger).
- **Gemerkte Ablehnung ist endgültig:** Hat die App einmal `stale` oder `missing` gemeldet und ging die Meldung verloren, bekommt Claude beim
  erneuten Ausgeben dasselbe. Das ist gewollt (der Auftrag ist entschieden); Claude liest neu und gibt einen neuen Auftrag aus.
- **Frist:** Nach 60 Tagen fällt der Eintrag; der Dienst lässt Aufträge nach 7 Tagen verfallen, die Frist ist also großzügig.
- **Zeilen der A7-Spec:** Die Zeilennummern in „Scope“ gelten für den Stand dieses Zweigs; die Spec A7 hat keine Überschrift „Zusammenfassung“ (die
  Analyse nannte sie); eine Stelle dieses Namens gibt es also nicht, das Purpose-Kapitel bleibt unverändert.
- Nichts auf Hennings Geräten geprüft; Simulator und Rechner sind frei.

## Definition of Done

- [ ] Build grün (Debug für den Simulator)
- [ ] #343-T1 bis #343-T6 erst rot, dann grün (je Auftragsart „Rückmeldung verloren, erneut ausgegeben, dasselbe Ergebnis“); #343-T1 bis #343-T18 grün, Bestandssuite grün, „Executed 0 tests“ gilt nicht
- [ ] #343-T19: Durchlauf im Simulator (eigener Wegwerf-Simulator, `dev-up.sh`, Vorschaltdienst mit 503 beim ersten `result`, `claimed_at` minus 11 Minuten, App im Vordergrund): `get_order_result` zeigt `done`; Beleg unter `docs/artifacts/fix-343-ergebnis-ledger/`, Kommentar an #343 und #279
- [ ] App-Code gezählt (`git diff --numstat origin/main -- SmartCart/`, höchstens 250, erwartet ~30 bis 40), Zahl im PR genannt
- [ ] Vertrag ergänzt (Halbsatz und Absatz, nichts umgedeutet); Spezifikationen A7 und A6 an allen aufgeführten Stellen korrigiert; `scripts/test_claude_folder_targets.py` grün
- [ ] Sperren `/tmp/heavy-build.lock` und `/tmp/loose-ends-testlauf.lock` genommen und freigegeben, fremde nie angefasst
- [ ] Issue #343 kommentiert, Epic #279 aktualisiert

## Changelog

- 2026-12-09: Erstfassung (Issue #343, Epic #279) nach `docs/context/fix-343-ergebnis-ledger.md` (Variante A, PO-Vorgabe: Ergebnis-Ledger je `orderID`
  für alle sechs Arten). Korrigiert die Spec A7, die „kein Ledger für die fünf Arten“ festlegte und dem Vertrag widersprach.
- 2026-12-09: Umsetzung: zusätzlich testA7T1, T19, T20, T20b, T21 (Schreibreihenfolge um Ergebnis-Ledger ergänzt) und Vorbedingung in #343-T8 (Aufzeichnung zurückgesetzt) angepasst.
