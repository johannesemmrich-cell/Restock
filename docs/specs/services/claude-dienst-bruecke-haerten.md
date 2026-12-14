---
entity_id: claude-dienst-bruecke-haerten
type: bugfix
created: 2026-12-14
updated: 2026-12-14
status: draft
workflow: fix-314-bruecke-haerten
tags: [claude-verbindung, dienst, bruecke, haertung, no-store, issue-314, epic-279]
---

# Claude-Dienst: Brücke härten (Host-Kopf, Parser-Antworten, einheitlich no-store) (Issue #314)

## Approval

- [ ] Approved

Kein PO-Entwurf nötig: nichts Sichtbares ändert sich, kein App-Code. Quelle der Festlegungen: `docs/context/fix-314-bruecke-haerten.md`.
Nichts wird auf Hennings Geräten geprüft.

## Purpose

Die Brücke in `server/src/main.ts` soll jede Antwort eindeutig und mit `cache-control: no-store` geben. Das gilt auch für Antworten,
die heute der HTTP-Parser von Node selbst gibt (kaputte Methode, fehlender Host, zu großer Kopf). Außerdem darf ein `Host`-Kopf mit
`/ ? #` den Weg, den der Dienst sieht, nicht mehr verschieben. Der Dienst ist die Verteidigung in der Tiefe: nginx fängt den Fall
heute ab, aber der Testmodus und jeder künftige Weg ohne nginx wären offen.

## Source

- **File:** `server/src/main.ts`
- **Identifier:** `start`, `bridge`, `buildRequest`, `bare`, `UNBUILDABLE`

## Root Cause

`start()` prüft den `Host` nicht vor der Verzweigung `isIssuerPath` und hat weder einen `clientError`- noch einen `connect`-Handler.
`buildRequest` vertraut dem `Host`. `TRACK` und `CONNECT` in `UNBUILDABLE` sind toter Code, weil beide die Brücke nie erreichen.
Gemessen mit Node 26.14 und rohen Sockets:

- `TRACK` und kleingeschriebene Methoden: 400 ohne `cache-control` (Standard von `clientError`).
- Fehlender `Host`: 400 aus `requireHostHeader` (Standard `true`), ohne `no-store`. Das ist nicht `clientError`.
- `CONNECT`: Verbindung endet ohne Antwort.
- `Host: a?b` und `a/b`: Der Handler läuft, `buildRequest` baut `http://a?b/p` (Weg `/`, Query `b/p`).
- Weitere Antworten ohne `no-store`: 404 und 500 aus `dispatch`, `notFound`, 503 aus `gated` und `unavailable`, `/health`,
  Metadaten, Antworten des MCP-SDK, Discovery und jwks des Ausstellers.

## Dependencies

| Entität | Art | Zweck |
|---|---|---|
| `node:http` (Node 26) | Laufzeit | `createServer({ requireHostHeader: false })`, Ereignisse `clientError` und `connect` |
| `server/test/service.ts` (`service()`) | Testhilfe | echter Dienst gegen echtes Postgres, unverändert |
| `server/scripts/test-local.sh` | Testlauf | Homebrew-Postgres, unverändert |
| `oidc-provider` 9.13.3 | Bestand | hat selbst eine Körpergrenze von 56 KiB (`lib/shared/selective_body.js`, `LIMIT`); wird nicht geändert |
| `isIssuerPath`, `buildRequest`, `bridge` | Bestand | `buildRequest` bleibt zweiter Riegel hinter der Host-Prüfung |

Keine neuen Pakete, keine neue Umgebungsvariable, keine neue Route.

## Lösung (Variante B)

1. **Host-Prüfung in `start()`, vor `isIssuerPath`.** Positive Regel (Allowlist): reg-name oder IPv4 oder `[IPv6]`, optional `:Port`,
   höchstens 255 Zeichen, Groß- und Kleinschreibung egal. Fehlender Host oder Verstoß → 400 ohne Körper, `cache-control: no-store`,
   `connection: close`. Die Route wird nicht erreicht. Vor `isIssuerPath`, weil `oidc-provider` Interaktions-URLs aus dem Host baut.
2. **`requireHostHeader: false`** in `http.createServer`. Damit beantwortet die eigene Prüfung den fehlenden Host mit `no-store`.
3. **`clientError`-Handler.** 431 bei `HPE_HEADER_OVERFLOW`, 408 bei `ERR_HTTP_REQUEST_TIMEOUT`, sonst 400. Rohe Antwort mit
   `cache-control: no-store`, `connection: close`, `content-length: 0`, dann Socket beenden. Bei `ECONNRESET` oder `!socket.writable`
   nur `destroy()`, es wird nicht auf einen toten Socket geschrieben.
4. **`connect`-Ereignis** → rohe Antwort 501 mit `no-store`, dann schließen.
5. **`UNBUILDABLE` nur noch `TRACE`.** `TRACK` und `CONNECT` fängt der Parser bzw. das `connect`-Ereignis ab.
6. **Einheitlich `no-store`.** Im Handler, vor jeder Verzweigung: `res.setHeader("cache-control", "no-store")`. Eigene `writeHead`-
   und `ctx.set`-Werte überschreiben es; alle eigenen Werte in `server/src` sind ohnehin `no-store`. Discovery und jwks bekommen damit
   bewusst auch `no-store`: Clients holen sie selten, das Verhalten ist einheitlich.
7. **`buildRequest` bleibt unverändert** als zweiter Riegel (400 bei unbaubarer Anfrage).
8. **Teil 3 (Postgres-Log)** ist erledigt: `log_error_verbosity = terse` läuft live (henemm-infra#611). Hier nur Doku.

## Scope

### Affected Files

| Datei | Änderung | Inhalt |
|---|---|---|
| `server/src/main.ts` | MODIFY | Host-Prüfung, `clientError`, `connect`, Standard-Kopf, `UNBUILDABLE` |
| `server/test/main-haerten.test.ts` | CREATE | rohe Sockets (`node:net`), Fälle aus dem Testplan |
| `server/test/main-doors.test.ts` | MODIFY | Prozesstest „nur eine `OAUTH_*`-Variable“ |
| `docs/vertrag/claude-verbindung.md` | MODIFY | Tabelle der Brücke, Absatz zum Parser, 56-KiB-Grenze |
| `docs/specs/services/claude-dienst-abschrift.md` | MODIFY | Reihenfolge der Brücke, Known Limitations |

### Estimated Changes

- Dateien: 5 (1 neu).
- Dienst-Code rund +40/-3 Zeilen in `main.ts`; Tests rund +200 Zeilen; Doku rund +25/-10 Zeilen. App-Code: keiner.

## Side-Effects

- Echte Anfragen über nginx sehen keinen Unterschied; nginx reicht den echten Host durch. Der Health-Check (`/health`) darf nicht
  abgewiesen werden (AC-3).
- Discovery, jwks und Weiterleitungen des Ausstellers tragen jetzt `cache-control: no-store`.
- Zu strenge Host-Regel sperrt echte Clients. Darum positiv formuliert und mit IPv6-Literal, Port und Großbuchstaben getestet.
- Rückweg: Abbild `restock-server:82438df`. Tür `ALLOWED_APPLE_SUBS` und Kontogrenze `NEW_ACCOUNTS_PER_DAY` bleiben unverändert.

## Test Plan

### Automated Tests (TDD RED)

Neue Datei `server/test/main-haerten.test.ts`: echter Dienst über `service()`, Anfragen als rohe Bytes über `node:net`, weil `fetch`
weder kleingeschriebene Methoden noch kaputte Hosts sendet. RED zuerst: alle Tests schlagen vor der Änderung fehl.

- [ ] #314-T1: GIVEN ein Host `a?b`, `a/b`, `a#b`, `a b`, `a@b` oder `[` WHEN GET und POST auf `/app/ping` und einen Issuer-Weg THEN 400, `no-store`, `connection: close`, und die Route wird nicht erreicht (Zähler an `extraRoutes` bleibt 0).
- [ ] #314-T2: GIVEN eine HTTP/1.1-Anfrage ohne `Host` WHEN gesendet THEN 400 mit `no-store`.
- [ ] #314-T3: GIVEN Host `localhost:port`, `127.0.0.1:port`, `[::1]:port` und `LOCALHOST:port` WHEN `/health` gerufen THEN nicht 400, die Antwort kommt von der Route.
- [ ] #314-T4: GIVEN Host `a/b` WHEN `/oauth/auth` und `/.well-known/openid-configuration` gerufen werden THEN 400 aus der Brücke, der Aussteller läuft nicht.
- [ ] #314-T5: GIVEN Methode `TRACK` und kleingeschrieben `post` WHEN gesendet THEN 400 mit `no-store`, `connection: close`, Körper leer.
- [ ] #314-T6: GIVEN ein Kopf über der Grenze von Node WHEN gesendet THEN 431 mit `no-store`.
- [ ] #314-T7: GIVEN Methode `CONNECT` WHEN gesendet THEN 501 mit `no-store`, danach schließt der Dienst die Verbindung.
- [ ] #314-T8: GIVEN ein Socket, der mitten im Kopf abbricht (halbe Zeile, dann `destroy`) WHEN danach `/health` gerufen THEN kein Absturz, 200.
- [ ] #314-T9: GIVEN der Dienst vor der Migration WHEN 404 (unbekannter Weg), `/health`, ein 503 von `gated`, Metadaten der Ressource und Discovery gerufen werden THEN jede Antwort trägt `cache-control: no-store`.
- [ ] #314-T10: GIVEN TRACE mit gültigem Host WHEN gesendet THEN weiter 501 mit `no-store` (Bestand aus `app-transcript.test.ts` bleibt grün).

In `server/test/main-doors.test.ts`:

- [ ] #314-T11: GIVEN der Prozess mit genau einer gesetzten `OAUTH_*`-Variable WHEN er startet THEN Exit 1 und die Ausgabe nennt `oauth config invalid: <Name>`, ohne einen Wert (Nachtrag #284).

Lauf: `server/scripts/test-local.sh`; danach Typprüfung und Strukturtests.

## Acceptance Criteria

- **AC-1:** Given ein `Host`-Kopf mit `/`, `?`, `#`, Leerzeichen, `@` oder `[` / When die Anfrage den Dienst erreicht / Then antwortet er 400 mit `cache-control: no-store` und `connection: close`, und keine Route läuft. Test: #314-T1
- **AC-2:** Given eine HTTP/1.1-Anfrage ohne `Host` / When sie den Dienst erreicht / Then antwortet er 400 mit `cache-control: no-store`. Test: #314-T2
- **AC-3:** Given gültige Hosts `localhost:port`, `127.0.0.1:port`, `[::1]:port` und Großbuchstaben / When die Anfrage gesendet wird / Then wird sie nicht abgewiesen und `/health` antwortet wie bisher. Test: #314-T3
- **AC-4:** Given ein Issuer-Weg (`/oauth/…`, Discovery) mit kaputtem Host / When die Anfrage kommt / Then antwortet 400 die Brücke, bevor der Aussteller etwas aus dem Host baut. Test: #314-T4
- **AC-5:** Given die Methode `TRACK` oder eine kleingeschriebene Methode / When sie gesendet wird / Then antwortet der Dienst 400 mit `no-store`, `connection: close` und leerem Körper. Test: #314-T5
- **AC-6:** Given ein Kopf über der Grenze von Node / When er gesendet wird / Then antwortet der Dienst 431 mit `cache-control: no-store`. Test: #314-T6
- **AC-7:** Given die Methode `CONNECT` / When sie gesendet wird / Then antwortet der Dienst 501 mit `no-store` und schließt die Verbindung. Test: #314-T7
- **AC-8:** Given eine Verbindung, die mitten im Kopf abbricht / When danach eine normale Anfrage kommt / Then ist der Dienst nicht abgestürzt und antwortet 200. Test: #314-T8
- **AC-9:** Given 404, `/health`, 503 vor der Migration, Metadaten und Discovery / When sie gerufen werden / Then trägt jede Antwort `cache-control: no-store`. Test: #314-T9
- **AC-10:** Given `TRACE` mit gültigem Host / When gesendet / Then bleibt es 501 mit `no-store`, und `UNBUILDABLE` enthält nur noch `TRACE`. Test: #314-T10, Durchsicht
- **AC-11:** Given der Prozess mit genau einer `OAUTH_*`-Variable / When er startet / Then endet er mit Exit 1 und `oauth config invalid: <Name>`, ohne Wert. Test: #314-T11
- **AC-12:** Given die Doku / When #314 ausgeliefert ist / Then nennen Vertrag und Spec `claude-dienst-abschrift` die neue Reihenfolge der Brücke, die Parser-Antworten mit `no-store`, die 56-KiB-Grenze von `oidc-provider` und `log_error_verbosity = terse` statt der alten Lücke. Test: Durchsicht, `scripts/test_claude_contract.py`
- **AC-13 (nachgelagert):** Given der gemergte Stand / When er auf dem Server ausgerollt ist (neuer `RS_COMMIT` in henemm-infra, Rückweg `restock-server:82438df`, Tür und `NEW_ACCOUNTS_PER_DAY` unverändert) / Then liefert `TRACK /health` über nginx 400 mit `no-store`, `CONNECT` 501 oder 400 mit `no-store`, und die Anmeldung mit Claude und mit ChatGPT gelingt weiter. Test: Live-Prüfung nach dem Ausrollen

## Alternativen

- **Variante A** (nur Host-Prüfung, `clientError`, `connect`): kleiner, aber 404, 503 und `/health` blieben ohne `no-store`. Verworfen.
- **Variante C** (Einzelkorrekturen an jeder Stelle): 4 bis 5 Dateien, 60 bis 80 Zeilen, leicht eine Stelle vergessen. Verworfen.
- **Kippen würde B**, wenn Discovery cachebar bleiben soll: dann bräuchte es eine Ausnahme je Pfad.

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine (neue); folgt `docs/adr/0001-claude-verbindung.md`.
- **Rationale:** Härtung innerhalb der bestehenden Brücke, keine neue Schnittstelle, keine neue Abhängigkeit. Die Wahl des zentralen
  Standardkopfs statt Einzelkorrekturen ist eine Umsetzungsentscheidung. Kippen würde sie nur, wenn Discovery cachebar sein muss.

## Offene Grenzen

- `oidc-provider` begrenzt Körper selbst auf 56 KiB (gemessen beim Lesen und am `Content-Length`). Das ist Bestand und wird nur festgehalten.
- Nach dem Ausrollen ist der Host-Filter im Dienst die zweite Linie; die erste bleibt nginx.
- #315 wird nicht vorgezogen.
- Nichts auf Hennings Geräten geprüft.

## Definition of Done

- [ ] Alle Dienst-Tests grün (Mac und CI), Typprüfung grün, Strukturtests grün
- [ ] Doku (Vertrag, Spec Abschrift) angepasst
- [ ] Ausgerollt (neuer `RS_COMMIT` per PR in henemm-infra), Rückweg `restock-server:82438df` bereit
- [ ] Live geprüft: `TRACK`, Host mit `?`, Anmeldung Claude und ChatGPT

## Changelog

- 2026-12-14: angelegt (#314)
- 2026-12-14: AC-13 als nachgelagert markiert (erst nach dem Ausrollen belegbar; Inhalt unverändert)
