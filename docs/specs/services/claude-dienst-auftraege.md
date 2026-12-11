---
entity_id: claude-dienst-auftraege
type: feature
created: 2026-12-07
updated: 2026-12-07
status: draft
workflow: feat-286-dienst-auftraege
tags: [feature, server, node, mcp, auftraege, schreiben, claude-verbindung]
---

# Claude-Verbindung: Aufträge (Warteschlange, Abholen, Ergebnis) und Schreibwerkzeuge, Schritt D6 (Issue #286, Epic #279)

## Approval

- [ ] Approved

Offenlegung für die Freigabe:

1. **Nur der Dienst (`server/`), kein App-Code, keine sichtbare Änderung in der App.** Die App holt Aufträge erst mit A6 (#293) ab;
   bis dahin bleiben Aufträge beim Dienst liegen und verfallen nach 7 Tagen.
2. **Eine neue Tabelle** (`orders`, Migration 006). Sie fällt mit dem Konto (Verbindung trennen löscht alle Aufträge).
3. **Der Vertrag wird nur ergänzt**, das Format von Auftrag und Ergebnis bleibt unverändert: die zwei App-Wege, der Verfall nach
   7 Tagen, die Argumente der Schreibwerkzeuge und die Antwort von `get_order_result`.
4. **Der Dienst prüft nur die Form** eines Auftrags, nie seine Bedeutung. Ob es den Artikel gibt und ob der Stand noch stimmt,
   entscheidet die App auf dem Gerät (Vertrag, „zweite Wand“).
5. **Was beim Dienst neu liegt:** der Text der Zeilen, die Claude einträgt (z. B. „500 g Hackfleisch“), Notizen aus
   `update_item` und Kennungen von Artikeln und Läden. Es wird in diesem Schritt nicht gelöscht, solange das Konto besteht
   (siehe „Known Limitations“).
6. **Keine neue Abhängigkeit, keine Geheimnisse.**

## Purpose

Claude soll Restock befüllen können: Zutaten eines Rezepts eintragen, Artikel abhaken, ändern, verschieben, eigene Einträge
zurückziehen. Der Dienst nimmt dazu Aufträge von Claude an, gibt sie an die App aus und hält das Ergebnis, das die App meldet.
Der Dienst führt nie selbst etwas aus und spricht nie mit iCloud.

## Source

- Issue #286, Epic #279 („Regeln für jeden Schritt“).
- Vertrag `docs/vertrag/claude-verbindung.md`: „Aufträge“, „Zustellung“, „Ergebnis“, „Werkzeuge für Claude“, „Weckruf“.
- Schemata `contracts/claude/schema/order-v1.schema.json`, `result-v1.schema.json`; Beispiele `contracts/claude/valid|invalid/order-*.json`, `result-*.json`.
- Vorlagen: Loose Ends `server/src/orders.ts`, `server/src/app-routes.ts`, `server/src/mcp.ts` (Stand df675ef); Healthy Habits
  `server/src/deliveries.ts` (Stand d3888a1). Übernommene Dateien nennen in der ersten Zeile Herkunft und Anpassung.
- Kontext und Analyse: `docs/context/feat-286-dienst-auftraege.md`.

## Dependencies

| Abhängigkeit | Art | Wofür |
|---|---|---|
| D2 (#282) Konto, App-Sitzung | Vorgänger, auf `main` | Sitzung an `/app/orders/*`, Kontolöschung |
| D3 (#283) Schema-Prüfer, Abschrift | Vorgänger, auf `main` | `schema.ts`, `instant`, `badText` |
| D4 (#284) Anmeldung von Claude | Vorgänger, auf `main` | Claude-Token an `/mcp` |
| D5 (#285) MCP und Lesewerkzeuge | Vorgänger, auf `main` | `guarded`, strikte Eingaben, Anleitung |
| D7 (#287) Weckruf | Vorgänger, auf `main` | `Waker` |
| A6 (#293), A7 (#294), B2 (#296) | Nachfolger | bauen gegen diese Spec und den ergänzten Vertrag |

## Architektur-Entscheidung (ADR)

**ADR-Nr.:** ADR-0001 (`docs/adr/0001-claude-verbindung.md`), keine neue ADR

Der Grundsatz bleibt; keine frühere Entscheidung wird gekippt. Längen zählen in Unicode-Codepunkten (wie der Prüfer). Für diesen Schritt:

| Frage | Entscheidung | Alternative (verworfen) |
|---|---|---|
| Tabellen | eine Tabelle `orders`, Ergebnis in der Zeile | zwei Tabellen wie Loose Ends: ein Join je Abfrage mehr |
| Formprüfung | Vertragsschemata über den erweiterten eigenen Prüfer | handgeschriebene Prüfung wie Loose Ends: driftet gegen den Vertrag |
| Erwarteter Stand | Claude nennt `expectedLastModified`, der Dienst prüft nur die Form | Dienst entnimmt ihn der Abschrift (Loose Ends): widerspricht „nur Form“ |
| Verfall | Etikett `expired` nach 7 Tagen, nichts wird gelöscht | zusätzlich löschen: nicht verlangt, gehört zur Öffnung (F1) |
| Uhr | Dienst-Uhr als Argument in jeder Anweisung | `now()` der Datenbank: 10 Minuten und 7 Tage nicht prüfbar |
| Spätes Ergebnis | nur das haltende Gerät meldet | jedes Gerät des Kontos: ohne Bedarf, Restock ist iPhone-only |

## Scope

**Dazu gehört:** Migration `006_orders.sql`; Formprüfung von Auftrag und Ergebnis über die Vertragsschemata; Warteschlange
(anlegen, abholen, Ergebnis, Stand); `POST /app/orders/claim`, `POST /app/orders/result`; Werkzeuge `add_items`, `check_off`,
`update_item`, `move_item`, `withdraw_item`, `get_order_result`; Weckruf beim Anlegen; Anleitung für Claude; Ergänzung des Vertrags.

**Nicht dazu:** Ausführung in der App (A6, A7), Löschen alter Aufträge, Obergrenze offener Aufträge, Prüfung gegen die Abschrift,
jede Änderung am Format von Auftrag oder Ergebnis.

### Estimated Changes

| Datei | Art | Zeilen (geschätzt) |
|---|---|---|
| `server/migrations/006_orders.sql` | neu | 30 |
| `server/src/orders.ts` | neu | 120 |
| `server/src/app-orders.ts` | neu | 75 |
| `server/src/write-tools.ts` | neu | 70 |
| `server/src/schema.ts` | geändert | +35 |
| `server/src/mcp.ts` | geändert | +45 |
| `server/src/main.ts` | geändert | +6 |
| `server/src/transcripts.ts` | geändert | 2 Exporte |
| `server/src/anleitung.ts` | geändert | ±8 |
| `server/src/accounts.ts` | geändert | Kommentar |

Rund 390 Zeilen Dienstcode in zehn Dateien. Die Grenzen des Epics (250 Zeilen, wenige Dateien) gelten für App-Code; dieser Schritt
ändert keinen. Er bleibt ein Schritt wie D4 und D5: Warteschlange, Wege und Werkzeuge sind einzeln nicht abnehmbar.
Tests: `server/test/orders.test.ts`, `orders-db.test.ts`, `app-orders.test.ts`, `mcp-write.test.ts` (neu); angepasst `schema.test.ts`,
`fixtures.ts`, `testmodus.test.ts`, `mcp-read.test.ts`, `mcp-tuer.test.ts`, `mcp-anleitung.test.ts`, `anmeldung-kreuz.test.ts`.
Dazu `.github/workflows/server.yml` (Schema-Dateien im Image), Vertrag, `docs/context/projektwissen.md`.

## Implementation Details

### Schema-Prüfer (`schema.ts`)

Neu sind genau vier Wörter, die die Vertragsschemata für Auftrag und Ergebnis brauchen:

- `oneOf`: nicht leere Liste von Schemata; der Wert passt, wenn **genau ein** Zweig ihn annimmt. Kein oder mehr als ein Treffer
  ergibt `<Pfad>: oneOf`.
- `enum`: nicht leere Liste von Texten; ein anderer Wert ergibt `<Pfad>: enum`.
- `minItems` (Liste), `minProperties` (Objekt): Zahl; darunter `<Pfad>: minItems` bzw. `<Pfad>: minProperties`.

Jedes andere unbekannte Wort lässt das Laden weiter scheitern. Die Prüfung der Abschrift ändert sich nicht (ihr Schema nutzt
keines der neuen Wörter); die Beispiele der Abschrift bleiben Testfälle.

### Formprüfung (`orders.ts`)

`checkOrder(doc)` und `checkResult(doc)` geben `undefined` oder einen Grund zurück, der den Dienst nie verlässt:

- Form über das geladene Vertragsschema (einmal beim Laden des Moduls; ohne die Datei startet der Dienst nicht).
- Auftrag zusätzlich: doppelte Zeilenkennung in `lines`; `expectedLastModified` ist ein Zeitpunkt, den es im Kalender gibt, ab 1970
  (`instant` aus `transcripts.ts`); kein Text mit U+0000 oder einzelnem Surrogat (`text` einer Zeile, `unit`, `note`).
- Ergebnis zusätzlich (wie `scripts/test_claude_contract.py`): doppelte `lineID`; `added` und `duplicate` brauchen `itemID`;
  `invalid` trägt weder `itemID` noch `storeID`; nie `lines` und `itemID` zugleich.

Der Dienst prüft ein Ergebnis nicht gegen seinen Auftrag (Art, Zeilenkennungen): nur Form.

### Tabelle (`006_orders.sql`)

Eine Zeile je Auftrag: `id text` (Primärschlüssel, Muster der Vertrags-UUID in Großbuchstaben, gleich `doc->>'id'`),
`account_id` (Fremdschlüssel auf `accounts`, `ON DELETE CASCADE`), `doc jsonb` (Version 1), `kind` (aus `doc`, eine der sechs
Arten), `created_at`, `claimed_by`, `claimed_at`, `result jsonb`, `reported_by`, `reported_at`. Prüfungen der Datenbank als
zweite Wand: Abholung nur vollständig (`claimed_by` und `claimed_at` gemeinsam), Ergebnis nur vollständig und nur an einem
abgeholten Auftrag, `result->>'orderID' = id`, `outcome` `done` oder `rejected`. Index für offene Aufträge je Konto.
Kein `DEFAULT now()`: jeden Zeitpunkt setzt der Dienst aus seiner Uhr.

### Warteschlange (`orders.ts`)

Jede Funktion bekommt Konto und Uhr als Argument; jede Anweisung trägt das Konto in der Bedingung.

- `putOrder(pool, account, doc, now)`: speichert einen formgültigen Auftrag; `"invalid"` ohne Datenbankzugriff bei Formfehler.
- `claimOrder(pool, account, device, now)`: **eine** Anweisung (`FOR UPDATE SKIP LOCKED`), der älteste offene Auftrag des Kontos
  geht an dieses Gerät. Offen heißt: kein Ergebnis, jünger als 7 Tage, und entweder nie abgeholt oder die Abholung ist
  mindestens 10 Minuten her. Die Bedingung steht in der Unterabfrage und in der äußeren Bedingung. Zurück kommt das Dokument,
  unverändert und mit derselben Kennung, oder `undefined`.
- `putResult(pool, account, device, doc, now)`: `"invalid"` bei Formfehler; `"stored"`, wenn dieses Gerät den Auftrag hält und
  noch kein Ergebnis da ist; `"repeat"`, wenn schon ein Ergebnis **dieses** Geräts da ist (nichts ändert sich, auch nicht bei
  anderem Inhalt); sonst `"refused"` (unbekannt, fremdes Konto, nie abgeholt, anderes Gerät hält ihn).
- `orderState(pool, account, orderID, now)`: `unknown` (kein UUID-Text, nicht vorhanden, fremdes Konto), sonst in dieser
  Reihenfolge `result` (Ergebnis hat Vorrang, auch nach 7 Tagen), `expired` (kein Ergebnis und `created_at` mindestens 7 Tage her),
  `pending`.

Konstanten: `CLAIM_TIMEOUT_MINUTES = 10`, `EXPIRY_DAYS = 7`. Gerätekennungen werden klein gespeichert und verglichen.

### App-Wege (`app-orders.ts`)

Beide nur `POST`, mit App-Sitzung (`Authorization: Bearer …`) und Kopf `X-Device` (UUID der Installation, beliebige Schreibung).
Jede Antwort trägt `Cache-Control: no-store`; keine Ablehnung hat einen Körper oder nennt ihren Grund. Die erste Verletzung in
dieser Reihenfolge ist die Antwort:

| Antwort | `/app/orders/claim` | `/app/orders/result` |
|---|---|---|
| 503 | Dienst noch nicht bereit | ebenso |
| 405 mit `Allow: POST` | andere Methode | ebenso |
| 401 mit `WWW-Authenticate: Bearer` | keine oder ungültige Sitzung | ebenso |
| 403 (seit #310) | gesperrtes Konto | ebenso |
| 400 | `X-Device` fehlt oder ist keine UUID | ebenso |
| 415 | – (ein Körper wird nicht gelesen) | Inhaltstyp nicht `application/json` |
| 413 | – | Körper über 65536 Byte |
| 400 | – | kein strenges UTF-8, kein JSON, Form des Ergebnisses verletzt |
| 204 | kein offener Auftrag | Ergebnis gespeichert, oder Wiederholung desselben Geräts (ohne Wirkung) |
| 200 | ein Auftrag: Körper ist das Auftragsdokument ohne Umschlag (`application/json`, Schlüssel sortiert) | – |
| 409 | – | dieses Gerät hält den Auftrag nicht (auch: unbekannt, fremdes Konto, inzwischen an ein anderes Gerät vergeben) |
| 500 | Fehler des Dienstes; Log nur „orders failed“ | ebenso |

Ein Abruf gibt höchstens einen Auftrag aus; die App ruft, bis 204 kommt. Das Gerät muss nicht für den Weckruf angemeldet sein.

### Werkzeuge (`write-tools.ts`, `mcp.ts`)

Konto nur aus dem geprüften Token (`guarded` aus D5). Zwei Stufen: Die Eingabeprüfung der MCP-Bibliothek (zod, strikt) prüft
nur Typen und Schlüssel; ein unbekanntes Argument oder ein falscher Typ wird dort abgewiesen (Protokollfehler oder `isError`,
wie in D5). Alle Grenzen des Vertrags (Anzahl, Längen in Unicode-Zeichen, Muster, Wertebereiche) prüft danach allein
`checkOrder` am fertigen Auftragsdokument; eine Verletzung dort ist immer der feste Satz „Eingabe ungültig. …“.
Kennungen dürfen in beliebiger Schreibung kommen und werden in Großbuchstaben gewandelt. Der Dienst vergibt die Auftragskennung
und bei `add_items` je Zeile eine Zeilenkennung (zufällige UUID, Großbuchstaben), baut daraus das Auftragsdokument des Vertrags
und prüft es mit `checkOrder`.

| Werkzeug | Argumente | Auftrag |
|---|---|---|
| `add_items` | `lines` (1 bis 50 Texte, je 1 bis 200 Zeichen, nicht nur Leerraum), optional `storeID` | `add_items` |
| `check_off` | `itemID`, `expectedLastModified`, optional `undo` | `check_off`, mit `undo: true` `uncheck` |
| `update_item` | `itemID`, `expectedLastModified`, `fields` (mindestens eines von `quantity`, `unit`, `note`, `urgent`) | `update_item` |
| `move_item` | `itemID`, `expectedLastModified`, `storeID` | `move_item` |
| `withdraw_item` | `itemID`, `expectedLastModified` | `withdraw_item` |
| `get_order_result` | `orderID` | – (liest) |

`expectedLastModified` ist der `lastModified` des Artikels, wie Claude ihn in `list_items` oder `search_items` gelesen hat.

- **Antwort eines Schreibwerkzeugs:** `{"orderID": "…", "state": "pending"}`, bei `add_items` dazu `lines` mit je `lineID` und `text`
  in der Reihenfolge der Eingabe. Nie das Ergebnis.
- **Antwort von `get_order_result`:** `{"orderID", "kind", "state"}` mit `state` `pending`, `done`, `rejected` oder `expired`;
  bei `rejected` dazu `reason` (`invalid`, `missing`, `stale`); bei `done` und `rejected` `itemID`, wenn das Ergebnis eines trägt;
  bei `done` eines `add_items` dazu `lines` aus dem Ergebnis. Der Text des Auftrags geht nie zurück.
- **Ablehnungen** sind feste Sätze mit `isError` ohne jeden Wert aus Eingabe oder Daten:
  `Eingabe ungültig. Kennungen und lastModified unverändert aus list_items oder search_items übernehmen.` (ein Schreibwerkzeug,
  dessen Auftrag die Form des Vertrags verletzt) und `Auftrag nicht gefunden.` (`get_order_result`: unbekannt, fremdes Konto
  oder ein Text, der keine UUID ist; immer derselbe Satz, weil dort nur nachgeschlagen wird). Ein Datenbankfehler ergibt den Satz „nicht erreichbar“ aus D5.
- **Anmerkungen:** die fünf Schreibwerkzeuge `readOnlyHint: false`, `destructiveHint: false`, `idempotentHint: false`;
  `get_order_result` `readOnlyHint: true`.
- **Weckruf:** Nach einem gespeicherten Auftrag ruft der Dienst `waker.wake(konto)` genau einmal, ohne darauf zu warten; ein
  Fehler dort ändert die Antwort nicht. Nach einer Ablehnung kein Weckruf.

`main.ts`: der Waker entsteht vor dem MCP-Handler; `mcpHandler(pool, now, log, waker)` mit einem Waker ohne Wirkung als Vorgabe.

### Anleitung (`anleitung.ts`)

Höchstens 2048 Bytes. Sie nennt die sechs neuen Werkzeuge und ersetzt den Satz „noch nicht möglich“ durch den Ablauf: erst
bestätigen lassen, dann eintragen; `expectedLastModified` aus der Liste übernehmen; „liegt bereit“ bis `get_order_result`
`done` zeigt; bei `stale` neu lesen und neu entscheiden; `duplicate` heißt, der Artikel steht schon da; `expired` heißt, die App
hat den Auftrag in 7 Tagen nicht abgeholt. Die übrigen Grundregeln aus D5 bleiben.

### Vertrag (`docs/vertrag/claude-verbindung.md`)

Ergänzt, nichts geändert: neuer Abschnitt „Abholen und Ergebnis (D6, Issue #286)“ mit der Tabelle der zwei Wege; „Zustellung“
um den Verfall (7 Tage, `expired`, Ergebnis hat Vorrang) und „nur das haltende Gerät meldet“; „Werkzeuge für Claude“ um den
Abschnitt „Schreibwerkzeuge (D6, Issue #286)“ (Argumente, Antworten, Ablehnungen); in der Tabelle der Wege der Zusatz bei `/mcp`;
„Was dieser Vertrag nicht regelt“ ohne die nun geregelten Wege.

## Expected Behavior

- Claude ruft `add_items` mit vier Zeilen: Antwort mit `orderID` und vier `lineID`; der Auftrag liegt bereit, das Konto wird geweckt.
- Die App ruft `claim`: erhält genau dieses Dokument; ein zweiter Abruf gleich danach ergibt 204.
- Die App meldet das Ergebnis: 204. `get_order_result` zeigt `done` mit den Zeilen. Ein zweites Ergebnis ändert nichts.
- Meldet die App nichts, geht derselbe Auftrag nach 10 Minuten beim nächsten Abholen erneut hinaus, mit derselben Kennung.
- Holt die App 7 Tage nicht ab, zeigt `get_order_result` `expired`, und der Auftrag wird nie mehr ausgegeben.

## Abgleich mit dem Issue

| Kriterium im Issue | Hier |
|---|---|
| Fünf Schreibwerkzeuge legen je einen Auftrag an und geben die Kennung zurück | AC-5, AC-6, AC-7 |
| `get_order_result` zeigt `pending`, `done`, `rejected` mit Grund | AC-8 (geschärft: dazu `expired`, unbekannt als Ablehnung) |
| `POST /app/orders/claim` und `/app/orders/result` | AC-10, AC-11 |
| Rückholung nach 10 Minuten mit derselben Kennung, zweites Ergebnis ändert nichts | AC-3, AC-4 |
| Verfall nach 7 Tagen, als verfallen gemeldet | AC-9 |
| Beispiele aus `contracts/claude/` sind die Testfälle | AC-2, AC-6, AC-11 |
| Test belegt die Trennung zweier Konten | AC-12 |

## Acceptance Criteria

- **AC-1 Schema-Prüfer:** `oneOf` nimmt einen Wert genau dann an, wenn genau ein Zweig passt (kein und zwei Treffer ergeben
  `oneOf`); `enum`, `minItems`, `minProperties` weisen mit ihrem Wort ab; ein falsch gebautes Wort (leeres `oneOf`, `enum` mit
  einer Zahl) und jedes weiterhin unbekannte Wort lassen das Laden scheitern; alle Tests der Abschrift aus D3 bleiben grün.
- **AC-2 Beispiele:** Jede Datei `valid/order-*.json` besteht `checkOrder`, jede `invalid/order-*.json` scheitert; ebenso
  `result-*.json` an `checkResult`. Zusätzlich scheitern: unmöglicher Zeitpunkt in `expectedLastModified`, U+0000 in einem Text,
  und beim Ergebnis doppelte `lineID`, `added` ohne `itemID`, `invalid` mit `itemID`, `lines` zusammen mit `itemID`.
- **AC-3 Abholen:** Ein gespeicherter Auftrag geht an genau ein Gerät, unverändert und ältester zuerst; zwei gleichzeitige Abrufe
  bekommen nie denselben Auftrag. Ohne Ergebnis geht er nach 9 Minuten 59 Sekunden nicht, nach 10 Minuten wieder hinaus, mit
  derselben Kennung, auch an ein anderes Gerät. Ein Auftrag mit Ergebnis geht nie wieder hinaus.
- **AC-4 Ergebnis:** Nur das Gerät, das den Auftrag hält, meldet (`stored`). Ein zweites Ergebnis desselben Geräts, auch mit
  anderem Inhalt, ist `repeat` und lässt das gespeicherte unverändert. Ein Ergebnis zu einem nie abgeholten, unbekannten oder
  von einem anderen Gerät gehaltenen Auftrag ist `refused` und speichert nichts.
- **AC-5 Werkzeugliste:** `/mcp` bietet genau zehn Werkzeuge: die vier aus D5, `get_order_result` (schreibgeschützt) und die fünf
  Schreibwerkzeuge mit `readOnlyHint: false`, `destructiveHint: false`.
- **AC-6 Aufträge der Werkzeuge:** Jedes Schreibwerkzeug speichert genau einen Auftrag des Kontos, dessen Dokument dem
  Vertragsbeispiel seiner Art gleicht (bis auf die vom Dienst vergebenen Kennungen): `add_items` ohne und mit `storeID`,
  `check_off`, `check_off` mit `undo` (Art `uncheck`), `update_item`, `move_item`, `withdraw_item`. Die Antwort trägt `orderID`,
  `state: "pending"` und bei `add_items` die Zeilen mit `lineID` und `text`. Kennungen in Kleinbuchstaben werden angenommen und groß gespeichert.
- **AC-7 Ablehnung der Werkzeuge:** (a) Eine Verletzung der Vertragsform ergibt genau den festen Satz „Eingabe ungültig. …“ mit
  `isError`: keine Zeile, 51 Zeilen, Zeile nur aus Leerraum, 201 Unicode-Zeichen (200 Emoji sind erlaubt), keine UUID als
  `itemID` oder `storeID`, Zeitpunkt mit Millisekunden oder 30. Februar, `fields` leer, `quantity` 0, `unit` mit 21 Zeichen,
  `note` mit 501 Zeichen, U+0000 in einem Text. (b) Ein unbekanntes Argument (`name`, `price` in `fields`, `account` oben) oder
  ein falscher Typ wird von der Eingabeprüfung abgewiesen (Protokollfehler oder `isError`). In beiden Fällen: nichts
  gespeichert, kein Weckruf, kein Wert der Eingabe in der Antwort. Ohne Konto im Token speichert kein Werkzeug.
- **AC-8 Stand:** `get_order_result` zeigt `pending` (auch während ein Gerät den Auftrag hält), nach dem Ergebnis `done` (bei
  `add_items` mit den Zeilen aus `result-add_items.json`) oder `rejected` mit `reason` und `itemID` (aus `result-stale.json`,
  `result-missing.json`, `result-invalid.json`). Der Text des Auftrags steht nie in der Antwort. Eine unbekannte Kennung und
  ein Text, der keine UUID ist, ergeben den Satz „Auftrag nicht gefunden.“ mit `isError`.
- **AC-9 Verfall:** Ein Auftrag ohne Ergebnis wird 6 Tage 23 Stunden nach dem Anlegen noch ausgegeben und als `pending` gemeldet;
  ab 7 Tagen wird er nie mehr ausgegeben, und `get_order_result` meldet `expired`. Ein Auftrag mit Ergebnis bleibt `done` bzw.
  `rejected`, auch nach 7 Tagen. Ein Ergebnis des haltenden Geräts, das nach 7 Tagen eintrifft, wird gespeichert und hat Vorrang.
- **AC-10 `POST /app/orders/claim`:** Antworten und Reihenfolge wie in der Tabelle (503, 405, 401, 400, 204, 200); der Körper bei
  200 ist das Auftragsdokument; jede Antwort trägt `no-store`; ein Claude-Token ergibt 401.
- **AC-11 `POST /app/orders/result`:** Antworten und Reihenfolge wie in der Tabelle (503, 405, 401, 400, 415, 413, 400, 204, 409);
  jedes `valid/result-*.json` wird zu seinem abgeholten Auftrag mit 204 angenommen, jedes `invalid/result-*.json` ergibt 400 und
  speichert nichts; die Wiederholung ergibt 204 ohne Wirkung; ein Claude-Token ergibt 401.
- **AC-12 Trennung zweier Konten:** Ein Auftrag von Konto A ist für Konto B nicht abholbar (204), B kann kein Ergebnis dazu
  melden (409, nichts gespeichert), und `get_order_result` von B antwortet wie bei einer unbekannten Kennung. Ein Werkzeugaufruf
  von A legt nie eine Zeile für B an. Die App-Sitzung gilt nicht an `/mcp`, das Claude-Token nicht an `/app/orders/*` (Kreuz-Test).
- **AC-13 Weckruf:** Jeder gespeicherte Auftrag ruft den Waker genau einmal mit dem Konto des Tokens; eine Ablehnung ruft ihn
  nicht; ein Waker, der scheitert oder hängt, ändert Antwort und gespeicherten Auftrag nicht.
- **AC-14 Konto löschen:** `POST /auth/delete` entfernt alle Aufträge des Kontos samt Ergebnissen; die eines anderen Kontos bleiben.
- **AC-15 Anleitung:** höchstens 2048 Bytes; nennt alle zehn Werkzeuge und kein anderes; enthält die Regeln zu Bestätigung,
  „liegt bereit“, `stale`, `duplicate`, `expired`; der Satz „noch nicht möglich“ ist entfernt.
- **AC-16 Vertrag und Image:** Der Vertrag beschreibt die zwei Wege, den Verfall, „nur das haltende Gerät meldet“, die
  Schreibwerkzeuge und die Zusatzregeln der Formprüfung (Kalenderzeitpunkt, U+0000 und Surrogate, doppelte Kennungen);
  `scripts/test_claude_contract.py` bleibt grün; das Image führt beide Schemadateien (Prüfung in `server.yml`).
- **AC-17 Kein Inhalt im Log:** Keine Logzeile des Dienstes trägt einen Zeilentext, eine Notiz oder eine Kennung; Fehler der
  neuen Wege und Werkzeuge erscheinen nur als feste Ereignisse („orders failed“, „mcp tool failed“). Ein Datenbankfehler an
  einem der zwei Wege ergibt 500 ohne Körper mit `no-store`.

## Definition of Done

- [ ] Alle AC durch Tests gegen echtes Postgres belegt (`server/scripts/test-local.sh`), Typprüfung grün, kein Test übersprungen.
- [ ] Der Ablauf `Server` (Linux, Postgres 18, Image) und die Pflichtprüfungen des PR sind grün.
- [ ] Durchlauf als Nutzer: lokal gestarteter Dienst, ein Werkzeugaufruf über `/mcp`, Abholen und Ergebnis über die App-Wege,
  `get_order_result` zeigt das Ergebnis.
- [ ] Vertrag, diese Spec und `docs/context/projektwissen.md` aktualisiert; Issue #286 geschlossen.

## Test Plan

| Datei | Belegt |
|---|---|
| `server/test/schema.test.ts` (erweitert) | AC-1 |
| `server/test/orders.test.ts` (ohne Datenbank: Beispiele, Zusatzregeln) | AC-2 |
| `server/test/orders-db.test.ts` (Warteschlange mit eigener Uhr) | AC-3, AC-4, AC-9, AC-12 |
| `server/test/app-orders.test.ts` (Dienst im Prozess, HTTP) | AC-10, AC-11, AC-12, AC-14, AC-17 |
| `server/test/mcp-write.test.ts` (MCP-Client im Prozess) | AC-5 bis AC-9, AC-12, AC-13, AC-17 |
| `server/test/mcp-anleitung.test.ts` (angepasst) | AC-15 |
| `server/test/anmeldung-kreuz.test.ts`, `testmodus.test.ts`, `konto.test.ts`/`fixtures.ts`, `mcp-read.test.ts`, `mcp-tuer.test.ts` (angepasst) | AC-5, AC-12, AC-14 |
| `scripts/test_claude_contract.py`, `server.yml` | AC-16 |

## Known Limitations

- **Aufträge werden nicht gelöscht**, solange das Konto besteht; Zeilentexte und Notizen liegen so lange beim Dienst. Eine Frist
  gehört zur Öffnung für alle (F1, #298, Datenschutztext); dort als Hinweis vermerkt.
- **Keine Obergrenze** offener Aufträge je Konto; bis zur Öffnung sind nur zugelassene Konten angemeldet.
- **Mindestens einmal:** Nach einer Rückholung kann ein Auftrag zweimal laufen; „höchstens einmal wirksam“ ist Pflicht der App
  (Vertrag). Meldet das erste Gerät danach doch noch, bekommt es 409 und sein Ergebnis geht verloren; das zweite meldet.
- **Verfall und spätes Ergebnis:** Ein Auftrag, der kurz vor Ablauf der 7 Tage abgeholt wurde, kann erst `expired` und nach
  dem Ergebnis `done` zeigen.
- Der Dienst prüft nicht, ob Artikel oder Laden in der Abschrift stehen; ein Irrtum von Claude wird erst auf dem Gerät zu
  `missing` oder `stale`.

## Changelog

- 2026-12-07: Erstfassung (Workflow `feat-286-dienst-auftraege`).
