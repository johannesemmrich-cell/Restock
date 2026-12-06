# Kontext: feat-281-dienst-geruest (Issue #281, Epic #279, Schritt D1)

## Auftrag
Lauffähiger, leerer Dienst für die Claude-Verbindung im neuen Ordner `server/`: Node 26 mit TypeScript ohne Build-Schritt,
Postgres 18, Migrationen, `/health`, Tests gegen echtes Postgres, Dockerfile, eigener Linux-CI-Ablauf `server.yml`,
`server/scripts/dev-up.sh` für Simulator-Durchläufe auf dem Mac mit Testmodus (Sitzung ohne Apple-Anmeldung), Abschnitt
„Claude-Verbindung (Dienst)“ in CLAUDE.md. Akzeptanzkriterien siehe Issue #281; die Spec darf schärfen, nicht streichen.

## Vorlage (Healthy Habits, henemm/Meditationstimer @ d3888a1, lokal `/home/hem/Meditationstimer`)
| Datei | Zeilen | Übernahme |
|---|---|---|
| `server/src/migrate.ts` | 109 | wortgleich (Lock-ID neu) |
| `server/src/health.ts` | 65 | wortgleich |
| `server/src/main.ts` | 346 | stark gekürzt: nur Pool, Migration mit Wiederholung, Brücke node:http ↔ Request, `/health`, 404/500, Fehlerfenster, Herunterfahren; ohne Apple, OAuth, MCP, App-Routen (D2–D6) |
| `server/test/db.ts` | 23 | wortgleich (Schema je Test) |
| `server/scripts/test-local.sh` | 36 | wortgleich |
| `server/Dockerfile` | 17 | gekürzt: ohne Contracts-Kopien (kommen mit D3) |
| `.github/workflows/server.yml` | 137 | gekürzt: Pfade `server/**`, `contracts/**`, eigene Datei; Image-Job ohne Türen-Prüfung |
| `server/src/accounts.ts` | 135 | nur `findOrCreate`, `createSession`, `resolveSession` (für den Testmodus) |
| `server/migrations/005_accounts.sql` | 51 | nur `accounts` und `sessions` als `001_accounts.sql` |
Loose Ends (henemm/loose-ends @ df675ef): `server/scripts/local-service.sh` und `local-fixture.ts` sind das Muster für
`dev-up.sh` (Wegwerf-Postgres, Dienst ohne Apple/OAuth, Sitzung direkt in die lokale Datenbank, `state.env`).
`package.json` der Vorlage hat `pg`, `@modelcontextprotocol/*`, `oidc-provider`, `ajv`, `zod`; D1 braucht nur `pg`
(Dev: `typescript`, `@types/node`, `@types/pg`).

## Vertrag (PR #301, Zweig `claude/280-vertrag-claude-verbindung`, noch nicht auf main)
`docs/vertrag/claude-verbindung.md`, `contracts/claude/{schema,valid,invalid}`. D1 berührt das Format nicht; HTTP-Wege
übernimmt D1/D3/D6 aus Loose Ends und schreibt sie im Vertrag fort, sobald gebaut (D1 baut noch keinen fachlichen Weg).
Die CI des Dienstes läuft auch bei Änderungen unter `contracts/`.

## Abhängige Arbeit
- PR #300 (Issue #114, Pfadprüfung in `ci.yml`): `scripts/ci_changed_paths.py` zählt `server/**`, `contracts/**` und
  `.github/**` außer `ci.yml` schon als übersprungbar für die macOS-Jobs. D1 ändert `ci.yml` nicht; Einreichen erst nach
  dessen Merge. Beide ändern CLAUDE.md → nach Merge von #300 nachziehen.
- PR #301 (Vertrag) muss vor dem Einreichen gemergt sein.
- D2 (#282) baut Apple-Anmeldung, Tür und App-Routen auf `accounts`/`sessions` auf.

## Umgebung
Server: Node 22 lokal (zu alt), kein Postgres, aber Docker mit `node:26-slim` und `postgres:18.7`. Tests laufen lokal in
Containern. Repo ist öffentlich: keine Geheimnisse, Test sucht nach Schlüsselmustern.
Strukturtests (Python) in `ci.yml` sind eine feste Liste; ein neuer Eintrag dort würde dieselbe Stelle wie #300 ändern.

## Risiken
- Ob die Cloud-/Repo-Rechte einen neuen Workflow erlauben (Epic, offenes Risiko): hier vom Server mit `gh` gepusht.
- Testmodus darf im Produktions-Image nicht erreichbar sein: Muster Loose Ends — Sitzung nur per Skript direkt in die
  lokale DB, Skripte nicht im Image, kein Schalter im Dienst.
- „Höchstens 250 Zeilen App-Code“: D1 enthält keinen App-Code (Swift); Dienst-Code großteils übernommen.

## Analysis

**Type:** Feature (neuer Ordner `server/`, kein Swift-/App-Code). **Risiko:** niedrig bis mittel (isoliert, aber öffentlich einsehbares Repo und neuer CI-Ablauf).

### Entscheidung: Variante B
Vorlage kürzen wie oben beschrieben, `accounts`/`sessions` schon in D1 (für den Testmodus nötig), dazu eine minimale geschützte Probe-Route `GET /app/ping` (204 mit gültiger Sitzung, 401 sonst, 503 vor der Migration). Ohne sie bewiese das Kriterium zum Testmodus nichts über HTTP, und der Image-Schritt „Türen prüfen“ hätte kein Ziel (das Gerüst liefert sonst 404). Vorher den Pfad gegen den Namensraum im Vertrag (PR #301) prüfen; bei Kollision Pfad wechseln. Verworfen: Variante A (keine Route) und C (Platzhalter-Migration, bräuchte einen Schalter im Dienst, verboten).

### Betroffene Dateien (alle CREATE, außer CLAUDE.md = MODIFY), ca. 26 Dateien / ~2050 Zeilen, davon ~1100 aus der Vorlage
- `server/package.json` (nur `pg`; dev: typescript, @types/node, @types/pg), `tsconfig.json`, `.gitignore`, `package-lock.json` (per npm erzeugt)
- `server/src/migrate.ts` (neue Lock-ID, nicht 7_960_055_002), `health.ts` (wortgleich), `main.ts` (~225, gekürzt, ohne `allowedSubsFromEnv`), `accounts.ts` (~55: hash, SESSION_IDLE_DAYS, findOrCreate, createSession, resolveSession), `config.ts` (~25, `publicUrlFromEnv`)
- `server/migrations/001_accounts.sql` (nur accounts + sessions; die Migrationsfolge muss lückenlos ab 001 sein, daher Umbenennung von 005)
- `server/test/db.ts`, `main.test.ts`, `migrate.test.ts`, `accounts.test.ts` (gekürzt, ohne fixtures/oauth-adapter), neu `secrets.test.ts`, `testmodus.test.ts`
- `server/scripts/test-local.sh` (wortgleich), `test-docker.sh` (neu, Docker-Weg für diesen Server), `dev-up.sh` + `dev-fixture.ts` (Muster Loose Ends)
- `server/Dockerfile` (Build-Kontext Repo-Wurzel, ohne Contracts), `.dockerignore` (Repo-Wurzel, Positivliste), `.github/workflows/server.yml`
- `CLAUDE.md`: Abschnitt „Claude-Verbindung (Dienst)“ (am Ende anhängen; nach Merge von #300/#301 nachziehen)
- NICHT ändern: `.github/workflows/ci.yml` (Strukturtest `test_ci_unchanged`; die Änderung kommt mit PR #300)

### Technischer Ansatz
- **PUBLIC_URL:** Pflicht ohne Vorgabewert, geprüft in `main()` vor Pool und Port. Regel: absolute URL ohne Userinfo/Pfad/Query/Fragment, `https`; `http` nur für 127.0.0.1/localhost/[::1]. Fehlt oder ungültig → exit 1, Meldung nennt nur den Variablennamen, nie den Wert. Kein `ENV PUBLIC_URL` im Dockerfile. `dev-up.sh` setzt `http://127.0.0.1:$PORT`, Job `image` setzt `http://127.0.0.1:18080` plus ein Start ohne PUBLIC_URL, der exit 1 liefern muss. (Die Vorlage macht PUBLIC_URL nur bei OAuth-Schlüsseln zur Pflicht; das Issue verlangt sie bedingungslos.)
- **Schlüsselmuster-Test:** Node-Test `server/test/secrets.test.ts` (nicht als Python-Strukturtest, sonst Änderung an derselben Liste in ci.yml wie #300). Dateiliste per `git ls-files -z`, im Docker-Lauf vom Host über `REPO_FILE_LIST` (das Worktree-`.git` ist im Container unbrauchbar). Muster aus Fragmenten zusammengesetzt (keine Selbsttreffer): PEM-Blöcke mit `PRIVATE KEY` (nur PRIVATE, `.github/crash-recipient.asc` ist ein öffentlicher PGP-Block), `AKIA` mit Wortgrenzen (sonst Fehlalarm in `docs/artifacts/test-145-d4-kauf-wiederherstellen/test-red-ui-output.txt` Z. 1416), `ghp_`/`github_pat_`/`sk-ant-`/`xox[bp]-`, JWK mit `"d"`, JWT, Postgres-URL mit Passwort außer `postgres:postgres@127.0.0.1|localhost`, lange Werte bei SECRET/TOKEN/PASSWORD/KEY in .sh/.yml und Umgebungsdateien, getrackte `*.p8|*.p12|*.pem|*.key` und Umgebungsdateien. Positiv- und Negativfälle. Grenze: läuft nur, wenn `server.yml` läuft (Pfadfilter).
- **Testmodus nicht einschaltbar:** (1) `testmodus.test.ts`: Umgebungsnamen in `src/` nur aus fester Liste (DATABASE_URL, PORT, HOST, PUBLIC_URL, NODE_ENV), kein dynamischer Zugriff, `src/` importiert nichts aus scripts/test, Routentabelle nur `/health` und `/app/ping`, Fixture verweigert Nicht-Loopback-DB und `NODE_ENV=production`. (2) Image-Job: kein `scripts/`, kein `test/`, kein `dev-fixture*`, `createSession` nur in `accounts.ts`, `/app/ping` ohne Token = 401. Der eigentliche Nachweis ist (1); (2) belegt nur, dass die Hilfsskripte fehlen.
- **dev-up.sh:** Wegwerf-Postgres 18 per Homebrew-Binaries (nur TCP 127.0.0.1), Dienst ohne Apple/OAuth-Variablen, wartet auf /health 200, das Fixture legt Konto + Sitzung direkt in der lokalen Datenbank an, schreibt die Zustandsdatei `state` (DATABASE_URL, PORT, SERVICE_URL, SESSION_TOKEN) in einen mktemp-Ordner, `trap` räumt auf; prüft sich per curl auf `/app/ping`. Kann hier nicht auf dem Mac laufen → Mac-Lauf (`ssh imac`/`mbp`) in der Validierung, sonst als offene Grenze.
- **Lokale Tests hier (Node 22, kein Postgres):** `test-local.sh` bleibt wortgleich (Mac), `test-docker.sh` startet `postgres:18.7` + `node:26-slim`.
- **server.yml:** Jobs `test` (Postgres-18-Service, npm ci, typecheck, test) und `image` (bauen, uid≠0, Dateienprüfung, Start, /health, `/app/ping` 401, Start ohne PUBLIC_URL = exit 1, Log ohne Verbindungsdaten, Ende auf SIGTERM mit exit 0). Pfadfilter `server/**`, `contracts/**`, `.dockerignore`, `.github/workflows/server.yml` (Kleinschreibung `contracts/` wie im Issue; der Kopfkommentar der Vorlage widerspricht ihrem Inhalt, nicht übernehmen). Aktionsversionen: die in den Restock-Workflows genutzten bzw. die der Vorlage, im Lauf prüfen. Kein Push, kein Deploy.
- **TDD-Reihenfolge:** (1) package/tsconfig/db + übernommene Tests grün; (2) rot: secrets/testmodus; (3) rot: PUBLIC_URL (Unit + Prozess) → config.ts; (4) rot: accounts/Probe-Route → Migration, accounts.ts, Route; (5) dev-fixture (Loopback-Test) → dev-up.sh; (6) Dockerfile, .dockerignore, server.yml, test-docker.sh, CLAUDE.md; (7) Gesamtlauf in Docker, Image-Schritte lokal nachstellen.

### Dependencies / Reihenfolge
- PR #301 (Vertrag) und PR #300 (Pfadprüfung in ci.yml) vor dem Einreichen mergen; beide ändern CLAUDE.md → Abschnitt danach neu anhängen. Bis #300 läuft die macOS-Suite bei jedem PR weiter (teuer, nicht falsch).
- Branch-Schutz darf `Server` nicht als Pflicht-Check führen (der Pfadfilter würde sonst nie melden).
- `scripts/test_testflight_workflow.py::test_scope` wird rot (Zweig-Regel #109, nicht in CI).
- D2 (#282) ergänzt Umgebungsnamen (z. B. ALLOWED_APPLE_SUBS) bewusst in der Erlaubnisliste.

### Offene Fragen
- Produktfragen an den PO: **keine** (alles technisch, der Tech Lead entscheidet).
- Technisch in Spec/Umsetzung zu prüfen: Pfad `/app/ping` gegen den Vertrag #301; Aktionsversionen; Mac-Lauf von `dev-up.sh`.

## Vorentscheidungen der Kontext-Sitzung (zur Prüfung in /20-analyse)
- Testmodus wie Loose Ends: `dev-up.sh` startet Wegwerf-Postgres und Dienst ohne Apple/OAuth; ein Hilfsskript
  (`server/scripts/dev-fixture.ts`) legt Konto und Sitzung direkt in der lokalen DB an (nur 127.0.0.1/localhost) und
  schreibt das Token in die Zustandsdatei im Wegwerf-Ordner. Dafür kommen `accounts`/`sessions` (Teilmenge HH 005) und
  `createSession`/`resolveSession` schon in D1. Nachweis „nicht einschaltbar“: Image-Prüfung in `server.yml` (kein
  `scripts/`, kein `test/` im Image) und ein Test, dass `src/` keinen Testmodus-Schalter liest.
- Geheimnis-Suche als Node-Test im Dienst (`server/test/secrets.test.ts`) über `git ls-files` des ganzen Repos; kein
  Eintrag in `ci.yml` (Konflikt mit #300). Grenze: läuft nur, wenn `server.yml` läuft.
- `server.yml` Pfadfilter: `server/**`, `contracts/**`, `.github/workflows/server.yml`, `.dockerignore`.
- Lokale Tests laufen in Docker (`node:26-slim` + `postgres:18.7`), Node 22 auf dem Server ist zu alt.
- Vorlage als Archiv: `git -C /home/hem/Meditationstimer archive d3888a1 server .github/workflows/server.yml`.
