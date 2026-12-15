-- Issue #393: bestehende Verbindungen von der Browser-Sitzung lösen (14 Tage). Neue Token tragen das Merkmal nicht mehr
-- (expiresWithSession in oauth-provider.ts). Nur dieses Merkmal, nur diese drei Modelle; Ablauf und Zustimmung bleiben.
-- Kein BEGIN/COMMIT: der Migrationslauf packt die Datei in eine eigene Transaktion.

UPDATE oauth_records SET payload = payload - 'expiresWithSession'
WHERE model IN ('AuthorizationCode', 'AccessToken', 'RefreshToken') AND payload ? 'expiresWithSession';
