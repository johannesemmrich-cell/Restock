# Adversary Dialog — feat-281-dienst-geruest
Spec: docs/specs/services/claude-dienst-geruest.md
Datum: 2026-12-06 11:11

## Checkliste
- [x] **AC-1:** Given der Dienst im Zweig (Dienst und `/health`) / When die Prüfung läuft / Then gilt: `server/` startet mit Node 26 ohne Build-Schritt; `GET /health` liefert 200 bei erreichbarer Datenbank, 503 sonst (T1).
- [x] **AC-2:** Given der Dienst im Zweig (Migrationen) / When die Prüfung läuft / Then gilt: Migrationen laufen beim Start mit Wiederholung, sind idempotent, parallelsicher und lückenlos ab 001 (T2, T3).
- [x] **AC-3:** Given der Dienst im Zweig (Tests gegen echtes Postgres) / When die Prüfung läuft / Then gilt: Die Tests laufen gegen Postgres 18 mit eigenem Schema je Test, ohne Datenbank-Attrappen; lokal per `test-docker.sh` und `test-local.sh`, in der CI im Job `test`.
- [x] **AC-4:** Given der Dienst im Zweig (Image und Linux-CI) / When die Prüfung läuft / Then gilt: `server/Dockerfile` baut ein Image, das als uid ≠ 0 läuft; `.github/workflows/server.yml` läuft eigenständig auf Linux mit den Jobs `test` und `image` und dem Pfadfilter `server/**`, `contracts/**`, `.dockerignore`, `.github/workflows/server.yml` (T12).
- [x] **AC-5:** Given der Dienst im Zweig (Testmodus und Doku) / When die Prüfung läuft / Then gilt: `server/scripts/dev-up.sh` startet für Simulator-Durchläufe auf dem Mac einen Dienst mit Wegwerf-Postgres und einer Sitzung ohne Apple-Anmeldung (T13); `CLAUDE.md` enthält den Abschnitt „Claude-Verbindung (Dienst)“ mit Start, Tests, Testmodus und Grenzen. **[T13 (Mac-Lauf von dev-up.sh) ausdruecklich OFFEN fuer Phase 7; hier nur gelesen und `bash -n`.]**
- [x] **AC-6:** Given der Dienst im Zweig (`/app/ping`) / When die Prüfung läuft / Then gilt: 204 mit gültiger Sitzung, 401 sonst, 503 vor der Migration; der Pfad kollidiert nicht mit dem Namensraum im Vertrag aus PR #301 (T4, T5).
- [x] **AC-7:** Given der Dienst im Zweig (PUBLIC_URL) / When die Prüfung läuft / Then gilt: Pflicht ohne Vorgabewert, Regel wie oben, Meldung ohne Wert, kein `ENV PUBLIC_URL` im Dockerfile; `dev-up.sh` setzt `http://127.0.0.1:$PORT`, der Job `image` `http://127.0.0.1:18080` und zusätzlich einen Start ohne PUBLIC_URL, der Exit 1 liefern muss (T6, T7, T12).
- [x] **AC-8:** Given der Dienst im Zweig (Schlüsselmuster) / When die Prüfung läuft / Then gilt: `secrets.test.ts` findet im getrackten Repo keine Schlüssel oder Passwörter und schlägt bei künstlichen Beispielen je Muster an (T8).
- [x] **AC-9:** Given der Dienst im Zweig (Testmodus nicht einschaltbar) / When die Prüfung läuft / Then gilt: `testmodus.test.ts` besteht, das Fixture verweigert Nicht-Loopback und Produktion, das Image enthält keine Hilfsskripte (T9, T10, T12).
- [x] **AC-10:** Given der Dienst im Zweig (Image-Prüfungen) / When die Prüfung läuft / Then gilt: alle Schritte des Jobs `image` aus T12 laufen grün.
- [x] **AC-11:** Given der Dienst im Zweig (`ci.yml` unverändert) / When die Prüfung läuft / Then gilt: `.github/workflows/ci.yml` und `scripts/ci_changed_paths.py` sind im Zweig unverändert (T14).
- [x] **AC-12:** Given der Dienst im Zweig (Hygiene) / When die Prüfung läuft / Then gilt: Keine Geheimnisse im Repo, keine Verbindungsdaten in Logs und Fehlermeldungen, Typprüfung (`tsc --noEmit`) ohne Fehler, kein Platzhaltertext in den neuen Dateien.

## Dialog

### Runde 1
**Adversary:** Tests: `bash server/scripts/test-docker.sh` -> 44 pass, 0 fail, 0 skipped. ci.yml/ci_changed_paths.py gegenueber debb7ce: kein Diff. Aktive Brechversuche unten.

Finding:
  ID: F001
  Severity: HIGH
  Category: security
  Code reference: server/scripts/dev-fixture.ts:42
  Description: Loopback-Pruefung liest nur URL.parse(...).hostname. pg-connection-string wertet aber den Query-Parameter `host` und ueberschreibt den Host. Belegt: `postgres://u@localhost/db?host=evil.example` -> URL-Hostname localhost, pg-Host evil.example. Reproduktion: Fixture mit DATABASE_URL='postgres://u@localhost/db?host=192.0.2.1' gestartet: keine Ablehnung, Prozess haengt im Verbindungsversuch (Timeout rc=124), statt sofort mit Exit 1 zu enden.
  Spec requirement: AC-9 / T10 — Fixture verweigert jede Datenbank ausserhalb von Loopback
  Conflict: Konto und Sitzung koennten in eine fremde Datenbank geschrieben werden. T10 testet nur Hostnamen, nicht Query-Parameter.
  Remediation: URL mit pg-connection-string parsen (Host wie pg ihn nutzt) oder Query `host`/`hostaddr`/`port`-Overrides ablehnen (url.search muss leer sein); Test-Fall mit `?host=` ergaenzen.

Finding:
  ID: F002
  Severity: LOW
  Category: edge_case
  Code reference: server/test/secrets.test.ts:78
  Description: Die neue Ausnahme entfernt das Wort pendingShareExtensionReceipt aus dem ganzen Dateitext, bevor das Muster laeuft. Ein Geheimnis der Form `PASSWORD=pendingShareExtensionReceipt<bis 23 Zeichen>` wird dadurch nicht erkannt (Wert nach Entfernung < 24). Die Ausnahme ist an das Wort gebunden, nicht an die Zeile PAYLOAD_KEY="...". Sie weicht damit minimal auf, ist aber eng (ein Wort, nur .sh/.yml/env) und der Negativfall ist im Test.
  Spec requirement: AC-8 — Muster schlagen an
  Conflict: Theoretische Luecke, kein realer Treffer im Repo.
  Remediation: Ausnahme nur auf den exakten Wert in Anfuehrungszeichen beschraenken (Regex `=\s*"pendingShareExtensionReceipt"`).

Finding:
  ID: F003
  Severity: LOW
  Category: spec_violation
  Code reference: server/src/main.ts:116
  Description: /app/ping antwortet auf Nicht-GET (auch HEAD, auch ohne Token) mit 405 statt 401.
  Spec requirement: AC-6 — 204 mit gueltiger Sitzung, 401 sonst
  Conflict: Woertlich "401 sonst"; 405 mit allow:GET ist praxisueblich, Spec aber nicht eindeutig (Nicht-Scope: Methoden). Kein Test fuer Nicht-GET.
  Remediation: Spec praezisieren oder 401 vor 405 pruefen.

Nebenbefunde ohne Finding: PUBLIC_URL `https:///example.test` und `https:example.test` werden von WHATWG-URL normalisiert und angenommen (origin korrekt, harmlos). `/app/ping/` -> 404, `/app/ping?x=1` -> Route trifft. Fehlermeldung nennt nur "PUBLIC_URL" (config.ts:10,15; main.ts:174). Lock-ID 7_281_001_001 != 7_960_055_002 (migrate.ts:45).

### Runde 2
**Adversary:** Rigorous je AC (siehe Confirmations). Dockerfile: USER node (uid 1000), kein ENV PUBLIC_URL (nur Kommentar), .dockerignore Positivliste, Image-Check lokal im Artefakt image-check-local.txt (FILES_OK, Exit 1 ohne URL, 200/401/401, SIGTERM Exit 0, Log ISO/ohne Verbindungsdaten). server.yml: Pfadfilter exakt wie Spec, actions/checkout@v4 wie ci.yml, setup-node@v4, postgres:18, Jobs test+image, kein Push. Offen: T13 (dev-up.sh) nur gelesen und `bash -n` ok, Mac-Lauf nicht ausfuehrbar -> offen.
**Implementierer:** (nicht beteiligt)

Confirmation:
  AC: AC-1
  Code reference: server/src/health.ts:50
  Evidence: 200 nur migriert+DB up, sonst 503, Body nur Zahlen/Woerter; Test T1 gruen.
  Status: CONFIRMED

Confirmation:
  AC: AC-2
  Code reference: server/src/migrate.ts:45
  Evidence: Advisory-Lock, Transaktion je Datei, Retry in main.ts:40; T2/T3 gruen; Migration 001 lueckenlos (server/migrations/001_accounts.sql:5).
  Status: CONFIRMED

Confirmation:
  AC: AC-3
  Code reference: server/scripts/test-docker.sh:167
  Evidence: postgres:18.7 + node:26-slim, 44 Tests gruen, eigenes Schema je Test (server/test/db.ts), CI-Job test in .github/workflows/server.yml:22.
  Status: CONFIRMED

Confirmation:
  AC: AC-4
  Code reference: server/Dockerfile:11
  Evidence: USER node, server.yml:6-19 Pfadfilter wie Spec, Jobs test/image; .dockerignore:3 Positivliste.
  Status: CONFIRMED

Confirmation:
  AC: AC-5
  Code reference: server/scripts/dev-up.sh:101
  Evidence: Wegwerf-PG, PUBLIC_URL http://127.0.0.1:$PORT, Selbstpruefung 128-133, trap-Aufraeumen 66-76; CLAUDE.md-Abschnitt vorhanden (Start, Tests, Testmodus, Grenzen). Nur gelesen/bash -n; T13 laeuft hier nicht -> OFFEN.
  Status: CONFIRMED (T13 offen)

Confirmation:
  AC: AC-6
  Code reference: server/src/main.ts:114
  Evidence: 204/401, gated 503 (main.ts:103), T4/T5 gruen; Hash-Lookup accounts.ts:50-53, Ablauf 90 Tage in DB-Zeit; Token nur als SHA-256 (accounts.ts:39, T11). Ausnahme F003.
  Status: CONFIRMED

Confirmation:
  AC: AC-7
  Code reference: server/src/config.ts:9
  Evidence: leer/Pfad/Userinfo/Query/Fragment/http-extern abgelehnt, Meldung nur Variablenname; Prozess-Exit 1 (main.ts:172-176); Dockerfile ohne ENV PUBLIC_URL; server.yml:91-102 und :107.
  Status: CONFIRMED

Confirmation:
  AC: AC-8
  Code reference: server/test/secrets.test.ts:72
  Evidence: Positiv-/Negativfaelle je Muster, Repo-Scan gruen; Ausnahme eng (F002 LOW).
  Status: CONFIRMED

Confirmation:
  AC: AC-10
  Code reference: .github/workflows/server.yml:74
  Evidence: alle T12-Schritte vorhanden und lokal nachgestellt (image-check-local.txt); echter CI-Lauf nicht beobachtet.
  Status: CONFIRMED

Confirmation:
  AC: AC-11
  Code reference: .github/workflows/server.yml:1
  Evidence: git diff debb7ce -- .github/workflows/ci.yml scripts/ci_changed_paths.py leer.
  Status: CONFIRMED

Confirmation:
  AC: AC-12
  Code reference: server/src/main.ts:25
  Evidence: Logs nur Ereignisnamen; keine Platzhalter (grep TODO/FIXME leer); tsc im Testlauf gruen; Fehlertext nach aussen leer (main.ts:61).
  Status: CONFIRMED

Finding:
  ID: F004
  Severity: HIGH
  Category: spec_violation
  Code reference: server/scripts/dev-fixture.ts:44
  Description: AC-9 ist wegen F001 DISPROVEN (Fixture verweigert nicht jede Nicht-Loopback-Datenbank).
  Spec requirement: AC-9
  Conflict: siehe F001
  Remediation: siehe F001

Code reference: server/src/accounts.ts:31
Code reference (weitere Dateien): server/src/accounts.ts:38, server/migrations/001_accounts.sql:5, server/test/testmodus.test.ts:57, server/src/migrate.ts:45, server/src/health.ts:50, server/scripts/dev-up.sh:101, .github/workflows/server.yml:74, server/Dockerfile:11, .dockerignore:3, CLAUDE.md:206, server/src/config.ts:9, server/src/main.ts:114

### Runde 3 (Nachpruefung der Korrekturen)
**Adversary:** `bash server/scripts/test-docker.sh`: 45 pass, 0 fail, 0 skipped.

Confirmation:
  AC: AC-9
  Code reference: server/scripts/dev-fixture.ts:23
  Evidence: F001 behoben. Umgehungsversuche im Container (mit PGHOST=192.0.2.1 gesetzt): `?host=` (Zeile 23 lehnt jede Query ab), Mehrfach-Host `localhost,evil` und `localhost:5432,192.0.2.1:5432`, `%6Cocalhost`, `localhost%2f`, `LOCALHOST`, `localhost.`, `postgres:///db`, `;host=` im Pfad, `#x`, `/%3Fhost=` -> entweder sofort abgelehnt oder Verbindung nur an Loopback (schneller Fehlschlag, kein Haengen an 192.0.2.1); PGHOST greift nie, weil die URL immer einen Host traegt. IPv6 `[::1]` wird akzeptiert (Zeile 24/27, gewollt). Zusaetzlich prueft Zeile 26-27 den pg-Host per pg-connection-string.
  Status: CONFIRMED

Confirmation:
  AC: AC-8
  Code reference: server/test/secrets.test.ts:80
  Evidence: F002 behoben. Ausnahme nur fuer den ganzen Wert (`="pendingShareExtensionReceipt"` bzw. bis Whitespace/Zeilenende); Positivfaelle mit angehaengtem Text (Zeile 84) schlagen an; Rest nach Entfernen wie `KEY=<Wert> geheimgeheim...` bleibt Treffer.
  Status: CONFIRMED

Confirmation:
  AC: AC-6
  Code reference: server/src/main.ts:114
  Evidence: F003 behoben. Sitzung vor Methode: ohne gueltige Sitzung immer 401 (alle Methoden), mit Sitzung 204 (GET) bzw. 405; Test server/test/ping.test.ts:45 deckt POST/PUT/DELETE ab.
  Status: CONFIRMED

Confirmation:
  AC: AC-4
  Code reference: server/package.json:16
  Evidence: pg-connection-string 2.14.1 als devDependency, im Lock identisch (server/package-lock.json:417, gleiche Version wie pg-Abhaengigkeit). Image lokal gebaut: node_modules enthaelt kein typescript und kein @types, uid 1000; pg-connection-string ist nur als Abhaengigkeit von pg dabei, die Fixture liegt nicht im Image.
  Status: CONFIRMED

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`)

## Verdict

VERDICT: VERIFIED
F001-F004 behoben und unabhaengig nachgestellt. Tests 45 passed, 0 failed, 0 skipped. Offen (kein Befund): T13 (dev-up.sh, Mac-Lauf) nur gelesen, echter CI-Lauf von server.yml nicht beobachtet.

## Geprüfte Dateien

- sha256:0e6aea10f7f3c913a3c7d85aedcbd59247ceb435c4769becf0e0f062b21baa87  .github/workflows/server.yml
- sha256:07d8c840b08d51e8548c1187f345caa04efb2cfe4b70ac0fe0705d481eb5c3ad  server/Dockerfile
- sha256:76f914d98af129b7a9bcaec763cea2749bc53ac13d4ad0177b988ca8c45c551d  server/package.json
- sha256:8b8442dc4d1b0d242e7dd7feaf5f588496604ff8f600590d9af98acf74344a82  server/scripts/dev-fixture.ts
- sha256:97b36757310a9b6c7a37279240b8549e3222149b705cf1c7fee64681356b531e  server/scripts/dev-up.sh
- sha256:c75904e871269080221b8bc34a6ca989a38ce3c8aa26a29fd7c47dd112923279  server/scripts/test-docker.sh
- sha256:0e76a95a4adedca80f6e30704a42948eda307ef2a83374728f37b31a768b7291  server/src/accounts.ts
- sha256:9abdfe80f4aa4456119947b09a4695087315cb51c97d814253ad2ed9ceb4a02d  server/src/config.ts
- sha256:8c04f65609d40402a0ecd9618599f20fe9bcad8106bb75bc9799ab31805a0b10  server/src/health.ts
- sha256:1fda1c8ec119d6f0b2d1c2281d49a1f8643d74626fad5bd1198a89f871da4e07  server/src/main.ts
- sha256:30fc8c4c25932f7ce6d2a9bd07f6cb234de5a90e96eb839f4270a557efa923d1  server/src/migrate.ts
- sha256:3c690915e3f0a49319943c80cb931ac5427b756b0f01be3b8d3a994c0cc14775  server/test/secrets.test.ts

## Prüfbasis

- base: debb7ce1071b4ec983789c309b246e58d30344b1
- blob:2b00b1b777f2545c102f9a7002f2d14f3613d06d  .github/workflows/server.yml
- blob:8855a7486f0649e1e75ebc2846901242e468ea2d  server/Dockerfile
- blob:8a5bb130d05a0b793690d368ed9c25ae78072ef2  server/package.json
- blob:6ff86000c226fe03276681a32c77183451e29d1e  server/scripts/dev-fixture.ts
- blob:08c519240eae81a8e2fa9700168bb963001dd229  server/scripts/dev-up.sh
- blob:7e60d959cb2471ca74ff92c8631debc51022f309  server/scripts/test-docker.sh
- blob:94156d05fe5b13c4cdb3118c965879798bdc02e2  server/src/accounts.ts
- blob:fa4d76b5c261be24f93df35c6817a16d66865ad7  server/src/config.ts
- blob:b32ab5c9b5a988e89eb6871f9eabf9e9a21abc84  server/src/health.ts
- blob:1a4d73803ed31881ceb17a0928e55c1b23807263  server/src/main.ts
- blob:2e2e5a09b91e825c25f9ffac9910768e4330074d  server/src/migrate.ts
- blob:4d95d8563d96b217356b3e4d73be4092250cb8db  server/test/secrets.test.ts
- fp:d455ac38bad380890c03bee5372103c2fa17947b665e2350669f0d2c2ca54e7b  .github/workflows/server.yml
- fp:4c9c0e3c4bad88edae3bb681c28e07681e684c79bafaa4b404ac96d44fad8248  server/Dockerfile
- fp:3d46768824cb116fffde21a878700b4c2ddd26bd8b58e8c27aefa51e02b5dd9b  server/package.json
- fp:4dd8abe8cb65542f726cd75dc23f13a3c953dbf42c7d349ba7ddbfd7f0565d5e  server/scripts/dev-fixture.ts
- fp:6b9d6fec8d8a97418b7f032a058197cea1eedec08cd80188ef6e8d73dc425c77  server/scripts/dev-up.sh
- fp:891f002150e5c00bacdd4e0ca61baa27118190a51e025d895b990958337f390d  server/scripts/test-docker.sh
- fp:d823da46c52810b9cf5e5a56e42b500153fec6e8b5a9e99275751177ca1071bf  server/src/accounts.ts
- fp:979a095899b4f43d3720c8812c313aad7685e513c1019eb6471259c0c3f5cb5c  server/src/config.ts
- fp:7b8ed136e86759c6af7e91d3c94c1e2efadbbe4058b178ccf88948338cac5341  server/src/health.ts
- fp:faf5b6872f1531254e8b7c0407e701c59351f312fec95f0d35d08da12c68f971  server/src/main.ts
- fp:c451efc094d1b4261218434dc1172ab9e69472d1154bb9d922d2184e191e4e6a  server/src/migrate.ts
- fp:25ca108fe455e34df91a6f81064ccf8ec724e6dca67413e43c0fa25da19bc04d  server/test/secrets.test.ts
