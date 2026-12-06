-- Aus dem Healthy-Habits-Dienst (server/migrations/005_accounts.sql @ d3888a1) gekürzt: nur accounts und sessions, als 001.
-- Konten und Sitzungen der App. apple_sub ist der eine Kontoschlüssel, nie die E-Mail-Adresse.
-- Kein BEGIN/COMMIT: der Migrationslauf packt die Datei in eine eigene Transaktion.

CREATE TABLE accounts (
  id text PRIMARY KEY DEFAULT gen_random_uuid()::text,
  apple_sub text NOT NULL UNIQUE,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- Gespeichert wird nur der SHA-256 eines Sitzungs-Tokens, nie das Token.
CREATE TABLE sessions (
  token_hash bytea PRIMARY KEY,
  account_id text NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  last_used_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX sessions_account_id ON sessions (account_id);
