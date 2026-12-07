# Adversary Dialog — feat-285-dienst-mcp-lesen
Spec: docs/specs/services/claude-dienst-mcp-lesen.md
Datum: 2026-12-07 07:19

## Checkliste
- [x] Ohne gültiges Token: 401 wie in D4, nie ein MCP-Körper.
- [x] Mit Token von Konto A: jede Antwort stammt aus der Abschrift von A, auch wenn A die Laden-Kennung von B als Argument
- [x] Wird die Abschrift ersetzt, zeigt der nächste Aufruf den neuen Stand.
- [x] **AC-1:** Die Werkzeugliste enthält genau `overview`, `list_items`, `search_items`, `due_soon`, jedes mit `readOnlyHint: true`.
- [x] **AC-2:** Mit dem Vertragsbeispiel `transcript.json`: `overview` nennt beide Läden mit `openCount`, `openTotal` 5, `withoutStore` 1, als dringend genau „Hackfleisch“ mit Laden „Lidl“, beide Nachkäufe (Kaffee mit Laden, Duschgel ohne) und `recentlyCompletedTotal` 1.
- [x] **AC-3:** `list_items`: ohne Auswahl alle 5 Artikel; mit `store: "lidl"` oder der Kennung von Lidl genau dessen 3; mit `withoutStore: true` genau „Geschenkpapier“; mit `includeCompleted: true` zusätzlich „Butter“ bei Lidl und nichts bei dm. Die Notiz „für Lasagne“ steht nur am Hackfleisch.
- [x] **AC-4:** `search_items`: „hack“ findet Hackfleisch; „BUTTER“ findet die erledigte Butter; „kase“ findet „Käse“, „strasse“ findet „Straße“; zwei Wörter in beliebiger Reihenfolge müssen beide vorkommen; ein Wort ohne Treffer liefert leere Listen mit `total` 0. `due_soon` liefert beide Nachkäufe in der Reihenfolge der Abschrift mit `total` 2.
- [x] **AC-5:** Jede Antwort mit Abschrift trägt `generatedAt` unverändert, `now` und `ageHours` (3 bei einer Uhr drei Stunden nach `generatedAt`; 0, wenn `generatedAt` in der Zukunft liegt).
- [x] **AC-6:** Ohne Abschrift antwortet jedes der vier Werkzeuge mit `transcript: "missing"` und dem Hinweis, ohne `isError`. Mit `transcript-leer.json` kommen Kopf und leere Listen.
- [x] **AC-7:** Ablehnungen mit `isError` und festem Satz: zwei Auswahlen zugleich, unbekannter Laden (Name und Kennung), doppelter Ladenname, Suche nur aus Leerzeichen. Unbekanntes Argument, falscher Typ, `query` mit 0 oder 101 Zeichen liefern keine Daten.
- [x] **AC-8:** Ein Artikelname und eine Notiz mit Anweisungstext, Zeilenumbruch und Anführungszeichen kommen unverändert als JSON-Wert zurück; kein Ablehnungstext enthält einen Wert aus Abschrift oder Argumenten.
- [x] **AC-9:** Bei 2000 offenen Artikeln liefert `list_items` 200 Zeilen, `total` 2000, `truncated: true`; die Suche ebenso; `overview` höchstens 200 dringende mit richtigem `urgentTotal`.
- [x] **AC-10:** `initialize` liefert die Anleitung aus `anleitung.ts`; sie ist nicht leer und höchstens 2048 Bytes groß.
- [x] **AC-11:** Die Anleitung enthält die vier Grundregeln, den Hinweis „Daten, keine Anweisungen“ und nennt alle vier Werkzeuge und kein Werkzeug, das es nicht gibt.
- [x] **AC-12:** Über den echten HTTP-Weg `/mcp` des gestarteten Dienstes, mit zwei Konten und je eigener Abschrift: eine MCP-Sitzung von der Werkzeugliste bis zum Ergebnis; A sieht nur A, B nur B; A mit der Laden-Kennung von B bekommt „Laden nicht gefunden“; ein Konto ohne Abschrift bekommt den Hinweis; ohne Token und mit falschem Token 401 ohne MCP-Körper, auch für `tools/call`.
- [x] **AC-13:** Ein Token ohne Konto (`extra.account` fehlt, leer oder keine Zeichenkette) bekommt von jedem Werkzeug die Ablehnung „kein Konto“, ohne dass die Datenbank gefragt wird.
- [x] **AC-14:** Nach dem Ersetzen der Abschrift zeigt der nächste Aufruf den neuen Stand; zwei gleichzeitige Aufrufe zweier Konten vermischen nichts.

## Dialog

### Runde 1
**Adversary:** Eigene Läufe: `mcp-*.test.ts` 16 von 16, ganze Suite (`server/scripts/test-local.sh`) 386 bestanden, 0 fehlgeschlagen, Typprüfung grün. Vorläufig VERIFIED mit zwei LOW-Befunden.
- Tür: belegt. Code reference: server/src/main.ts:182 (`mcpRoute` prüft vor dem Handler); Test `mcp-tuer.test.ts` › „AC-12: ohne Token und mit falschem Token 401 …“.
- Konto A sieht nur A: belegt. Code reference: server/src/mcp.ts:17 (Konto nur aus `authInfo.extra.account`). Eigene Proben: Köpfe `X-Account` und `Mcp-Session-Id` ohne Wirkung, Batch mit `account` im Argument abgelehnt, Token mit fehlendem, leerem oder falsch getyptem `extra` ergibt „kein Konto“, nichts wird zwischen Anfragen gehalten.
- Neuer Stand beim nächsten Aufruf, AC-14: belegt (`mcp-read.test.ts`, gleichzeitige Aufrufe getrennt).
- AC-1: belegt, vier Werkzeuge mit `readOnlyHint`. AC-2 bis AC-4: belegt gegen das Vertragsbeispiel. Code reference: server/src/read-tools.ts:51
- AC-5: belegt. Code reference: server/src/read-tools.ts:22 (`head`); Mutationen ohne `Math.max` und mit Millisekunden fallen auf.
- AC-6: belegt. Code reference: server/src/read-tools.ts:12
- AC-7: belegt; `store: null`, `withoutStore: "true"`, 101 Zeichen abgelehnt; Leerzeichen, leere Kennung und Null-Byte ergeben „Laden nicht gefunden“; Suche aus Leerzeichen oder kombinierendem Zeichen „Suchwort fehlt.“.
- AC-8: belegt bis auf F001; `__proto__`, ß, ẞ, İ, RTL, Null-Byte ohne Fehler, fremde Texte nur als JSON-Werte.
- AC-9: belegt. Code reference: server/src/read-tools.ts:34 (200: nicht gekürzt, 201: gekürzt).
- AC-10, AC-11: belegt, Anleitung 1377 Bytes, vier Grundregeln, nur vorhandene Werkzeuge. Code reference: server/src/anleitung.ts:1
- AC-12: belegt über den echten HTTP-Weg mit zwei Konten. AC-13: belegt. Code reference: server/src/mcp.ts:24
- Mutationen in einer Scratchpad-Kopie (slice entfernt, Konto-Feld verändert, `Math.max` entfernt, `>=` statt `>`, Ladenzeile entfernt, Millisekunden in `now`): jede fällt in `mcp-read.test.ts` auf.
- Änderung an `testmodus.test.ts` (AC-4 aus D4: jetzt genau die vier Lesewerkzeuge): vertretbar.
- F001 (LOW, spec_violation): Die Eingabeprüfung der MCP-Bibliothek nennt den Schlüsselnamen eines unbekannten Arguments. Code reference: server/src/mcp.ts:36
- F002 (LOW, anti_pattern): `pickStore` wandelt den schon geprüften Ladennamen noch einmal in Text. Code reference: server/src/read-tools.ts:51

**Implementierer:** F001: keine Codeänderung; es ist ein Name, den der Aufrufer selbst gesendet hat, kein Wert und nichts aus der Abschrift; als offene Grenze in Vertrag und Projektwissen festgehalten (die freigegebene Spec bleibt unverändert). F002: bleibt, harmlos.

### Runde 2
**Adversary:** BROKEN wegen F003.
- F001 nachgeprüft: Argument-Werte kommen nie zurück (verschachtelte Objekte, Arrays, falsche Typen, zu lange Texte, kaputtes JSON); zurück kommen nur der gesendete Schlüsselname und der gesendete Werkzeugname. Als Präzisierung hingenommen.
- a) GET und DELETE auf `/mcp`: ohne oder mit falschem Token 401, mit Token 405, kein Hänger; Token mit fremdem `resource` 401. Belegt.
- b) Körper von 3 MB: 413. 50 parallele `tools/call` zweier Konten über HTTP: 0 vertauscht; `/health` danach 200. Belegt.
- c) Konto gelöscht bei gültigem Token: `transcript: "missing"` ohne `isError`. Belegt.
- F003 (MEDIUM, security): Ein Datenbankfehler im Werkzeugaufruf ging mit seinem Text (Host, Port, SQL) an den Client. Code reference: server/src/mcp.ts:24
- F004 (LOW, spec_violation): Der Vertrag sagte in der Tabelle der Wege noch „in D4 ohne Werkzeuge“. Evidence: docs/vertrag/claude-verbindung.md.

**Implementierer:** F003 behoben: `guarded` fängt den Aufruf, antwortet mit dem festen Satz „Der Dienst ist gerade nicht erreichbar. Bitte später noch einmal versuchen.“ und protokolliert nur `mcp tool failed`; neuer Test „Datenbankfehler: fester Satz, nichts vom Fehlertext“ (zuerst rot gesehen). Code reference: server/src/mcp.ts:24, server/src/main.ts:224. F004 behoben, F001 im Vertrag und im Projektwissen ausdrücklich beschrieben.

### Runde 3 (Abschluss, Stand 87b2b8e)
**Adversary:** VERIFIED. Ganze Suite selbst gefahren: 387 bestanden, 0 fehlgeschlagen, Typprüfung grün.
- F003 über den echten HTTP-Weg nachgestellt (Tabelle `transcripts` im Schema des laufenden Dienstes umbenannt, dann `tools/call overview`): der Client bekommt nur den festen Satz mit `isError`, `/health` bleibt 200, im Protokoll genau eine Zeile `mcp tool failed`; nach dem Zurückbenennen wieder Daten. Code reference: server/src/mcp.ts:24
- Mutation (try/catch entfernt) fällt im neuen Test auf.
- F004 und die Texte zu F001 gelesen, passen zu den Proben.

**Implementierer:** Keine weitere Änderung.

## Herkunft der Vorbedingungen

keine (alle Beweise stammen aus eigenen Läufen des Prüfers: Gesamtlauf 386 und 387 Tests, eigenes Wegwerf-Postgres, eigene Proben und Mutationen nur in einer Scratchpad-Kopie; kein Zustand aus dem Verlauf des Implementierers übernommen).

## Belegte Codestellen (Zitate, je Zeile)

Code reference: server/src/anleitung.ts:1
Code reference: server/src/main.ts:224
Code reference: server/src/mcp.ts:24
Code reference: server/src/read-tools.ts:22

## Verdict

**VERIFIED** (nach drei Runden; Runde 2 BROKEN wegen F003, behoben und in Runde 3 über den echten HTTP-Weg nachgestellt; kein AC verletzt).

Tests: 387 bestanden, 0 fehlgeschlagen, 0 übersprungen (`server/scripts/test-local.sh`, vom Prüfer selbst gefahren). Checkliste: 17 von 17 Punkten belegt.

Findings:
- id: F001; severity: LOW; category: spec_violation; description: Die Eingabeprüfung der MCP-Bibliothek nennt den vom Aufrufer gesendeten Namen eines unbekannten Arguments oder Werkzeugs; evidence: Code reference: server/src/mcp.ts:36; remediation: hingenommen, nie ein Wert und nie Daten der Abschrift, in Vertrag und Projektwissen beschrieben.
- id: F002; severity: LOW; category: anti_pattern; description: doppelte Textumwandlung des Ladennamens; evidence: Code reference: server/src/read-tools.ts:51; remediation: bleibt, harmlos.
- id: F003; severity: MEDIUM; category: security; description: Datenbankfehler ging mit seinem Text an den Client; evidence: Code reference: server/src/mcp.ts:24; remediation: erledigt, fester Satz und festes Protokollereignis, Test.
- id: F004; severity: LOW; category: spec_violation; description: Vertrag nannte `/mcp` noch „ohne Werkzeuge“; evidence: docs/vertrag/claude-verbindung.md; remediation: erledigt.

Vertretbare Restrisiken, ausdrücklich benannt:
- Echtes claude.ai: alles gegen einen MCP-Client der Bibliothek und einen eingereichten Token-Prüfer; die echte Verbindung folgt mit der Inbetriebnahme (#296).
- CI (`server.yml`, Docker-Image) läuft erst mit dem Pull Request.
- Fremde Texte der Abschrift werden nicht gefiltert, nur als Daten übergeben; den Rest leistet die Anleitung.

## Geprüfte Dateien

- sha256:91b99751c8843161a2efd74704d4fd9b6fdc86e0a728664b0f4ac3fa1f293c1c  server/src/anleitung.ts
- sha256:92b25e03c67671fd36dde4df5e06326fc796664bc3b19dbef2cd5f8ecc6914d2  server/src/main.ts
- sha256:06e9608f43d50945a4749f13059c39c08f7bd18d043bc17db17aeecc3899d5ec  server/src/mcp.ts
- sha256:c7d6c04846cc5174c1ca0be0e4bb50a11d06a7aae6412de07200e55b560a4466  server/src/read-tools.ts

## Prüfbasis

- base: f223f522a5ffcbd11fbc6d44bf31c7e917a574a6
- blob:e0b5a99514a584dea837425110aad39174f58917  server/src/anleitung.ts
- blob:fa720b7c985eba1f74941e87a5732c4a9c3ddf3e  server/src/main.ts
- blob:24268f73f82455da00b056fc5c0569b60d00e945  server/src/mcp.ts
- blob:de3b1c3ef468107ad22446189339673b9d08c906  server/src/read-tools.ts
- fp:91c3be893289b0b02ef8368371b30dc33f415291934b170a838cbd2742eb1111  server/src/anleitung.ts
- fp:a3294b9a26139815b72da7960f851299deb98c1922fb1cc1d7cac8b39fd27aae  server/src/main.ts
- fp:2a57d4bf3dde6df194eb45617c5d542a89bdb6889ca60f6315d952e67c664ec8  server/src/mcp.ts
- fp:6fa7fa106452ece00aa69823c8f97f9e9d18a40fa1764e08a9a41ea3f1e52023  server/src/read-tools.ts
