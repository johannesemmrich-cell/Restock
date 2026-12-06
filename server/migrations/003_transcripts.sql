-- Aus dem Healthy-Habits-Dienst (server/migrations/002_transcripts.sql @ d3888a1) und loose-ends (006_transcript_views.sql @ df675ef,
-- Schlüssel-Prüfung unterhalb der obersten Ebene); angepasst: Fremdschlüssel aufs Konto, Zeitbindung als Textvergleich, Schlüssel des Restock-Vertrags.
-- Kein BEGIN/COMMIT: der Migrationslauf packt die Datei in eine eigene Transaktion.

-- Eine Abschrift je Konto, kein Verlauf; sie fällt mit dem Konto. Die Prüfungen sind die zweite Wand hinter dem Prüfer des Dienstes:
-- sie prüfen Version, Zeitbindung und Schlüssel, keine Pflichtfelder der Einträge. Die Schlüssellisten gleichen dem Schema
-- contracts/claude/schema/transcript-v1.schema.json (Test AC-13); eine Version 2 braucht eine neue Migration.
CREATE TABLE transcripts (
  account_id text PRIMARY KEY REFERENCES accounts (id) ON DELETE CASCADE,
  doc jsonb NOT NULL,
  generated_at timestamptz NOT NULL,
  received_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT transcripts_version CHECK ((jsonb_typeof(doc) = 'object' AND doc->'version' = '1'::jsonb) IS TRUE),
  -- Als Text verglichen, in der Schreibweise des Vertrags und in UTC, also unabhängig von der Zeitzone der Verbindung
  -- (kein Cast von Text nach Zeitpunkt). IS TRUE: ein fehlender Schlüssel ergibt NULL, und NULL ließe ein CHECK durch.
  -- Ganze Sekunden: to_char schnitte einen Bruchteil der Spalte ab, er ginge am Textvergleich vorbei.
  CONSTRAINT transcripts_generated_at CHECK ((jsonb_typeof(doc->'generatedAt') = 'string'
    AND doc->>'generatedAt' = to_char(generated_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')
    AND generated_at = date_trunc('second', generated_at)) IS TRUE),
  -- Datenschutzgrenze: nur diese Schlüssel. strict: eine Liste wird nicht ausgepackt und ein Nicht-Objekt in einer Liste
  -- lässt keyvalue() einen Fehler werfen, wird also ebenfalls abgewiesen.
  CONSTRAINT transcripts_top_keys CHECK (NOT jsonb_path_exists(doc,
    'strict $.keyvalue() ? (!(@.key like_regex "^(version|generatedAt|stores|items|recentlyCompleted|dueSoon)$"))')),
  CONSTRAINT transcripts_lists CHECK ((jsonb_typeof(doc->'stores') = 'array' AND jsonb_typeof(doc->'items') = 'array'
    AND jsonb_typeof(doc->'recentlyCompleted') = 'array' AND jsonb_typeof(doc->'dueSoon') = 'array') IS TRUE),
  CONSTRAINT transcripts_store_keys CHECK (NOT jsonb_path_exists(doc,
    'strict $.stores[*].keyvalue() ? (!(@.key like_regex "^(id|name|emoji|shared|openCount)$"))')),
  CONSTRAINT transcripts_item_keys CHECK (NOT jsonb_path_exists(doc,
    'strict $.items[*].keyvalue() ? (!(@.key like_regex "^(id|storeID|name|quantity|unit|category|urgent|note|lastModified|addedByClaude)$"))')),
  CONSTRAINT transcripts_completed_keys CHECK (NOT jsonb_path_exists(doc,
    'strict $.recentlyCompleted[*].keyvalue() ? (!(@.key like_regex "^(id|storeID|name|completedAt|lastModified)$"))')),
  CONSTRAINT transcripts_due_keys CHECK (NOT jsonb_path_exists(doc,
    'strict $.dueSoon[*].keyvalue() ? (!(@.key like_regex "^(name|storeID|dueSince)$"))'))
);
