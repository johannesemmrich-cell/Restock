# Adversary Dialog — feat-286-dienst-auftraege
Spec: docs/specs/services/claude-dienst-auftraege.md
Datum: 2026-12-07 08:09

## Checkliste
- [x] Claude ruft `add_items` mit vier Zeilen: Antwort mit `orderID` und vier `lineID`; der Auftrag liegt bereit, das Konto wird geweckt.
- [x] Die App ruft `claim`: erhält genau dieses Dokument; ein zweiter Abruf gleich danach ergibt 204.
- [x] Die App meldet das Ergebnis: 204. `get_order_result` zeigt `done` mit den Zeilen. Ein zweites Ergebnis ändert nichts.
- [x] Meldet die App nichts, geht derselbe Auftrag nach 10 Minuten beim nächsten Abholen erneut hinaus, mit derselben Kennung.
- [x] Holt die App 7 Tage nicht ab, zeigt `get_order_result` `expired`, und der Auftrag wird nie mehr ausgegeben.
- [x] **AC-1 Schema-Prüfer:** `oneOf` nimmt einen Wert genau dann an, wenn genau ein Zweig passt (kein und zwei Treffer ergeben `oneOf`); `enum`, `minItems`, `minProperties` weisen mit ihrem Wort ab; ein falsch gebautes Wort (leeres `oneOf`, `enum` mit einer Zahl) und jedes weiterhin unbekannte Wort lassen das Laden scheitern; alle Tests der Abschrift aus D3 bleiben grün.
- [x] **AC-2 Beispiele:** Jede Datei `valid/order-*.json` besteht `checkOrder`, jede `invalid/order-*.json` scheitert; ebenso `result-*.json` an `checkResult`. Zusätzlich scheitern: unmöglicher Zeitpunkt in `expectedLastModified`, U+0000 in einem Text, und beim Ergebnis doppelte `lineID`, `added` ohne `itemID`, `invalid` mit `itemID`, `lines` zusammen mit `itemID`.
- [x] **AC-3 Abholen:** Ein gespeicherter Auftrag geht an genau ein Gerät, unverändert und ältester zuerst; zwei gleichzeitige Abrufe bekommen nie denselben Auftrag. Ohne Ergebnis geht er nach 9 Minuten 59 Sekunden nicht, nach 10 Minuten wieder hinaus, mit derselben Kennung, auch an ein anderes Gerät. Ein Auftrag mit Ergebnis geht nie wieder hinaus.
- [x] **AC-4 Ergebnis:** Nur das Gerät, das den Auftrag hält, meldet (`stored`). Ein zweites Ergebnis desselben Geräts, auch mit anderem Inhalt, ist `repeat` und lässt das gespeicherte unverändert. Ein Ergebnis zu einem nie abgeholten, unbekannten oder von einem anderen Gerät gehaltenen Auftrag ist `refused` und speichert nichts.
- [x] **AC-5 Werkzeugliste:** `/mcp` bietet genau zehn Werkzeuge: die vier aus D5, `get_order_result` (schreibgeschützt) und die fünf Schreibwerkzeuge mit `readOnlyHint: false`, `destructiveHint: false`.
- [x] **AC-6 Aufträge der Werkzeuge:** Jedes Schreibwerkzeug speichert genau einen Auftrag des Kontos, dessen Dokument dem Vertragsbeispiel seiner Art gleicht (bis auf die vom Dienst vergebenen Kennungen): `add_items` ohne und mit `storeID`, `check_off`, `check_off` mit `undo` (Art `uncheck`), `update_item`, `move_item`, `withdraw_item`. Die Antwort trägt `orderID`, `state: "pending"` und bei `add_items` die Zeilen mit `lineID` und `text`. Kennungen in Kleinbuchstaben werden angenommen und groß gespeichert.
- [x] **AC-7 Ablehnung der Werkzeuge:** (a) Eine Verletzung der Vertragsform ergibt genau den festen Satz „Eingabe ungültig. …“ mit `isError`: keine Zeile, 51 Zeilen, Zeile nur aus Leerraum, 201 Unicode-Zeichen (200 Emoji sind erlaubt), keine UUID als `itemID` oder `storeID`, Zeitpunkt mit Millisekunden oder 30. Februar, `fields` leer, `quantity` 0, `unit` mit 21 Zeichen, `note` mit 501 Zeichen, U+0000 in einem Text. (b) Ein unbekanntes Argument (`name`, `price` in `fields`, `account` oben) oder ein falscher Typ wird von der Eingabeprüfung abgewiesen (Protokollfehler oder `isError`). In beiden Fällen: nichts gespeichert, kein Weckruf, kein Wert der Eingabe in der Antwort. Ohne Konto im Token speichert kein Werkzeug.
- [x] **AC-8 Stand:** `get_order_result` zeigt `pending` (auch während ein Gerät den Auftrag hält), nach dem Ergebnis `done` (bei `add_items` mit den Zeilen aus `result-add_items.json`) oder `rejected` mit `reason` und `itemID` (aus `result-stale.json`, `result-missing.json`, `result-invalid.json`). Der Text des Auftrags steht nie in der Antwort. Eine unbekannte Kennung und ein Text, der keine UUID ist, ergeben den Satz „Auftrag nicht gefunden.“ mit `isError`.
- [x] **AC-9 Verfall:** Ein Auftrag ohne Ergebnis wird 6 Tage 23 Stunden nach dem Anlegen noch ausgegeben und als `pending` gemeldet; ab 7 Tagen wird er nie mehr ausgegeben, und `get_order_result` meldet `expired`. Ein Auftrag mit Ergebnis bleibt `done` bzw. `rejected`, auch nach 7 Tagen. Ein Ergebnis des haltenden Geräts, das nach 7 Tagen eintrifft, wird gespeichert und hat Vorrang.
- [x] **AC-10 `POST /app/orders/claim`:** Antworten und Reihenfolge wie in der Tabelle (503, 405, 401, 400, 204, 200); der Körper bei 200 ist das Auftragsdokument; jede Antwort trägt `no-store`; ein Claude-Token ergibt 401.
- [x] **AC-11 `POST /app/orders/result`:** Antworten und Reihenfolge wie in der Tabelle (503, 405, 401, 400, 415, 413, 400, 204, 409); jedes `valid/result-*.json` wird zu seinem abgeholten Auftrag mit 204 angenommen, jedes `invalid/result-*.json` ergibt 400 und speichert nichts; die Wiederholung ergibt 204 ohne Wirkung; ein Claude-Token ergibt 401.
- [x] **AC-12 Trennung zweier Konten:** Ein Auftrag von Konto A ist für Konto B nicht abholbar (204), B kann kein Ergebnis dazu melden (409, nichts gespeichert), und `get_order_result` von B antwortet wie bei einer unbekannten Kennung. Ein Werkzeugaufruf von A legt nie eine Zeile für B an. Die App-Sitzung gilt nicht an `/mcp`, das Claude-Token nicht an `/app/orders/*` (Kreuz-Test).
- [x] **AC-13 Weckruf:** Jeder gespeicherte Auftrag ruft den Waker genau einmal mit dem Konto des Tokens; eine Ablehnung ruft ihn nicht; ein Waker, der scheitert oder hängt, ändert Antwort und gespeicherten Auftrag nicht.
- [x] **AC-14 Konto löschen:** `POST /auth/delete` entfernt alle Aufträge des Kontos samt Ergebnissen; die eines anderen Kontos bleiben.
- [x] **AC-15 Anleitung:** höchstens 2048 Bytes; nennt alle zehn Werkzeuge und kein anderes; enthält die Regeln zu Bestätigung, „liegt bereit“, `stale`, `duplicate`, `expired`; der Satz „noch nicht möglich“ ist entfernt.
- [x] **AC-16 Vertrag und Image:** Der Vertrag beschreibt die zwei Wege, den Verfall, „nur das haltende Gerät meldet“, die Schreibwerkzeuge und die Zusatzregeln der Formprüfung (Kalenderzeitpunkt, U+0000 und Surrogate, doppelte Kennungen); `scripts/test_claude_contract.py` bleibt grün; das Image führt beide Schemadateien (Prüfung in `server.yml`).
- [x] **AC-17 Kein Inhalt im Log:** Keine Logzeile des Dienstes trägt einen Zeilentext, eine Notiz oder eine Kennung; Fehler der neuen Wege und Werkzeuge erscheinen nur als feste Ereignisse („orders failed“, „mcp tool failed“). Ein Datenbankfehler an einem der zwei Wege ergibt 500 ohne Körper mit `no-store`.

## Dialog

### Runde 1
**Adversary:** Je Checklistenpunkt ein Beweis aus Dienstcode und Test; ganze Suite selbst gefahren (`server/scripts/test-local.sh`, mit den Rechner-Sperren): Typprüfung ohne Fehler, 434 Tests, 434 bestanden, 0 fehlgeschlagen, 0 übersprungen; `python3 scripts/test_claude_contract.py`: 8 Tests grün. Alle 22 Punkte belegt.
- Expected Behavior 1 (add_items mit vier Zeilen, Weckruf): belegt. Code reference: server/src/mcp.ts:75 (`place`: speichern, dann losgelöst wecken); Test `mcp-write.test.ts` › „AC-6: jedes Schreibwerkzeug …“.
- Expected Behavior 2 und 3 (claim liefert das Dokument, danach 204; Ergebnis 204, `done`, zweites ändert nichts): belegt am echten Dienst. Code reference: server/src/app-orders.ts:41 (`claim`), server/src/app-orders.ts:50 (`result`); Test `mcp-tuer.test.ts` › „D6 Kette …“ (Werkzeugaufruf über `/mcp`, Abholen und Melden über HTTP, Lesen über `/mcp`).
- Expected Behavior 4 und 5 (Rückholung nach 10 Minuten, Verfall nach 7 Tagen): belegt. Code reference: server/src/orders.ts:70 (`open`: Bedingung in Unterabfrage und äußerer Anweisung); Tests `orders-db.test.ts` › „AC-3: ohne Ergebnis …“, „AC-9 …“.
- AC-1: belegt. Code reference: server/src/schema.ts:94 (`oneOf`: genau ein Zweig), server/src/schema.ts:52 (falsch gebaute Wörter scheitern beim Laden); Test `schema.test.ts` › „D6 AC-1 …“, „AC-12 …“.
- AC-2: belegt, 7 gültige und 16 ungültige Auftragsbeispiele, 6 gültige und 3 ungültige Ergebnisbeispiele. Code reference: server/src/orders.ts:51 (`checkOrder`), server/src/transcripts.ts:17 (`instant`, wiederverwendet).
- AC-3, AC-4: belegt. Code reference: server/src/orders.ts:75 (`claimOrder`, eine Anweisung mit `FOR UPDATE SKIP LOCKED`), server/src/orders.ts:88 (`putResult`).
- AC-5 bis AC-8: belegt. Code reference: server/src/mcp.ts:82 (`registerOrders`), server/src/write-tools.ts:30 (`itemOrder`), server/src/write-tools.ts:46 (`resultAnswer`).
- AC-9: belegt. Code reference: server/src/orders.ts:106 (`orderState`: Ergebnis vor Verfall).
- AC-10, AC-11: belegt. Code reference: server/src/app-orders.ts:30 (`caller`: 503, 405, 401, 400), server/src/main.ts:213 (Routentabelle).
- AC-12: belegt, `account_id` in jeder Anweisung. Tests `orders-db.test.ts` › „AC-12 …“, `app-orders.test.ts` › „AC-12 …“, `mcp-write.test.ts` › „AC-12 …“, `anmeldung-kreuz.test.ts` (Claude-Token an beiden neuen Wegen 401).
- AC-13: belegt für scheiternden, werfenden und hängenden Waker. Code reference: server/src/main.ts:230 (Waker entsteht vor dem MCP-Handler).
- AC-14: belegt, `ON DELETE CASCADE` in `server/migrations/006_orders.sql`. Code reference: server/src/accounts.ts:75
- AC-15: belegt, Anleitung 1748 Bytes, nennt nur die zehn Werkzeuge. Code reference: server/src/anleitung.ts:1
- AC-16: belegt, Vertrag ergänzt, Strukturtest grün, `server.yml` prüft beide Schemadateien und die Migration im Image.
- AC-17: belegt. Code reference: server/src/app-orders.ts:67 (`safe`: 500 und „orders failed“).
- Frage an den Implementierer: Schließt ein Test die Kette, oder legt sich jeder seinen Ausgangszustand selbst zurecht? Und ist der Weckruf im echten `start()` mit dem MCP-Handler verbunden?

**Implementierer:** Die Kette schließt `mcp-tuer.test.ts` › „D6 Kette“ am echten `start()` mit HTTP und Postgres: nichts wird von Hand in die Tabelle gelegt, der Auftrag entsteht über das Werkzeug. Der Waker wird in `start()` vor dem MCP-Handler erzeugt und ihm übergeben (server/src/main.ts:230); ohne APNs-Einstellungen ist er ohne Wirkung, deshalb zeigt der Ketten-Test ihn nicht. Befunde der Runde 1: keine.

### Runde 2
**Adversary:** Angriffe mit eigenen Wegwerf-Skripten gegen ein eigenes Wegwerf-Postgres und den echten Dienst:
- Grenzen auf die Millisekunde: Rückholung bei 9:59,999 nichts, bei 10:00,000 derselbe Auftrag; `pending` bei 7 Tagen minus 1 ms, `expired` und nicht mehr abholbar bei genau 7 Tagen. Ergebnis für einen verfallenen, nie abgeholten Auftrag: `refused`.
- Kontotrennung: fremdes Konto holt nichts, meldet nichts (auch mit derselben Gerätekennung), sieht `unknown`; SQL-artiger Text und Kennung mit Zeilenumbruch: `unknown`.
- Wettlauf nach Rückholung (altes und haltendes Gerät melden gleichzeitig): genau `refused` und `stored`, gespeichert ist das Ergebnis des haltenden Geräts. 20 gleichzeitige Abrufe bei 5 Aufträgen: 5 verschiedene, keiner doppelt, keiner verloren.
- CHECKs der Migration mit direktem INSERT/UPDATE: Kennung klein, `doc.id` ungleich `id`, Version 2, falsche Art, halbe Abholung, Ergebnis ohne Abholung, falsche `orderID`, falsches `outcome`, unbekanntes Konto: alle abgewiesen, kein halber Zustand.
- `/app/orders/result` am echten Dienst: kaputtes UTF-8, BOM, leerer Körper, 60000 verschachtelte Klammern, `orderID` klein, doppelte `lineID`: 400; 65537 Byte: 413; falscher Inhaltstyp: 415; fremdes Konto: 409; genau 65536 Byte: 204; alle ohne Körper mit `no-store`. Antwort von `claim`: nur die Schlüssel des Auftrags, kein Spaltenwert.
- Werkzeuge: `__proto__` in `fields`, 1001 Zeilen, überlange Texte: abgewiesen, nichts gespeichert, kein Wert in der Antwort.
- Weckruf im echten `start()` mit APNs-Einstellungen, einem Gerät und einem Spion auf `http2.connect`: nach einem `add_items` genau ein Verbindungsversuch zu Apples Sandbox, nach einem abgelehnten Auftrag keiner.
- Angepasste Tests (`testmodus`, `auth`, `mcp-read`, `mcp-tuer`, `anmeldung-kreuz`, `fixtures`): nur Listen und Tabellen ergänzt, keine Schärfe verloren.
- Nicht selbst ausgeführt (Skripte vom Werkzeug abgelehnt): Schema-Randfälle (`oneOf` mit überlappenden Zweigen, Prototyp-Schlüssel, Surrogate, 30. Februar); belegt nur über die Tests der Umsetzung und durch Lesen des Codes.

Befunde (alle LOW, keiner blockiert):
- F001 (LOW, edge_case): Die Verdrahtung des Wakers in `start()` hat keinen eigenen Test; richtig ist sie, belegt durch die Probe oben. Code reference: server/src/main.ts:230
- F002 (LOW, spec_violation): `toUpperCase()` machte aus vier Ligaturen „ﬀ“ acht „F“; eine Kennung, die keine UUID ist, wurde so formgültig, statt „Eingabe ungültig“ zu ergeben (AC-7). Kein Datenleck. Code reference: server/src/write-tools.ts:19
- F003 (LOW, anti_pattern): Die Eingabeprüfung der MCP-Bibliothek nennt den Namen eines unbekannten Arguments, nie einen Wert; dasselbe Muster wie in D5, von der Spec gedeckt. Code reference: server/src/mcp.ts:56
- F004 (LOW, edge_case): `/app/orders/result` liest den Körper ganz, bevor 413 kommt; begrenzt durch das 1-MiB-Limit der Brücke, wie bei `/app/transcript`. Code reference: server/src/app-orders.ts:50
- F005 (LOW, regression): `lockIsFree` in `migrate.test.ts` stellt sich jetzt bis 20 s an, statt 5 s zu probieren; eine hängen gebliebene Sperre fällt weiter auf.

**Implementierer:** F002 behoben: Kennungen werden nur noch in den Buchstaben a bis f groß geschrieben (server/src/write-tools.ts:19), dazu drei Testfälle mit Ligaturen in `mcp-write.test.ts` › „AC-7: was die Form des Vertrags verletzt …“ (`move_item`, `check_off`, `add_items`). F001: nicht nachgezogen; die Verdrahtung ist eine Zeile, typgeprüft und durch die Probe des Prüfers belegt, ein Test über `http2.connect` gehört zum Weckruf (D7). F003, F004: Verhalten wie in D5 und D3, von Spec und Vertrag gedeckt. F005: Absicht; mit den zusätzlichen Datenbank-Tests kam die alte Probe nie zum Zug, weil wartende Migrationen immer vor ihr an der Reihe waren. Nach der Korrektur von F002 ist die ganze Suite erneut grün gelaufen (siehe `server-test-output.txt`).

## Herkunft der Vorbedingungen

keine (alle Beweise stammen aus eigenen Läufen des Prüfers: Gesamtlauf mit 434 Tests, eigenes Wegwerf-Postgres, eigene Proben nur im Scratchpad; kein Zustand aus dem Verlauf der Umsetzung wurde übernommen. `precondition_origins` ist für dieses Projekt nicht eingerichtet.)

## Belegte Codestellen (Zitate, je Zeile)
Code reference: server/src/accounts.ts:75
Code reference: server/src/anleitung.ts:1
Code reference: server/src/app-orders.ts:30
Code reference: server/src/main.ts:230
Code reference: server/src/mcp.ts:75
Code reference: server/src/orders.ts:75
Code reference: server/src/schema.ts:94
Code reference: server/src/transcripts.ts:17
Code reference: server/src/write-tools.ts:19

## Verdict

**VERIFIED** (nach zwei Runden; fünf LOW-Befunde, F002 behoben; kein AC verletzt).

Tests: 435 bestanden, 0 fehlgeschlagen, 0 übersprungen (`server/scripts/test-local.sh`, zwei Läufe nach der Korrektur; der Prüfer fuhr die Suite zuvor selbst mit 434 Tests). Checkliste: 22 von 22 Punkten belegt.

## Geprüfte Dateien

- sha256:6bedc5d4ae5fc4abd3db3e5058a6305e82a78c8535a004d27f9a218e11256d49  server/src/accounts.ts
- sha256:7c688ca7c1e74066302c6e8bf7d131732436b9e6af0cc249f55c9147ddb5f6d6  server/src/anleitung.ts
- sha256:4cfe78c1c7ed36c173df66cff85c09ea0da6a74ed56beb12c6712eebf1d189c5  server/src/app-orders.ts
- sha256:b6496f90a0f309d9d3a57413b5709203549ee3cf4a9e58ed605fd059ee041820  server/src/main.ts
- sha256:30c108522a09521fc64f882ee2ac1bc5e4056d52ee3f9a3eb9cdeda452787f8d  server/src/mcp.ts
- sha256:fcbef707e51f0b408b1109692ef0e6a4e7a87aef3fb6d0182c7764a26c6ac764  server/src/orders.ts
- sha256:db17e309f0d0a49fe7a6d5f046b3d518f0ea57414c825482a02565715c3558b2  server/src/schema.ts
- sha256:1d4d6274e379fb7d10b2ada68e1e6cf82db0440f4ae984948bc7765e54e4a468  server/src/transcripts.ts
- sha256:0abe6fe8452e004e86e454821c4eae199477ec3a87273399d625a6cda2cb65cc  server/src/write-tools.ts

## Prüfbasis

- base: d7a5dc0a6126bb2dc2fc6a74bfa421f5ed164d09
- blob:96e1542b5eb4033ac277d26041340ce75d224bd9  server/src/accounts.ts
- blob:2bc0542edb27cf60b2aaa87c7de34f4252f42ae2  server/src/anleitung.ts
- blob:054f1024bb2367d7d5472770f7cba24854acbcc8  server/src/app-orders.ts
- blob:b6119f736df1808fb2add1e049d4a42960963f88  server/src/main.ts
- blob:6a43d91ba464d228503fff17228e72aebde30c7a  server/src/mcp.ts
- blob:d01ce98a9fd4c713640b0b45ed50bf0ebed2eb68  server/src/orders.ts
- blob:cd068c1a76aeae3bad74370686df123ac1934195  server/src/schema.ts
- blob:7098aa48251316a3ab7dce89ec4bae4c42982f61  server/src/transcripts.ts
- blob:9e528598326496e9c2ebb0da65cd37ea881e5c1d  server/src/write-tools.ts
- fp:cd4c7abba9484bd966eead3eb3062ec75cafbd8961714dc9ec7649f4b4ef8032  server/src/accounts.ts
- fp:27b0704914848a2c25ae9275d8bae970ff0a8541165d142e11787acacbfce5f7  server/src/anleitung.ts
- fp:00781760ee68f6c64dc886185af1b08b7fd7c7e6c6c6db99afd654543070a0bf  server/src/app-orders.ts
- fp:2f6d95539418bfead7a310f44aa9e751750a0f805995d67055b102f61319e302  server/src/main.ts
- fp:c0ebfca0b54736b55b0cc94eb946886773f834ac6e8da106f1a4f1535f220928  server/src/mcp.ts
- fp:d5bd80d06da1875841ae5e463d66cd8a329077fe38456286d2645d8811e833f6  server/src/orders.ts
- fp:1896371c848f2dc6b25f5bb2132e37c7506810930689a1e0758ae629c2ad7bf2  server/src/schema.ts
- fp:b27d01e84145f236d44ffd50f084558b17f26efe423bac4aca0832b32493eb55  server/src/transcripts.ts
- fp:54f78e79563b89f136fdbce6b40919c907cd13b25521af119059049861d43aa4  server/src/write-tools.ts
