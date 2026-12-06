---
entity_id: claude-dienst-geruest
type: feature
created: 2026-12-06
updated: 2026-12-06
status: draft
workflow: feat-281-dienst-geruest
tags: [feature, server, node, postgres, ci, docker, claude-verbindung]
---

# Claude-Verbindung: lauffähiges Dienst-Gerüst, Schritt D1 (Issue #281, Epic #279)

## Approval

- [ ] Approved

Offenlegung für die Freigabe:

1. **Variante B ist gewählt.** Das Gerüst enthält zusätzlich zu `/health` die geschützte Probe-Route `GET /app/ping` und
   die Tabellen `accounts` und `sessions`. Ohne sie bewiese der Testmodus nichts über HTTP, und die Image-Prüfung hätte kein
   Ziel. Verworfen: Variante A (keine Route) und Variante C (Platzhalter-Migration, bräuchte einen Schalter im Dienst).
2. **Die Acceptance Criteria aus Issue #281 sind hier geschärft, nicht gestrichen.** Abgleich mit dem Issue-Wortlaut
   (erledigt): Issue 1 (Start lokal und in der CI, `/health`) → AC-1 bis AC-3; Issue 2 (`server.yml` nur bei `server/` und
   `contracts/`, macOS-Jobs unberührt) → AC-4, AC-11; Issue 3 (`PUBLIC_URL` Pflicht, keine Geheimnisse, Schlüsselmuster-Test)
   → AC-7, AC-8, AC-12; Issue 4 (`dev-up.sh`, Testmodus nicht einschaltbar im Image) → AC-5, AC-9, AC-10; Issue 5
   (CLAUDE.md-Abschnitt) → AC-5.
3. **`ci.yml` bleibt unverändert** (Strukturtest `test_ci_unchanged`). Die Pfadprüfung für die macOS-Jobs kommt mit PR #300.
4. **Einreichen erst nach Merge von PR #300 (Pfadprüfung) und PR #301 (Vertrag).** Beide ändern `CLAUDE.md`; der Abschnitt
   dieser Spec wird danach neu angehängt.
5. **Produktfragen an den PO: keine.** Alles ist technisch und vom Tech Lead entschieden.

## Purpose

Die Claude-Verbindung (Konnektor für die Claude-App) bekommt im Repo einen eigenen, leeren, aber lauffähigen Dienst im
Ordner `server/`: Node 26 mit TypeScript ohne Build-Schritt, Postgres 18, Migrationen, `/health`, Tests gegen echtes
Postgres, Dockerfile und ein eigener Linux-CI-Ablauf. Damit stehen Boden und Prüfkette, bevor Apple-Anmeldung (D2),
Verträge (D3) und fachliche Wege (D4–D6) darauf gebaut werden. Zusätzlich gibt es einen Testmodus für Simulator-Durchläufe
auf dem Mac (Sitzung ohne Apple-Anmeldung), der im ausgelieferten Dienst nicht einschaltbar ist.

Vorlage ist der Dienst von Healthy Habits (`henemm/Meditationstimer` @ d3888a1), gekürzt auf das Gerüst; das Muster des
Testmodus stammt aus Loose Ends (`henemm/loose-ends` @ df675ef, `local-service.sh`, `local-fixture.ts`).

## Source

- **Neu:** Ordner `server/`, Workflow `.github/workflows/server.yml`, `.dockerignore` (Repo-Wurzel)
- **Erweitert:** `CLAUDE.md` (Abschnitt „Claude-Verbindung (Dienst)“)
- **Identifier:** `main()` (`server/src/main.ts`), `publicUrlFromEnv` (`server/src/config.ts`), `migrate`
  (`server/src/migrate.ts`), `findOrCreate`/`createSession`/`resolveSession` (`server/src/accounts.ts`),
  Route `GET /app/ping`, `GET /health`

## Dependencies

| Entity | Type | Purpose |
|--------|------|---------|
| Node 26, TypeScript (ohne Build, Typprüfung per `tsc --noEmit`) | runtime | Dienst und Tests |
| `pg` (einzige Laufzeit-Abhängigkeit); Dev: `typescript`, `@types/node`, `@types/pg` | npm | Datenbankzugriff, Typen |
| Postgres 18 (CI-Service `postgres:18`, lokal `postgres:18.7`) | service | echte Datenbank in Tests und im Betrieb |
| Healthy-Habits-Dienst @ d3888a1 | Vorlage | `migrate.ts`, `health.ts`, `db.ts`, `test-local.sh` wortgleich; `main.ts`, Dockerfile, `server.yml`, `accounts.ts` gekürzt |
| Loose Ends @ df675ef | Vorlage | Muster von `dev-up.sh` und `dev-fixture.ts` |
| PR #301 (Vertrag, `docs/vertrag/claude-verbindung.md`, `contracts/claude/`) | Abhängigkeit | Namensraum der HTTP-Wege; `/app/ping` ist vor dem Einreichen dagegen zu prüfen, bei Kollision wechselt der Pfad |
| PR #300 (Issue #114, Pfadprüfung in `ci.yml`) | Abhängigkeit | `server/**`, `contracts/**`, `.github/**` zählen dort schon als übersprungbar für die macOS-Jobs |
| D2 (#282) | Folgearbeit | baut Apple-Anmeldung, Tür und App-Routen auf `accounts`/`sessions` auf und ergänzt Umgebungsnamen bewusst in der Erlaubnisliste |
| Docker (`node:26-slim`, `postgres:18.7`) | Werkzeug | lokale Tests auf dem Server (Node 22 dort zu alt, kein Postgres) |

## Scope

### Nicht-Scope

- Keine Apple-Anmeldung, kein OAuth, kein MCP, keine App-Routen außer `/app/ping` (D2–D6).
- Kein Swift-/App-Code, keine Änderung an `SmartCart/`, `project.pbxproj` oder CloudKit-Schemata.
- Kein Deploy, kein Push eines Images, kein Eintrag in Nginx oder BetterStack (kommt mit der Betriebsarbeit des Epics).
- Keine Änderung an `.github/workflows/ci.yml` und an `scripts/ci_changed_paths.py`.
- Keine Änderung am Vertragsformat; HTTP-Wege schreibt D3/D6 im Vertrag fort, D1 baut keinen fachlichen Weg.
- Kein Contracts-Kopieren ins Image (kommt mit D3).

### Affected Files

| File | Change Type | Description |
|------|-------------|-------------|
| `server/package.json`, `package-lock.json`, `tsconfig.json`, `.gitignore` | CREATE | nur `pg`; Lockdatei per npm erzeugt |
| `server/src/migrate.ts` | CREATE | wortgleich zur Vorlage, neue Advisory-Lock-ID (nicht 7_960_055_002) |
| `server/src/health.ts` | CREATE | wortgleich zur Vorlage |
| `server/src/config.ts` | CREATE | `publicUrlFromEnv` mit der PUBLIC_URL-Regel (~25 Zeilen) |
| `server/src/accounts.ts` | CREATE | Hash, `SESSION_IDLE_DAYS`, `findOrCreate`, `createSession`, `resolveSession` (~55 Zeilen) |
| `server/src/main.ts` | CREATE | gekürzt (~225 Zeilen): Pool, Migration mit Wiederholung, Brücke `node:http` ↔ Request, `/health`, `/app/ping`, 404/500, Fehlerfenster, Herunterfahren |
| `server/migrations/001_accounts.sql` | CREATE | nur `accounts` und `sessions`, lückenlos ab 001 (Vorlage 005, umbenannt) |
| `server/test/db.ts` | CREATE | wortgleich (eigenes Schema je Test) |
| `server/test/main.test.ts`, `migrate.test.ts`, `accounts.test.ts` | CREATE | aus der Vorlage gekürzt, ohne fixtures/oauth-adapter |
| `server/test/config.test.ts`, `ping.test.ts` | CREATE | PUBLIC_URL-Regel (Unit und Prozess), Probe-Route |
| `server/test/secrets.test.ts`, `testmodus.test.ts` | CREATE | Schlüsselmuster-Suche, Nachweis „Testmodus nicht einschaltbar“ |
| `server/scripts/test-local.sh` | CREATE | wortgleich (Mac, lokales Postgres) |
| `server/scripts/test-docker.sh` | CREATE | Docker-Weg: `postgres:18.7` + `node:26-slim` |
| `server/scripts/dev-up.sh`, `dev-fixture.ts` | CREATE | Testmodus für Simulator-Durchläufe auf dem Mac |
| `server/Dockerfile` | CREATE | Build-Kontext Repo-Wurzel, ohne Contracts, ohne `scripts/`, `test/` |
| `.dockerignore` | CREATE | Positivliste |
| `.github/workflows/server.yml` | CREATE | Jobs `test` und `image` |
| `CLAUDE.md` | MODIFY | Abschnitt „Claude-Verbindung (Dienst)“, am Ende angehängt |

Nicht berührt: `.github/workflows/ci.yml`, `scripts/ci_changed_paths.py`, `contracts/`, `docs/vertrag/`.

### Estimated Changes

- Files: ca. 26 (alle CREATE, außer `CLAUDE.md`)
- LoC: ca. +2050, davon ca. 1100 aus der Vorlage übernommen; kein Swift-Code, also keine „höchstens 250 Zeilen App-Code“-Berührung.

## Implementation Details

### Dienst und Routen

`main.ts` liest die Konfiguration, prüft `PUBLIC_URL`, öffnet den Pool, migriert mit Wiederholung (Datenbank kann beim
Start noch nicht bereit sein) und startet erst danach den Port. Die Routentabelle enthält genau zwei Wege:

- `GET /health`: 200 mit JSON, wenn die Datenbank antwortet; sonst 503. Antworten und Logs nennen nie Verbindungsdaten.
- `GET /app/ping`: 204 mit gültiger Sitzung (Kopf `Authorization: Bearer <Token>`), 401 ohne oder mit ungültiger,
  abgelaufener Sitzung, 503 solange die Migration nicht durch ist. Reine Probe, kein fachlicher Weg.

Alles andere liefert 404, Ausnahmen 500 ohne Fehlertext nach außen; wiederholte Fehler laufen durch das Fehlerfenster der
Vorlage. SIGTERM beendet den Dienst geordnet (Server schließen, Pool beenden) mit Exit-Code 0.

### PUBLIC_URL (Pflicht, ohne Vorgabewert)

Geprüft in `main()` vor Pool und Port. Gültig ist eine absolute URL ohne Userinfo, Pfad, Query und Fragment mit Schema
`https`; `http` ist nur für `127.0.0.1`, `localhost` und `[::1]` erlaubt. Fehlt die Variable oder ist sie ungültig,
endet der Prozess mit Exit-Code 1 und die Meldung nennt nur den Variablennamen, nie den Wert. Das Dockerfile setzt kein
`ENV PUBLIC_URL`. (Die Vorlage macht PUBLIC_URL nur bei OAuth-Schlüsseln zur Pflicht; das Issue verlangt sie bedingungslos.)

### Konten und Sitzungen

`001_accounts.sql` legt `accounts` und `sessions` an. Von der Vorlage bleiben nur `findOrCreate`, `createSession` und
`resolveSession`; das Sitzungstoken wird nur als Hash gespeichert, Sitzungen verfallen nach `SESSION_IDLE_DAYS` ohne
Nutzung. `createSession` wird ausschließlich von `dev-fixture.ts` und von Tests aufgerufen, nie von einer Route in
`src/main.ts`.

### Migrationen

Dateien `NNN_name.sql` im Ordner `migrations/`, lückenlos ab `001` (Test). Anwendung in einer Transaktion je Datei unter
Advisory-Lock, protokolliert in einer Tabelle, mehrfaches Ausführen ändert nichts (idempotent), parallele Starts blockieren
einander statt zu kollidieren.

### Testmodus (nicht einschaltbar im Dienst)

Der Dienst kennt keinen Testmodus-Schalter. `dev-up.sh` startet auf dem Mac ein Wegwerf-Postgres 18 (Homebrew-Binaries, nur
TCP auf 127.0.0.1) und den Dienst ohne Apple-/OAuth-Variablen mit `PUBLIC_URL=http://127.0.0.1:$PORT`, wartet auf `/health`
200 und ruft `dev-fixture.ts`, das Konto und Sitzung direkt in die lokale Datenbank schreibt. Die Zustandsdatei `state`
(`DATABASE_URL`, `PORT`, `SERVICE_URL`, `SESSION_TOKEN`) liegt in einem `mktemp`-Ordner, ein `trap` räumt alles auf. Zum
Schluss prüft sich das Skript per `curl` auf `/app/ping` (204 mit Token, 401 ohne). Das Fixture verweigert jede Datenbank
außerhalb von Loopback und `NODE_ENV=production`.

Nachweis „im Produktions-Image nicht erreichbar“, zweistufig:

1. `testmodus.test.ts` (der eigentliche Nachweis): Umgebungsnamen in `src/` nur aus fester Liste (`DATABASE_URL`, `PORT`,
   `HOST`, `PUBLIC_URL`, `NODE_ENV`), kein dynamischer Zugriff auf die Umgebung, `src/` importiert nichts aus `scripts/`
   oder `test/`, Routentabelle nur `/health` und `/app/ping`, Fixture lehnt Nicht-Loopback-DB und Produktion ab.
2. Image-Job: im Image fehlen `scripts/`, `test/` und `dev-fixture*`, `createSession` kommt nur in `accounts.ts` vor,
   `/app/ping` ohne Token liefert 401. Das belegt nur, dass die Hilfsskripte fehlen.

### Schlüsselmuster-Test (`secrets.test.ts`)

Das Repo ist öffentlich. Der Node-Test liest die Dateiliste per `git ls-files -z` (im Docker-Lauf vom Host über
`REPO_FILE_LIST`, weil das Worktree-`.git` im Container unbrauchbar ist) und sucht Muster, die aus Fragmenten
zusammengesetzt sind, damit der Test sich nicht selbst trifft:

- PEM-Blöcke mit `PRIVATE KEY` (nur PRIVATE; `.github/crash-recipient.asc` ist ein öffentlicher PGP-Block und bleibt erlaubt)
- `AKIA` nur mit Wortgrenzen (sonst Fehlalarm in `docs/artifacts/test-145-d4-kauf-wiederherstellen/test-red-ui-output.txt`)
- `ghp_`, `github_pat_`, `sk-ant-`, `xoxb-`/`xoxp-`
- JWK mit privatem Anteil `"d"`, JWT, Postgres-URL mit Passwort (außer `postgres:postgres@127.0.0.1|localhost`)
- lange Werte hinter SECRET/TOKEN/PASSWORD/KEY in `.sh`, `.yml` und Umgebungsdateien
- getrackte `*.p8`, `*.p12`, `*.pem`, `*.key` und Umgebungsdateien

Jedes Muster hat einen Positiv- und einen Negativfall im Test. Er ist ein Node-Test und bewusst kein Python-Strukturtest,
weil ein neuer Eintrag in der festen Liste von `ci.yml` dieselbe Stelle wie PR #300 ändern würde.

### CI-Ablauf `server.yml`

Pfadfilter `server/**`, `contracts/**`, `.dockerignore`, `.github/workflows/server.yml`. Job `test`: Postgres-18-Service,
`npm ci`, Typprüfung, Tests. Job `image`: Image bauen, Nutzer uid ≠ 0, Dateienprüfung (siehe oben), Start mit
`PUBLIC_URL=http://127.0.0.1:18080`, `/health` 200, `/app/ping` ohne Token 401, Start ohne PUBLIC_URL endet mit Exit 1,
Log ohne Verbindungsdaten, Ende auf SIGTERM mit Exit 0. Kein Push, kein Deploy. Aktionsversionen: die in den
Restock-Workflows verwendeten bzw. die der Vorlage, im Lauf geprüft. Der Kopfkommentar der Vorlage zu den Pfaden
widerspricht ihrem Inhalt und wird nicht übernommen.

### Lokale Tests auf dem Server

`test-local.sh` bleibt wortgleich (für den Mac mit lokalem Postgres). `test-docker.sh` startet `postgres:18.7` und
`node:26-slim` und führt Typprüfung und Tests aus.

## Test Plan

### Automated Tests (TDD RED)

Reihenfolge: (1) package/tsconfig/db und übernommene Tests grün; (2) rot: `secrets`, `testmodus`; (3) rot: PUBLIC_URL
(Unit und Prozess) → `config.ts`; (4) rot: Konten und Probe-Route → Migration, `accounts.ts`, Route; (5) Fixture
(Loopback-Test) → `dev-up.sh`; (6) Dockerfile, `.dockerignore`, `server.yml`, `test-docker.sh`, `CLAUDE.md`; (7)
Gesamtlauf in Docker und Image-Schritte lokal nachgestellt.

- [ ] T1: GIVEN eine migrierte Datenbank WHEN `GET /health` THEN 200 mit JSON; GIVEN eine nicht erreichbare Datenbank THEN 503 ohne Verbindungsdaten im Body.
- [ ] T2: GIVEN eine leere Datenbank WHEN `migrate` zweimal läuft THEN das zweite Mal ändert nichts, und die Migrationsnummern sind lückenlos ab 001.
- [ ] T3: GIVEN zwei gleichzeitige `migrate`-Aufrufe THEN beide enden fehlerfrei, die Migration läuft genau einmal.
- [ ] T4: GIVEN eine Sitzung per `createSession` WHEN `GET /app/ping` mit Token THEN 204; ohne Token, mit falschem und mit abgelaufenem Token THEN 401.
- [ ] T5: GIVEN der Dienst noch ohne abgeschlossene Migration WHEN `GET /app/ping` THEN 503.
- [ ] T6: GIVEN PUBLIC_URL fehlt, ist leer, hat Pfad, Userinfo, Query, Fragment oder ist `http` außerhalb von Loopback WHEN `publicUrlFromEnv` THEN Fehler, der nur den Variablennamen nennt; `https://example.test` und `http://127.0.0.1:8080` sind gültig.
- [ ] T7: GIVEN der Dienst wird als Prozess ohne PUBLIC_URL gestartet THEN Exit-Code 1 und keine Ausgabe des Werts.
- [ ] T8: GIVEN die getrackten Dateien WHEN die Schlüsselmuster laufen THEN keine Treffer; GIVEN je ein künstliches Beispiel pro Muster THEN der Test schlägt an; `.github/crash-recipient.asc` und `postgres:postgres@127.0.0.1` bleiben erlaubt.
- [ ] T9: GIVEN `src/` WHEN `testmodus.test.ts` läuft THEN nur erlaubte Umgebungsnamen, keine Importe aus `scripts/` oder `test/`, Routentabelle genau `/health` und `/app/ping`.
- [ ] T10: GIVEN eine Nicht-Loopback-Datenbank oder `NODE_ENV=production` WHEN `dev-fixture.ts` startet THEN Abbruch ohne Schreibzugriff.
- [ ] T11: GIVEN ein Sitzungstoken WHEN gespeichert THEN nur der Hash liegt in der Tabelle, nie das Klartext-Token.
- [ ] T12: GIVEN der Job `image` WHEN er läuft THEN Image baut, Nutzer uid ≠ 0, `scripts/`, `test/`, `dev-fixture*` fehlen, `/health` 200, `/app/ping` ohne Token 401, Start ohne PUBLIC_URL Exit 1, SIGTERM Exit 0, Log ohne Verbindungsdaten.
- [ ] T13: GIVEN `dev-up.sh` auf dem Mac WHEN es läuft THEN `/app/ping` mit dem Token aus `state` 204, ohne Token 401, und nach Ende sind Postgres, Dienst und Ordner entfernt.
- [ ] T14: GIVEN der Zweig WHEN `git diff origin/main -- .github/workflows/ci.yml` THEN leer.

## Acceptance Criteria

Die Kriterien des Issues #281 sind auf AC-1 bis AC-12 verteilt (Zuordnung siehe Offenlegung 2); AC-6 bis AC-12 schärfen
und ergänzen sie.

- **AC-1:** Given der Dienst im Zweig (Dienst und `/health`) / When die Prüfung läuft / Then gilt: `server/` startet mit Node 26 ohne Build-Schritt; `GET /health` liefert 200 bei erreichbarer Datenbank, 503 sonst (T1).
- **AC-2:** Given der Dienst im Zweig (Migrationen) / When die Prüfung läuft / Then gilt: Migrationen laufen beim Start mit Wiederholung, sind idempotent, parallelsicher und lückenlos ab 001 (T2, T3).
- **AC-3:** Given der Dienst im Zweig (Tests gegen echtes Postgres) / When die Prüfung läuft / Then gilt: Die Tests laufen gegen Postgres 18 mit eigenem Schema je Test, ohne Datenbank-Attrappen; lokal per `test-docker.sh` und `test-local.sh`, in der CI im Job `test`.
- **AC-4:** Given der Dienst im Zweig (Image und Linux-CI) / When die Prüfung läuft / Then gilt: `server/Dockerfile` baut ein Image, das als uid ≠ 0 läuft; `.github/workflows/server.yml` läuft eigenständig auf Linux mit den Jobs `test` und `image` und dem Pfadfilter `server/**`, `contracts/**`, `.dockerignore`, `.github/workflows/server.yml` (T12).
- **AC-5:** Given der Dienst im Zweig (Testmodus und Doku) / When die Prüfung läuft / Then gilt: `server/scripts/dev-up.sh` startet für Simulator-Durchläufe auf dem Mac einen Dienst mit Wegwerf-Postgres und einer Sitzung ohne Apple-Anmeldung (T13); `CLAUDE.md` enthält den Abschnitt „Claude-Verbindung (Dienst)“ mit Start, Tests, Testmodus und Grenzen.
- **AC-6:** Given der Dienst im Zweig (`/app/ping`) / When die Prüfung läuft / Then gilt: 204 mit gültiger Sitzung, 401 sonst, 503 vor der Migration; der Pfad kollidiert nicht mit dem Namensraum im Vertrag aus PR #301 (T4, T5).
- **AC-7:** Given der Dienst im Zweig (PUBLIC_URL) / When die Prüfung läuft / Then gilt: Pflicht ohne Vorgabewert, Regel wie oben, Meldung ohne Wert, kein `ENV PUBLIC_URL` im Dockerfile; `dev-up.sh` setzt `http://127.0.0.1:$PORT`, der Job `image` `http://127.0.0.1:18080` und zusätzlich einen Start ohne PUBLIC_URL, der Exit 1 liefern muss (T6, T7, T12).
- **AC-8:** Given der Dienst im Zweig (Schlüsselmuster) / When die Prüfung läuft / Then gilt: `secrets.test.ts` findet im getrackten Repo keine Schlüssel oder Passwörter und schlägt bei künstlichen Beispielen je Muster an (T8).
- **AC-9:** Given der Dienst im Zweig (Testmodus nicht einschaltbar) / When die Prüfung läuft / Then gilt: `testmodus.test.ts` besteht, das Fixture verweigert Nicht-Loopback und Produktion, das Image enthält keine Hilfsskripte (T9, T10, T12).
- **AC-10:** Given der Dienst im Zweig (Image-Prüfungen) / When die Prüfung läuft / Then gilt: alle Schritte des Jobs `image` aus T12 laufen grün.
- **AC-11:** Given der Dienst im Zweig (`ci.yml` unverändert) / When die Prüfung läuft / Then gilt: `.github/workflows/ci.yml` und `scripts/ci_changed_paths.py` sind im Zweig unverändert (T14).
- **AC-12:** Given der Dienst im Zweig (Hygiene) / When die Prüfung läuft / Then gilt: Keine Geheimnisse im Repo, keine Verbindungsdaten in Logs und Fehlermeldungen, Typprüfung (`tsc --noEmit`) ohne Fehler, kein Platzhaltertext in den neuen Dateien.

## Definition of Done

- [ ] Tests T1 bis T14 sind grün (lokal per `test-docker.sh`, in der CI im Job `test`).
- [ ] `tsc --noEmit` meldet keine Fehler.
- [ ] Der Job `image` in `server.yml` ist grün.
- [ ] `.github/workflows/ci.yml` und `scripts/ci_changed_paths.py` sind unverändert.
- [ ] `CLAUDE.md` enthält den Abschnitt „Claude-Verbindung (Dienst)“.
- [ ] Keine Geheimnisse im Repo (`secrets.test.ts` grün).

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine
- **Rationale:** Das Gerüst übernimmt die bewährte Struktur des Healthy-Habits-Dienstes und trifft keine neue, dauerhafte Architekturentscheidung außerhalb des Epics #279. Die Wahl von Variante B und die Verbotsregel „kein Testmodus-Schalter im Dienst“ sind hier und im Kontextdokument begründet.

## Offene Grenzen

1. **Mac-Lauf von `dev-up.sh`:** Auf dem Server nicht ausführbar (Homebrew-Postgres, Mac). Der Lauf erfolgt in der Validierung per `ssh imac` oder `ssh mbp`; gelingt das nicht, bleibt T13 offen und wird im Issue so vermerkt.
2. **Schlüsselmuster-Test und Pfadfilter:** `secrets.test.ts` läuft nur, wenn `server.yml` läuft. Ein Geheimnis in einem Commit ohne Änderung unter `server/**`, `contracts/**` oder den anderen Pfaden würde nicht gefunden.
3. **Testmodus-Nachweis:** Der Image-Job belegt nur das Fehlen der Hilfsskripte; der eigentliche Nachweis ist der Quelltext-Test. Ein späterer Code, der die Umgebung dynamisch liest, fiele erst im Test auf.
4. **Branch-Schutz:** `Server` darf nicht als Pflicht-Check geführt werden, weil der Pfadfilter sonst nie meldet.
5. **Zweig-Regeln aus #109:** `scripts/test_testflight_workflow.py::test_scope` wird auf diesem Zweig rot (mehr als 250 geänderte Zeilen), nicht in der CI.
6. **macOS-Suite bis PR #300:** Sie läuft bei jedem PR weiter (teuer, nicht falsch).
7. **Repo-Rechte für Workflows:** Ob die Rechte einen neuen Workflow zulassen, ist ein offenes Risiko des Epics; der Push erfolgt vom Server mit `gh`.
8. **Nicht geprüft:** Betrieb hinter Nginx und TLS, Verhalten unter Last, Image-Größe, echte Apple-Anmeldung (D2), nichts auf Hennings Geräten.

## Changelog

- 2026-12-06: Initial spec created
