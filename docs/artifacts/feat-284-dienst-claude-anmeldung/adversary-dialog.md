# Adversary Dialog — feat-284-dienst-claude-anmeldung
Spec: docs/specs/services/claude-dienst-anmeldung.md
Datum: 2026-12-06 19:54

## Checkliste
- [x] **Input:** claude.ai-Verbindung eines Nutzers, dessen Apple-Kennung auf `ALLOWED_APPLE_SUBS` steht. **Output:** Zugriffs- und
- [x] **Side effects:** Zeilen in `oauth_records` (nur Hashes), ein Konto je Kennung (dasselbe wie die App), ein verschlüsseltes
- [x] **Fremde Kennung:** Rückweg endet mit Ticket `access_denied`; weder Konto noch Apple-Token noch Grant entstehen, Claude bekommt kein Token.
- [x] **AC-1 (Metadaten des Ausstellers):** Given der Dienst mit Schlüsseln / When GET auf beide Discovery-Pfade / Then 200 JSON mit `issuer` = Ursprung von `PUBLIC_URL` = `authorization_servers[0]`, `code_challenge_methods_supported` genau `["S256"]`, `client_id_metadata_document_supported: true`, `token_endpoint_auth_methods_supported` genau `["none"]`, Endpunkte unter `/oauth/`; kein Userinfo- und kein End-Session-Endpunkt (`/oauth/me`, `/oauth/session/end` 404, JWKS und Token-Weg bleiben). Test: `oauth-provider.test.ts` › „oauth-provider: metadaten unter beiden pfaden“; `oauth-return.test.ts` › „zustimmung: abgeschaltet sind userinfo und die abmeldeseite, jwks und token-weg bleiben“.
- [x] **AC-2 (Metadaten der Ressource):** Given der Dienst / When GET `/.well-known/oauth-protected-resource/mcp` / Then 200 JSON mit `resource` = `<PUBLIC_URL>/mcp`, genau einem Aussteller, `bearer_methods_supported: ["header"]`, ohne Scopes (`offline_access` gehört in die Metadaten des Ausstellers); jede andere Methode 405 mit `Allow: GET`; die Ressource folgt `PUBLIC_URL`, nie dem `Host` der Anfrage; die Antwort braucht keine Datenbank und lässt sich von keiner Zusatzroute überschreiben. Test: `oauth-resource.test.ts` › „metadaten dokument“, „metadaten nur get“, „metadaten vor migrate“, „ressource folgt public url“, „nicht ueberschreibbar“.
- [x] **AC-3 (401 mit Hinweis):** Given `/mcp` / When keine, eine falsche, eine abgelaufene, eine fremde (andere Zielgruppe), eine App-Sitzungs- oder eine Basic-Anmeldung / Then 401 mit `WWW-Authenticate` samt `resource_metadata` auf den Metadatenpfad und Körper `invalid_token`, nie ein MCP-Körper; wirft die Prüfung, 500 `server_error` im Fehlerfenster und ohne Token oder Fehlertext im Log; vor der Migration 503. Test: `oauth-resource.test.ts` › „mcp ohne token 401“, „ablehnungstabelle“, „verifizierer wirft 500“, „app-sitzung abgelehnt“, „mcp vor migrate 503“; `oauth-provider.test.ts` › „verifizierer streng“, „app-sitzung an mcp weiter 401“.
- [x] **AC-4 (ausgestelltes Token öffnet `/mcp`):** Given ein im vollen Durchlauf ausgestelltes Token / When `POST /mcp` `initialize` in den Revisionen 2025-03-26, 2025-06-18, 2025-11-25 / Then 200 und die Revision wird bestätigt, `serverInfo.name` ist `restock`; `mcp.ts` registriert keine Werkzeuge. Test: `anmeldung-rand.test.ts` › „mcp revisionen: initialize wird in allen drei Revisionen beantwortet“ (umgebaut, Name `restock`); `oauth-provider.test.ts` › „voller durchlauf“ (umgebaut: endet mit `initialize` statt `delivery_status`); Quelltest in `testmodus.test.ts`: `mcp.ts` enthält kein `registerTool`.
- [x] **AC-5 (PKCE, CIMD, Ressource):** Given eine Anfrage an `/oauth/auth` bzw. `/oauth/token` / When ohne `code_challenge`, mit fremdem Rücksprung, mit `client_id` auf fremdem Host oder ohne `https`, mit fremder `resource` oder ein Code zum zweiten Mal / Then abgelehnt, ohne Abruf fremder Adressen und ohne Weiterleitung zu einem fremden Ziel; der Rücksprung `https://claude.ai/api/mcp/auth_callback` wird angenommen. Test: `oauth-provider.test.ts` › „ohne pkce abgelehnt“, „cimd und resource streng“, „code nur einmal“; `anmeldung-rand.test.ts` › „claude code: loopback-ruecksprung mit port wird abgelehnt, ohne weiterleitung“.
- [x] **AC-6 (`offline_access`, Refresh):** Given Claude fragt `offline_access` / When der Nutzer zustimmt / Then die Zustimmung gewährt die fehlenden Rechte (`restock`, `offline_access`) und `/oauth/token` liefert ein Refresh-Token; das Refresh-Token rotiert, das alte gilt nicht mehr (`invalid_grant`); `id_token_signed_response_alg` ist ES256 und ein Dokument ohne Algorithmusangabe wird angenommen. Test: `oauth-return.test.ts` › „zustimmung: zulassen erteilt das recht und fuehrt mit code zu claude zurueck“; `oauth-provider.test.ts` › „refresh rotiert, altes invalid_grant“ (umgebaut auf `initialize`), „schluessel aus der umgebung“; `anmeldung-rand.test.ts` › „es256: …“.
- [x] **AC-7 (Zustand der Apple-Rückkehr in der Datenbank, mit Ticket):** Given der Hinweg zu Apple / When Apple per `form_post` zurückkehrt / Then Zustand und Nonce lagen unter dem Hash des Zustands in `oauth_records` (zufällig je Versuch, mit Ablauf, einmal einlösbar), kein Cookie wird für den Rückweg gebraucht, der Rückweg endet mit 303 auf `/oauth/interaction/<uid>/finish?ticket=…` und einem einmaligen, an die `uid` gebundenen, nur als Hash gespeicherten 60-Sekunden-Ticket; `finish` verlangt Cookie und Ticket, ein falsches Ticket verbraucht nichts, ein Ticket gilt genau einmal; die Einlösung beim Apple-Code sendet `redirect_uri`. Test: `oauth-interaction.test.ts` › „hinweg: login leitet mit allen parametern zu apple“, „hinweg: zustand gehasht, mit ablauf, einmal einlösbar“, „hinweg: ttl folgt der restlaufzeit“, „hinweg: state und nonce je versuch verschieden“; `oauth-return.test.ts` › „rueckweg: erfolg ergibt 303 auf finish mit ticket und legt konto an“, „rueckweg: ticket gehasht, gebunden, 60 sekunden, einmalig“, „rueckweg: replay desselben state wird abgelehnt“, „finish: ticket genau einmal und nicht leer“, „finish: ticket einer anderen interaktion 400 und ticket bleibt“; `apple-client.test.ts` › „redeem: redirect_uri nur mit option, leer wirft“.
- [x] **AC-8 (Rückweg streng):** Given `POST /oauth/apple/return` / When falsche Methode, falscher Inhaltstyp, über 16 KiB (beim Lesen gezählt), fehlende oder doppelte Felder, unbekannter, fremder oder abgelaufener Zustand, Apple-Fehler, abgelehnte Einlösung, ungültiges Identitätstoken, Apple nicht erreichbar / Then 405, 415, 413, 400 oder ein Ticket mit `access_denied` bzw. `temporarily_unavailable`, nie eine Weiterleitung ohne Ticket; das Web-Refresh-Token liegt verschlüsselt unter der Web-Kennung neben der App-Zeile. Test: `oauth-return.test.ts` › alle Tests „rueckweg: …“ (außer den in E5 unten genannten).
- [x] **AC-9 (Interaktion und Zustimmung an Cookie und `uid` gebunden):** Given eine Anfrage an `/oauth/interaction/<uid>` oder eines ihrer Unterwege / When ohne oder mit fremdem Cookie, mit fremder `uid`, falscher Methode, fremdem oder fehlendem `Origin` (nur Zustimmung), in einem anderen Prompt oder mit unbekanntem Pfadrest / Then fester 400 (405 mit `Allow`) ohne Folgen; ein zweiter Aufruf ohne Cookie (Safari, Link-Vorschau) ändert nichts. Test: `oauth-interaction.test.ts` › „hinweg: ohne passendes cookie feste 400“, „hinweg: ablagefehler ergibt 400 ohne weiterleitung“; `oauth-return.test.ts` › „finish: ohne cookie und mit fremdem cookie 400 und ticket bleibt“, „finish: anderer pfadrest falsche methode und anderer prompt 400“, „zustimmung: fremder oder fehlender origin, get, fremder cookie und fremde uid ergeben nichts“, „zustimmung: confirm und abort gelten nur im prompt consent“.
- [x] **AC-10 (Zustimmungsseite):** Given der Prompt `consent` / When GET auf die Interaktion / Then die Seite nennt den Host der `client_id` (nie den `client_name`), sagt, was Claude darf und was nicht, hat die Schutzkopfzeilen (`referrer-policy: same-origin`, keine `form-action`, `x-frame-options: DENY`, `no-store`), „Ablehnen“ endet mit `access_denied` ohne Recht und ohne Code. Test: `oauth-return.test.ts` › „zustimmung: die seite nennt den client, sagt was geht und was nicht, und hat die schutzkoepfe“, „zustimmung: nennt den host der client_id, nie den selbst gewaehlten client_name“, „zustimmung: ablehnen endet mit access_denied ohne recht und ohne code“.
- [x] **AC-11 (Tür: Konto außerhalb bekommt kein Token):** Given eine Apple-Kennung, die nicht auf `ALLOWED_APPLE_SUBS` steht / When die Anmeldung im Browser bis zum Rückweg läuft / Then Ticket `access_denied`, Claude bekommt kein Code und kein Token, und es entstehen weder Konto noch Sitzung noch Apple-Token noch Grant; dasselbe über den App-Weg. Test: `anmeldung.test.ts` › „tuer web: fremdes konto wird abgewiesen, nichts gespeichert“, „tuer app: fremdes konto wird abgewiesen, nichts gespeichert“; `oauth-return.test.ts` › „rueckweg: fremde sub ergibt access_denied ohne konto und ohne token“, „rueckweg: fremde sub auf der liste kommt bis zum ticket mit konto und web-token“.
- [x] **AC-12 (dasselbe Konto für App und Claude):** Given dieselbe Apple-Kennung / When Anmeldung in der App (`POST /auth/apple`) und im Browser für Claude / Then genau ein Konto; die App-Sitzung öffnet `GET /app/ping` (204), das Claude-Token öffnet `POST /mcp` (`initialize`), jedes ist am Weg des anderen ungültig. Test: `anmeldung.test.ts` › „ende zu ende: dasselbe konto ueber app und web, claude liefert, app holt ab“ (umgebaut: ein Konto über App und Web, Ende mit `initialize` und `/app/ping`); `anmeldung-kreuz.test.ts` › „kreuz: gueltige app-sitzung an /mcp -> 401 mit www-authenticate“, „kreuz: claude-access- und refresh-token an den app-tueren -> 401“ (App-Türen: `/app/ping`, `/auth/logout`, `/auth/delete`).
- [x] **AC-13 (503 ohne Schlüssel, vor der Migration):** Given der Dienst ohne `OAUTH_COOKIE_KEYS` und `OAUTH_SIGNING_JWK` bzw. vor Ende der Migration / When Anfrage an die Aussteller-Wege / Then 503 ohne Körper; `/health` und der Metadatenpfad der Ressource antworten, `/mcp` bleibt 401; nach der Migration antwortet dieselbe Instanz. Test: `oauth-provider.test.ts` › „ohne schluessel 503 und mcp bleibt zu“, „503 vor migrate“; `oauth-provider.test.ts` › „produkt-interaction meldet niemanden an“ (ohne Apple-Web-Kennung 501).
- [x] **AC-14 (Schlüssel aus der Umgebung):** Given `OAUTH_COOKIE_KEYS` und `OAUTH_SIGNING_JWK` / When der Dienst startet / Then alle oder keine; ein Schlüssel unter 32 Zeichen, ein Nicht-EC-/Nicht-P-256-/öffentlicher JWK oder nur eine der zwei Variablen beendet den Prozess mit Exit 1 und nennt nur den Namen; `dev-up.sh` setzt beide nie. Test: `oauth-provider.test.ts` › „schluessel aus der umgebung“; `testmodus.test.ts` (Namen in `allowedNames`, Literalzugriff).
- [x] **AC-15 (nichts Geheimes im Log, feste Ereignisse):** Given jeder Fehlerweg des Ausstellers (auch ein Fremdschlüsselfehler, dessen Detail die Konto-Kennung nennt), des Rückwegs und von `finish` / When der Fehler auftritt / Then im Log stehen nur die festen Ereignisnamen, nie Wert, Token, Zustand, Ticket oder Fehlertext. Test: `oauth-provider.test.ts` › „nichts im log, auch nicht beim fk fehler“; `oauth-adapter.test.ts` › „nichts im log“; `oauth-interaction.test.ts` › „protokoll: pruefer laesst nur feste ereignisse durch“, „hinweg: protokoll ohne werte“; `oauth-return.test.ts` › „rueckweg: protokoll nur feste ereignisse ohne werte“, „finish: protokoll nur feste ereignisse ohne werte“.
- [x] **AC-16 (Konto löschen räumt alles):** Given ein Konto mit Grant, Access- und Refresh-Token, Interaktion (nur `grant_id`), Sitzungen und Apple-Token neben einem zweiten Konto / When `POST /auth/delete` / Then bleibt in keiner Tabelle mit `account_id` und in `oauth_records` keine Zeile des Kontos, das zweite Konto bleibt unberührt, das Claude-Token öffnet `/mcp` nicht mehr (401). Test: `anmeldung.test.ts` › „verbindung trennen: alles des kontos weg, 401 fuer sitzung und claude-token, anderes konto unberuehrt“; `konto.test.ts` (`OWN_TABLES` mit `oauth_records`, bestehender Löschtest); `oauth-return.test.ts` › „rueckweg: geloeschtes konto ergibt 400 und raeumt tickets mit ab“, „finish: geloeschtes konto raeumt das ticket ab und ergibt 400“.
- [x] **AC-17 (Speicher des Ausstellers):** Given `PgAdapter` auf `oauth_records` / When einfügen, finden, Nutzer-/Grant-Suche, zerstören, widerrufen, einmal verbrauchen (auch gleichzeitig), Wiedereinspielschutz, Ablauf, Aufräumen (höchstens alle 10 Minuten) / Then Kennungen liegen nur als SHA-256 da, `jti` nie im Payload, abgelaufene Zeilen sind unsichtbar, ein unbekanntes Konto wirft, Tickets und Zustände verschiedener Modelle bleiben getrennt. Test: `oauth-adapter.test.ts` (14 Tests, wortgleich).
- [x] **AC-18 (Wächter erweitert):** Given der Quelltext und die Routentabelle / When `testmodus.test.ts` läuft / Then `ROUTES` enthält genau `/health`, `/app/ping`, die drei `/auth/*`-Wege, `/mcp` und den Metadatenpfad; `allowedNames` kennt zusätzlich `OAUTH_COOKIE_KEYS` und `OAUTH_SIGNING_JWK`; `oauthKeysFromEnv(process.env)` ist ein erlaubter Empfänger; kein dynamischer Umgebungszugriff in `oauth-*.ts`; `createSession` und `findOrCreate` kommen in den sechs `oauth-*.ts` und in `mcp.ts` nicht vor (Konten entstehen nur über `admit`); kein Import aus `scripts/` oder `test/`. Test: `testmodus.test.ts` (die vier bestehenden Tests, Listen bewusst erweitert, dazu ein Test auf `createSession` in `oauth-*.ts`).
- [x] **AC-19 (Prüfliste übernommen):** Given `docs/claude-anmeldung-pruefliste.md` / When geprüft / Then 30 Zeilen; jede nennt einen Test dieses Repos (Datei und Testname), einen Betriebsschritt für B2 (#296) oder (Nr. 30) den Vermerk nach E6; Zuordnung siehe Tabelle unten. Test: `server/test/pruefliste.test.ts` (neu, klein): liest die Datei, zählt 30 Nummern und prüft, dass jede genannte Testdatei existiert und jeder genannte Testname dort als `test("…")` vorkommt; Zeilen mit „Betrieb (B2)“ sind ausgenommen.
- [x] **AC-20 (Abhängigkeiten gepinnt):** Given `package.json` und Lock-Datei / When geprüft / Then `oidc-provider` 9.13.3, `@modelcontextprotocol/server` 2.4.0, `@types/oidc-provider` 9.13.1, `@modelcontextprotocol/client` 2.4.0 exakt (kein `^`, kein `~`), und die Lock-Datei löst genau diese Versionen auf. Test: `oauth-provider.test.ts` › „abhaengigkeit exakt gepinnt“ (erweitert).
- [x] **AC-21 (Aussteller vor `bridge()`, Fehlerfenster):** Given Anfragen an `/oauth/*` / When der Dienst läuft / Then die Bibliothek liest den Körper selbst (nicht der Puffer von `bridge`), 5xx zählen im Fehlerfenster, das feste 501 der Produkt-Interaktion und die 303 nicht; der Aussteller bleibt der konfigurierte Ursprung auch hinter `X-Forwarded-Proto: https` (Secure-Cookie). Test: `oauth-provider.test.ts` › „vor bridge und im fehlerfenster“; `oauth-interaction.test.ts` › „hinweg: fehlerfenster unberuehrt“; `oauth-return.test.ts` › „finish: fehlerfenster zaehlt weder 400 noch 303“, „rueckweg: fehlerfenster zaehlt 5xx und nicht die 303“; `anmeldung-rand.test.ts` › „proxy: x-forwarded-proto bestimmt das secure-cookie, der aussteller bleibt der konfigurierte origin“.
- [x] **AC-22 (Gesamtlauf):** Given der Zweig / When `server/scripts/test-local.sh` (Typprüfung, alle Tests gegen echtes Postgres) und der CI-Ablauf `server.yml` laufen / Then alles grün, `secrets.test.ts` findet kein Geheimnis, die Image-Prüfung besteht mit den neuen Abhängigkeiten, `main-doors.test.ts` (umgebaut) belegt im echten Prozess: nach Migration `POST /mcp` und `GET /mcp` ohne Anmeldung 401, `GET /app/ping` ohne Anmeldung 401. Test: `main-doors.test.ts`; Gesamtlauf als Beleg im Validierungslauf.

## Dialog

### Runde 1
**Adversary:** Urteil der Runde: BROKEN. Gesamtlauf selbst gefahren (`server/scripts/test-local.sh`: 288/288, Typprüfung grün, `npm ci --dry-run` sauber), echten Prozess gegen ein eigenes Wegwerf-Postgres gestartet, zwölf Mutationen in einer Kopie gefahren (jede von einem Test erkannt: `admit` durch `findOrCreate` ersetzt, Zielgruppe im Verifizierer entfernt, `/mcp`-Vorrang vor `extraRoutes` entfernt, Origin-Prüfung der Zustimmung entfernt, uid-Bindung des Tickets entfernt, Zustand nicht verbraucht, Ticket-Laufzeit 6000 s, 16-KiB-Grenze angehoben, Fehlerfenster aus, doppelte Felder erlaubt, Tür-Ablehnung wirkungslos, `grant_id`-Löschung entfernt). Sicherheitskern hält: Tür, Token-Trennung, Rückweg, Log. Je Punkt:
- Input/Output, Side effects: belegt. Code reference: server/src/oauth-adapter.ts:21 (nur Hashes), Test `anmeldung.test.ts` › „ende zu ende …“; live `tools/list` → „Method not found“.
- Fremde Kennung, AC-11: belegt. Code reference: server/src/oauth-return.ts:94 (`admit` vor `storeRefreshToken`, Ablehnung → Ticket `access_denied`); Tests „tuer web …“, „tuer app …“, „rueckweg: fremde sub …“. Fehlende, leere Liste oder `*`: `main()` Exit 1.
- AC-1: belegt bis auf die Endpunkt-Adressen (F002). AC-2: belegt (live, auch mit fremdem `Host`; POST 405 mit `Allow: GET`). Code reference: server/src/oauth-resource.ts:21
- AC-3: belegt (live sechs Ablehnungsformen 401 mit `resource_metadata`). Code reference: server/src/oauth-resource.ts:33
- AC-4: belegt. Code reference: server/src/mcp.ts:9 (kein `registerTool`, keine Datenbank); `anmeldung-rand.test.ts` „mcp revisionen: …“.
- AC-5, AC-6: belegt (live: fremde, `http`-, Userinfo- und Subdomain-`client_id` je 400 ohne Weiterleitung; Refresh rotiert).
- AC-7, AC-8: belegt. Code reference: server/src/oauth-return.ts:35 (zählt beim Lesen); Mutationen gefangen.
- AC-9: belegt. Code reference: server/src/oauth-interaction.ts:66 (`detailsFor` bindet uid und Cookie).
- AC-10: belegt. Code reference: server/src/oauth-consent.ts:65 (Host der `client_id`, Schutzkopfzeilen), server/src/oauth-consent.ts:80 (Origin-Prüfung).
- AC-12: belegt; `/auth/logout` mit Claude-Token 204 ohne Wirkung (Token gilt weiter). Code reference: server/src/auth.ts:97
- AC-13, AC-14: belegt (live: ohne Schlüssel 503 am Aussteller, `/mcp` 401; acht Fehlformen der Schlüssel je Exit 1, nur Variablenname im Log).
- AC-15: belegt (alle `log`-Aufrufe nur feste Ereignisnamen).
- AC-16: teilweise (F004). AC-17: belegt (15 Tests, Spec nennt 14: F006). AC-18: belegt, `testmodus.test.ts` unverändert seit RED; die zwei Teständerungen (`auth.test.ts` Erwartung `[1, 2, 1, 4]`, drei `appleReturn`-Aufrufe mit `allowedSubs`) sind berechtigt und verdecken nichts.
- AC-19: belegt (Stichprobe neun Zeilen), Zeile 17 mit der Lücke aus F002. AC-20: belegt (neun Pakete exakt, Lock-Datei konsistent).
- AC-21: belegt für „vor `bridge()`“ und `X-Forwarded-Proto`, widerlegt für die Endpunkt-Adressen (F002). AC-22: nicht belegt (F001).

Befunde Runde 1:
- id: F001; severity: HIGH; category: spec_violation; description: `server.yml` startet den Container ohne `ALLOWED_APPLE_SUBS`, `main()` endet mit Exit 1, die Image-Prüfung würde rot; evidence: .github/workflows/server.yml:104 und Prozessprobe; remediation: Stand von fd5ac33 (#282) übernehmen.
- id: F002; severity: MEDIUM; category: security; description: `Host`/`X-Forwarded-Host` verschieben `authorization_endpoint`, `token_endpoint`, `jwks_uri` der Discovery, nur `issuer` war fest; evidence: live curl; remediation: Host vor der Bibliothek festsetzen, Test erweitern.
- id: F003; severity: MEDIUM; category: spec_violation; description: `POST /oauth/token/revocation` antwortet 404, Spec-Tabelle führt ihn als „bleibt an“; evidence: live; remediation: `features.revocation` einschalten und testen.
- id: F004; severity: LOW; category: edge_case; description: Interaktion zwischen Anmeldung und Zustimmung überlebt „Konto löschen“ bis zu 10 Minuten; evidence: Probe; remediation: über Payload-Pfad mitlöschen, Test.
- id: F005; severity: LOW; category: anti_pattern; description: Doku „/auth/logout immer 204“ überzieht (ohne Kopf 401, andere Methode 405); remediation: präzisieren.
- id: F006; severity: LOW; category: anti_pattern; description: Spec nennt 14 Adapter-Tests, es sind 15; remediation: festhalten.
- id: F007; severity: LOW; category: anti_pattern; description: Pushed-Authorization-Endpunkt an, Spec nennt ihn nicht; remediation: abschalten.

**Implementierer:** Alle sieben bearbeitet, Gesamtlauf 292/292.
- F001: `.github/workflows/server.yml` inhaltsgleich mit `origin/feat/282-dienst-konto` (Diff leer); Prozessprobe mit den Werten des Schritts „Starten“: `/health` 200, ohne die Variable Exit 1 mit Namen im Log.
- F002: Code reference: server/src/oauth-provider.ts:111 (Host aus `PUBLIC_URL`, `X-Forwarded-Host` entfernt); Test `anmeldung-rand.test.ts` › „proxy: x-forwarded-proto bestimmt das secure-cookie, der aussteller bleibt der konfigurierte origin“ (vier Kopf-Kombinationen × beide Discovery-Pfade).
- F003: Code reference: server/src/oauth-provider.ts:97 (`revocation` an); Test `anmeldung.test.ts` › „widerruf: access-token danach 401 an /mcp, refresh-token danach invalid_grant, unbekanntes token aendert nichts“.
- F004: Code reference: server/src/accounts.ts:96 (Löschung der Interaktion über drei genaue JSON-Pfade); Test `anmeldung.test.ts` › „verbindung trennen: eine offene zustimmung des kontos wird mit geraeumt, anderes konto unberuehrt“.
- F005: Vertrag und D4-Absatz in CLAUDE.md präzisiert. F006: Spec eingefroren, Abweichung im D4-Absatz festgehalten.
- F007: PAR abgeschaltet; Test `anmeldung-rand.test.ts` › „par: abgeschaltet, die discovery nennt ihn nicht und POST /oauth/request ist 404“.
- Zusatz: `main.test.ts` › „D4: ohne oauth.publicUrl ist /mcp 401, der Metadatenpfad 404, der Aussteller 503 und /health 200“.

### Runde 2
**Adversary:** Gesamtlauf selbst 292/292. Jede Abhilfe live nachgefahren und per Mutation bewacht gefunden (Host-Festsetzung entfernt → „proxy: …“ rot; Widerruf aus → „widerruf: …“ rot; Interaktions-Löschung wirkungslos → „verbindung trennen: eine offene zustimmung …“ rot; PAR an → „par: abgeschaltet …“ rot). Nebenwirkungen gejagt:
- F002: `Forwarded`, `X-Forwarded-Port`, doppelter `Host` verschieben nichts; voller Durchlauf, Secure-Cookie und Apple-Rückweg (Code reference: server/src/apple-client.ts:138) unberührt. Rest: absolute Request-URI verschiebt die Adressen weiter (F002-R).
- F003: unbekanntes Token 200 ohne Körper (kein Existenz-Orakel); ohne `client_id` 400; fremder Client widerruft nichts; falscher `token_type_hint` wirkt trotzdem; anderes Konto unberührt.
- F004: Löschung trifft nur das eigene Konto (`$1 IN (…)` auf exakten Pfaden), Interaktion vor der Anmeldung und die eines anderen Kontos bleiben.
- F007: kein Weg von claude.ai braucht PAR (nicht gegen echtes claude.ai geprüft).
- Urteil der Runde: AMBIGUOUS wegen F002-R, dazu:
- id: F002-R; severity: LOW; category: security; description: absolute Request-URI (`GET http://evil.example/…`) verschiebt die Endpunkt-Adressen der Discovery; evidence: live über Socket; remediation: URL in der Middleware auf Pfad plus Query kürzen.
- id: F008; severity: LOW; category: anti_pattern; description: Bibliothek schreibt beim ersten Widerruf eine unformatierte NOTICE-Zeile (`allowedPolicy` nicht gesetzt); remediation: `allowedPolicy` ausdrücklich setzen.
- id: F009; severity: LOW; category: edge_case; description: die drei JSON-Pfade der Interaktions-Löschung sind nicht einzeln bewacht; remediation: Test je Pfad.

**Implementierer:** Entscheidung des Tech Lead: F002-R im Code schließen, nicht als Restrisiko führen. Gesamtlauf 295/295.
- F002-R: Code reference: server/src/oauth-provider.ts:118 (Request-URL mit Schema wird auf Pfad plus Query gekürzt, auch Koas `originalUrl`); Test `anmeldung-rand.test.ts` › „proxy: eine absolute request-uri mit fremdem host verschiebt keine adresse des ausstellers“ (18 Fälle über einen rohen Socket). Betriebsvorgabe im D4-Absatz von CLAUDE.md: nur über den Proxy erreichbar, Proxy überschreibt `X-Forwarded-Proto` und `Host`.
- F008: Code reference: server/src/oauth-provider.ts:97 (`allowedPolicy`: nur der Client, dem das Token gehört); Test `anmeldung.test.ts` › „widerruf: ein fremder client widerruft nichts, und die bibliothek schreibt keinen hinweis“.
- F009: Test `konto.test.ts` › „AC-16: deleteAccount räumt eine Interaktion über jeden der drei Payload-Pfade einzeln und lässt die des anderen Kontos stehen“.

### Runde 3 (Abschluss)
**Adversary:** Gesamtlauf selbst 295/295, Typprüfung grün. Absolute Request-URI live in 15 Varianten × 2 Discovery-Dokumente (Schema groß, Userinfo, `ftp`, IPv6, `//host`, `http:/host`, kodiert, führendes Leerzeichen/Tab): keine verschobene Adresse. Mutationen: Kürzung aus → Test rot; nur `originalUrl` nicht gesetzt → rot; `allowedPolicy` immer wahr → rot; jeder der drei JSON-Pfade einzeln entfernt → rot. Absolute Request-URI außerhalb des Ausstellers (`/health`, `/mcp`, `/app/ping`, Ressourcen-Metadaten) ergibt 500 mit leerem Körper aus `bridge()` (Code reference: server/src/main.ts:106): keine fremde Adresse, kein Abfluss, Stand aus D1, Folgepunkt für ein eigenes Issue, kein Befund für #284. F001 bis F009 und F002-R geschlossen. Urteil: VERIFIED.
**Implementierer:** Keine Rücknahme; Folge-Issue für das 500 der Brücke wird angelegt.

### Runde 4 (nach Zusammenführen mit main, #283; PO-Override 2026-12-07)
**Anlass:** `origin/main` mit #283 (`POST /app/transcript`, geänderte Brücke `bridge()`) eingezogen; `server/src/main.ts` trägt jetzt beide Schritte, Migration umbenannt auf `004_oauth.sql`.
**Adversary:** Gesamtlauf selbst 341/341, Typprüfung grün. (1) Zwei Türen: `/app/transcript` löst nur über `resolveSession` gegen `sessions` auf (server/src/app-routes.ts:33, server/src/accounts.ts:31), ein Claude-Token liegt nur in `oauth_records`, also 401; Gegenrichtung per Test (server/test/anmeldung.test.ts:262). Lücke L1: kein Test für Claude-Token an `/app/transcript`. (2) Konto löschen: `transcripts` per Kaskade (server/migrations/003_transcripts.sql:9), `oauth_records` per Kaskade, `grant_id` und offene Interaktion (server/src/accounts.ts:92, server/src/accounts.ts:98); `OWN_TABLES` führt beide Tabellen (server/test/fixtures.ts:8). (3) Aussteller zweigt weiter vor `bridge()` ab; die neuen Vorprüfungen 501/413/400 greifen nur außerhalb. D1 (nur Doku): CLAUDE.md nennt für die absolute Request-URI außerhalb des Ausstellers noch 500, seit #283 ist es 400 (server/test/app-transcript.test.ts:233). (4) Migrationen 001 bis 004 lückenlos, `004_oauth.sql` hängt nur an `accounts`; kein Code oder Test nennt `003_oauth`. (5) `RouteDeps` verträgt beide Schritte; `/app/transcript` ist wie `/app/ping` über die Testschnittstelle `extraRoutes` ersetzbar, im Prozess nie. Urteil: VERIFIED, kein Code-Befund.
**Implementierer:** L1 geschlossen: `kreuz: claude-access- und refresh-token an den app-tueren -> 401` prüft jetzt auch `POST /app/transcript` (401, keine Zeile in `transcripts`). D1 geschlossen: CLAUDE.md nennt 400. Der Folgepunkt „500 der Brücke“ aus Runde 3 ist durch #283 erledigt. Gesamtlauf danach erneut grün.

### Runde 5 (nach Einziehen von #287 Weckruf; PO-Override 2026-12-07)
**Anlass:** Vor dem Festschreiben von Runde 4 kam auf `main` noch #287 dazu (`POST /app/device`, Waker, Migration `004_device_tokens.sql`). Die Migration von D4 heißt seitdem `005_oauth.sql` (Runde 4 nennt noch 004); `server/src/main.ts` an fünf Stellen von Hand zusammengeführt.
**Adversary:** Gesamtlauf selbst 370/370, Typprüfung grün, zwei eigene Prozessstarts. (1) `main.ts` ganz gelesen und gegen beide Seiten verglichen: nichts verloren, nichts doppelt; alle Routen beider Seiten in `ROUTES` (server/src/main.ts:197), Aussteller-Abzweig vor `bridge()`, Schutz von `/health`, `/mcp` und Metadatenpfad vor `extraRoutes`, Waker in `deps` (server/src/main.ts:235), OAuth-Schlüsselprüfung und `apnsFromEnvOrExit` beide vor `start()`. (2) Zwei Türen: Claude-Token an `/app/transcript` und `/app/device` je 401 und keine Zeile in `transcripts`/`device_tokens` (server/test/anmeldung-kreuz.test.ts:239). (3) Konto löschen: alle sechs Tabellen in `OWN_TABLES` (server/test/fixtures.ts:8), `konto.test.ts` verlangt Füllung und Leere je Tabelle und bricht bei einer fehlenden Tabelle mit `account_id` (server/test/konto.test.ts:113). (4) Migrationen 001 bis 005 lückenlos; `testmodus.test.ts` führt die Umgebungsnamen beider Schritte. (5) Start ohne `OAUTH_*` und `APNS_*` läuft (`main-doors.test.ts`), nur `OAUTH_COOKIE_KEYS` gesetzt: Exit 1 mit „oauth config invalid: OAUTH_SIGNING_JWK“, nur `APNS_TEAM_ID`: Exit 1 mit „apns config invalid: APNS_KEY_ID“. LOW: `main-doors.test.ts` filterte `APNS_` nicht aus der geerbten Umgebung; kein Prozesstest für halbe `OAUTH_*` und für SIGTERM (nur Image-Job). Urteil: VERIFIED, kein Code-Befund.
**Implementierer:** `main-doors.test.ts` filtert jetzt auch `APNS_`. Halbe `OAUTH_*` bleibt auf Funktionsebene getestet (`oauth-provider.test.ts`) plus Handprobe des Prüfers; SIGTERM prüft der Image-Job in `server.yml` mit dem Pull Request.

## Herkunft der Vorbedingungen

keine (alle Beweise stammen aus eigenen Läufen des Prüfers: Gesamtlauf 288, 292 und 295 Tests, eigener Prozess gegen eigenes Wegwerf-Postgres, Mutationen in einer Scratchpad-Kopie; kein Zustand aus dem Verlauf des Implementierers übernommen).

## Belegte Codestellen (Zitate, je Zeile)

Code reference: server/src/accounts.ts:96
Code reference: server/src/apple-client.ts:90
Code reference: server/src/apple-jwks.ts:36
Code reference: server/src/apple-vault.ts:40
Code reference: server/src/apple.ts:93
Code reference: server/src/auth.ts:97
Code reference: server/src/main.ts:203
Code reference: server/src/mcp.ts:9
Code reference: server/src/oauth-adapter.ts:21
Code reference: server/src/oauth-consent.ts:65
Code reference: server/src/oauth-interaction.ts:66
Code reference: server/src/oauth-provider.ts:111
Code reference: server/src/oauth-resource.ts:33
Code reference: server/src/oauth-return.ts:94

## Verdict

**VERIFIED** (nach fünf Runden; Runden 4 und 5 nur zur Zusammenführung mit #283 und #287, ohne Code-Befund; Gesamtlauf zuletzt 370 bestanden, 0 fehlgeschlagen; Runde 1 BROKEN, Runde 2 AMBIGUOUS, alle Befunde F001 bis F009 und F002-R geschlossen, kein AC verletzt).

Tests: 295 bestanden, 0 fehlgeschlagen, 0 übersprungen (`server/scripts/test-local.sh`, vom Prüfer selbst gefahren). Checkliste: 25 von 25 Punkten belegt.

Findings (alle geschlossen, Einzelheiten in den Runden):
- id: F001; severity: HIGH; category: spec_violation; description: `server.yml` startete den Container ohne `ALLOWED_APPLE_SUBS`; evidence: .github/workflows/server.yml:119; remediation: erledigt, Stand von #282 übernommen.
- id: F002; severity: MEDIUM; category: security; description: Host-Köpfe und absolute Request-URI (F002-R) verschoben die Endpunkt-Adressen der Discovery; evidence: Code reference: server/src/oauth-provider.ts:111; remediation: erledigt, Host fest und URL gekürzt, zwei Tests.
- id: F003; severity: MEDIUM; category: spec_violation; description: Widerrufsweg war aus; evidence: Code reference: server/src/oauth-provider.ts:97; remediation: erledigt, eingeschaltet mit eigener `allowedPolicy` (F008), zwei Tests.
- id: F004; severity: LOW; category: edge_case; description: offene Interaktion überlebte „Konto löschen“; evidence: Code reference: server/src/accounts.ts:96; remediation: erledigt, drei JSON-Pfade, je Pfad bewacht (F009).
- id: F005; severity: LOW; category: anti_pattern; description: Doku zu `/auth/logout` überzog; evidence: docs/vertrag/claude-verbindung.md; remediation: erledigt.
- id: F006; severity: LOW; category: anti_pattern; description: Spec nennt 14 Adapter-Tests, es sind 15; evidence: server/test/oauth-adapter.test.ts; remediation: als Abweichung in CLAUDE.md festgehalten, Spec eingefroren.
- id: F007; severity: LOW; category: anti_pattern; description: PAR-Endpunkt war an, Spec nennt ihn nicht; evidence: Code reference: server/src/oauth-provider.ts:95; remediation: erledigt, abgeschaltet, Test.

Vertretbare Restrisiken, ausdrücklich benannt:
- CI/Docker nicht gelaufen: Image-Prüfung in `server.yml` nur am Skript und per Prozessprobe belegt; der echte Lauf folgt mit dem Pull Request.
- Echtes Apple und echtes claude.ai: alles gegen Schein-Gegenstellen; Widerruf, Verzicht auf PAR und der volle Ablauf erst bei der Inbetriebnahme (#296).
- Hinter echtem nginx: Host-Festsetzung und Schema-Weitergabe (`X-Forwarded-Proto`) nicht am echten Proxy geprüft; Betriebsvorgabe steht im D4-Absatz von CLAUDE.md.
- Eine gestrichene Kennung behält ihr Claude-Token bis zum Ablauf (Zugriff 1 h, Refresh bis 30 Tage), in der Spec dokumentiert (#310).
- Folgepunkt aus D1 erledigt: `bridge()` antwortet seit #283 auf eine nicht auswertbare Request-URI mit 400.
- F006: Spec nennt 14 Adapter-Tests, es sind 15; Spec eingefroren, Abweichung im D4-Absatz von CLAUDE.md.

## Geprüfte Dateien

- sha256:7859ad14940845147dbb11edbe1bec2b235dd984bdadf16b9cf20551f5bc529f  server/src/accounts.ts
- sha256:1d7b80e692f464b1bbae9da1c57992a4168768ee2501818bf3eb2e1380b36f44  server/src/apple-client.ts
- sha256:5f65599dca389d95c2e497abf2d1b957239c4479941e52d58ef12dededb657d7  server/src/apple-jwks.ts
- sha256:04bd05f3915d7b055aa06b1710bdbaf2e083ac394340a6f4233e8b3b63b3ec0e  server/src/apple-vault.ts
- sha256:5883f73ccbc1dbb3e5d4cab0d475b51037a17dbf2cc2a79256453e5d77b3b1a7  server/src/apple.ts
- sha256:b36ce99cc8f92965a88b75bafe862b5f287f6134a04b6b50a2c4602ad7dd22ee  server/src/auth.ts
- sha256:7a17c1137f6a13d0e190c050f0155903ac376944d51760f91e884bdabb21d49a  server/src/main.ts
- sha256:3abf6a404f107594c290990e0b2320734d34a5c1e28f0c0fa694c69fa61d23ff  server/src/mcp.ts
- sha256:d7e1f44f51388f98d0538d91cfb4e05ea3d3789fd7f9cb947f80e858e063714f  server/src/oauth-adapter.ts
- sha256:0d32e100bfb7a1b7301179cd04de81c54dd51744b21695ad6a0b14e342ddfc74  server/src/oauth-consent.ts
- sha256:07691c8eb0b868db5d3c42a12a2ec33b4fb2122f81ccf7c86f8b87a35449dd50  server/src/oauth-interaction.ts
- sha256:4acca21ff56b0f303215554a6b666e69bd7706896a619ced9c2758f6af994b07  server/src/oauth-provider.ts
- sha256:24a2f37e648f87e353c145a14bdd5b4c74bd16868a3926b2764d4dc419730228  server/src/oauth-resource.ts
- sha256:72b52fe673c436aec79d3058ba2108aff6d3ac3ddd5c1bec462996c82510b10c  server/src/oauth-return.ts

## Prüfbasis

- base: eb6ee97c105970f12551d29917506999f627b91d
- blob:db50b45e962160645b09966bfc29bad49d7f27c8  server/src/accounts.ts
- blob:32ecc05c72fcab7a31b91a068ff7e603046a54a9  server/src/apple-client.ts
- blob:779d15e35beb312942539fef17e3d38e154cf45a  server/src/apple-jwks.ts
- blob:2f27e264b285ca9da681090e610c4d6128c63826  server/src/apple-vault.ts
- blob:8f1ec55d46ef55224c630ddecfd5469413dbdd92  server/src/apple.ts
- blob:a4fe97d6bc23056fa30368658dfaf8056045c91c  server/src/auth.ts
- blob:87ae374c920749bb70a9a32fa96ec8b4961eb8bd  server/src/main.ts
- blob:89dfc50e34c98dfa4f11cb1131a8055063271b0c  server/src/mcp.ts
- blob:3a868b8cb1956105a2286e8899c5e36061f9c5a2  server/src/oauth-adapter.ts
- blob:d8daaca25bd6d18572bb4a65283bee167e802487  server/src/oauth-consent.ts
- blob:1897b50845df6914f3ba655c65607c2ae0ccb32b  server/src/oauth-interaction.ts
- blob:d634224233d283003fae689b60ffd43a25eb5928  server/src/oauth-provider.ts
- blob:14a3db5012c31eec41825771e26c4d4d9e854e04  server/src/oauth-resource.ts
- blob:1700be5499a1358043051d32b5eb8f6d4f02d07b  server/src/oauth-return.ts
- fp:9d7930dd65c71fa4cb31aeacce9cda6edc19d68f2752b4d483b431a0617f0643  server/src/accounts.ts
- fp:a399e0b77e84a25c974b637bb915486e78b7ecaa0e23a13ffe0663b3e6c92513  server/src/apple-client.ts
- fp:3b8171335330e6cee875b7545f4a6f257c8a01be3aa2bc5d5eadcfd6c396cb9b  server/src/apple-jwks.ts
- fp:1bd534226e868b6a00e7424ce12195f8d42d8b3a2e1c4af57bf95504375fae0d  server/src/apple-vault.ts
- fp:b1ad528e343ab1f796fce7b44d87fa86c50af78b7600a40258e80d18419305cf  server/src/apple.ts
- fp:c79196ad5d0f2cd484fc63f61b93d6e223c1083bd1a03b31ec2308f03a0eda1f  server/src/auth.ts
- fp:104972b90c09f6e464bcfea88a769dba701d0a87f8d37df94a18b11c2384a96d  server/src/main.ts
- fp:90a98286238624ed2b69520cd972ef018f7d635b45e01dfe49298355fce2c0ed  server/src/mcp.ts
- fp:7da8e8ac29250c35c193726fc0755651f57178bf0b9d3f472a04e5bdf49b52a7  server/src/oauth-adapter.ts
- fp:9be5ae79620d2d400a756a2d02ee0483048c987abab28f4706df331a89d7ec8e  server/src/oauth-consent.ts
- fp:34a6df960b32ffd788929588403985edad0c6aedf81ff6108d2be41e4c37ba81  server/src/oauth-interaction.ts
- fp:9e6bf5cf11c1711757747e9254569cf939273b75f037708ccf0a7576d4149b9f  server/src/oauth-provider.ts
- fp:8ba18d4a00b00ba5edee3fe918ebf967bce25bd78cdaf3a9c5eec9932c399803  server/src/oauth-resource.ts
- fp:568ba98cc7b16f454be3a3c00e53824f8d737d342dd04bcb67956cc7e882d29a  server/src/oauth-return.ts

## Geprüfte Dateien

- sha256:7859ad14940845147dbb11edbe1bec2b235dd984bdadf16b9cf20551f5bc529f  server/src/accounts.ts
- sha256:1d7b80e692f464b1bbae9da1c57992a4168768ee2501818bf3eb2e1380b36f44  server/src/apple-client.ts
- sha256:5f65599dca389d95c2e497abf2d1b957239c4479941e52d58ef12dededb657d7  server/src/apple-jwks.ts
- sha256:04bd05f3915d7b055aa06b1710bdbaf2e083ac394340a6f4233e8b3b63b3ec0e  server/src/apple-vault.ts
- sha256:5883f73ccbc1dbb3e5d4cab0d475b51037a17dbf2cc2a79256453e5d77b3b1a7  server/src/apple.ts
- sha256:b36ce99cc8f92965a88b75bafe862b5f287f6134a04b6b50a2c4602ad7dd22ee  server/src/auth.ts
- sha256:be65688add779e89adc43edb873bcdac1a35f23e65aefcea2b70ac4fed020152  server/src/main.ts
- sha256:3abf6a404f107594c290990e0b2320734d34a5c1e28f0c0fa694c69fa61d23ff  server/src/mcp.ts
- sha256:d7e1f44f51388f98d0538d91cfb4e05ea3d3789fd7f9cb947f80e858e063714f  server/src/oauth-adapter.ts
- sha256:0d32e100bfb7a1b7301179cd04de81c54dd51744b21695ad6a0b14e342ddfc74  server/src/oauth-consent.ts
- sha256:07691c8eb0b868db5d3c42a12a2ec33b4fb2122f81ccf7c86f8b87a35449dd50  server/src/oauth-interaction.ts
- sha256:4acca21ff56b0f303215554a6b666e69bd7706896a619ced9c2758f6af994b07  server/src/oauth-provider.ts
- sha256:24a2f37e648f87e353c145a14bdd5b4c74bd16868a3926b2764d4dc419730228  server/src/oauth-resource.ts
- sha256:72b52fe673c436aec79d3058ba2108aff6d3ac3ddd5c1bec462996c82510b10c  server/src/oauth-return.ts

## Prüfbasis

- base: d481db10586c2404347230e13a1eac1c32f09fa6
- blob:db50b45e962160645b09966bfc29bad49d7f27c8  server/src/accounts.ts
- blob:32ecc05c72fcab7a31b91a068ff7e603046a54a9  server/src/apple-client.ts
- blob:779d15e35beb312942539fef17e3d38e154cf45a  server/src/apple-jwks.ts
- blob:2f27e264b285ca9da681090e610c4d6128c63826  server/src/apple-vault.ts
- blob:8f1ec55d46ef55224c630ddecfd5469413dbdd92  server/src/apple.ts
- blob:a4fe97d6bc23056fa30368658dfaf8056045c91c  server/src/auth.ts
- blob:f9708f3ece966ddaeadc9c23e7a3a5941543b93d  server/src/main.ts
- blob:89dfc50e34c98dfa4f11cb1131a8055063271b0c  server/src/mcp.ts
- blob:3a868b8cb1956105a2286e8899c5e36061f9c5a2  server/src/oauth-adapter.ts
- blob:d8daaca25bd6d18572bb4a65283bee167e802487  server/src/oauth-consent.ts
- blob:1897b50845df6914f3ba655c65607c2ae0ccb32b  server/src/oauth-interaction.ts
- blob:d634224233d283003fae689b60ffd43a25eb5928  server/src/oauth-provider.ts
- blob:14a3db5012c31eec41825771e26c4d4d9e854e04  server/src/oauth-resource.ts
- blob:1700be5499a1358043051d32b5eb8f6d4f02d07b  server/src/oauth-return.ts
- fp:962b531b466f44c28a7aae619285acd7f9043b67e344a4a25086b9a8204c1c36  server/src/accounts.ts
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  server/src/apple-client.ts
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  server/src/apple-jwks.ts
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  server/src/apple-vault.ts
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  server/src/apple.ts
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  server/src/auth.ts
- fp:24dad0471c27181b4a0f84fdd919edc875535a7b46b0e773973030d7b777b4d7  server/src/main.ts
- fp:90a98286238624ed2b69520cd972ef018f7d635b45e01dfe49298355fce2c0ed  server/src/mcp.ts
- fp:7da8e8ac29250c35c193726fc0755651f57178bf0b9d3f472a04e5bdf49b52a7  server/src/oauth-adapter.ts
- fp:9be5ae79620d2d400a756a2d02ee0483048c987abab28f4706df331a89d7ec8e  server/src/oauth-consent.ts
- fp:34a6df960b32ffd788929588403985edad0c6aedf81ff6108d2be41e4c37ba81  server/src/oauth-interaction.ts
- fp:9e6bf5cf11c1711757747e9254569cf939273b75f037708ccf0a7576d4149b9f  server/src/oauth-provider.ts
- fp:8ba18d4a00b00ba5edee3fe918ebf967bce25bd78cdaf3a9c5eec9932c399803  server/src/oauth-resource.ts
- fp:568ba98cc7b16f454be3a3c00e53824f8d737d342dd04bcb67956cc7e882d29a  server/src/oauth-return.ts

## Geprüfte Dateien

- sha256:7859ad14940845147dbb11edbe1bec2b235dd984bdadf16b9cf20551f5bc529f  server/src/accounts.ts
- sha256:1d7b80e692f464b1bbae9da1c57992a4168768ee2501818bf3eb2e1380b36f44  server/src/apple-client.ts
- sha256:5f65599dca389d95c2e497abf2d1b957239c4479941e52d58ef12dededb657d7  server/src/apple-jwks.ts
- sha256:04bd05f3915d7b055aa06b1710bdbaf2e083ac394340a6f4233e8b3b63b3ec0e  server/src/apple-vault.ts
- sha256:5883f73ccbc1dbb3e5d4cab0d475b51037a17dbf2cc2a79256453e5d77b3b1a7  server/src/apple.ts
- sha256:b36ce99cc8f92965a88b75bafe862b5f287f6134a04b6b50a2c4602ad7dd22ee  server/src/auth.ts
- sha256:caf04dd72327c4c6b53ba44306503221e1f605b02a2d1035eff8c5b20bd11f2a  server/src/main.ts
- sha256:3abf6a404f107594c290990e0b2320734d34a5c1e28f0c0fa694c69fa61d23ff  server/src/mcp.ts
- sha256:d7e1f44f51388f98d0538d91cfb4e05ea3d3789fd7f9cb947f80e858e063714f  server/src/oauth-adapter.ts
- sha256:0d32e100bfb7a1b7301179cd04de81c54dd51744b21695ad6a0b14e342ddfc74  server/src/oauth-consent.ts
- sha256:07691c8eb0b868db5d3c42a12a2ec33b4fb2122f81ccf7c86f8b87a35449dd50  server/src/oauth-interaction.ts
- sha256:4acca21ff56b0f303215554a6b666e69bd7706896a619ced9c2758f6af994b07  server/src/oauth-provider.ts
- sha256:24a2f37e648f87e353c145a14bdd5b4c74bd16868a3926b2764d4dc419730228  server/src/oauth-resource.ts
- sha256:72b52fe673c436aec79d3058ba2108aff6d3ac3ddd5c1bec462996c82510b10c  server/src/oauth-return.ts

## Prüfbasis

- base: d481db10586c2404347230e13a1eac1c32f09fa6
- blob:db50b45e962160645b09966bfc29bad49d7f27c8  server/src/accounts.ts
- blob:32ecc05c72fcab7a31b91a068ff7e603046a54a9  server/src/apple-client.ts
- blob:779d15e35beb312942539fef17e3d38e154cf45a  server/src/apple-jwks.ts
- blob:2f27e264b285ca9da681090e610c4d6128c63826  server/src/apple-vault.ts
- blob:8f1ec55d46ef55224c630ddecfd5469413dbdd92  server/src/apple.ts
- blob:a4fe97d6bc23056fa30368658dfaf8056045c91c  server/src/auth.ts
- blob:201873269a6ac5c44fe8e1155e675d5ed484a590  server/src/main.ts
- blob:89dfc50e34c98dfa4f11cb1131a8055063271b0c  server/src/mcp.ts
- blob:3a868b8cb1956105a2286e8899c5e36061f9c5a2  server/src/oauth-adapter.ts
- blob:d8daaca25bd6d18572bb4a65283bee167e802487  server/src/oauth-consent.ts
- blob:1897b50845df6914f3ba655c65607c2ae0ccb32b  server/src/oauth-interaction.ts
- blob:d634224233d283003fae689b60ffd43a25eb5928  server/src/oauth-provider.ts
- blob:14a3db5012c31eec41825771e26c4d4d9e854e04  server/src/oauth-resource.ts
- blob:1700be5499a1358043051d32b5eb8f6d4f02d07b  server/src/oauth-return.ts
- fp:962b531b466f44c28a7aae619285acd7f9043b67e344a4a25086b9a8204c1c36  server/src/accounts.ts
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  server/src/apple-client.ts
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  server/src/apple-jwks.ts
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  server/src/apple-vault.ts
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  server/src/apple.ts
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  server/src/auth.ts
- fp:113723d244a8287aca63790bbab30e6c24a5c1d3b9ad2489bef278c42e5af39b  server/src/main.ts
- fp:90a98286238624ed2b69520cd972ef018f7d635b45e01dfe49298355fce2c0ed  server/src/mcp.ts
- fp:7da8e8ac29250c35c193726fc0755651f57178bf0b9d3f472a04e5bdf49b52a7  server/src/oauth-adapter.ts
- fp:9be5ae79620d2d400a756a2d02ee0483048c987abab28f4706df331a89d7ec8e  server/src/oauth-consent.ts
- fp:34a6df960b32ffd788929588403985edad0c6aedf81ff6108d2be41e4c37ba81  server/src/oauth-interaction.ts
- fp:9e6bf5cf11c1711757747e9254569cf939273b75f037708ccf0a7576d4149b9f  server/src/oauth-provider.ts
- fp:8ba18d4a00b00ba5edee3fe918ebf967bce25bd78cdaf3a9c5eec9932c399803  server/src/oauth-resource.ts
- fp:568ba98cc7b16f454be3a3c00e53824f8d737d342dd04bcb67956cc7e882d29a  server/src/oauth-return.ts
