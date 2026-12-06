-- Aus dem Healthy-Habits-Dienst (server/migrations/005_accounts.sql @ d3888a1, dort aus loose-ends @ 24a6da6): nur der Teil oauth_records, wortgleich.
-- D4 (#284): Speicher des OAuth-Ausstellers. Kein BEGIN/COMMIT: der Migrationslauf packt die Datei in eine eigene Transaktion.

-- Speicher des OAuth-Ausstellers: eine Tabelle für jedes Modell von oidc-provider.
-- Kennungen liegen nur als SHA-256, jti nie im Payload, so steht kein Token im Klartext da.
-- grant_id, uid und account_id sind Kennungen, keine Zugangsdaten; account_id ist null bei Zeilen ohne Konto.
CREATE TABLE oauth_records (
  model text NOT NULL,
  id_hash bytea NOT NULL,
  payload jsonb NOT NULL,
  grant_id text,
  uid text,
  account_id text REFERENCES accounts (id) ON DELETE CASCADE,
  expires_at timestamptz,
  consumed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (model, id_hash)
);
CREATE INDEX oauth_records_grant_id ON oauth_records (grant_id);
CREATE INDEX oauth_records_uid ON oauth_records (uid);
CREATE INDEX oauth_records_account_id ON oauth_records (account_id);
CREATE INDEX oauth_records_expires_at ON oauth_records (expires_at);
