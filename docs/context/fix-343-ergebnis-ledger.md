# Kontext: fix-343-ergebnis-ledger (Issue #343, Epic #279)

## Problem
Geht die Rückmeldung (`POST /app/orders/result`) eines ausgeführten Auftrags verloren (5xx, Netzfehler, App beendet nach dem
Speichern), gibt der Dienst den Auftrag nach 10 Minuten erneut aus. Die App prüft dann erneut: `check_off`, `uncheck`,
`update_item`, `move_item` ergeben `stale` (die erste Ausführung hat `lastModified` weitergesetzt), `withdraw_item` ergibt
`missing` (Artikel weg). Claude meldet dem Nutzer „hat nicht geklappt“, obwohl die Änderung wirkt. Nur `add_items` liefert über
das Zeilen-Ledger dasselbe Ergebnis.

## Betroffene Stellen
- `SmartCart/Claude/OrderExecutor.swift`: `OrderLedger` (Zeilen-Ledger `claudeOrderLineLedger`, Kennungsliste
  `claudeAddedItemIDs`, 60 Tage, App-Gruppe), `OrderExecutor.execute` (Verteiler, baut die Ergebnis-Daten).
- `SmartCart/Claude/OrderExecutor+Items.swift`: `change` (Prüfreihenfolge missing → stale → invalid → Schreiben).
- `SmartCart/Claude/OrderPuller.swift:66`: Scheitert `putResult`, endet der Durchgang (richtig nach Vertrag).
- Tests: `RestockTests/OrderExecutorItemsTests.swift` (A7-T23 hält heute `stale`/`missing` bei Wiederholung fest, A7-T24/T25
  „nie Ledger“), `RestockTests/OrderExecutorTests.swift` (A6, Zeilen-Ledger), `RestockTests/OrderPullerTests.swift`.

## Vertrag und Specs
- Vertrag `docs/vertrag/claude-verbindung.md`, Tabelle „Verhalten der App beim Abholen“, Zeile „429, 5xx …“: „Geschah es
  beim Melden, bleibt der Auftrag ausgeführt, die erneute Ausgabe liefert dasselbe Ergebnis aus dem Ledger“. Abschnitt
  „Zustellung“: „höchstens einmal wirksam“ ist Pflicht der App (Zeilen-Ledger bei `add_items`, erwarteter Stand bei allen anderen).
- Spec `docs/specs/services/claude-auftraege-ausfuehren.md` (A7, #294), Abschnitt „Ledger und Kennungsliste“: die fünf Arten
  schreiben kein Ledger; „Nicht in diesem Schritt: Ein Ledger für die fünf Arten“. Widerspruch zum Vertrag.
- Spec `docs/specs/services/claude-auftraege-abholen.md` (A6, #293): Zeilen-Ledger, Schreibreihenfolge Speichern → Kennungsliste → Ledger → Abgleich.

## Loose Ends (henemm/loose-ends @ e263551)
`Shared/Services/OrderExecutor.swift` und `LooseEnds/Claude/ClaudeSync.swift` haben **kein** Ergebnis-Ledger. Vertrag
`docs/reference/claude-abschrift-vertrag.md` „Rückholen“ (c): „Zugestellt wird mindestens einmal … macht der erwartete Stand aus
der zweiten Ausführung `stale`; nur ein `capture` ist nicht geschützt“. Loose Ends nimmt das falsche `stale` also bewusst hin.
Restocks Vertrag verspricht dagegen schon „dasselbe Ergebnis aus dem Ledger“; der Auftrag des PO verlangt, dem Vertrag zu folgen.

## Ähnliche Lösung im Repo
Das Zeilen-Ledger von `add_items` (`OrderLedger.lines`/`record`): JSON in der App-Gruppe, Datum `at`, 60 Tage, Schreiben erst
nach erfolgreichem Speichern. Ein Ergebnis-Ledger je `orderID` folgt demselben Muster.

## Durchlauf-Vorlage
`docs/artifacts/claude-auftraege-ausfuehren/durchlauf-simulator.txt` (#294): `dev-up.sh`, App mit
`-claudeDebugServiceForUITests <URL> -claudeDebugSessionForUITests <TOKEN>`, MCP-Aufrufe per curl, `psql` für `orders`.
Für „erste Rückmeldung scheitert“: ein Wegwerf-Vorschaltdienst vor dem Dienst, der das erste `POST /app/orders/result` mit 503
beantwortet; danach `claimed_at` per SQL um 11 min zurück, App in den Vordergrund, `get_order_result` = done.

## Risiken
- Wiederholung auf einem **anderen** Gerät (Rückholung an ein zweites Gerät) findet kein Ledger: dort weiter `stale`/`missing`.
- Absturz zwischen Speichern und Ledger-Schreiben: Wiederholung ergibt `stale` (wie heute bei `add_items` hingenommen).
- Bestehende Tests A7-T23/T24/T25 und Spec-Abschnitte müssen umgeschrieben werden (bewusste Änderung, kein Drive-by).

## Analysis

### Art
Bugfix (Abweichung der Spec A7 vom Vertrag). PO-Vorgabe 2026-12-09: Ergebnis-Ledger je `orderID` für alle sechs Arten.

### Root Cause
- `SmartCart/Claude/OrderExecutor+Items.swift:9-35` (`change`): kein Ledger-Lesen, kein Merken; einziger Wiederholungsschutz ist
  der erwartete Stand. Die erste Ausführung rückt `lastModified` selbst weiter (Z. 16 → `stale`), `withdraw_item` entfernt den
  Artikel (Z. 15 → `missing`).
- `SmartCart/Claude/OrderExecutor.swift:46-64` (`execute`): kein Lookup je `orderID`; nur `add()` schreibt ein (Zeilen-)Ledger (Z. 142).
- `OrderPuller.swift:65-71` ist korrekt (Durchgang endet bei Fehler, 409 wird geschluckt).
- Spec `claude-auftraege-ausfuehren.md:168-174` und AC-14/A7-T23 legen das Fehlverhalten fest; Vertrag Z. 583 verspricht das Gegenteil.

### Wege zum Symptom
1. 5xx/503/Netzfehler beim `POST /app/orders/result`, bevor der Dienst speichert (Hauptweg).
2. App beendet zwischen Speichern und Melden.
3. Rückholung an ein anderes Gerät (Ledger gerätelokal) – nicht lokal lösbar, Restrisiko.
Kein Symptom: Antwort verloren nach Speichern beim Dienst (`claimOrder` nur `result IS NULL`), Speicherfehler (nichts geschrieben).

### Dienst (unverändert)
`server/src/orders.ts:88-103`: zweites Ergebnis vom selben Gerät → 204 ohne Wirkung, anderes Gerät → 409. Aufträge verfallen nach 7 Tagen.

### Varianten
| | A: Auftrags-Ledger, alle 6 Arten | B: nur 5 Arten | C: „pending“ vor Speichern + Zielzustand prüfen |
|---|---|---|---|
| App-Zeilen | ~30–35 | ~26–32 | ~90–120 |
| Risiko | gering, ein Lookup, ein Schreibpunkt | gering, zwei Mechanismen | hoch; `update_item`/`move_item` nicht von Nutzeränderung unterscheidbar |
| Ergebnis bei Wiederholung | exakt dasselbe JSON | wie A | abgeleitet |

**Empfehlung A** (entspricht PO-Vorgabe). Alternative B würde nur kippen, wenn das Zeilen-Ledger von `add_items` als alleiniger
Schutz gewollt wäre (Spec A6, #293); C nur, wenn das Absturzfenster zwischen Speichern und Ledger als untragbar gälte.
Loose Ends hat kein Ergebnis-Ledger (nimmt `stale` hin); Restock weicht bewusst ab, weil sein Vertrag das Ledger zusagt.

### Festlegungen (Tech Lead)
- Neuer App-Gruppen-Schlüssel `claudeOrderResultLedger`: `orderID` → Ergebnis-JSON (ohne `orderID`/`itemID`) + `at`; Frist 60 Tage
  (`keepDays`, gemeinsamer Filter mit dem Zeilen-Ledger), alte Einträge beim Schreiben verworfen.
- Lookup in `execute` **nach** der Formprüfung; Treffer → gemerktes Ergebnis, keine erneute Prüfung, kein Schreiben, kein Abgleich.
- Gemerkt: `done` und Ablehnungen aus der Zustandsprüfung (`stale`, `missing`, `invalid` aus `fits`, `missing` Laden bei `add_items`).
  Nicht gemerkt: Form-`invalid`, `nil` (Lese-/Speicherfehler).
- Schreiben nach Speichern und Abgleich-Anstoß, vor dem Melden; bei `add_items` zusätzlich zum Zeilen-Ledger (Zeilen-Ledger bleibt).
- Kein Fingerabdruck (Vertrag: Kennung ist Primärschlüssel, Inhalt unveränderlich).
- Abmeldung löscht keines der Ledger (wie heute).

### Vertrag (nur ergänzen)
- „Zustellung“: Halbsatz „zusätzlich ein Ergebnis-Ledger je Auftragskennung bei allen sechs Arten“.
- Neuer Absatz nach „Jede Zeile von `add_items` wirkt höchstens einmal …“: Ergebnis-Ledger, was gemerkt wird, Lookup nach
  Formprüfung, Frist, Restrisiken (anderes Gerät, Absturz zwischen Speichern und Ledger).

### Spec-Anpassungen
`claude-auftraege-ausfuehren.md`: Tabelle Z. 72/81, Z. 131, Abschnitt „Ledger und Kennungsliste“, A7-T18/AC-11, A7-T22, A7-T23/AC-14,
A7-T24, A7-T25, „Nicht in diesem Schritt“, Zusammenfassung. `claude-auftraege-abholen.md`: Satz zum Auftrags-Ledger.

### Tests (Plan)
A7-T23 je Art: `done`, Wiederholung liefert dasselbe JSON, kein zweites Speichern/Abgleich. A7-T24/T25 angepasst. Neu: Ablehnung
gemerkt (Artikel ändert sich danach, Wiederholung bleibt `stale`); Form-`invalid` mit bekannter ID kein Treffer; Speicherfehler
nicht gemerkt; Frist 60 Tage; leeres Ledger (anderes Gerät) weiter `stale`/`missing`; `add_items` mit leerem Zeilen-, aber gefülltem
Auftrags-Ledger; Puller-Test nach A6-T26b je Art (erstes Melden offline, zweite Ausgabe, gleicher Body). Pflicht-Durchlauf
Simulator: 503-Vorschaltdienst, `claimed_at` −11 min, `get_order_result` = done.

### Umfang
App-Code ~30–40 Zeilen in 2 Dateien (`OrderExecutor.swift`, ggf. Kommentar `OrderExecutor+Items.swift`); Grenze 250 sicher.

### Risiko
Niedrig: Ein zusätzlicher Lookup und ein Schreibpunkt; Dienst unverändert; bestehende A6-Tests zum Zeilen-Ledger bleiben gültig.
