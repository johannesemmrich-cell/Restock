# Kontext: fix-314-bruecke-haerten (Issue #314, Epic #279)

## Auftrag
Brücke des Claude-Dienstes (`server/src/main.ts`) härten: jede Antwort eindeutig und mit `cache-control: no-store`,
auch die, die heute der HTTP-Parser von Node selbst gibt. Danach Ausrollen auf dem Server (`ssh rennwienix`,
`henemm-infra/scripts/deploy-restock.sh`, neuer `RS_COMMIT` per PR in henemm-infra, Rückweg-Abbild = heutiges
`restock-server:82438df`), Tür (`ALLOWED_APPLE_SUBS`) und Kontogrenze (`NEW_ACCOUNTS_PER_DAY`) unverändert, danach
Claude- und ChatGPT-Anmeldung live prüfen. #315 nicht vorziehen.

## Stand am laufenden Dienst (2026-12-14, geprüft)
- Server: `restock-server:82438df` läuft seit 36 h, Rückweg-Abbild `e7ee737` liegt noch.
- Teil 3 (Postgres-Log) erledigt: `SHOW log_error_verbosity` = `terse` (henemm-infra#611).
- Teil 2 offen: `TRACK /health` und `FOO /health` über nginx → `400`, ohne `cache-control` (Node-Parser, nginx setzt
  nur `Server`).
- Teil 1: `Host: …?x` endet bei nginx (404 Standard-Site); hinter nginx nicht erreichbar, im Dienst selbst aber offen
  (Verteidigung in der Tiefe, Testmodus und jeder künftige Weg ohne nginx).

## Betroffener Code
- `server/src/main.ts`
  - `bare()` (Z. ~115): Antworten der Brücke, immer `no-store`.
  - `buildRequest()` (Z. ~121): baut `http://${Host}${url}`; ein Host mit `/ ? #` verschiebt Weg/Query.
  - `bridge()` (Z. ~134): 501 für `TRACE/TRACK/CONNECT`, 413 über 1 MiB, 400 für unbaubare Anfrage.
  - `start()` (Z. ~249): `http.createServer(handler)`; Aussteller-Wege (`/oauth/…`, Discovery) zweigen VOR der Brücke
    ab (`isIssuerPath`) und bekommen deren Vorprüfungen nicht.
- Node-Verhalten ohne eigene Handler:
  - Parserfehler (unbekannte/kleingeschriebene Methode, kaputte Kopfzeilen) → Node schreibt `400 Bad Request` ohne
    `cache-control` (`clientError`-Standard; `HPE_HEADER_OVERFLOW` 431, Zeitüberschreitung 408).
  - Fehlender `Host` bei HTTP/1.1 → Node antwortet 400 selbst (`requireHostHeader`, Standard `true`), ohne `no-store`.
  - `CONNECT` ohne `connect`-Listener → Verbindung wird geschlossen, keine Antwort.
- `oidc-provider` 9.13.3 setzt selbst eine Körpergrenze von 56 KiB (`lib/shared/selective_body.js`, `LIMIT`), gemessen
  beim Lesen und am `Content-Length`; damit ist die offene Frage aus dem Nachtrag zu #284 beantwortet.
- Prozesstest „nur eine `OAUTH_*`-Variable“ fehlt (`main()` beendet laut Code mit Exit 1, `oauth config invalid: <Name>`).

## Tests (Vorbild)
- `server/test/app-transcript.test.ts`: Brücke (501 TRACE, 413, 400 kaputter Host, absolute Form).
- `server/test/main-doors.test.ts`: Prozess mit `spawn`, eigenes Schema, freier Port.
- Rohe Sockets (`node:net`) für Parser-Fälle nötig, weil `fetch` keine kleingeschriebenen Methoden/kaputten Hosts sendet.
- Lauf lokal: `server/scripts/test-local.sh` (Homebrew-Postgres).

## Doku
- `docs/vertrag/claude-verbindung.md` Z. ~195–214 (Tabelle der Brücke, Absatz über den Node-Parser).
- `docs/specs/services/claude-dienst-abschrift.md` Z. ~98–100 (Reihenfolge) und Known Limitations Z. ~235–238.

## Risiken
- Zu strenge Host-Prüfung sperrt echte Clients (IPv6-Literal `[::1]:8080`, Port, Großbuchstaben): Regel positiv
  formulieren (reg-name/IPv4 oder `[IPv6]`, optional `:Port`).
- `clientError` darf nicht auf einen schon zerstörten Socket schreiben (`ECONNRESET`, `!socket.writable`).
- nginx davor: echte Anfragen sehen keinen Unterschied; Anmeldung Claude/ChatGPT nach dem Ausrollen live prüfen.

## Analysis

### Art und Ursache
Bugfix/Härtung, nur Dienst (`server/`), keine sichtbare App-Änderung (keine Entwurfsvorschau nötig).
Lokal nachgestellt mit rohen Sockets (Node 26.14, 2026-12-14):
- `TRACK`, `post` → `400 Bad Request`, nur `Connection: close`, kein `cache-control` (Node `clientError`-Standard).
- Fehlender `Host` → 400 mit `Date`/`Transfer-Encoding`, ohne `no-store`. Das ist NICHT `clientError`, sondern
  Nodes `requireHostHeader` (antwortet als `ServerResponse` vor unserem Handler). Abdeckung nur mit
  `requireHostHeader: false` plus eigener Prüfung (fehlender Host → 400).
- `CONNECT` → Verbindungsende ohne Antwort (kein `connect`-Listener).
- `Host: a?b` / `a/b` → Handler läuft, `buildRequest` baut `http://a?b/p` (Weg `/`, Query `b/p`).
Root Cause: `start()` (`main.ts` ~Z. 249) hat weder Host-Prüfung vor der Verzweigung `isIssuerPath` noch
`clientError`-/`connect`-Handler; `buildRequest` vertraut dem Host. `TRACK`/`CONNECT` in `UNBUILDABLE` sind toter Code.

### Weitere Antworten ohne `no-store` (Bug-Intake)
`dispatch` 404/500, `notFound` (Metadaten ohne `PUBLIC_URL`), `gated` 503, `unavailable` 503, `/health`,
Ressourcen-Metadaten, MCP-SDK-Antworten, oidc-provider Discovery/jwks/Redirects. oidc-provider baut
Interaktions-URLs aus dem Host (`ctx.href`) → Host-Prüfung muss VOR `isIssuerPath` liegen.

### Varianten
| Variante | Inhalt | Dateien | App-Zeilen | Risiko |
|---|---|---|---|---|
| A | Wortlaut Teile 1–2: Host-Prüfung, `clientError`, `connect` | 1 | ~30 | gering, Lücken 404/503/health bleiben |
| **B (gewählt)** | A + zentraler Standard `res.setHeader("cache-control","no-store")` im Handler vor jeder Verzweigung | 1 | ~40 | gering |
| C | A + Einzelkorrekturen an jeder Stelle | 4–5 | ~60–80 | mittel, Streuung, leicht eine Stelle vergessen |

Gemessen (Plan-Agent): `setHeader` als Standard wird von eigenen `writeHead`-/`ctx.set`-Werten überschrieben; alle
eigenen `cache-control` in `server/src` sind ohnehin `no-store`. Discovery und jwks bekommen damit auch `no-store`:
bewusst akzeptiert (Clients holen sie selten, einheitliches Verhalten). Alternative, die kippen würde: wollte man
Discovery cachebar halten (Vertrag/ADR 0001 schriebe das vor), bräuchte es eine Ausnahme je Pfad.

### Entscheidungen (Tech Lead)
- Host-Regel positiv (Allowlist): reg-name/IPv4 oder `[IPv6]`, optional `:Port`, Länge ≤ 255; fehlender Host → 400.
  Verstoß → 400, `no-store`, `connection: close`. Prüfung in `start()` vor `isIssuerPath`; `buildRequest` bleibt
  zweiter Riegel.
- `requireHostHeader: false` in `createServer`, damit die eigene Prüfung den fehlenden Host mit `no-store` beantwortet.
- `clientError`: 431 bei `HPE_HEADER_OVERFLOW`, 408 bei `ERR_HTTP_REQUEST_TIMEOUT`, sonst 400; rohe Antwort mit
  `cache-control: no-store`, `connection: close`, `content-length: 0`; bei `ECONNRESET` oder `!socket.writable` nur
  `destroy()`.
- `connect` → 501 mit `no-store`, dann schließen. `UNBUILDABLE` auf `TRACE` reduzieren.
- Teil 3 (Postgres-Log) live erledigt, nur Doku nachziehen; 56-KiB-Grenze von oidc-provider in Vertrag/Spec
  festhalten. Prozesstest „nur eine `OAUTH_*`-Variable“ in `main-doors.test.ts` ergänzen (Nachtrag #284).

### Tests (RED zuerst)
Neue Datei `server/test/main-haerten.test.ts` (rohe Sockets `node:net`, `service()` aus `test/service.ts`):
Host `a?b`, `a/b`, `a#b`, `a b`, `a@b`, `[`, fehlend → 400 + `no-store`, Route nicht erreicht; gültig
`localhost:port`, `127.0.0.1:port`, `[::1]:port` → nicht 400; Issuer-Pfad mit `a/b` → 400; `TRACK`, `post`,
Kopf > Grenze (431) → `no-store`; `CONNECT` → 501; Abbruch mitten im Kopf ohne Absturz; Stichproben `no-store` auf
404, `/health`, 503 vor Migration, Metadaten, Discovery.

### Betroffene Dateien
`server/src/main.ts` (MODIFY), `server/test/main-haerten.test.ts` (CREATE), `server/test/main-doors.test.ts`
(MODIFY), `docs/vertrag/claude-verbindung.md`, `docs/specs/services/claude-dienst-abschrift.md` (Grenzen).

### Danach
Ausrollen (neuer `RS_COMMIT` in henemm-infra, Rückweg-Abbild `restock-server:82438df`), live `TRACK`, Host mit `?`,
dann Claude- und ChatGPT-Anmeldung prüfen. Risiko gesamt: niedrig bis mittel (Host-Filter darf echte Clients und den
Health-Check nicht abweisen; nginx reicht den echten Host durch).
