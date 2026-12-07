# Kontext: #286 Dienst: Aufträge und Schreibwerkzeuge (D6, Epic #279)

Stand 2026-12-07. Auftrag der Sitzung: eine Workflow-Runde in **dieser einen Sitzung** (keine Nachfolgesitzung, kein
`workflow.py chain` bei `CONTEXT_HANDOFF=on`, nächsten Skill direkt aufrufen), eigener Worktree
`.claude/worktrees/feat-286-dienst-auftraege`, Einreichen und Übernehmen erst nach grünen Prüfungen, am Ende Issue und
herdr-Arbeitsbereich (`w22`, Label „#286 …“) schließen. Nichts auf Hennings Geräten. Keine technischen Rückfragen an den PO.

## Ziel

Claude kann Restock befüllen: Ein Schreibwerkzeug legt einen Auftrag an, die App holt ihn ab (`POST /app/orders/claim`),
führt ihn aus und meldet das Ergebnis (`POST /app/orders/result`); Claude liest den Stand mit `get_order_result`.

## Akzeptanzkriterien aus dem Issue

- Werkzeuge `add_items`, `check_off`, `update_item`, `move_item`, `withdraw_item` legen je einen Auftrag an und geben dessen
  Kennung zurück; `get_order_result` zeigt `pending`, `done` oder `rejected` mit Grund.
- `POST /app/orders/claim` und `/app/orders/result`; ein nicht beantworteter Auftrag wird nach 10 Minuten neu vergeben, trägt
  dieselbe Kennung, ein zweites Ergebnis ändert nichts.
- Aufträge älter als 7 Tage verfallen und werden als verfallen gemeldet.
- Die Beispiele aus `contracts/claude/` sind die Testfälle; ein Test belegt die Trennung zweier Konten.

## Vertrag (`docs/vertrag/claude-verbindung.md`)

- Abschnitte „Aufträge“, „Zustellung“, „Ergebnis“, „Werkzeuge für Claude“, „Weckruf → Senden“ („Legt der Dienst einen Auftrag
  an (D6), weckt er jedes Gerät des Kontos“), „Was dieser Vertrag nicht regelt“ (die Wege `/app/orders/claim` und
  `/app/orders/result` schreibt D6 dort ergänzend fort).
- Sechs Auftragsarten: `add_items`, `check_off`, `uncheck`, `update_item`, `move_item`, `withdraw_item`. Fünf Schreibwerkzeuge:
  `check_off` mit `undo` erzeugt die Art `uncheck`.
- Kennungen: UUID in Großbuchstaben. Der Dienst vergibt die Auftragskennung und bei `add_items` je Zeile eine Zeilenkennung.
- Der Dienst prüft nur die Form (Schema), nie die Bedeutung; die App ist die zweite Wand.
- Schemata: `contracts/claude/schema/order-v1.schema.json`, `result-v1.schema.json`. Beispiele: `valid/order-*.json` (7),
  `valid/result-*.json` (6), `invalid/order-*.json` (16), `invalid/result-*.json` (3).

## Bestehender Aufbau im Dienst (`server/`)

| Datei | Rolle für D6 |
|---|---|
| `src/mcp.ts` | Werkzeug-Registrierung (D5): `guarded`, strikte zod-Eingaben, Konto nur aus `authInfo`. Schreibwerkzeuge kommen hier dazu; `mcpHandler(pool, now, log)` braucht zusätzlich den Waker. |
| `src/read-tools.ts` | reine Funktionen der Lesewerkzeuge; Muster für eine eigene Datei der Schreibwerkzeuge. |
| `src/anleitung.ts` | Anleitung für Claude, ≤ 2048 Bytes, nennt nur vorhandene Werkzeuge; der Satz „noch nicht möglich“ muss weichen. |
| `src/schema.ts` | eigener Schema-Prüfer; kennt `oneOf`, `enum`, `minItems`, `minProperties` noch nicht (die Auftrags- und Ergebnisschemata brauchen sie). |
| `src/app-routes.ts` | `POST /app/transcript`: Muster für Prüfreihenfolge und bare Antworten mit `no-store`. |
| `src/app-device.ts`, `src/devices.ts` | `X-Device`-Kopf (`isDeviceId`), Muster für eine Route mit Gerät. |
| `src/apns.ts` | `Waker = { wake(account) }`, `createWaker`; in `main.ts` schon als `deps.waker` verdrahtet, bisher von niemandem gerufen. |
| `src/main.ts` | `ROUTES`-Tabelle, `RouteDeps` (mit `waker`), `mcpHandler(pool, now, logError)` wird vor dem Waker gebaut. |
| `src/accounts.ts` | `deleteAccount`: neue Tabellen mit `account_id` hier und in `test/fixtures.ts` (`OWN_TABLES`, `fillAccount`) eintragen. |
| `migrations/` | 001–005 lückenlos; D6 bringt `006_orders.sql`. |
| `test/mcp-client.ts`, `test/abschrift.ts`, `test/service.ts`, `test/db.ts` | Testgeschirr: MCP-Client im Prozess, Vertragsbeispiele, Dienst im Prozess, frisches Schema je Test. |
| `test/anmeldung-kreuz.test.ts` | Kreuz-Test der zwei Türen; neue App-Wege gehören hinein. |
| `.github/workflows/server.yml` | eigener Linux-Ablauf (Typprüfung, Tests gegen Postgres 18, Image); Image-Prüfung nennt Schema-Dateien einzeln. |

## Vorlagen (laut Issue)

- Loose Ends `server/src/orders.ts` @ df675ef: `putOrder`, `claimOrder` (eine Anweisung, `FOR UPDATE SKIP LOCKED`, Rückholen
  nach 10 min nur ohne Ergebnis), `putResult` (nur vom haltenden Gerät, zweites ändert nichts), `getResult`
  (unknown/waiting/claimed/result; fremdes Konto = unknown).
- Healthy Habits `server/src/deliveries.ts` @ d3888a1: feste Kennung, Zustand in der Zeile, Uhr als Argument.
- Übernommene Dateien nennen in der ersten Zeile Herkunft und Anpassung.

## Tests lokal (iMac, ohne Docker)

`server/scripts/test-local.sh`: Wegwerf-Postgres (Homebrew `postgresql@18`), Typprüfung, `npm test`. Kein Xcode, kein
Simulator; die Sperren `/tmp/heavy-build.lock` und `/tmp/loose-ends-testlauf.lock` gelten für schwere Läufe und werden vor
dem Dienst-Testlauf trotzdem geprüft (belegt = warten).

## Risiken

- **Kontotrennung:** jede Abfrage trägt das Konto; fremde Auftragskennung = unbekannt (gleiche Antwort wie „gibt es nicht“).
- **Zwei Türen:** App-Sitzung nur an `/app/orders/*`, Claude-Token nur an `/mcp`.
- **Datenschutz/Injection:** Ablehnungen sind feste Sätze, nie Werte; Logs nie mit Inhalt.
- **Verfall (7 Tage):** steht nicht im Vertrag, nur im Issue; wird in der Spec geschärft und im Vertrag ergänzt (ergänzend,
  ohne das Format zu ändern).
- **Schema-Prüfer:** neue Wörter dürfen die Prüfung der Abschrift nicht aufweichen.

## Analysis

Art: Feature (nur Dienst `server/`, kein App-Code, keine sichtbare Änderung). Risiko mittel: neue Wege hinter der App-Tür,
neue Werkzeuge hinter der Claude-Tür, Kontotrennung, Erweiterung des Schema-Prüfers (Datenschutzwand der Abschrift).

### Entscheidungen und Alternativen

| Frage | Entscheidung | Alternative (verworfen) |
|---|---|---|
| Tabellen | **eine** Tabelle `orders`, Ergebnis in der Zeile (Muster Healthy Habits) | zwei Tabellen wie Loose Ends: ein Join je Abfrage mehr, Wettlauf beim Einfügen des Ergebnisses |
| Formprüfung | `schema.ts` um `oneOf`, `enum`, `minItems`, `minProperties` erweitern; die Vertragsschemata bleiben die einzige Quelle | handgeschriebene Prüfung wie Loose Ends (`shape`): rund 120 Zeilen, driftet gegen den Vertrag |
| Erwarteter Stand | Claude nennt `expectedLastModified` selbst (aus `list_items`/`search_items`); der Dienst prüft nur die Form (Vertrag) | Loose Ends: Claude nennt `generatedAt`, der Dienst entnimmt den Stand der Abschrift; rund 45 Zeilen, neue Ablehnungen, widerspricht „Dienst prüft nur Form“ |
| Verfall | Auftrag ohne Ergebnis, älter als 7 Tage: wird nie mehr vergeben, `get_order_result` meldet `expired`; ein vorhandenes Ergebnis hat Vorrang | zusätzlich Löschen nach 30 Tagen: nicht im Issue verlangt, bleibt als bekannte Grenze (Hinweis an F1 #298, Datenschutz) |
| Kennung in der Datenbank | `id text` mit Muster in Großbuchstaben, gleich `doc->>'id'` | `uuid`-Spalte: gibt klein zurück, wirft bei Unsinn einen Datenbankfehler |
| Uhr | Dienst-Uhr als Argument in jede Anweisung (`created_at`, `claimed_at`, Vergleiche), nie `now()` der Datenbank | `now()` wie Loose Ends: 10 Minuten und 7 Tage nicht prüfbar |
| Spätes Ergebnis | nur vom Gerät, das den Auftrag hält; nach Rückholung durch ein zweites Gerät bekommt das erste 409 | Ergebnis von jedem Gerät des Kontos: weicht von der Vorlage ab, ohne Bedarf (Restock ist iPhone-only) |
| Obergrenze offener Aufträge | keine (nicht verlangt; Konten stehen auf der Zulassungsliste) | 100 je Konto: bekannte Grenze, bei der Öffnung (F1/F2) neu bewerten |

### Befunde gegen den Plan

- `main.ts`: `mcpHandler(...)` entsteht vor `createWaker(...)`; der Waker muss davor entstehen, `mcpHandler` bekommt ihn als
  4. Argument mit No-op als Vorgabe (Testgeschirr `mcp-client.ts` bleibt gültig).
- Gerätekennung klein speichern und vergleichen (wie `/app/device`), sonst passt nie ein Ergebnis.
- Eingaben von Claude (`itemID`, `storeID`, `orderID`) vor der Prüfung in Großbuchstaben wandeln.
- Was zod durchlässt, die Vertragsform aber abweist (Text nur aus Leerraum, unmöglicher Zeitpunkt, U+0000, einzelnes Surrogat),
  ist eine feste Ablehnung, nie „nicht erreichbar“. `instant` und `badText` aus `transcripts.ts` exportieren.
- Verfallsgrenze in beiden Teilen der Abhol-Anweisung (Unterabfrage und äußere Bedingung).
- `oneOf` braucht einen eigenen Test mit überlappenden Zweigen (0 und 2 Treffer sind Fehler).
- Tests mit festen Listen: `testmodus.test.ts` (ROUTES), `mcp-read.test.ts` und `mcp-tuer.test.ts` (Werkzeugliste, `readOnlyHint`),
  `mcp-anleitung.test.ts` (`LATER`, „noch nicht“), `fixtures.ts` (`OWN_TABLES`, `fillAccount`), `schema.test.ts` (AC-12),
  `anmeldung-kreuz.test.ts` (neue App-Wege), `server.yml` (Schema-Dateien im Image).

### Betroffene Dateien (geschätzt)

Neu: `server/migrations/006_orders.sql` (~30), `server/src/orders.ts` (~120), `server/src/app-orders.ts` (~75),
`server/src/write-tools.ts` (~70). Geändert: `schema.ts` (+35), `mcp.ts` (+45), `main.ts` (+6), `transcripts.ts` (2 Exporte),
`anleitung.ts` (±6), `accounts.ts` (Kommentar). Summe rund 390 Zeilen Dienstcode in 10 Dateien; die 250-Zeilen-Grenze des Epics
gilt für App-Code (Swift), der Dienst-Schritt bleibt ein Schritt (wie D4 und D5). Tests: rund 6 neue Dateien, 7 angepasste.
Doku: Vertrag ergänzt, Spec `docs/specs/services/claude-dienst-auftraege.md`, ein Absatz in `docs/context/projektwissen.md`.

### Reihenfolge

1. `schema.ts` + Tests, 2. `main.ts`/`mcpHandler` (Waker), 3. Migration + Fixtures, 4. `orders.ts`, 5. `app-orders.ts` + ROUTES,
6. `write-tools.ts` + `mcp.ts`, 7. Anleitung, 8. Vertrag, `server.yml`.
