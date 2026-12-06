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
