# Prüfliste: Anmeldung von Claude am Dienst (Issue #284, Epic #279, Schritt D4)

Übernommen aus dem Healthy-Habits-Dienst (`DOCS/claude-anmeldung-pruefliste.md` in `henemm/Meditationstimer` @ d3888a1, dort aus
Loose Ends): 30 Eigenheiten, an denen die Verbindung von claude.ai mit einem eigenen Dienst scheitern kann. Jede Zeile nennt, wie sie
in diesem Repo gesichert ist: durch einen Test (Datei unter `server/test/` und Testname), durch einen Betriebsschritt für die
Inbetriebnahme B2 (#296), hier „Betrieb (B2)“, oder durch einen Vermerk (Nr. 30).

Die Tests laufen im Prozess gegen ein Schein-Apple und ein Schein-claude.ai; nichts davon ist gegen die echten Gegenstellen geprüft.
Die Zeilen mit „Betrieb (B2)“ sind zugleich die Arbeitsliste für #296. `server/test/pruefliste.test.ts` hält diese Datei an den Tests
fest: jede genannte Testdatei muss es geben, jeder genannte Testname muss dort vorkommen.

Spec: `docs/specs/services/claude-dienst-anmeldung.md`. Vertrag: `docs/vertrag/claude-verbindung.md`.

| Nr | Eigenheit | Hier gesichert |
|---|---|---|
| 1 | Der Verbinden-Knopf erscheint nur, wenn `/mcp` ohne Token mit 401 und `WWW-Authenticate` samt `resource_metadata` antwortet | Test: `oauth-resource.test.ts` › „oauth-resource: mcp ohne token 401“ › „oauth-resource: ablehnungstabelle“; `main-doors.test.ts` › „Türen im Betrieb: Prozess nach Migration -> /mcp (POST, GET) und /app/ping ohne Anmeldung 401“ |
| 2 | CIMD nutzt claude.ai nur bei `client_id_metadata_document_supported: true` und der Anmeldeart `none` | Test: `oauth-provider.test.ts` › „oauth-provider: metadaten unter beiden pfaden“ |
| 3 | `code_challenge_methods_supported` ist genau `["S256"]`, PKCE ist Pflicht | Test: `oauth-provider.test.ts` › „oauth-provider: metadaten unter beiden pfaden“ › „oauth-provider: ohne pkce abgelehnt“ |
| 4 | Rücksprung ist `https://claude.ai/api/mcp/auth_callback`, ein fremder wird abgelehnt | Test: `oauth-provider.test.ts` › „oauth-provider: cimd und resource streng“; `anmeldung.test.ts` › „ende zu ende: dasselbe konto ueber app und web, claude liefert, app holt ab“; für ChatGPT (fester Rücksprung `https://chatgpt.com/connector_platform_oauth_redirect`, #375): `anmeldung-chatgpt.test.ts` › „chatgpt: fremder ruecksprung und kreuz mit claude“ |
| 5 | Die `client_id` ist die CIMD-Adresse von claude.ai; abgerufen wird nur `https` auf dem Host `claude.ai` | Test: `oauth-provider.test.ts` › „oauth-provider: cimd und resource streng“; `anmeldung.test.ts` › „ende zu ende: dasselbe konto ueber app und web, claude liefert, app holt ab“; ChatGPT steht fest in der Liste (`https://chatgpt.com/oauth/client.json`, nichts wird abgerufen, #375): `anmeldung-chatgpt.test.ts` › „chatgpt: andere adressen werden nicht abgerufen“. Betrieb (B2): die genaue CIMD-Adresse, die claude.ai heute sendet, und ob ein Rücksprung unter `claude.com` kommt, am echten Lauf prüfen. Beleg (B2, 2026-12-07): nginx-Protokoll des Verbindens: `client_id` = `https://claude.ai/oauth/mcp-oauth-client-metadata`, Rücksprung `https://claude.ai/api/mcp/auth_callback` (kein `claude.com`); Token 200, danach `/mcp` 200 |
| 6 | `/oauth/token` nimmt `application/x-www-form-urlencoded`; das Refresh-Token rotiert, das alte ergibt `invalid_grant` | Test: `oauth-provider.test.ts` › „oauth-provider: refresh rotiert, altes invalid_grant“ › „oauth-provider: code nur einmal“ |
| 7 | claude.ai nimmt nur den ersten Eintrag von `authorization_servers`; der Aussteller ist der Ursprung von `PUBLIC_URL` | Test: `oauth-resource.test.ts` › „oauth-resource: metadaten dokument“; `oauth-provider.test.ts` › „oauth-provider: metadaten unter beiden pfaden“ |
| 8 | `resource` ist die in Claude eingetragene Adresse; es gibt genau eine Ressource, jede andere ist `invalid_target` | Test: `oauth-resource.test.ts` › „oauth-resource: ressource folgt public url“; `oauth-provider.test.ts` › „oauth-provider: cimd und resource streng“. Betrieb (B2): `PUBLIC_URL` gleich der in Claude eingetragenen Adresse, nginx reicht `/mcp` durch. Beleg (B2, 2026-12-07): `PUBLIC_URL` = `https://restock.henemm.com`; Konnektor-Adresse `https://restock.henemm.com/mcp`; `resource` in `/oauth/auth` = `https://restock.henemm.com/mcp`; `/.well-known/oauth-protected-resource/mcp` nennt dieselbe Ressource |
| 9 | `offline_access` wird gewährt, sonst gibt es kein Refresh-Token | Test: `anmeldung.test.ts` › „ende zu ende: dasselbe konto ueber app und web, claude liefert, app holt ab“; `oauth-return.test.ts` › „zustimmung: zulassen erteilt das recht und fuehrt mit code zu claude zurueck“ |
| 10 | claude.ai hält die Discovery-Dokumente etwa 5 Minuten im Cache | Betrieb (B2): nach jeder Änderung an Metadaten oder Adresse 5 Minuten warten, bevor neu verbunden wird. Beleg (B2, 2026-12-07): beim ersten Verbinden keine Änderung an Metadaten nötig; Regel im Runbook von henemm-infra (5 Minuten warten) bleibt |
| 11 | MCP-Revisionen 2025-03-26, 2025-06-18 und 2025-11-25, Beginn mit `initialize` | Test: `anmeldung-rand.test.ts` › „mcp revisionen: initialize wird in allen drei Revisionen beantwortet“. Ob claude.ai schon 2026-07-28 spricht, ist unbelegt (Folge-Issue). Betrieb (B2): am echten Lauf ablesen, welche Revision claude.ai sendet. Beleg (B2, 2026-12-07): Mitschnitt der Kopfzeilen zwischen nginx und Dienst: claude.ai sendet `Mcp-Protocol-Version: 2026-07-28` (57 von 57 Anfragen), der Dienst antwortet 200/202; Anpassung an diese Revision bleibt #315 |
| 12 | Die Zustimmungsseite nennt den Host der `client_id`, nie den selbst gewählten `client_name` | Test: `oauth-return.test.ts` › „zustimmung: nennt den host der client_id, nie den selbst gewaehlten client_name“ › „zustimmung: die seite nennt den client, sagt was geht und was nicht, und hat die schutzkoepfe“ |
| 13 | Claude Code mit Loopback-Rücksprung scheitert (bekannt, nicht unterstützt) | Test: `anmeldung-rand.test.ts` › „claude code: loopback-ruecksprung mit port wird abgelehnt, ohne weiterleitung“ |
| 14 | claude.ai ruft aus dem Netz 160.79.104.0/21 ab, nur über IPv4 | Betrieb (B2): Firewall und Ratenbegrenzung lassen das Netz durch; unter der öffentlichen Adresse liegt eine IPv4-Adresse. Beleg (B2, 2026-12-07): A-Eintrag 178.104.143.19, kein AAAA; ufw erlaubt Nginx Full; Abrufe aus 160.79.106.0/24 im Zugriffsprotokoll mit 200 |
| 15 | fail2ban kann den Connector abschalten | Betrieb (B2): Sperrregeln nehmen 160.79.104.0/21 aus; nach dem Einrichten prüfen. Beleg (B2, 2026-12-07): `fail2ban-client get nginx-limit-req ignoreip` enthält 160.79.104.0/21 |
| 16 | Keine WAF und keine Weiterleitung vor `/.well-known/*` | Test: `oauth-resource.test.ts` › „oauth-resource: metadaten dokument“. Betrieb (B2): nginx reicht die Pfade direkt durch. Beleg (B2, 2026-12-07): eigene `location = /.well-known/oauth-protected-resource/mcp` und `/.well-known/oauth-authorization-server`, beide 200 ohne Weiterleitung |
| 17 | `provider.proxy = true`; nginx setzt `Host` und `X-Forwarded-Proto` | Test: `anmeldung-rand.test.ts` › „proxy: x-forwarded-proto bestimmt das secure-cookie, der aussteller bleibt der konfigurierte origin“. Betrieb (B2): die zwei `proxy_set_header`. Beleg (B2, 2026-12-07): `proxy_set_header Host` und `X-Forwarded-Proto` in jeder Dienst-`location` der nginx-Site restock.henemm.com |
| 18 | `/mcp` streamt (SSE): `proxy_buffering off`, HTTP 1.1, Lesezeit 3600 | Betrieb (B2): genau diese nginx-Einstellungen für `= /mcp`. Beleg (B2, 2026-12-07): `location = /mcp` mit `proxy_http_version 1.1`, `proxy_buffering off`, `proxy_read_timeout 3600s` |
| 19 | Die User-Agents im nginx-Protokoll zeigen, wer ruft | Betrieb (B2): Zugriffsprotokoll mit User-Agent; ein vereinzeltes 400 auf der Interaktion ist kein Fehler (Nr. 29). Beleg (B2, 2026-12-07): Zugriffsprotokoll im Format `combined`; User-Agents `Claude-User` (MCP) und `python-httpx` (Token, Discovery) sichtbar |
| 20 | `devInteractions` aus; `getResourceServerInfo` ersetzt die Standardregeln der Bibliothek | Test: `oauth-provider.test.ts` › „oauth-provider: dev interactions aus“ › „oauth-provider: cimd und resource streng“ |
| 21 | Die Pfade des Ausstellers zweigen ab, bevor der Körper gepuffert wird | Test: `oauth-provider.test.ts` › „oauth-provider: vor bridge und im fehlerfenster“; `oauth-resource.test.ts` › „oauth-resource: nicht ueberschreibbar“ |
| 22 | `id_token_signed_response_alg: ES256` (für die Vorgabe RS256 gibt es keinen Schlüssel) | Test: `anmeldung-rand.test.ts` › „es256: der aussteller kennt nur ES256 und claudes dokument ohne angabe wird angenommen“; `oauth-provider.test.ts` › „oauth-provider: schluessel aus der umgebung“ |
| 23 | Die `uid` im Pfad wird gegen das Interaktions-Cookie geprüft | Test: `oauth-interaction.test.ts` › „hinweg: ohne passendes cookie feste 400“; `oauth-return.test.ts` › „finish: ohne cookie und mit fremdem cookie 400 und ticket bleibt“ › „finish: ticket einer anderen interaktion 400 und ticket bleibt“ › „zustimmung: fremder oder fehlender origin, get, fremder cookie und fremde uid ergeben nichts“ |
| 24 | Fehlerobjekte nie loggen, nur feste Ereignisnamen | Test: `oauth-provider.test.ts` › „oauth-provider: nichts im log, auch nicht beim fk fehler“; `oauth-return.test.ts` › „rueckweg: protokoll nur feste ereignisse ohne werte“ › „finish: protokoll nur feste ereignisse ohne werte“ |
| 25 | `SameSite=Lax` trägt kein `form_post`: Zustand in der Datenbank, Ticket, 303 auf `finish` | Test: `oauth-interaction.test.ts` › „hinweg: zustand gehasht, mit ablauf, einmal einlösbar“; `oauth-return.test.ts` › „rueckweg: erfolg ergibt 303 auf finish mit ticket und legt konto an“ › „rueckweg: ticket gehasht, gebunden, 60 sekunden, einmalig“; `anmeldung.test.ts` › „ende zu ende: dasselbe konto ueber app und web, claude liefert, app holt ab“ |
| 26 | Die Einlösung des Web-Codes bei Apple verlangt `redirect_uri` | Test: `apple-client.test.ts` › „redeem: redirect_uri nur mit option, leer wirft“ › „redeem: app-formular bytegleich ohne redirect_uri“ (schon in D2); `oauth-return.test.ts` › „rueckweg: erfolg ergibt 303 auf finish mit ticket und legt konto an“ |
| 27 | Die Services ID (Web) ist nicht die App-ID | Test: `apple.test.ts` › „config: web-id gleich app-id oder mit komma wirft“ › „auth: web-token am app-weg abgelehnt“ › „verify: app-token mit web-audiences abgelehnt, Standard unverändert“ (schon in D2). Betrieb (B2): im Apple-Portal eine Services ID mit verifizierter Domain und der Rückweg-Adresse `<PUBLIC_URL>/oauth/apple/return` anlegen und als `APPLE_WEB_CLIENT_ID` eintragen. Beleg (B2, 2026-12-07): Services ID `com.johannesemmrich.Restock.claude` mit Domain und Rückweg angelegt, als `APPLE_WEB_CLIENT_ID` eingetragen; Web-Anmeldung über appleid.apple.com → `POST /oauth/apple/return` 303 → Konnektor verbunden |
| 28 | `referrer-policy: same-origin`, keine `form-action` in der CSP | Test: `oauth-return.test.ts` › „zustimmung: die seite nennt den client, sagt was geht und was nicht, und hat die schutzkoepfe“ |
| 29 | Safari und Link-Vorschau rufen die Interaktion ohne Cookie ein zweites Mal auf: 400 ohne Folgen | Test: `oauth-interaction.test.ts` › „hinweg: ohne passendes cookie feste 400“; `oauth-return.test.ts` › „finish: ohne cookie und mit fremdem cookie 400 und ticket bleibt“. Betrieb (B2): ein vereinzeltes 400 nicht als Fehler deuten. Beleg (B2, 2026-12-07): beim Verbinden ein 400 auf `/oauth/interaction/…` durch Link-Vorschau (facebookexternalhit), ohne Folgen: Verbindung kam zustande |
| 30 | Zeitfenster „erstes Konto“ ohne Liste | Entfällt (E6): die Tür ist hier Pflicht, ohne `ALLOWED_APPLE_SUBS` startet der Dienst nicht; offen für alle ist sie nur ausdrücklich mit `*` und Tagesgrenze (#299). Gegentests: `config.test.ts` › „AC-5: als Prozess ohne ALLOWED_APPLE_SUBS endet der Dienst mit Exit 1 und nennt nur den Namen“; `konto.test.ts` › „AC-5: start() ohne Tür wirft, bevor ein Port geöffnet wird“; `anmeldung.test.ts` › „tuer web: fremdes konto wird abgewiesen, nichts gespeichert“ |

## Vier Zusagen neben der Tabelle

Die Vorlage führt unter ihrer Tabelle vier Zusagen; hier sind sie so gesichert:

- **Tür über die App:** `anmeldung.test.ts` › „tuer app: fremdes konto wird abgewiesen, nichts gespeichert“
- **Tür über das Web:** `anmeldung.test.ts` › „tuer web: fremdes konto wird abgewiesen, nichts gespeichert“
- **Ein Konto für App und Claude:** `anmeldung.test.ts` › „ende zu ende: dasselbe konto ueber app und web, claude liefert, app holt ab“; `anmeldung-kreuz.test.ts` › „kreuz: gueltige app-sitzung an /mcp -> 401 mit www-authenticate“ › „kreuz: claude-access- und refresh-token an den app-tueren -> 401“
- **Verbindung trennen:** `anmeldung.test.ts` › „verbindung trennen: alles des kontos weg, 401 fuer sitzung und claude-token, anderes konto unberuehrt“

`PUBLIC_URL` ist Pflicht (D1): `config.test.ts`.

## Hinweise zu einzelnen Testnamen

- Der Test „ende zu ende: … claude liefert, app holt ab“ trägt den Namen der Vorlage. In D4 gibt es weder Liefern noch Abholen: er
  endet mit `initialize` an `/mcp` und `GET /app/ping` (Werkzeuge folgen in D5, #285).
- Der Kreuz-Test „… an den app-tueren -> 401“ prüft an `/app/ping` und `/auth/delete` 401. `/auth/logout` antwortet seit D2 auf jedes
  Token mit 204; dort prüft der Test 204 ohne Wirkung (das Claude-Token bleibt gültig, keine Sitzung endet).

## Für B2 (#296) in einem Zug

Die Betriebsschritte der Tabelle: Nr. 5 (CIMD-Adresse, `claude.com`), 8 (`PUBLIC_URL`, nginx `/mcp`), 10 (Cache), 11 (Revision), 14
(Netz, IPv4), 15 (fail2ban), 16 (`/.well-known/*` direkt), 17 (`proxy_set_header`), 18 (SSE), 19 (Zugriffsprotokoll), 27 (Services ID),
29 (vereinzeltes 400). Dazu die Schlüssel `OAUTH_COOKIE_KEYS` und `OAUTH_SIGNING_JWK` (beide oder keiner) und `APPLE_WEB_CLIENT_ID`.
