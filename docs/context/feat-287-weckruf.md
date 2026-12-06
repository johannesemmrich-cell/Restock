# Kontext #287 (D7): Dienst, Weckruf an die App

Epic #279, Grundlage D2 (#282, PR #309, Zweig `feat/282-dienst-konto`). Vertrag `docs/vertrag/claude-verbindung.md`.

## Vorlage
Loose Ends `server/src/apns.ts`, `devices.ts`, `migrations/008_device_tokens.sql`, Tests `apns.test.ts`, `devices.test.ts`,
Route `/app/device` aus `app-routes.ts` (Stand df675ef). Wortgleich übernehmbar bis auf: Thema der Mitteilung (`looseends` → `restock` im
Nutzlast-Schlüssel), Fehlerklasse `FormError` und `shape` aus `transcripts.ts` (gehört zu D3 #283, parallel in Arbeit: hier nicht abhängig machen,
eigene kleine Formprüfung), Tests nutzen Restocks `service()`/`freshPool`.

## Bestand im Zweig D2
- `server/src/main.ts`: `ROUTES` (Pfadtabelle), `RouteDeps`, `start()`; Sitzung über `resolveSession`, `bearerToken`.
- `accounts.deleteAccount` löscht per Fremdschlüssel (CASCADE); neue Tabelle `device_tokens` hängt am Konto, Test-Fixture `OWN_TABLES` ergänzen.
- Migrationen 001, 002; neu 003 (Abgleich mit D3/D6 vor dem Einreichen; deren Zweige haben noch keine neuen).
- Node 22 lokal (Projekt ≥ 26), Postgres nur über Docker (`server/scripts/test-docker.sh`).

## Risiken
- Auftragswarteschlange (D6) fehlt noch: der Weckruf bekommt eine Schnittstelle `deps.waker.wake(accountId)`, die D6 beim Anlegen eines Auftrags
  ruft; in D7 bewiesen durch Test gegen den Waker. Der Vertrag nennt den Weckruf nicht im Detail: Abschnitt „Wege der App“ ergänzen.
- Gemeinsame Dateien mit D3/D4/D6: `main.ts` (ROUTES, RouteDeps), `fixtures.ts`, Migrationsnummer.
- Geheimnisse: APNS_*-Variablen nur aus der Umgebung, nie im Repo; Test erzeugt eigenen Schlüssel.
- Echte Zustellung nicht prüfbar vor E1: offene Grenze.

## Analysis (Phase 2)

**Art:** Feature, Übernahme aus Loose Ends (Vorlage per `gh api repos/henemm/loose-ends/contents/server/...` lesbar, Stand df675ef).

**Betroffen (CREATE):** `server/migrations/003_device_tokens.sql`, `server/src/apns.ts` (ES256-JWT, HTTP/2 zu APNs, Nutzlast `content-available`), `server/src/devices.ts` (Speichern, Entfernen abgelaufener Token, Drossel 1 je Gerät/15 min), Route `/app/device` in `main.ts` (`ROUTES`), Tests `apns.test.ts`, `devices.test.ts`, Erweiterung `http.test.ts`; `test/fixtures.ts` (`OWN_TABLES`); Vertrag Abschnitt „Wege der App“; Spec `docs/specs/services/claude-dienst-weckruf.md`.
**Schnittstelle:** `deps.waker.wake(accountId)` (D6 ruft sie beim Anlegen eines Auftrags). Ohne `APNS_*` ist der Waker ein No-op; Dienst läuft weiter, Abholen nur beim Öffnen (Test).
**Drossel (#960-Lehre):** Zeitpunkt der letzten stillen Mitteilung je Gerät in der Datenbank (`last_woken_at`), atomar per `UPDATE … WHERE last_woken_at IS NULL OR < now()-15min RETURNING`, damit parallele Aufträge nicht doppelt senden.
**Token-Pflege:** APNs-Antwort 410/`BadDeviceToken`/`Unregistered` → Zeile löschen. Löschen des Kontos räumt per CASCADE.
**Entscheidungen (Tech Lead):** keine Abhängigkeit von D3 (`FormError`), eigene kleine Formprüfung; Migrationsnummer 003 vor dem Einreichen mit D3/D6 abgleichen; APNs nur per Node-`http2` ohne neue Abhängigkeit.
**Risiko:** Niedrig bis mittel. Konflikte in `main.ts`/`fixtures.ts`/Migrationsnummer mit D3/D4/D6; echte Zustellung erst E1 prüfbar (offene Grenze).
**Offene Produktfragen:** keine.
