# Kontext: feat-283-dienst-abschrift (Issue #283, Epic #279, Schritt D3)

## Auftrag
Der Dienst nimmt die Abschrift der App an (`POST /app/transcript`), prüft sie gegen den Vertrag und hält je Konto genau
eine, die neueste. Grundlage ist D2 (#282, PR #309, Zweig `feat/282-dienst-konto`); dieser Zweig baut darauf auf.

## Vertrag (verbindlich)
- `docs/vertrag/claude-verbindung.md`, Abschnitte „Allgemein“ und „Was das Gerät verlässt (Abschrift)“: eine Abschrift je
  Konto, ersetzt nur durch neueres `generatedAt` (gleich alt oder älter: ohne Wirkung), höchstens 256 KiB, `version` 1,
  unbekannter Schlüssel = Formfehler, nie `null`, Zeitpunkte in ganzen Sekunden UTC, UUIDs groß.
- Form: `contracts/claude/schema/transcript-v1.schema.json` (JSON Schema 2020-12; genutzte Wörter: `type`, `const`,
  `pattern`, `minLength`, `maxLength`, `maxItems`, `minimum`, `exclusiveMinimum`, `maximum`, `required`,
  `additionalProperties`, `properties`, `items`, `$ref`, `$defs`). Mengengrenzen: 100 Läden, 2000 Artikel, 500 erledigte,
  200 fällige.
- Beispiele (Testfälle): gültig `transcript.json`, `transcript-leer.json`; ungültig `transcript-foto`,
  `-hinzugefuegt-von`, `-kaufhistorie`, `-leere-notiz`, `-millisekunden`, `-mitglieder`, `-ohne-faellige`, `-preis`,
  `-version-2`.
- Zusatzregeln, die das Schema nicht ausdrückt (`scripts/test_claude_contract.py`, `rule_errors`): Laden- und
  Artikelkennungen eindeutig, `storeID` zeigt auf einen Laden der Abschrift, `lastModified` ≤ `generatedAt`,
  `completedAt` in den 7 Tagen vor `generatedAt`, `openCount` = Zahl der Artikel des Ladens.
- Die HTTP-Wege (Pfade, Statuscodes) regelt der Vertrag nicht; D3 übernimmt sie aus den Vorlagen (Vertrag, letzter
  Abschnitt).

## Bestand im Dienst (Stand D2)
- `server/src/main.ts`: Routentabelle `ROUTES` (genau fünf Wege, `testmodus.test.ts` T9 prüft die Liste), `gated`,
  `bearerToken`, `pingRoute` (Sitzung zuerst, dann Methode), Brücke mit Körperlimit 1 MiB (413), Verteiler 404/500.
- `server/src/accounts.ts`: `resolveSession` (Sitzung → Konto), `deleteAccount` (Folgeschritte tragen ihre Tabellen ein).
- `server/migrations/001_accounts.sql`, `002_apple_tokens.sql`; `migrate.ts` verlangt lückenlose Nummern.
- Tests: `server/test/service.ts` (Dienst im Prozess, eigenes Schema), `db.ts` (`freshPool`), `fixtures.ts`
  (`OWN_TABLES`, `fillAccount`), `konto.test.ts` findet jede Tabelle mit `account_id` selbst.
- Image: `server/Dockerfile` und `.dockerignore` ohne `contracts/` („kommen mit D3“); `server.yml` prüft das Image.
- Einzige Laufzeit-Abhängigkeit: `pg`.

## Vorlagen (Issue)
- Healthy Habits `server/src/transcripts.ts`, `app-routes.ts`, `migrations/002_transcripts.sql` @ d3888a1: ein
  `INSERT … ON CONFLICT … WHERE generated_at <` (stored / stale / invalid), Prüfreihenfolge Methode → Konto →
  Inhaltstyp (415) → Größe (413) → UTF-8/JSON/Form (400), 204 bei Erfolg und bei „älter“, `no-store`, Ablehnung ohne
  Körper; Tabelle mit CHECKs (`generated_at` ans Dokument gebunden, Version, erlaubte Schlüssel der obersten Ebene).
  Dort prüft Ajv das Schema.
- Loose Ends `server/migrations/006_transcript_views.sql` @ df675ef: Schlüssel-Prüfung in der Datenbank per
  `jsonb_path_exists(… keyvalue() ? (!(@.key like_regex …)))`, auch für verschachtelte Objekte.

## Offene Punkte für die Analyse
1. Schema-Prüfung: Ajv (neue Abhängigkeit) oder kleiner eigener Prüfer für genau die genutzten Schema-Wörter.
2. Zusatzregeln: welche weist der Dienst ab? A4 nennt als offene Grenze, dass doppelte geteilte Läden doppelte
   Artikelkennungen liefern können; der Vertrag sagt „der Dienst rechnet nichts nach“.
3. Datenbank-Prüfung der Schlüssel: oberste Ebene und die vier Listen.
4. Sitzung mit gestrichener Kennung (offene Grenze aus D2, „vor D3 neu bewerten“).
5. Konto löschen: `transcripts` in `deleteAccount`/`fixtures.ts`.
6. Image: Schema-Datei muss ins Image; Pfad relativ zu `server/`.

## Nachbarn
- #284 (Anmeldung von Claude, Arbeitsbereich w18, Sitzung `restock-bd`) arbeitet parallel in `server/`: Migration 003
  ist für #283 angemeldet, #284 ab 004; gemeinsame Dateien `main.ts` (ROUTES), `fixtures.ts`, `testmodus.test.ts`,
  `Dockerfile`, `server.yml`, `CLAUDE.md` vor dem Einreichen abgleichen.
- A5 (#292) sendet später gegen diesen Weg; D5 (#285) liest die Abschrift (`getTranscript`).

## Tests lokal
`server/scripts/test-local.sh` (Wegwerf-Postgres aus Homebrew, kein Docker, kein Xcode; die Xcode-Sperren betreffen nur
den App-Lauf des Qualitätstors).

## Analysis (2026-12-06)

Unabhängige Bewertung (Plan-Agent) eingearbeitet. Entscheidungen des Tech Lead, je mit Alternative:

| Punkt | Entscheidung | Alternative (verworfen) | Grund |
|---|---|---|---|
| Schema-Prüfung | eigener kleiner Prüfer, lädt `contracts/claude/schema/transcript-v1.schema.json`, kennt genau die genutzten Schema-Wörter, unbekanntes Wort = Start scheitert | Ajv wie in der Vorlage (5 Pakete mehr im Laufzeit-Baum) | einzige Laufzeit-Abhängigkeit bleibt `pg`; `scripts/test_claude_contract.py` macht es ebenso; keine Lock-Datei-Kollision mit #284 |
| Zusatzregeln | abgewiesen: doppelte Laden-/Artikelkennung, `storeID` ohne Laden, kein echtes Kalenderdatum, `generatedAt` mehr als 15 min vor der Dienstuhr | zusätzlich `openCount`, 7-Tage-Fenster, `lastModified` nachrechnen | Vertrag: „der Dienst rechnet nichts nach“; Kennungen müssen eindeutig sein, weil Aufträge (D6) per Kennung adressieren |
| Zukunftsgrenze | 15 Minuten | keine Grenze (eine Abschrift mit falscher Uhr sperrt alle späteren) oder 24 h (sperrt bis zu 24 h still) | heilt sich selbst, sobald die Uhr stimmt |
| Tür je Anfrage | `/app/ping` und `/app/transcript` prüfen, dass die Apple-Kennung des Kontos noch in `ALLOWED_APPLE_SUBS` steht (sonst 401) | offene Grenze aus D2 stehen lassen | ab D3 kommen Daten herein; D2 hat „vor D3 neu bewerten“ vermerkt |
| Speicherung | ein `INSERT … ON CONFLICT … WHERE generated_at <`, Tabelle mit Fremdschlüssel `ON DELETE CASCADE` | Lesen-dann-Schreiben in einer Transaktion | ein Statement ist unter gleichzeitigen Anfragen richtig |
| Datenbank-Wand | CHECKs: Version, Zeitbindung als Textvergleich, erlaubte Schlüssel auf oberster Ebene und in den vier Listen (strict-Pfade) | nur oberste Ebene wie Healthy Habits | Issue verlangt Schlüssel-Prüfung in der Datenbank; Preise/Fotos/Namen stünden in Listeneinträgen |
| Größe | 256 KiB als Längenvergleich des schon gelesenen Körpers (Brücke puffert bis 1 MiB, darüber 413 vor allem anderen) | eigener Zähler beim Lesen | Brücke liest ohnehin |

Befunde für andere Schritte:
- 2000 Artikel passen nicht in 256 KiB (ein Artikel braucht mindestens rund 185 Byte; ab etwa 1400 Artikeln 413). Für A5 (#292) und den Vertrag vermerken.
- A4 kann bei doppelten geteilten Läden doppelte Artikelkennungen liefern; der Dienst weist das ab. Folge-Issue: die App
  muss vor A5 nach Kennung entdoppeln.
- CHECK-Verstoß zur Laufzeit = Prüfer und Datenbank laufen auseinander = 500 (nie 400). Fremdschlüssel-Verstoß (Konto
  zwischen Sitzungsprüfung und Schreiben gelöscht) = 401.

Umfang: neue Dateien `server/src/schema.ts`, `server/src/transcripts.ts`, `server/src/app-routes.ts`,
`server/migrations/003_transcripts.sql`; geändert `main.ts`, `accounts.ts`, `Dockerfile`, `.dockerignore`, `server.yml`,
Tests, Vertrag (Ergänzung), CLAUDE.md. Rund 250 Zeilen Dienst-Code, kein App-Code. Risiko: mittel (Netz, Datenannahme).

## Analysis

Art: Feature. Hat es bisher funktioniert? Entfällt, den Weg gibt es noch nicht.

### Recherche und Vorlagen
- Healthy Habits `transcripts.ts`/`app-routes.ts`/`002_transcripts.sql` @ d3888a1 und Loose Ends `006_transcript_views.sql`
  @ df675ef gelesen (Kopien nur im Scratchpad). Muster: Ajv 2020 (`ajv/dist/2020.js`, 8.20.0, strict), ein
  `INSERT … ON CONFLICT … WHERE generated_at <`, CHECKs an der Tabelle, Ablehnung ohne Körper, `no-store`.
- Ajv zählt `maxLength` in Codepunkten (`ucs2length`), wie JSON Schema es verlangt und wie der Python-Prüfer; JavaScripts
  `.length` zählt UTF-16-Einheiten (Quelle: ajv.js.org/json-schema, `lib/runtime/ucs2length.ts`).
- Postgres jsonpath: Fehler in Filtern werden unterdrückt, `keyvalue()` auf Nicht-Objekten wirft; das Argument `silent`
  ließe einen CHECK über NULL passieren und wird nie benutzt (Quelle: PostgreSQL-Handbuch „JSON Functions“, Vorlage).

### Entscheidungen (Arbeitsstand, je mit Alternative)
1. **Schema-Prüfung: Ajv 8.20.0, exakt gepinnt, strict, beim Import kompiliert.** Grund: Die Prüfung ist die
   Datenschutzgrenze; D6 braucht `oneOf`/`enum`/`minItems`/`minProperties`; Codepunkt-Zählung stimmt ohne eigenen Code;
   fehlt die Schema-Datei im Image, scheitert schon der Start. Kosten: zweite Laufzeit-Abhängigkeit (plus vier
   transitive). Alternative: eigener Prüfer (~80–105 Zeilen, `schema.ts`, keine Abhängigkeit) — wäre der dritte
   handgeschriebene Prüfer neben Python und Swift; verworfen, bleibt Rückfall. Handgeschriebene Prüfungen ohne Schema:
   verworfen (dritte Wahrheit).
2. **Zusatzregeln aus `rule_errors` weist der Dienst nicht ab** (Kennungen eindeutig, `storeID` → Laden,
   `lastModified` ≤ `generatedAt`, 7-Tage-Fenster, `openCount`). Grund: Vertrag „der Dienst rechnet nichts nach“; A4 kann
   bei doppelten geteilten Läden doppelte Artikelkennungen liefern, eine harte Ablehnung sperrte solche Nutzer dauerhaft
   aus (die App sendet dasselbe wieder, 400 ohne Körper erklärt nichts). Keines der neun Ungültig-Beispiele verletzt eine
   Zusatzregel. Alternative: nur `storeID`/`openCount`/Zeitregeln abweisen (~25 Zeilen) — sperrt bei App-Fehlern
   ebenfalls aus. Der Vertrag bekommt dazu einen klärenden Satz (Ergänzung, kein Formatwechsel).
3. **Zwei Grenzen, die das Schema nicht ausdrückt:** (a) `generatedAt` höchstens 24 h in der Zukunft, sonst 400 — ein
   Gerät mit falscher Uhr würde sonst jede spätere Abschrift als „älter“ still verwerfen, auch nach Korrektur der Uhr;
   (b) kein echtes Kalenderdatum (30. Februar besteht das Pattern), `\u0000` und einzelne Surrogate scheitern in der
   Datenbank (SQLSTATE-Klasse 22) und werden auf 400 abgebildet statt 500. Alternative zu (a): keine Grenze, Risiko in
   Known Limitations — verworfen, weil der Schaden still und dauerhaft wäre.
4. **Datenbank-Prüfung der Schlüssel an fünf Stellen** (oberste Ebene, `stores`, `items`, `recentlyCompleted`,
   `dueSoon`), dazu `version` 1, `generatedAt` endet auf `Z` und ist an die Spalte gebunden, Dokument ist Objekt.
   Verletzung (23514) bleibt 500: sie darf nach dem Schema nie auftreten und soll auffallen. Ein Test hält Schema und
   SQL-Listen gleich. Alternative: nur oberste Ebene (11 Zeilen weniger) — ließe Foto/Preis/Mitglieder in Elementen
   allein vom Schema abhängen. Kosten bei 2000 Artikeln ungemessen, im Test protokollieren.
5. **HTTP:** 503 (`gated`) → Sitzung 401 → Methode 405 → Inhaltstyp 415 → Größe 413 → UTF-8/JSON/Form 400 → 204
   (gespeichert und „gleich alt oder älter“). Sitzung vor Methode wie `pingRoute` (Abweichung von der Vorlage, dort
   Methode zuerst). Alle Antworten ohne Körper, `cache-control: no-store`. Tabelle mit Fremdschlüssel auf `accounts`
   und `ON DELETE CASCADE` (Abweichung von der Vorlage); Konto während des Schreibens gelöscht (23503) → 401.
   `deleteAccount` braucht keinen neuen Code, `OWN_TABLES`/`fillAccount` bekommen `transcripts`.
6. **Sitzung mit gestrichener Kennung (Grenze aus D2): eigenes Issue #310, vor D5.** Die Tür bei jeder Anfrage zu prüfen
   ändert das Verhalten von D2 und berührt `accounts.ts`, `auth.ts`, `main.ts` (Kollision mit #284); Abmelden und
   Löschen müssen für Gestrichene offen bleiben. In D3 bleibt es bekannte Grenze. Alternative: in D3 mitlösen
   (~15 Zeilen) — sprengt die Dateizahl.

### Befund für A5 (#292), kein Blocker
Das Schema erlaubt 2000 Artikel, der Vertrag höchstens 256 KiB. Ein Artikel braucht mindestens 183 Byte, im Beispiel
193–265 Byte: Die Größengrenze greift bei etwa 1000–1300 offenen Artikeln, 2000 sind über HTTP nie erreichbar.
Mengengrenzen werden deshalb als Test gegen den Prüfer belegt, die Größengrenze über HTTP.

### Betroffene Dateien (App-Code, geschätzt ~125 Zeilen)
- CREATE `server/src/transcript.ts` (~85: Prüfer, Grenzen, Speichern, Route), `server/migrations/003_transcripts.sql`
  (~28).
- MODIFY `server/src/main.ts` (+3, ROUTES), `server/package.json` + Lock (+1), `server/Dockerfile` (+2, Schema nach
  `/app/contracts/claude/schema`), `.dockerignore` (+1, nur `contracts/claude/schema`), `.github/workflows/server.yml`
  (+4, Schema im Image), `docs/vertrag/claude-verbindung.md` (HTTP-Weg und Satz zu den Zusatzregeln), `CLAUDE.md`.
- Tests: CREATE `server/test/transcript.test.ts`; MODIFY `fixtures.ts`, `testmodus.test.ts` (sechs Wege).
- Sieben Code-/Build-Dateien statt 4–5, davon drei Einzeiler fürs Image; Zeilen weit unter 250. Kein Schnitt in zwei
  Issues: ohne Image-Teil startete das Image nicht (Schema fehlt), der Weg wäre nicht auslieferbar.

### Risiko
Niedrig: erprobtes Muster, zwei Wände an der Datenschutzgrenze, wenig Code. Mittel nur die gemeinsamen Dateien mit #284
(`main.ts`, `fixtures.ts`, `testmodus.test.ts`, `Dockerfile`, `server.yml`, `CLAUDE.md`): Einzeiler, vor dem Einreichen
abgleichen.

### Reihenfolge
Migration + SQL-Tests → Prüfer + Beispiel-/Grenztests → Route + HTTP-Tests → ROUTES/Listen → Image → Doku.

### Produktentscheidungen
Keine offen.
