-- Aus Loose Ends (server/migrations/008_device_tokens.sql @ df675ef); angepasst: Nummer 003, dazu last_woken_at für die Drossel in der Datenbank.
-- Das Apple-Gerätetoken je Konto und Installation für den Weckruf (D7, #287). Ein Token gehört genau einem Konto und Gerät;
-- das Löschen des Kontos entfernt die Zeilen per CASCADE. last_woken_at: Zeitpunkt der letzten stillen Mitteilung an das Gerät,
-- damit die 15-Minuten-Grenze einen Neustart des Dienstes übersteht (iOS drosselt zu häufige stille Mitteilungen).
-- Kein BEGIN/COMMIT: der Migrationslauf packt die Datei in eine eigene Transaktion.

CREATE TABLE device_tokens (
  account_id    text        NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
  device        text        NOT NULL,
  token         text        NOT NULL,
  environment   text        NOT NULL CHECK (environment IN ('sandbox', 'production')),
  updated_at    timestamptz NOT NULL DEFAULT now(),
  last_woken_at timestamptz NULL,
  PRIMARY KEY (account_id, device),
  UNIQUE (token)
);
