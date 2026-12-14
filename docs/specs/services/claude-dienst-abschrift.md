---
entity_id: claude-dienst-abschrift
type: feature
created: 2026-12-06
updated: 2026-12-06
status: draft
workflow: feat-283-dienst-abschrift
tags: [feature, server, node, postgres, abschrift, claude-verbindung]
---

# Claude-Verbindung: Dienst nimmt die Abschrift an, Schritt D3 (Issue #283, Epic #279)

## Approval

- [ ] Approved

Offenlegung für die Freigabe:

1. **Rein technischer Schritt im Dienst (`server/`), kein App-Code, keine sichtbare Änderung.** Die Kriterien des Issues sind
   geschärft, nicht gestrichen (Abschnitt „Abgleich mit dem Issue“).
2. **Der Vertrag wird nur ergänzt, nicht geändert:** `docs/vertrag/claude-verbindung.md` bekommt einen Abschnitt „Annahme
   der Abschrift durch den Dienst“ (Weg, Antworten, was der Dienst über die Form hinaus abweist). Kein Feld kommt dazu, kein
   Beispiel ändert sich.
3. **Der Dienst weist mehr ab als nur Formfehler:** doppelte Laden- oder Artikelkennungen, einen Artikel mit unbekanntem
   Laden, ein Datum, das es nicht gibt, und eine Abschrift, deren Zeitpunkt mehr als 15 Minuten in der Zukunft liegt. Er
   rechnet nichts nach (`openCount`, 7-Tage-Fenster, `lastModified`), wie es der Vertrag verlangt.
   *Alternative (verworfen):* nur die Form prüfen; dann könnten spätere Aufträge von Claude über eine mehrdeutige Kennung den
   falschen Artikel treffen, und eine einzige Abschrift mit falscher Geräteuhr sperrte alle späteren.
4. **Keine neue Abhängigkeit:** Die Form prüft ein kleiner eigener Prüfer, der die Schema-Datei des Vertrags liest.
   *Alternative (verworfen):* die Bibliothek Ajv wie in der Vorlage Healthy Habits (fünf Pakete mehr im laufenden Dienst).
5. **Offene Grenze aus D2, seit #310 über die Kontosperre lösbar** (`claude-dienst-kontosperre.md`). Stand von D3: Wird eine Apple-Kennung aus `ALLOWED_APPLE_SUBS`
   gestrichen, bleiben ihre laufenden Sitzungen bis zu 90 Tage gültig und können weiter eine Abschrift ablegen.
   *Alternative (verworfen):* in diesem Schritt mitlösen; es ändert das Verhalten von D2 und berührt Dateien, an denen
   #284 parallel arbeitet.
6. **Basis:** Zweig von PR #309 (D2). Der PR dieser Spec wird erst nach dessen Übernahme eingereicht. Parallel läuft #284
   im selben Ordner; Migration 003 gehört diesem Schritt, 004 gehört #284.

## Purpose

Die App legt beim Dienst ihre Abschrift ab (das eine Dokument mit dem, was Claude sehen darf). Der Dienst prüft sie gegen
den Vertrag, hält je Konto genau eine ohne Verlauf und ersetzt sie nur durch eine neuere. Damit haben A5 (App sendet) und
D5 (Claude liest) ihre Gegenstelle.

Vorlagen: Healthy Habits (`henemm/Meditationstimer` @ d3888a1: `transcripts.ts`, `app-routes.ts`,
`migrations/002_transcripts.sql`), Schlüssel-Prüfung in der Datenbank aus Loose Ends (`henemm/loose-ends` @ df675ef,
`migrations/006_transcript_views.sql`). Neu geschrieben nach dem Vertrag; übernommene Muster nennt Zeile 1 jeder Datei.

## Source

- **Neu:** `server/src/schema.ts`, `server/src/transcripts.ts`, `server/src/app-routes.ts`,
  `server/migrations/003_transcripts.sql`
- **Erweitert:** `server/src/main.ts` (Route), `server/Dockerfile`, `.dockerignore`, `.github/workflows/server.yml`, `docs/vertrag/claude-verbindung.md`, `CLAUDE.md`
- **Identifier:** `POST /app/transcript`; `checkTranscript`, `putTranscript`, `getTranscript`; Tabelle `transcripts`

## Dependencies

| Entity | Type | Purpose |
|--------|------|---------|
| D2 (#282, PR #309) | Basis | Konto, Sitzung, Tür, `deleteAccount` |
| `docs/vertrag/claude-verbindung.md`, `contracts/claude/schema/transcript-v1.schema.json` | Vertrag | einzige Quelle der Form |
| `contracts/claude/valid/transcript*.json`, `invalid/transcript-*.json` | Testfälle | gültige angenommen, ungültige abgewiesen |
| Healthy Habits @ d3888a1, Loose Ends @ df675ef | Vorlage | Muster, siehe oben |
| A5 (#292), D5 (#285) | Folgeschritte | senden bzw. lesen (`getTranscript`) |
| #284 (parallel) | Nachbar | Migration 004, gemeinsame Dateien `main.ts`, `fixtures.ts`, `testmodus.test.ts` |

Keine neue Laufzeit- oder Entwicklungs-Abhängigkeit.

## Scope

### Nicht-Scope

Kein Lese-Weg über HTTP (D5 liest über `getTranscript`), keine Aufträge (D6), kein MCP, kein Swift-Code, kein Deploy. Der
Dienst leitet aus der Abschrift nichts ab und speichert keinen Verlauf.

### Affected Files

| File | Change Type | Description |
|------|-------------|-------------|
| `server/src/schema.ts` | CREATE | Prüfer für die im Vertrag genutzten Schema-Wörter |
| `server/src/transcripts.ts` | CREATE | Form und Zusatzregeln, Ablegen, Lesen |
| `server/src/app-routes.ts` | CREATE | `POST /app/transcript` |
| `server/migrations/003_transcripts.sql` | CREATE | Tabelle `transcripts` mit Prüfungen |
| `server/src/main.ts` | MODIFY | Route in `ROUTES` |
| `server/Dockerfile`, `.dockerignore`, `.github/workflows/server.yml` | MODIFY | Schema-Datei im Image, Prüfung |
| `server/test/*.test.ts`, `server/test/fixtures.ts` | CREATE/MODIFY | siehe Test Plan |
| `docs/vertrag/claude-verbindung.md`, `CLAUDE.md` | MODIFY | Ergänzung, Betriebswissen |

### Estimated Changes

Rund 13 Dateien; etwa 240 Zeilen Dienst-Code und Migration, dazu Tests. Kein App-Code.

## Implementation Details

### Weg `POST /app/transcript`

Reihenfolge, die erste Verletzung ist die Antwort:

1. Die Brücke, vor jeder Route (also auch vor 503 und 401) und für alle Wege gleich (#314): zuerst die Host-Prüfung,
   noch vor dem Abzweig zum Aussteller (fehlender oder kaputter `Host`, etwa mit `/ ? # @`, Leerzeichen oder `[` → 400 mit
   `connection: close`); dann Methode `TRACE` → 501 (`TRACK` und kleingeschriebene Methoden weist der Parser mit 400 ab,
   `CONNECT` ergibt 501, beides mit `no-store`); Körper über 1 MiB → 413; eine Anfrage, die sich nicht bauen lässt
   (unbrauchbare Anfragezeile, etwa in absoluter Form) → 400.
2. Vor der Migration 503 (`gated`).
3. Sitzung (`resolveSession`): ohne gültige Sitzung 401 mit `WWW-Authenticate: Bearer`, bei jeder Methode (wie
   `/app/ping`). Seit #310: gesperrtes Konto → 403, ebenfalls bei jeder Methode.
4. Methode: nicht `POST` → 405 mit `Allow: POST`.
5. Inhaltstyp: genau `application/json`, als Parameter höchstens `charset=utf-8` → sonst 415.
6. Größe: mehr als 262144 Byte (256 KiB) → 413; genau 262144 Byte sind erlaubt.
7. Inhalt → 400: kein strenges UTF-8 (auch BOM), kein JSON, U+0000 oder ein einzelnes Surrogat in einem Schlüssel oder Text,
   Form oder Zusatzregel verletzt.
8. Ablegen: 204, auch wenn schon eine gleich alte oder neuere Abschrift liegt (kein Fehler, Wiederholen änderte nichts).

Jede Antwort trägt `cache-control: no-store`, auch die der Brücke (501, 413, 400 und ihr 500); keine Antwort hat einen
Körper, keine Ablehnung nennt den Grund. Wird das
Konto zwischen Schritt 3 und 8 gelöscht (Fremdschlüssel-Verstoß), ist die Antwort 401. Ein Verstoß gegen eine Prüfung der
Datenbank ist ein Fehler des Dienstes (Prüfer und Datenbank laufen auseinander): 500 und eine Logzeile ohne Daten.

### Form (`schema.ts`, `checkTranscript`)

Der Prüfer liest `contracts/claude/schema/transcript-v1.schema.json` einmal beim Laden des Moduls und wertet genau diese
Wörter aus: `type` (`object`, `array`, `string`, `number`, `integer`, `boolean`), `const`, `pattern`, `minLength`,
`maxLength`, `maxItems`, `minimum`, `exclusiveMinimum`, `maximum`, `required`, `properties`, `additionalProperties: false`,
`items`, `$ref` (nur `#/$defs/…`); `$schema`, `$id`, `title`, `description`, `$defs` sind Beiwerk. Ein anderes Wort, ein
unauflösbarer Verweis oder eine fehlende Datei lassen das Laden scheitern (der Dienst startet nicht). Textlängen zählen in
Unicode-Zeichen (Codepunkten), Muster laufen mit Unicode-Schalter, Schlüssel werden nur als eigene Eigenschaften gelesen
(`__proto__`, `constructor` sind unbekannte Schlüssel). `checkTranscript(doc, now)` liefert `undefined` oder einen Grund aus
Pfad und Regel, nie Inhalte; der Grund verlässt den Dienst nicht.

### Zusatzregeln (nach der Form)

- Jeder Zeitpunkt (`generatedAt`, `lastModified`, `completedAt`, `dueSince`) ist ein echter Kalenderzeitpunkt (Monat 1–12,
  Tag im Monat, Stunde 0–23, Minute und Sekunde 0–59, Jahr ab 1970).
- `generatedAt` liegt höchstens 15 Minuten nach der Uhr des Dienstes.
- Ladenkennungen in `stores` sind eindeutig; Artikelkennungen über `items` und `recentlyCompleted` zusammen sind eindeutig.
- Jede `storeID` in `items`, `recentlyCompleted` und `dueSoon` nennt einen Laden aus `stores`.

Nicht geprüft (der Dienst rechnet nichts nach): `openCount`, das 7-Tage-Fenster von `recentlyCompleted`, `lastModified`
gegen `generatedAt`, Reihenfolgen.

### Ablegen (`putTranscript`, `getTranscript`)

Ein Statement: `INSERT … ON CONFLICT (account_id) DO UPDATE … WHERE transcripts.generated_at < excluded.generated_at`.
Ergebnis `"stored"`, `"stale"` (gleich alt oder älter, nichts ändert sich, auch `received_at` nicht) oder `"invalid"`.
Gespeichert wird das geparste Dokument, nie der Rohtext. `getTranscript(pool, account)` gibt das Dokument unverändert oder
`undefined`.

### Migration `003_transcripts.sql`

`transcripts (account_id text PRIMARY KEY REFERENCES accounts ON DELETE CASCADE, doc jsonb NOT NULL, generated_at
timestamptz NOT NULL, received_at timestamptz NOT NULL DEFAULT now())` mit Prüfungen als zweite Wand:

- `doc` ist ein Objekt mit `version` 1;
- `generatedAt` im Dokument ist ein Text und gleicht `generated_at` in der Schreibweise des Vertrags (Vergleich als Text,
  kein Cast von Text nach Zeitpunkt);
- nur die sechs erlaubten Schlüssel auf oberster Ebene; die vier Listen sind Listen von Objekten, und jeder Eintrag trägt
  nur die Schlüssel seiner Art (Laden 5, Artikel 10, erledigter Artikel 5, fälliger Nachkauf 3).

Die Schlüssellisten stehen damit an zwei Stellen (Schema, Migration); ein Test hält sie gleich.

### Konto löschen, Image

`transcripts` fällt beim Löschen des Kontos über den Fremdschlüssel; `fixtures.ts` führt die Tabelle in `OWN_TABLES` und
füllt sie, `konto.test.ts` belegt, dass keine Zeile bleibt. Das Image bekommt `contracts/claude/schema/` unter
`/app/contracts/claude/schema/` (gleicher relativer Pfad wie im Repo), `.dockerignore` lässt genau diesen Ordner zu, der
Job `image` prüft die Datei.

## Expected Behavior

- **Input:** `POST /app/transcript`, `Authorization: Bearer <Sitzung>`, `Content-Type: application/json`, Abschrift nach
  Vertrag, höchstens 256 KiB.
- **Output:** 204 ohne Körper. Sonst 401, 405, 415, 413, 400 (Reihenfolge oben), 503 vor der Migration.
- **Side effects:** genau eine Zeile je Konto in `transcripts`, ersetzt nur durch neueres `generatedAt`. Nichts wird
  geloggt, was aus der Abschrift stammt.

## Definition of Done

- [ ] Alle Tests des Dienstes grün gegen echtes Postgres (`server/scripts/test-local.sh`: Typprüfung und Tests); CI-Ablauf
  `server.yml` grün (Jobs `test` und `image`).
- [ ] AC-1 bis AC-13 durch Tests belegt; jedes Vertragsbeispiel `transcript*` ist Testfall.
- [ ] Durchlauf gegen den lokal gestarteten Dienst (`server/scripts/dev-up.sh`): gültiges Beispiel 204 und in der Datenbank,
  ungültiges 400, ohne Sitzung 401; Beleg unter `docs/artifacts/feat-283-dienst-abschrift/`.
- [ ] Übernommene Dateien nennen Herkunft und Anpassung in Zeile 1; Vertrag und `CLAUDE.md` ergänzt; kein Geheimnis im Repo.
- [ ] Mit #284 abgeglichen (Migrationsnummer, `ROUTES`, `fixtures.ts`, `testmodus.test.ts`) und auf `main` nachgezogen.

## Acceptance Criteria

- **AC-1:** Given eine gültige Sitzung / When `POST /app/transcript` mit einem gültigen Vertragsbeispiel (`transcript.json`, `transcript-leer.json`) / Then 204, und das gespeicherte Dokument gleicht dem gesendeten.
- **AC-2:** Given eine gültige Sitzung / When jedes ungültige Vertragsbeispiel `invalid/transcript-*.json` gesendet wird / Then je 400 ohne Körper, und es entsteht keine Zeile bzw. die vorhandene bleibt unverändert.
- **AC-3:** Given ein Dokument mit einem unbekannten Schlüssel auf oberster Ebene oder in einem Eintrag von `stores`, `items`, `recentlyCompleted`, `dueSoon` / When es über HTTP kommt / Then 400; When es am Prüfer vorbei direkt in die Tabelle geschrieben wird / Then lehnt die Datenbank es ab (ebenso Version 2, ein Nicht-Objekt und ein `generatedAt`, das nicht zu `generated_at` passt).
- **AC-4:** Given eine abgelegte Abschrift / When eine mit älterem oder gleichem `generatedAt` kommt / Then 204 und Dokument samt `received_at` bleiben unverändert; When eine neuere kommt / Then ersetzt sie die alte; es gibt je Konto nie mehr als eine Zeile, auch bei gleichzeitigen Anfragen (das Ergebnis ist die mit dem größten `generatedAt`).
- **AC-5:** Given zwei Konten / When jedes eine Abschrift sendet / Then sieht `getTranscript` je Konto nur die eigene.
- **AC-6:** Given ein Körper von genau 262144 Byte / Then wird er nicht wegen der Größe abgewiesen; Given 262145 Byte / Then 413; Given mehr als 1 MiB / Then 413 auch ohne Sitzung.
- **AC-7:** Given die Mengen- und Wertgrenzen des Schemas / When ein Dokument genau an der Grenze liegt / Then gültig; When eins darüber / Then abgewiesen: 100/101 Läden, 2000/2001 Artikel (im Prüfer), 500/501 erledigte, 200/201 fällige, Name 200/201 Zeichen (in Unicode-Zeichen gezählt), Notiz 500/501, Einheit 20/21, Kategorie 100/101, Emoji 16/17, Menge 9999 gültig und 0 sowie 9999,0001 ungültig, `openCount` nur ganze Zahl ab 0.
- **AC-8:** Given ein formgültiges Dokument / When es eine Laden- oder Artikelkennung doppelt führt (auch zwischen `items` und `recentlyCompleted`), eine `storeID` ohne Laden nennt, einen Zeitpunkt trägt, den es nicht gibt (30. Februar, Stunde 24, Sekunde 60), oder `generatedAt` mehr als 15 Minuten nach der Dienstuhr liegt / Then 400; der 29. Februar eines Schaltjahrs und `generatedAt` genau 15 Minuten voraus sind gültig; ein falsches `openCount` wird nicht abgewiesen.
- **AC-9:** Given keine, eine unbekannte oder eine abgelaufene Sitzung / When irgendeine Methode auf `/app/transcript` / Then 401 mit `WWW-Authenticate: Bearer`; Given eine gültige Sitzung / When nicht `POST` / Then 405 mit `Allow: POST`; When der Inhaltstyp fehlt, `text/plain` ist oder einen anderen Parameter als `charset=utf-8` trägt / Then 415; vor der Migration 503; `HEAD` und `OPTIONS` wie jede andere Methode (401 bzw. 405); `TRACE` ergibt 501 und eine Anfrage mit kaputtem `Host` oder unbrauchbarer Anfragezeile 400, beides aus der Brücke, mit und ohne Sitzung. Jede Antwort trägt `cache-control: no-store` (auch 501, 400 und das 413 über 1 MiB), keine hat einen Körper.
- **AC-10:** Given ein Körper, der kein strenges UTF-8 ist, mit BOM beginnt, kein JSON ist, `null`, eine Liste oder ein Skalar ist, U+0000 oder ein einzelnes Surrogat enthält oder `__proto__` als Schlüssel führt / Then 400, nie 500.
- **AC-11:** Given ein Konto mit Abschrift / When es gelöscht wird (`POST /auth/delete`) / Then ist die Abschrift weg und die des anderen Kontos unberührt; läuft das Löschen gleichzeitig mit dem Senden, ist die Antwort nie 500 und es bleibt keine Zeile.
- **AC-12:** Given die Schema-Datei / When sie ein Wort enthält, das der Prüfer nicht kennt, einen Verweis, den er nicht auflöst, oder fehlt / Then scheitert das Laden mit einem Fehler; Given das Image / Then liegt die Datei unter `/app/contracts/claude/schema/` und der Dienst startet (`/health` 200).
- **AC-13:** Given Schema und Migration / When der Abgleich-Test läuft / Then nennen beide je Ebene dieselben Schlüssel.

### Abgleich mit dem Issue

Issue-Kriterium 1 (nur Vertragsdokumente, unbekannte Felder abgelehnt, Datenbank-Prüfung) → AC-1, AC-2, AC-3, AC-8, AC-10,
AC-13; 2 (genau eine, ältere überschreibt nie) → AC-4, AC-5, AC-11; 3 (Beispiele als Testfälle) → AC-1, AC-2; 4 (Größen-
und Mengengrenzen) → AC-6, AC-7. Dazu AC-9 (Weg) und AC-12 (Schema als einzige Quelle).

## Test Plan

Alle gegen echtes Postgres, eigenes Schema je Test (`server/scripts/test-local.sh`).

- `schema.test.ts`: Prüfer je Schema-Wort, Grenzwerte (AC-7), unbekanntes Wort, Verweis, fehlende Datei (AC-12),
  `__proto__`.
- `transcripts.test.ts`: Vertragsbeispiele gültig/ungültig am Prüfer, Zusatzregeln (AC-8), `putTranscript` stored/stale,
  Gleichstand, zwei Konten, gleichzeitige Aufrufe (AC-4, AC-5), `getTranscript`.
- `transcripts-db.test.ts`: Wand der Datenbank per direktem SQL (AC-3), Abgleich Schema ↔ Migration (AC-13).
- `app-transcript.test.ts`: ganzer Weg über HTTP (AC-1, AC-2, AC-6, AC-9, AC-10), Löschen gleichzeitig (AC-11).
- Angepasst: `fixtures.ts`/`konto.test.ts` (Tabelle `transcripts`), `testmodus.test.ts` (Routenliste).
- Durchlauf mit `dev-up.sh` und `curl` als Beleg (Definition of Done).

## Known Limitations

- 2000 Artikel passen nicht in 256 KiB (ein Artikel braucht mindestens rund 185 Byte): Ab etwa 1400 Artikeln antwortet der
  Dienst 413. Die Mengengrenze 2000 ist deshalb nur am Prüfer testbar. Seit #311 kürzt die App vor dem Senden
  (`claude-abschrift-grenzen.md`); nur eine ältere App erhält noch 413.
- Der Dienst weist doppelte Artikelkennungen ab; seit #311 liefert die App auch bei doppelten geteilten Läden jede Kennung
  nur einmal.
- Sitzungen einer aus `ALLOWED_APPLE_SUBS` gestrichenen Kennung können weiter eine Abschrift ablegen, bis der Betreiber
  das Konto sperrt (seit #310: 403, `claude-dienst-kontosperre.md`).
- Eine Geräteuhr, die mehr als 15 Minuten vorgeht, führt zu 400, bis sie stimmt.
- Die Schlüssellisten stehen in Schema und Migration; eine Version 2 braucht eine neue Migration (der Test AC-13 schlägt an).
- Kein Verlauf, kein Lese-Weg über HTTP, keine Mengenbegrenzung je Zeit (Anfragen je Minute); echte App erst mit A5.
- Verstößt eine Zeile gegen eine Prüfung der Datenbank, schreibt Postgres ohne Einstellung die abgelehnte Zeile in sein Log;
  `log_error_verbosity = terse` läuft live (henemm-infra#611), die Zeile erscheint dort nicht mehr.
- Doppelte Schlüssel im gesendeten JSON: der letzte gewinnt (Verhalten von `JSON.parse`), geprüft und gespeichert wird
  dieser Stand.
- Antworten des HTTP-Parsers von Node (400, 408, 431) und `CONNECT` (501) gibt der Dienst seit #314 roh mit `no-store` und
  schließt danach die Verbindung; die 501 der Brücke trifft nur `TRACE`. Der Aussteller begrenzt Körper selbst auf 56 KiB.
- Die App-Seite (eindeutige Kennungen, Größe) ist Issue #311, vor A5.
- Nichts auf Hennings Geräten geprüft.

## Changelog

- 2026-12-06: Erstfassung (Issue #283, Workflow `feat-283-dienst-abschrift`).
- 2026-12-06: Tür je Anfrage herausgenommen, sie ist Issue #310.
- 2026-12-06: Nach der Gegenprüfung: Brücke antwortet 501 (TRACE) und 400 (unbrauchbare Anfrage), alle ihre
  Antworten mit `no-store`; Spalte `generated_at` nur ganze Sekunden; Verweis im Kreis lässt das Laden des Schemas
  scheitern; zwei bekannte Grenzen ergänzt (Postgres-Log, doppelte Schlüssel).
- 2026-12-14: Brücke gehärtet (#314): Host-Prüfung vor dem Abzweig zum Aussteller, Parser-Antworten und `CONNECT` mit
  `no-store`, Postgres-Log terse live (henemm-infra#611).
