# Adversary Dialog — fix-343-ergebnis-ledger
Spec: docs/specs/services/claude-auftraege-ergebnis-ledger.md
Datum: 2026-12-09 17:15

## Checkliste
- [x] **AC-1 (Kern, fünf Arten auf Artikeln):** Given ein ausgeführter `check_off`, `uncheck`, `update_item`, `move_item` oder `withdraw_item`, dessen Rückmeldung verloren ging / When der Dienst denselben Auftrag erneut ausgibt / Then meldet die App Byte für Byte dasselbe Ergebnis (`done`) statt `stale` oder `missing`, ohne zu speichern oder abzugleichen (#343-T1 bis #343-T5).
- [x] **AC-2 (`add_items`):** Given ein ausgeführter `add_items`, dessen Rückmeldung verloren ging / When der Auftrag erneut ausgegeben wird / Then meldet die App dasselbe Ergebnis mit `lines`, legt keinen zweiten Artikel an und schreibt das Zeilen-Ledger weiter wie in A6 (#343-T6, #343-T12).
- [x] **AC-3 (Ablehnungen gemerkt):** Given eine Ablehnung aus der Zustandsprüfung (`stale`, `missing`, `invalid` aus `fits`, `missing` des Ladens bei `add_items`) / When der Auftrag erneut ausgegeben wird, auch nachdem sich der Artikel so geändert hat, dass er jetzt `done` wäre / Then bleibt das gemerkte Ergebnis (#343-T7).
- [x] **AC-4 (Form zuerst):** Given eine bekannte `orderID` / When ein Körper mit derselben `id` und verletzter Form ankommt / Then lautet das Ergebnis `rejected/invalid` und nicht das gemerkte; Form-`invalid` wird nie gemerkt (#343-T8).
- [x] **AC-5 (Fehler nicht gemerkt):** Given ein Lese- oder Speicherfehler (`stopped(.executionFailed)`) / When der Auftrag nach 10 Minuten wiederkommt / Then ist kein Eintrag im Ergebnis-Ledger und die Ausführung läuft vollständig (#343-T9).
- [x] **AC-6 (Ort, Frist, Abmeldung, Inhalt):** Given das Ergebnis-Ledger / When es geschrieben und gelesen wird / Then liegt es unter `claudeOrderResultLedger` in der App-Gruppe, gilt 60 Tage (59 Treffer, 61 Tage kein Treffer, alte Einträge beim Schreiben entfernt), wird von einer Abmeldung nicht gelöscht, enthält keinen Fingerabdruck und wird erst nach Speichern und Abgleich-Anstoß, vor dem Melden geschrieben (#343-T10, #343-T13).
- [x] **AC-7 (anderes Gerät, Restrisiko):** Given ein leeres Ergebnis-Ledger (Rückholung an ein anderes Gerät) / When der Auftrag ausgeführt wird / Then gilt weiter `stale` bzw. `missing`; das Restrisiko steht im Vertrag (#343-T11, #343-T17).
- [x] **AC-8 (Puller, je Art):** Given je Art eine erste Meldung, die offline scheitert / When der Dienst den Auftrag erneut ausgibt und `pull()` läuft / Then ist das zweite Ende `done`, der Container verändert sich nicht ein zweites Mal und der gesendete Körper entspricht dem ersten (#343-T15).
- [x] **AC-9 (Vertrag, nur ergänzt):** Given `docs/vertrag/claude-verbindung.md` / When die Korrektur fertig ist / Then enthält „Zustellung“ den Halbsatz und folgt dem Absatz „Jede Zeile von `add_items` …“ der neue Absatz im vorgegebenen Wortlaut; kein bestehender Satz ist geändert oder entfernt (#343-T17).
- [x] **AC-10 (Spec-Korrekturen):** Given die Specs A7 und A6 / When die Korrektur fertig ist / Then sind alle in „Scope“ aufgeführten Stellen (A7: Z. 72, 131, 168 bis 174, 258, 281, 285, 286, 287, 288, 333, 336, 344; A6: Z. 41 und 191 bis 195) angepasst und kein Satz mehr verlangt „kein Ledger für die fünf Arten“ (#343-T17).
- [x] **AC-11 (Umfang und Bestand):** Given der Diff und die Bestandssuite / When gezählt und gelaufen wird / Then höchstens 250 Zeilen App-Code in höchstens einer App-Datei, keine Funktion über 50 Zeilen, die angepassten A7-Tests (T18, T22, T23, T24, T25) und alle A6-Tests zum Zeilen-Ledger grün (#343-T14, #343-T16, #343-T18).
- [x] **AC-12 (Durchlauf):** Given `server/scripts/dev-up.sh`, ein Wegwerf-Vorschaltdienst, der das erste `POST /app/orders/result` mit 503 beantwortet, und ein eigener Wegwerf-Simulator / When ein `check_off` ausgeführt, `claimed_at` um 11 Minuten zurückgestellt und die App in den Vordergrund geholt wird / Then zeigt `get_order_result` `done` (nicht `stale`) und der Artikel bleibt abgehakt (#343-T19).

## Dialog

### Runde 1
**Adversary:** Angriffe: Form-invalid mit bekannter ID, Speicherfehler, verfallene Eintraege, Schreibreihenfolge, Abmeldung, Nebenlaeufigkeit, add_items mit Zeilen-Ledger.
- Form zuerst: `result` startet als rejected/invalid, `decide` wird nur in den formgueltigen Zweigen gerufen; Form-invalid wird nie gemerkt/beantwortet. (AC-4)
Code reference: SmartCart/Claude/OrderExecutor.swift:66
- Lookup/Schreibpunkt: `decide` liest das Ergebnis-Ledger, sonst run, merkt nur `result != nil`; nil (Lese-/Speicherfehler, `context.rollback()` + `return nil` in change/add) wird nicht gemerkt. (AC-1, AC-3, AC-5)
Code reference: SmartCart/Claude/OrderExecutor.swift:83
- Schreibreihenfolge: `change` ruft `push` vor `return done`, `add` ruft `ledger.record` und `push` vor dem Rueckgabewert; `remember` danach in `decide`. (AC-6, AC-2)
Code reference: SmartCart/Claude/OrderExecutor+Items.swift:32
Code reference: SmartCart/Claude/OrderExecutor.swift:166
- Frist/Ort/Abmeldung: gemeinsamer Filter `keepDays` (>= Grenze, 59 Tage Treffer, 61 nicht), `remember` baut aus gueltigen Eintraegen neu auf (alte fallen weg); Schluessel kommt nur in OrderExecutor.swift vor, kein Fingerabdruck, kein Loeschen bei Abmeldung (grep). (AC-6)
Code reference: SmartCart/Claude/OrderExecutor.swift:26
- Byte-Gleichheit: gemerkt wird das Ergebnis ohne orderID/itemID, `at` wird beim Lesen entfernt, orderID/itemID und sortedKeys werden wie zuvor aufgebaut; Puller-Test T15 vergleicht die gesendeten Koerper je Art. (AC-1, AC-8)
Code reference: SmartCart/Claude/OrderExecutor.swift:75
- Nebenlaeufigkeit: `pulling`-Wache im Puller serialisiert Durchgaenge; remember liest/schreibt ohne await. Kein Fund.
- Anderes Geraet: leeres Ledger -> normale Pruefung, stale/missing (Test T11, Vertragsabsatz). (AC-7)
- Bestand: nur OrderExecutor.swift geaendert, 30+/6- Zeilen, laengste Funktion `add` (~38 Zeilen, unveraendert), `execute` 19. (AC-11)
- Vertrag: 10 Zeilen hinzu, 1 Zeile (Klammer in Zustellung) erweitert wie vorgegeben; Absatz nach „keiner haelt die App auf.“. Spec A7/A6: Stellen angepasst, verbleibende „weder Ledger“ nur im Changelog (Verlauf, laut Spec zulaessig). (AC-9, AC-10)
- Lauf: scripts.test_claude_folder_targets 34 Tests OK (eigener Lauf); Swift 100 Tests gruen laut Beleg green-targeted.txt (eigener Lauf wegen fremder Sperren nicht erreicht).
- AC-12: durchlauf-simulator.txt (Commit 2e5d77f, nur Artefakte): erstes Ergebnis 503 zurueckgehalten, claimed_at -11 min, zweite Ausgabe, byte-gleicher Koerper, Dienst 204, get_order_result done, Artikel bleibt abgehakt, kein zweites Speichern (generatedAt unveraendert). PROVEN.
**Implementierer:** keine Einwaende.

### Runde 2
**Adversary:** Zweiter Angriff auf Randfaelle: (a) Ablehnung `missing` bei noch nicht synchronisiertem Artikel bleibt gemerkt (Spec-gewollt, AC-3). (b) Bekannte ID mit anderer Art und gueltiger Form liefert das gemerkte Ergebnis (Spec: kein Fingerabdruck, Inhalt unveraenderlich). (c) `remember`: JSON-Serialisierung scheitert nur bei nicht-JSON-Werten; Ergebnisse enthalten nur Strings/Doubles. (d) Zeilen- und Ergebnis-Ledger getrennte Schluessel; add_items-Treffer umgeht das Zeilen-Ledger bewusst (Test T6/T12). (e) Wachstum des Ledgers ohne Obergrenze innerhalb 60 Tagen (wie Zeilen-Ledger), LOW, kein Fund.
Code reference: SmartCart/Claude/OrderExecutor.swift:29
**Implementierer:** n/a

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`)

## Verdict

Confirmations: AC-1..AC-12 CONFIRMED (Belege siehe Runde 1). Findings: keine.
Code reference: SmartCart/Claude/OrderExecutor.swift:71

VERDICT: VERIFIED

## Geprüfte Dateien

- sha256:3456cc539b1349a793f3b3b8e723c4045722ed454843aa074e000face3d6be34  SmartCart/Claude/OrderExecutor.swift

## Prüfbasis

- base: 436c93d88d6e4b2bcae73af50bd92dcb817b01d1
- blob:5cef22db9ec0c5f3a9dfb3ee42d58652d34a6a63  SmartCart/Claude/OrderExecutor.swift
- fp:a9fbf1684dd107e2412cd40ea8a12672ad7c6fc928b1884d2576b4a4f839e3a1  SmartCart/Claude/OrderExecutor.swift

## Geprüfte Dateien

- sha256:a0b9dc327e84454e26fadda5648282d6df5b29b64709e3cd4af9319677fcce35  SmartCart/Claude/OrderExecutor+Items.swift
- sha256:3456cc539b1349a793f3b3b8e723c4045722ed454843aa074e000face3d6be34  SmartCart/Claude/OrderExecutor.swift

## Prüfbasis

- base: 436c93d88d6e4b2bcae73af50bd92dcb817b01d1
- blob:36397c1742a6670ca6a33de5f6d81ef6ef76c629  SmartCart/Claude/OrderExecutor+Items.swift
- blob:5cef22db9ec0c5f3a9dfb3ee42d58652d34a6a63  SmartCart/Claude/OrderExecutor.swift
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  SmartCart/Claude/OrderExecutor+Items.swift
- fp:a9fbf1684dd107e2412cd40ea8a12672ad7c6fc928b1884d2576b4a4f839e3a1  SmartCart/Claude/OrderExecutor.swift
