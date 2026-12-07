-- Muster aus Loose Ends (Tabellen zu server/src/orders.ts @ df675ef) und dem Healthy-Habits-Dienst (zu server/src/deliveries.ts @ d3888a1); angepasst: eine Tabelle
-- (das Ergebnis steht in der Zeile des Auftrags), Kennung als Text in Großbuchstaben, die sechs Arten des Restock-Vertrags, kein DEFAULT now().
-- Kein BEGIN/COMMIT: der Migrationslauf packt die Datei in eine eigene Transaktion.

-- Ein Auftrag von Claude je Zeile (D6, #286); er fällt mit dem Konto. Jeden Zeitpunkt setzt der Dienst aus seiner Uhr. Die Prüfungen
-- sind die zweite Wand hinter der Formprüfung des Dienstes (contracts/claude/schema/order-v1.schema.json, result-v1.schema.json).
-- IS TRUE: ein fehlender Schlüssel ergibt NULL, und NULL ließe ein CHECK durch.
CREATE TABLE orders (
  id          text        PRIMARY KEY CHECK (id ~ '^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$'),
  account_id  text        NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
  doc         jsonb       NOT NULL,
  kind        text        GENERATED ALWAYS AS (doc->>'kind') STORED,
  created_at  timestamptz NOT NULL,
  claimed_by  text        NULL,
  claimed_at  timestamptz NULL,
  result      jsonb       NULL,
  reported_by text        NULL,
  reported_at timestamptz NULL,
  CONSTRAINT orders_doc CHECK ((jsonb_typeof(doc) = 'object' AND doc->'version' = '1'::jsonb AND doc->>'id' = id) IS TRUE),
  CONSTRAINT orders_kind CHECK ((kind IN ('add_items', 'check_off', 'uncheck', 'update_item', 'move_item', 'withdraw_item')) IS TRUE),
  -- Abholung nur vollständig: Gerät und Zeitpunkt gemeinsam.
  CONSTRAINT orders_claim CHECK ((claimed_by IS NULL) = (claimed_at IS NULL)),
  -- Ergebnis nur vollständig, nur an einem abgeholten Auftrag und nur zu diesem Auftrag.
  CONSTRAINT orders_result CHECK ((result IS NULL AND reported_by IS NULL AND reported_at IS NULL)
    OR ((claimed_by IS NOT NULL AND reported_by IS NOT NULL AND reported_at IS NOT NULL AND jsonb_typeof(result) = 'object'
      AND result->>'orderID' = id AND result->>'outcome' IN ('done', 'rejected')) IS TRUE))
);

-- Offene Aufträge je Konto in der Reihenfolge der Ausgabe.
CREATE INDEX orders_open ON orders (account_id, created_at, id) WHERE result IS NULL;
