-- Aus dem Healthy-Habits-Dienst (server/migrations/005_accounts.sql @ d3888a1, Teil apple_tokens); angepasst: eigene Migration 002, 001 hat accounts und sessions.
-- Das verschlüsselte Apple-Refresh-Token für das Widerrufen beim Löschen, eines je Konto und Client (App und Web-Anmeldung
-- führen je ein eigenes); der Widerruf muss genau die Client-ID senden, für die es ausgestellt wurde.
-- Kein BEGIN/COMMIT: der Migrationslauf packt die Datei in eine eigene Transaktion.

CREATE TABLE apple_tokens (
  account_id text NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
  client_id text NOT NULL,
  refresh_token_enc bytea NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (account_id, client_id)
);
