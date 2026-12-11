-- Issue #310: ein einzelnes Konto sperren. Leer = frei; nur der Betreiber setzt das Feld, per Datenbank, kein Weg über HTTP.
-- Die Befehle zum Sperren und Freigeben stehen im Runbook (henemm-infra docs/restock-runbook.md).
-- Kein BEGIN/COMMIT: der Migrationslauf packt die Datei in eine eigene Transaktion.

ALTER TABLE accounts ADD COLUMN blocked_at timestamptz;
