---
entity_id: claude-dienst-anmeldung
type: feature
created: 2026-12-06
updated: 2026-12-06
status: draft
workflow: feat-284-dienst-claude-anmeldung
tags: [feature, server, node, postgres, oauth, mcp, claude-verbindung]
---

# Claude-Verbindung: Anmeldung von Claude (OAuth, Zustimmungsseite, Prüfliste), Schritt D4 (Issue #284, Epic #279)

## Approval

- [ ] Approved

Offenlegung für die Freigabe:

1. **Rein technischer Schritt im Dienst (`server/`), kein App-Code, keine Produktfrage.** Die Acceptance Criteria des Issues sind hier
   geschärft, nicht gestrichen (Abgleich im Abschnitt „Abgleich mit dem Issue“).
2. **Übernahme, keine Neuentwicklung.** Sechs Dateien des Ausstellers, ihre Tests und die Prüfliste kommen aus dem Healthy-Habits-Dienst
   (`henemm/Meditationstimer` @ d3888a1, dort aus `henemm/loose-ends` @ 24a6da6), im Betrieb erprobt. Die Abweichungen sind wenige und
   je Datei benannt.
3. **Entscheidungen E1 bis E6 sind getroffen** (Analyse in `docs/context/feat-284-dienst-claude-anmeldung.md`) und hier übernommen:
   E1 `/mcp` ohne Werkzeuge; E2 `oidc-provider` bleibt bei 9.13.3; E3 Migration `003_oauth.sql`, später umbenennbar; E4 die festen
   Wächter-Listen werden bewusst erweitert; E5 Vorlage-Tests gemischt übernommen; E6 Prüfliste Nr. 30 entfällt mit Vermerk.
4. **Alternative (verworfen):** `oidc-provider` 9.16.0 mit CIMD Draft -03 und MCP-Revision 2026-07-28 gleich mitnehmen. Fehler wären
   dann nicht von Übernahmefehlern zu trennen; das wird ein Folge-Issue für beide Dienste.
5. **Größe, ehrlich:** rund 750 Zeilen Dienst-Code (Übernahme), rund 25 Zeilen `mcp.ts`, rund 3 700 Zeilen Tests. Kein App-Code; die
   ±250-Zeilen-Grenze gilt für App-Code und ist hier nicht berührt. Mehr als fünf Dateien, weil es eine Übernahme ist.
6. **Nichts gegen echtes Apple oder echtes claude.ai geprüft.** Alles läuft im Prozess gegen Schein-Apple und Schein-claude.ai; die
   echte Anmeldung ist B2 (#296).
7. **Basis:** Zweig von `feat/282-dienst-konto` (PR #309, D2). Einreichen erst nach dessen Übernahme; Reihenfolge mit #283 siehe Risiken.

## Purpose

claude.ai kann den Konnektor des Dienstes verbinden. Der Dienst ist dafür OAuth-2.1-Aussteller und zugleich geschützte Ressource
(`/mcp`): Claude holt die Metadaten, schickt den Nutzer zur Anmeldung mit Apple im Browser, der Nutzer sieht eine Zustimmungsseite,
Claude bekommt ein Zugriffs- und ein Auffrischungs-Token. Die Apple-Kennung ist dieselbe wie bei der App-Anmeldung (D2), also dasselbe
Konto; wer nicht auf der Tür-Liste steht, bekommt kein Token. Hinter `/mcp` liegt in diesem Schritt nur ein Handler ohne Werkzeuge
(Werkzeuge: D5, #285), damit ein ausgestelltes Token an der echten Tür geprüft werden kann.

## Source

- **Neu (Übernahme):** `server/src/oauth-adapter.ts`, `oauth-consent.ts`, `oauth-interaction.ts`, `oauth-provider.ts`,
  `oauth-resource.ts`, `oauth-return.ts`; `server/migrations/003_oauth.sql`
- **Neu (eigen):** `server/src/mcp.ts`, `docs/claude-anmeldung-pruefliste.md`
- **Erweitert:** `server/src/main.ts`, `server/src/accounts.ts` (`deleteAccount`), `server/package.json`, `package-lock.json`,
  `docs/vertrag/claude-verbindung.md`, `CLAUDE.md`
- **Identifier:** Wege des Ausstellers `/oauth/*` und zwei Discovery-Dokumente, `GET /.well-known/oauth-protected-resource/mcp`,
  `/mcp`; Umgebung `OAUTH_COOKIE_KEYS`, `OAUTH_SIGNING_JWK`; Tabelle `oauth_records`

## Dependencies

| Entity | Type | Purpose |
|--------|------|---------|
| D1 (#281), D2 (#282, PR #309) | Basis | Routentabelle `ROUTES`, `PUBLIC_URL` Pflicht, Konto, Sitzung, Tür (`ALLOWED_APPLE_SUBS`), Apple-Client mit `authorizeUrl`, `appleReturnUrl`, `redeemCode` mit `redirectUri`, Tresor für Refresh-Token |
| Healthy Habits @ d3888a1 | Vorlage | Dateien und Tests siehe Scope; jede Datei nennt in Zeile 1 Herkunft und Anpassung |
| `oidc-provider` 9.13.3 | npm, Laufzeit, exakt | Aussteller (Koa-Anwendung, CIMD, PKCE, opake Token) |
| `@modelcontextprotocol/server` 2.4.0 | npm, Laufzeit, exakt | `requireBearerAuth`, `OAuthError`, `getOAuthProtectedResourceMetadataUrl`, `createMcpHandler`, `McpServer` |
| `@types/oidc-provider` 9.13.1, `@modelcontextprotocol/client` 2.4.0 | npm, Entwicklung, exakt | Typen; Client für die Tests von `initialize` |
| `zod` 4.6.7 | npm | **offen:** die Vorlage führt es, weil ihre Werkzeuge es brauchen; ob `@modelcontextprotocol/server` es als Peer verlangt und ob `mcp.ts` ohne Werkzeuge es braucht, klärt der erste `npm install`. Wird es gebraucht, dann exakt 4.6.7, sonst nicht aufnehmen |
| Client A1 (`SmartCart/Claude/`) | Gegenstück | nicht berührt; die App nutzt weiter nur die drei `/auth/*`-Wege |
| claude.ai, Apple | Gegenstellen | nur als Schein-Gegenstelle im Test; echt in B2 (#296) |

## Scope

### Nicht-Scope

- MCP-Werkzeuge und ihr Inhalt (Abschrift lesen, Aufträge schreiben): D5 (#285), D6.
- Echte Gegenstellen (Apple-Portal mit Services-ID, claude.ai-Verbindung, nginx, Firewall, Zertifikate, Deploy): B2 (#296).
- Aktualisierung des Ausstellers (`oidc-provider` 9.16.0, CIMD Draft -03, `offline_access`-Regel, MCP-Revision 2026-07-28 zustandslos,
  `iss` nach RFC 9207): ein Folge-Issue für beide Dienste.
- Tür je Anfrage (gestrichene Kennung sperrt bestehende Token sofort): in #310 verworfen, dort stattdessen die Sperre eines einzelnen
  Kontos (`claude-dienst-kontosperre.md`).
- Offene Tür mit Tagesgrenze (Öffnung, F1), Claude Code mit Loopback-Rücksprung (bekannt nicht unterstützt, Prüfliste Nr. 13).
- Swift-Code, App-Oberfläche, Eintrag echter Schlüssel.

### Affected Files

| File | Change Type | Description |
|------|-------------|-------------|
| `server/src/oauth-adapter.ts` | CREATE | Speicher des Ausstellers auf `oauth_records`, Kennungen nur als SHA-256; wortgleich, Herkunftszeile |
| `server/src/oauth-provider.ts` | CREATE | Aussteller; Scope `restock` statt `habits`; Umgebungsnamen als Literalzugriff (`env.OAUTH_COOKIE_KEYS`, `env.OAUTH_SIGNING_JWK`) statt `env[KONSTANTE]` |
| `server/src/oauth-resource.ts` | CREATE | Ressourcen-Metadaten, `bearerGate`, `rejectAll`; ohne `publicUrlFromEnv` (gibt es in `config.ts`) |
| `server/src/oauth-interaction.ts` | CREATE | Hinweg zu Apple, `finish`, Zustimmungs-Antworten; keine fachliche Anpassung |
| `server/src/oauth-return.ts` | CREATE | Rückweg (`form_post`), Ticket; `allowedSubs` ist hier Pflicht (Typ `ReadonlySet<string>`, nicht optional) |
| `server/src/oauth-consent.ts` | CREATE | Zustimmungsseite; Seitentext für Restock (Titel, Rechte, Nicht-Rechte), Recht `restock` |
| `server/src/mcp.ts` | CREATE | `createMcpHandler(() => new McpServer({ name: "restock", version: "1" }))`, keine Werkzeuge; rund 25 Zeilen mit Kommentar |
| `server/migrations/003_oauth.sql` | CREATE | Tabelle `oauth_records` mit vier Indizes, wortgleich zum Teil der Vorlage |
| `server/src/main.ts` | MODIFY | `StartOptions.oauth`, `isIssuerPath` vor `bridge()`, `mountIssuer`, `interactionFor`, `returnFor`, `mcpRoute`, `bearerGate`, Schlüssel aus der Umgebung mit Exit 1, `ROUTES` + `/mcp` + Metadatenpfad, `RouteDeps` nur additiv, Kopfkommentar |
| `server/src/accounts.ts` | MODIFY | `deleteAccount` löscht eine Anweisung mehr: OAuth-Zeilen, die nur über `grant_id` am Konto hängen |
| `server/package.json`, `server/package-lock.json` | MODIFY | Abhängigkeiten exakt, siehe Dependencies |
| `server/test/oauth-adapter.test.ts`, `oauth-provider.test.ts`, `oauth-resource.test.ts`, `oauth-interaction.test.ts`, `oauth-return.test.ts` | CREATE | Übernahme, Umbauten nach E5 |
| `server/test/anmeldung.test.ts`, `anmeldung-kreuz.test.ts`, `anmeldung-rand.test.ts`, `main-doors.test.ts` | CREATE | Übernahme, Umbauten nach E5 |
| `server/test/fixtures.ts`, `testmodus.test.ts`, `konto.test.ts` | MODIFY | `OWN_TABLES` + `oauth_records` samt Füllung; Wächter-Listen nach E4; Löschtest deckt die neue Tabelle |
| `.github/workflows/server.yml`, `server/scripts/dev-up.sh` | CHECK/MODIFY (klein) | Image-Prüfung kennt die neuen Abhängigkeiten; `dev-up.sh` entfernt die zwei OAuth-Namen schon (`unset`), bleibt unverändert, wenn die Prüfung das bestätigt |
| `docs/claude-anmeldung-pruefliste.md` | CREATE | 30 Zeilen, Zuordnung siehe unten |
| `docs/vertrag/claude-verbindung.md`, `CLAUDE.md` | MODIFY | Wege der Anmeldung, Absatz D4 |

### Estimated Changes

Rund 30 Dateien (davon 4 große Testdateien): +750 Zeilen Dienst-Code, +25 Zeilen `mcp.ts`, +3 700 Zeilen Tests, rund +100 Zeilen
Doku; Änderungen an bestehenden Dateien klein (`main.ts` rund +80, `accounts.ts` +4). Kein Swift-Code.

## Implementation Details

### Aufbau

Aussteller-Pfade (`/oauth/…` und die zwei Discovery-Dokumente) zweigen in `http.createServer` **vor** `bridge()` ab: die Bibliothek
liest den Körper selbst (Prüfliste Nr. 21). Alle anderen Pfade gehen wie bisher durch `dispatch` und die Routentabelle `ROUTES`; `/mcp`
und der Metadatenpfad der Ressource kommen als Einträge dazu, die Aussteller-Pfade stehen nicht in `ROUTES`. `RouteDeps` bekommt nur
zusätzliche Felder (Aussteller, Prüfer, MCP-Handler), nichts fällt weg, damit #283 additiv daneben ändern kann.

Der Aussteller ist die Ursprungsadresse von `PUBLIC_URL` (= `authorization_servers[0]`); `provider.proxy = true`, weil TLS am nginx
endet. Die eine Ressource ist `<PUBLIC_URL>/mcp`, Scope `restock`, opake Token (Zugriff 1 h, Refresh 30 Tage, Code 60 s,
Interaktion 600 s, Grant 30 Tage, seit #393 ab der letzten Erneuerung statt fest ab Zustimmung, Sitzung 14 Tage, seit #393 ohne
Einfluss auf die Token, siehe `claude-dienst-verbindungsdauer.md`), `clientAuthMethods: ["none"]`, PKCE Pflicht, Refresh-Token rotieren,
`devInteractions`, `userinfo` und `rpInitiatedLogout` aus, CIMD an mit `allowFetch` nur für `https` auf dem Host `claude.ai`.

### HTTP-Wege

Pfade aus `oauth-provider.ts` (`ROUTES` der Bibliothek) und `main.ts` der Vorlage abgelesen. Alle Antworten ohne Körper tragen keinen
Hinweis, welche Prüfung fehlschlug.

| Weg | Methode | Antworten | Anmerkung |
|-----|---------|-----------|-----------|
| `/.well-known/oauth-authorization-server`, `/.well-known/openid-configuration` | GET | 200 JSON; ohne Schlüssel oder vor Migration 503 ohne Körper | `issuer` = Ursprung von `PUBLIC_URL`; `code_challenge_methods_supported` genau `["S256"]`; `client_id_metadata_document_supported: true`; `token_endpoint_auth_methods_supported` genau `["none"]`; keine `userinfo_endpoint`, kein `end_session_endpoint`; ohne `offline_access` in den Scopes der Ressource |
| `/oauth/auth` | GET | 303 zur Interaktion bzw. `invalid_request`/`invalid_target`/`invalid_client`-Fehlerseite (fester Text mit Fehlercode) | Pflicht: `code_challenge` (S256), `resource` = `<PUBLIC_URL>/mcp` (fehlt es, gilt die Vorgabe; jede andere Angabe `invalid_target`), `redirect_uri` genau `https://claude.ai/api/mcp/auth_callback`; `client_id` ist eine `https`-Adresse auf `claude.ai` (CIMD), jede andere wird nicht abgerufen und abgelehnt; seit #375 zusätzlich ChatGPT als fest eingetragener Client (`https://chatgpt.com/oauth/client.json`, Rücksprung `https://chatgpt.com/connector_platform_oauth_redirect`, ohne Abruf), siehe `claude-dienst-ki-liste.md` |
| `/oauth/token` | POST (`application/x-www-form-urlencoded`) | 200 JSON mit `access_token`, `refresh_token`, `expires_in`; sonst 400 `invalid_grant`/`invalid_request`/`invalid_target` | Code einmal einlösbar; Refresh rotiert, das alte Token danach `invalid_grant` |
| `/oauth/token/revocation` | POST | wie Bibliothek (200 bzw. 400/401) | bleibt an |
| `/oauth/jwks` | GET | 200 JSON, nur der öffentliche ES256-Schlüssel | Sinn: ID-Token-Signatur |
| `/oauth/me`, `/oauth/session/end` | beliebig | 404 | abgeschaltet |
| `/oauth/interaction/<uid>` | GET | 303 zu Apple (Prompt `login`) oder 200 Zustimmungsseite (Prompt `consent`); 400 fester Text ohne passendes Interaktions-Cookie; 501 ohne Apple-Web-Kennung; 405 bei anderer Methode (Zustimmungsseite) | Hinweg: Zustand und Nonce zufällig, unter dem Hash des Zustands in `oauth_records` (Modell `AppleLogin`) höchstens 600 s bzw. Restlaufzeit; Weiterleitung nie ohne gespeicherten Zustand; die `uid` im Pfad wird gegen das Cookie geprüft |
| `/oauth/apple/return` | POST (`application/x-www-form-urlencoded`, höchstens 16 KiB) | 303 auf `/oauth/interaction/<uid>/finish?ticket=…`; 400 fester Text; 405 mit `Allow: POST`; 413; 415 | Apples `form_post` trägt kein `SameSite=Lax`-Cookie: der Zustand liegt in der Datenbank. Feld `state` genau einmal, genau eines von `code` und `error`; Feld `user` wird nie gelesen. Ergebnis (Konto oder `access_denied`/`temporarily_unavailable`) als einmaliges Ticket (Modell `AppleTicket`, 60 s, nur Hash) |
| `/oauth/interaction/<uid>/finish` | GET | Weiterleitung der Bibliothek zurück zum Aussteller (Ergebnis `login` mit dem Konto oder Fehler); 400 fester Text; 405 mit `Allow: GET` | nur mit Cookie der Interaktion, Prompt `login` und einem gültigen Ticket dieser `uid`; ein falsches Ticket verbraucht nichts; Browser-Sitzung wird nicht gemerkt (`remember: false`) |
| `/oauth/interaction/<uid>/confirm`, `/abort` | POST | Weiterleitung zu Claudes Rücksprung (mit Code bzw. `access_denied`); 400; 405 mit `Allow: POST` | nur Prompt `consent`, nur mit Cookie und `Origin` = Ursprung von `PUBLIC_URL`; `confirm` gewährt genau die fehlenden Rechte (`restock`, `offline_access`) |
| `GET /.well-known/oauth-protected-resource/mcp` | GET (sonst 405 mit `Allow: GET`) | 200 JSON `{resource, authorization_servers: [Ursprung], bearer_methods_supported: ["header"]}`, keine Scopes | braucht keine Datenbank; direkt, ohne Weiterleitung |
| `/mcp` | POST, GET, DELETE (von `createMcpHandler`) | ohne gültiges Token 401 mit `WWW-Authenticate: Bearer … resource_metadata="<…/.well-known/oauth-protected-resource/mcp>"`, Körper `{"error":"invalid_token",…}` (nie ein MCP-Körper, nie 200 mit `isError`); Verifizierer wirft: 500 `server_error`; vor Migration 503; sonst die Antwort des Handlers | gültig nur: Token im Speicher, nicht abgelaufen, Zielgruppe genau `<PUBLIC_URL>/mcp`, Konto und Client vorhanden; App-Sitzungstoken sind hier ungültig, Claude-Token an den App-Wegen ebenso |
| alle Aussteller-Wege | – | ohne `OAUTH_COOKIE_KEYS` und `OAUTH_SIGNING_JWK` 503 ohne Körper; Metadatenpfad der Ressource und `/health` antworten trotzdem; `/mcp` bleibt 401 (alle Token abgelehnt) | |

Fehlerfenster: Antworten des Ausstellers zählen im `ErrorWindow` mit (außer dem festen 501 der Produkt-Interaktion). Log: nur feste
Ereignisnamen („oauth server error“, „oauth error“, „oauth interaction refused“, „oauth return refused“, „oauth return store
failed“, „oauth interaction store failed“, „account refused“), nie Token, Kennungen, Fehlertext oder Verbindungsdaten.

### Zustimmungsseite

Titel und Überschrift nennen den **Host der `client_id`** (nie den selbst gewählten `client_name`), gekürzt auf 60 Zeichen und
maskiert. Der Wortlaut folgt der Werkzeugliste und der Liste „Nicht vorgesehen“ des Vertrags (`docs/vertrag/claude-verbindung.md`,
Abschnitte „Werkzeuge für Claude“ und „Was das Gerät verlässt“) und verspricht nicht mehr als dieser. `<Host>` steht für den Host
der `client_id`:

- Seitentitel: „Restock“
- Überschrift: „`<Host>` möchte auf Restock zugreifen“
- Einleitung: „Wenn du zustimmst, kann `<Host>` in deinem Namen:“
- Punkt 1: „deine Einkaufslisten lesen: Läden, offene und in den letzten 7 Tagen erledigte Artikel, fällige Nachkäufe“
- Punkt 2: „Artikel auf deine Listen setzen und eigene Einträge wieder zurückziehen“
- Punkt 3: „Artikel abhaken, in einen anderen Laden verschieben und Menge, Einheit, Notiz oder „dringend“ ändern“
- Grau, Absatz 1: „Nicht möglich: Artikel löschen, die du oder andere eingetragen haben, Läden anlegen oder ändern, Namen und
  Kategorien ändern. Preise, Bons, Fotos, Kaufhistorie und die Namen der Mitglieder geteilter Läden kann `<Host>` nicht lesen.“
- Grau, Absatz 2: „Du kannst den Zugriff jederzeit in `<Host>` beenden. In den Einstellungen von Restock lässt sich die Verbindung
  trennen; dabei wird alles gelöscht, was der Dienst von dir hat.“
- Knöpfe: „Zulassen“ (hervorgehoben), „Ablehnen“

Aufbau, Farben (hell und dunkel) und Reihenfolge wie in der Vorlage. Der zweite Satz von Absatz 2 setzt den Einstellungsbereich
der App voraus, der mit A3 (#290) kommt; sein Name dort ist noch nicht festgelegt, deshalb nennt die Seite keinen Knopfnamen.
Kopfzeilen: `referrer-policy: same-origin`, kein `form-action`
in der CSP, `x-frame-options: DENY`, `cache-control: no-store`.

### Umgebung

| Variable | Pflicht | Verhalten |
|----------|---------|-----------|
| `OAUTH_COOKIE_KEYS` | zusammen mit `OAUTH_SIGNING_JWK` | kommagetrennt, jeder Schlüssel mindestens 32 Zeichen |
| `OAUTH_SIGNING_JWK` | zusammen mit `OAUTH_COOKIE_KEYS` | privater ES256-Schlüssel (JWK, P-256, mit `d`), den `node:crypto` annimmt |

**Alle oder keine.** Keine von beiden (leer zählt als nicht gesetzt): Dienst startet, der Aussteller antwortet 503, `/mcp` bleibt zu.
Genau eine oder ein ungültiger Wert: Exit 1 vor Pool und Port, die Meldung nennt nur den Variablennamen. `PUBLIC_URL` und die Tür
(`ALLOWED_APPLE_SUBS`) bleiben Pflicht wie in D1/D2; ohne `APPLE_WEB_CLIENT_ID` bleibt der Hinweg beim festen 501. Testschlüssel entstehen zur
Laufzeit im Test, kein Schlüssel im Repo.

### Migration

`003_oauth.sql` legt `oauth_records` an: `model`, `id_hash` (SHA-256), `payload` jsonb ohne `jti`, `grant_id`, `uid`, `account_id`
(Fremdschlüssel auf `accounts`, `ON DELETE CASCADE`), `expires_at`, `consumed_at`, `created_at`; Schlüssel `(model, id_hash)`; Indizes
auf `grant_id`, `uid`, `account_id`, `expires_at`. Nummernregel nach E3: `migrate.ts` verweigert Lücken, daher 003 auf diesem Zweig. Ist
#283 (nimmt `003_transcripts.sql`) beim Einreichen schon auf `main`, wird diese Datei in `004_oauth.sql` umbenannt (nichts ist ausgerollt,
kein Test nennt die Nummer); sonst nimmt #283 die 004. Eine Doppelnummer lehnt `migrate.ts` laut ab.

### Konto löschen

`deleteAccount` löscht zusätzlich in derselben Transaktion `oauth_records`, die nur über die `grant_id` eines Grants des Kontos hängen
(Interaktionen); Zeilen mit `account_id` fallen per Fremdschlüssel. Danach ist jedes Claude-Token des Kontos ungültig (`/mcp` 401).
`OWN_TABLES` in `test/fixtures.ts` nennt `oauth_records` samt Füllung (Grant, Access-, Refresh-Token, Interaktion mit nur `grant_id`).

## Expected Behavior

- **Input:** claude.ai-Verbindung eines Nutzers, dessen Apple-Kennung auf `ALLOWED_APPLE_SUBS` steht. **Output:** Zugriffs- und
  Auffrischungs-Token; `POST /mcp` mit `initialize` antwortet in den Revisionen 2025-03-26, 2025-06-18 und 2025-11-25.
- **Side effects:** Zeilen in `oauth_records` (nur Hashes), ein Konto je Kennung (dasselbe wie die App), ein verschlüsseltes
  Refresh-Token für die Web-Kennung in `apple_tokens`. Nie Klartext von Token, Zustand, Ticket oder Schlüssel.
- **Fremde Kennung:** Rückweg endet mit Ticket `access_denied`; weder Konto noch Apple-Token noch Grant entstehen, Claude bekommt kein Token.

## Definition of Done

- Typprüfung und alle Tests des Dienstes grün gegen echtes Postgres (`server/scripts/test-local.sh`), `server.yml` grün.
- AC-1 bis AC-22 durch die genannten Tests belegt; Prüfliste mit 30 Zeilen übernommen.
- Übernommene Dateien nennen Herkunft und Anpassung in Zeile 1; `CLAUDE.md` und Vertrag ergänzt.
- Kein Geheimnis im Repo (`secrets.test.ts` grün).

## Acceptance Criteria

Die vier Kriterien des Issues stehen als AC-1/AC-2/AC-3/AC-5/AC-6 (Kriterium 1), AC-7/AC-8/AC-9 (2), AC-19 (3), AC-11/AC-12 (4).

- **AC-1 (Metadaten des Ausstellers):** Given der Dienst mit Schlüsseln / When GET auf beide Discovery-Pfade / Then 200 JSON mit `issuer` = Ursprung von `PUBLIC_URL` = `authorization_servers[0]`, `code_challenge_methods_supported` genau `["S256"]`, `client_id_metadata_document_supported: true`, `token_endpoint_auth_methods_supported` genau `["none"]`, Endpunkte unter `/oauth/`; kein Userinfo- und kein End-Session-Endpunkt (`/oauth/me`, `/oauth/session/end` 404, JWKS und Token-Weg bleiben). Test: `oauth-provider.test.ts` › „oauth-provider: metadaten unter beiden pfaden“; `oauth-return.test.ts` › „zustimmung: abgeschaltet sind userinfo und die abmeldeseite, jwks und token-weg bleiben“. Seit #375 erscheint die feste Liste (ChatGPT) dort nicht; die Metadaten bleiben unverändert (`claude-dienst-ki-liste.md`, AC-10).
- **AC-2 (Metadaten der Ressource):** Given der Dienst / When GET `/.well-known/oauth-protected-resource/mcp` / Then 200 JSON mit `resource` = `<PUBLIC_URL>/mcp`, genau einem Aussteller, `bearer_methods_supported: ["header"]`, ohne Scopes (`offline_access` gehört in die Metadaten des Ausstellers); jede andere Methode 405 mit `Allow: GET`; die Ressource folgt `PUBLIC_URL`, nie dem `Host` der Anfrage; die Antwort braucht keine Datenbank und lässt sich von keiner Zusatzroute überschreiben. Test: `oauth-resource.test.ts` › „metadaten dokument“, „metadaten nur get“, „metadaten vor migrate“, „ressource folgt public url“, „nicht ueberschreibbar“.
- **AC-3 (401 mit Hinweis):** Given `/mcp` / When keine, eine falsche, eine abgelaufene, eine fremde (andere Zielgruppe), eine App-Sitzungs- oder eine Basic-Anmeldung / Then 401 mit `WWW-Authenticate` samt `resource_metadata` auf den Metadatenpfad und Körper `invalid_token`, nie ein MCP-Körper; wirft die Prüfung, 500 `server_error` im Fehlerfenster und ohne Token oder Fehlertext im Log; vor der Migration 503. Test: `oauth-resource.test.ts` › „mcp ohne token 401“, „ablehnungstabelle“, „verifizierer wirft 500“, „app-sitzung abgelehnt“, „mcp vor migrate 503“; `oauth-provider.test.ts` › „verifizierer streng“, „app-sitzung an mcp weiter 401“.
- **AC-4 (ausgestelltes Token öffnet `/mcp`):** Given ein im vollen Durchlauf ausgestelltes Token / When `POST /mcp` `initialize` in den Revisionen 2025-03-26, 2025-06-18, 2025-11-25 / Then 200 und die Revision wird bestätigt, `serverInfo.name` ist `restock`; `mcp.ts` registriert keine Werkzeuge. Test: `anmeldung-rand.test.ts` › „mcp revisionen: initialize wird in allen drei Revisionen beantwortet“ (umgebaut, Name `restock`); `oauth-provider.test.ts` › „voller durchlauf“ (umgebaut: endet mit `initialize` statt `delivery_status`); Quelltest in `testmodus.test.ts`: `mcp.ts` enthält kein `registerTool`.
- **AC-5 (PKCE, CIMD, Ressource):** Given eine Anfrage an `/oauth/auth` bzw. `/oauth/token` / When ohne `code_challenge`, mit fremdem Rücksprung, mit `client_id` auf fremdem Host oder ohne `https`, mit fremder `resource` oder ein Code zum zweiten Mal / Then abgelehnt, ohne Abruf fremder Adressen und ohne Weiterleitung zu einem fremden Ziel; der Rücksprung `https://claude.ai/api/mcp/auth_callback` wird angenommen. Test: `oauth-provider.test.ts` › „ohne pkce abgelehnt“, „cimd und resource streng“, „code nur einmal“; `anmeldung-rand.test.ts` › „claude code: loopback-ruecksprung mit port wird abgelehnt, ohne weiterleitung“. Seit #375 wird zusätzlich genau `https://chatgpt.com/oauth/client.json` mit seinem festen Rücksprung angenommen, ohne Abruf; jede andere Adresse auf `chatgpt.com` und jeder Kreuz-Rücksprung bleibt abgelehnt (`claude-dienst-ki-liste.md`, AC-5 und AC-6).
- **AC-6 (`offline_access`, Refresh):** Given Claude fragt `offline_access` / When der Nutzer zustimmt / Then die Zustimmung gewährt die fehlenden Rechte (`restock`, `offline_access`) und `/oauth/token` liefert ein Refresh-Token; das Refresh-Token rotiert, das alte gilt nicht mehr (`invalid_grant`); `id_token_signed_response_alg` ist ES256 und ein Dokument ohne Algorithmusangabe wird angenommen. Test: `oauth-return.test.ts` › „zustimmung: zulassen erteilt das recht und fuehrt mit code zu claude zurueck“; `oauth-provider.test.ts` › „refresh rotiert, altes invalid_grant“ (umgebaut auf `initialize`), „schluessel aus der umgebung“; `anmeldung-rand.test.ts` › „es256: …“.
- **AC-7 (Zustand der Apple-Rückkehr in der Datenbank, mit Ticket):** Given der Hinweg zu Apple / When Apple per `form_post` zurückkehrt / Then Zustand und Nonce lagen unter dem Hash des Zustands in `oauth_records` (zufällig je Versuch, mit Ablauf, einmal einlösbar), kein Cookie wird für den Rückweg gebraucht, der Rückweg endet mit 303 auf `/oauth/interaction/<uid>/finish?ticket=…` und einem einmaligen, an die `uid` gebundenen, nur als Hash gespeicherten 60-Sekunden-Ticket; `finish` verlangt Cookie und Ticket, ein falsches Ticket verbraucht nichts, ein Ticket gilt genau einmal; die Einlösung beim Apple-Code sendet `redirect_uri`. Test: `oauth-interaction.test.ts` › „hinweg: login leitet mit allen parametern zu apple“, „hinweg: zustand gehasht, mit ablauf, einmal einlösbar“, „hinweg: ttl folgt der restlaufzeit“, „hinweg: state und nonce je versuch verschieden“; `oauth-return.test.ts` › „rueckweg: erfolg ergibt 303 auf finish mit ticket und legt konto an“, „rueckweg: ticket gehasht, gebunden, 60 sekunden, einmalig“, „rueckweg: replay desselben state wird abgelehnt“, „finish: ticket genau einmal und nicht leer“, „finish: ticket einer anderen interaktion 400 und ticket bleibt“; `apple-client.test.ts` › „redeem: redirect_uri nur mit option, leer wirft“.
- **AC-8 (Rückweg streng):** Given `POST /oauth/apple/return` / When falsche Methode, falscher Inhaltstyp, über 16 KiB (beim Lesen gezählt), fehlende oder doppelte Felder, unbekannter, fremder oder abgelaufener Zustand, Apple-Fehler, abgelehnte Einlösung, ungültiges Identitätstoken, Apple nicht erreichbar / Then 405, 415, 413, 400 oder ein Ticket mit `access_denied` bzw. `temporarily_unavailable`, nie eine Weiterleitung ohne Ticket; das Web-Refresh-Token liegt verschlüsselt unter der Web-Kennung neben der App-Zeile. Test: `oauth-return.test.ts` › alle Tests „rueckweg: …“ (außer den in E5 unten genannten).
- **AC-9 (Interaktion und Zustimmung an Cookie und `uid` gebunden):** Given eine Anfrage an `/oauth/interaction/<uid>` oder eines ihrer Unterwege / When ohne oder mit fremdem Cookie, mit fremder `uid`, falscher Methode, fremdem oder fehlendem `Origin` (nur Zustimmung), in einem anderen Prompt oder mit unbekanntem Pfadrest / Then fester 400 (405 mit `Allow`) ohne Folgen; ein zweiter Aufruf ohne Cookie (Safari, Link-Vorschau) ändert nichts. Test: `oauth-interaction.test.ts` › „hinweg: ohne passendes cookie feste 400“, „hinweg: ablagefehler ergibt 400 ohne weiterleitung“; `oauth-return.test.ts` › „finish: ohne cookie und mit fremdem cookie 400 und ticket bleibt“, „finish: anderer pfadrest falsche methode und anderer prompt 400“, „zustimmung: fremder oder fehlender origin, get, fremder cookie und fremde uid ergeben nichts“, „zustimmung: confirm und abort gelten nur im prompt consent“.
- **AC-10 (Zustimmungsseite):** Given der Prompt `consent` / When GET auf die Interaktion / Then die Seite nennt den Host der `client_id` (nie den `client_name`), sagt, was Claude darf und was nicht, hat die Schutzkopfzeilen (`referrer-policy: same-origin`, keine `form-action`, `x-frame-options: DENY`, `no-store`), „Ablehnen“ endet mit `access_denied` ohne Recht und ohne Code. Test: `oauth-return.test.ts` › „zustimmung: die seite nennt den client, sagt was geht und was nicht, und hat die schutzkoepfe“, „zustimmung: nennt den host der client_id, nie den selbst gewaehlten client_name“, „zustimmung: ablehnen endet mit access_denied ohne recht und ohne code“.
- **AC-11 (Tür: Konto außerhalb bekommt kein Token):** Given eine Apple-Kennung, die nicht auf `ALLOWED_APPLE_SUBS` steht / When die Anmeldung im Browser bis zum Rückweg läuft / Then Ticket `access_denied`, Claude bekommt kein Code und kein Token, und es entstehen weder Konto noch Sitzung noch Apple-Token noch Grant; dasselbe über den App-Weg. Test: `anmeldung.test.ts` › „tuer web: fremdes konto wird abgewiesen, nichts gespeichert“, „tuer app: fremdes konto wird abgewiesen, nichts gespeichert“; `oauth-return.test.ts` › „rueckweg: fremde sub ergibt access_denied ohne konto und ohne token“, „rueckweg: fremde sub auf der liste kommt bis zum ticket mit konto und web-token“.
- **AC-12 (dasselbe Konto für App und Claude):** Given dieselbe Apple-Kennung / When Anmeldung in der App (`POST /auth/apple`) und im Browser für Claude / Then genau ein Konto; die App-Sitzung öffnet `GET /app/ping` (204), das Claude-Token öffnet `POST /mcp` (`initialize`), jedes ist am Weg des anderen ungültig. Test: `anmeldung.test.ts` › „ende zu ende: dasselbe konto ueber app und web, claude liefert, app holt ab“ (umgebaut: ein Konto über App und Web, Ende mit `initialize` und `/app/ping`); `anmeldung-kreuz.test.ts` › „kreuz: gueltige app-sitzung an /mcp -> 401 mit www-authenticate“, „kreuz: claude-access- und refresh-token an den app-tueren -> 401“ (App-Türen: `/app/ping`, `/auth/logout`, `/auth/delete`).
- **AC-13 (503 ohne Schlüssel, vor der Migration):** Given der Dienst ohne `OAUTH_COOKIE_KEYS` und `OAUTH_SIGNING_JWK` bzw. vor Ende der Migration / When Anfrage an die Aussteller-Wege / Then 503 ohne Körper; `/health` und der Metadatenpfad der Ressource antworten, `/mcp` bleibt 401; nach der Migration antwortet dieselbe Instanz. Test: `oauth-provider.test.ts` › „ohne schluessel 503 und mcp bleibt zu“, „503 vor migrate“; `oauth-provider.test.ts` › „produkt-interaction meldet niemanden an“ (ohne Apple-Web-Kennung 501).
- **AC-14 (Schlüssel aus der Umgebung):** Given `OAUTH_COOKIE_KEYS` und `OAUTH_SIGNING_JWK` / When der Dienst startet / Then alle oder keine; ein Schlüssel unter 32 Zeichen, ein Nicht-EC-/Nicht-P-256-/öffentlicher JWK oder nur eine der zwei Variablen beendet den Prozess mit Exit 1 und nennt nur den Namen; `dev-up.sh` setzt beide nie. Test: `oauth-provider.test.ts` › „schluessel aus der umgebung“; `testmodus.test.ts` (Namen in `allowedNames`, Literalzugriff).
- **AC-15 (nichts Geheimes im Log, feste Ereignisse):** Given jeder Fehlerweg des Ausstellers (auch ein Fremdschlüsselfehler, dessen Detail die Konto-Kennung nennt), des Rückwegs und von `finish` / When der Fehler auftritt / Then im Log stehen nur die festen Ereignisnamen, nie Wert, Token, Zustand, Ticket oder Fehlertext. Test: `oauth-provider.test.ts` › „nichts im log, auch nicht beim fk fehler“; `oauth-adapter.test.ts` › „nichts im log“; `oauth-interaction.test.ts` › „protokoll: pruefer laesst nur feste ereignisse durch“, „hinweg: protokoll ohne werte“; `oauth-return.test.ts` › „rueckweg: protokoll nur feste ereignisse ohne werte“, „finish: protokoll nur feste ereignisse ohne werte“.
- **AC-16 (Konto löschen räumt alles):** Given ein Konto mit Grant, Access- und Refresh-Token, Interaktion (nur `grant_id`), Sitzungen und Apple-Token neben einem zweiten Konto / When `POST /auth/delete` / Then bleibt in keiner Tabelle mit `account_id` und in `oauth_records` keine Zeile des Kontos, das zweite Konto bleibt unberührt, das Claude-Token öffnet `/mcp` nicht mehr (401). Test: `anmeldung.test.ts` › „verbindung trennen: alles des kontos weg, 401 fuer sitzung und claude-token, anderes konto unberuehrt“; `konto.test.ts` (`OWN_TABLES` mit `oauth_records`, bestehender Löschtest); `oauth-return.test.ts` › „rueckweg: geloeschtes konto ergibt 400 und raeumt tickets mit ab“, „finish: geloeschtes konto raeumt das ticket ab und ergibt 400“.
- **AC-17 (Speicher des Ausstellers):** Given `PgAdapter` auf `oauth_records` / When einfügen, finden, Nutzer-/Grant-Suche, zerstören, widerrufen, einmal verbrauchen (auch gleichzeitig), Wiedereinspielschutz, Ablauf, Aufräumen (höchstens alle 10 Minuten) / Then Kennungen liegen nur als SHA-256 da, `jti` nie im Payload, abgelaufene Zeilen sind unsichtbar, ein unbekanntes Konto wirft, Tickets und Zustände verschiedener Modelle bleiben getrennt. Test: `oauth-adapter.test.ts` (14 Tests, wortgleich).
- **AC-18 (Wächter erweitert):** Given der Quelltext und die Routentabelle / When `testmodus.test.ts` läuft / Then `ROUTES` enthält genau `/health`, `/app/ping`, die drei `/auth/*`-Wege, `/mcp` und den Metadatenpfad; `allowedNames` kennt zusätzlich `OAUTH_COOKIE_KEYS` und `OAUTH_SIGNING_JWK`; `oauthKeysFromEnv(process.env)` ist ein erlaubter Empfänger; kein dynamischer Umgebungszugriff in `oauth-*.ts`; `createSession` und `findOrCreate` kommen in den sechs `oauth-*.ts` und in `mcp.ts` nicht vor (Konten entstehen nur über `admit`); kein Import aus `scripts/` oder `test/`. Test: `testmodus.test.ts` (die vier bestehenden Tests, Listen bewusst erweitert, dazu ein Test auf `createSession` in `oauth-*.ts`).
- **AC-19 (Prüfliste übernommen):** Given `docs/claude-anmeldung-pruefliste.md` / When geprüft / Then 30 Zeilen; jede nennt einen Test dieses Repos (Datei und Testname), einen Betriebsschritt für B2 (#296) oder (Nr. 30) den Vermerk nach E6; Zuordnung siehe Tabelle unten. Test: `server/test/pruefliste.test.ts` (neu, klein): liest die Datei, zählt 30 Nummern und prüft, dass jede genannte Testdatei existiert und jeder genannte Testname dort als `test("…")` vorkommt; Zeilen mit „Betrieb (B2)“ sind ausgenommen.
- **AC-20 (Abhängigkeiten gepinnt):** Given `package.json` und Lock-Datei / When geprüft / Then `oidc-provider` 9.13.3, `@modelcontextprotocol/server` 2.4.0, `@types/oidc-provider` 9.13.1, `@modelcontextprotocol/client` 2.4.0 exakt (kein `^`, kein `~`), und die Lock-Datei löst genau diese Versionen auf. Test: `oauth-provider.test.ts` › „abhaengigkeit exakt gepinnt“ (erweitert).
- **AC-21 (Aussteller vor `bridge()`, Fehlerfenster):** Given Anfragen an `/oauth/*` / When der Dienst läuft / Then die Bibliothek liest den Körper selbst (nicht der Puffer von `bridge`), 5xx zählen im Fehlerfenster, das feste 501 der Produkt-Interaktion und die 303 nicht; der Aussteller bleibt der konfigurierte Ursprung auch hinter `X-Forwarded-Proto: https` (Secure-Cookie). Test: `oauth-provider.test.ts` › „vor bridge und im fehlerfenster“; `oauth-interaction.test.ts` › „hinweg: fehlerfenster unberuehrt“; `oauth-return.test.ts` › „finish: fehlerfenster zaehlt weder 400 noch 303“, „rueckweg: fehlerfenster zaehlt 5xx und nicht die 303“; `anmeldung-rand.test.ts` › „proxy: x-forwarded-proto bestimmt das secure-cookie, der aussteller bleibt der konfigurierte origin“.
- **AC-22 (Gesamtlauf):** Given der Zweig / When `server/scripts/test-local.sh` (Typprüfung, alle Tests gegen echtes Postgres) und der CI-Ablauf `server.yml` laufen / Then alles grün, `secrets.test.ts` findet kein Geheimnis, die Image-Prüfung besteht mit den neuen Abhängigkeiten, `main-doors.test.ts` (umgebaut) belegt im echten Prozess: nach Migration `POST /mcp` und `GET /mcp` ohne Anmeldung 401, `GET /app/ping` ohne Anmeldung 401. Test: `main-doors.test.ts`; Gesamtlauf als Beleg im Validierungslauf.

### Abgleich mit dem Issue

Kriterium 1 (OAuth 2.1 mit PKCE, CIMD, `offline_access`; 401 trägt `WWW-Authenticate`) → AC-1, AC-2, AC-3, AC-5, AC-6; 2 (Zustand der Apple-Rückkehr in
der Datenbank mit Ticket) → AC-7, AC-8, AC-9; 3 (Prüfliste übernommen, jeder Punkt mit Test oder Betriebsschritt) → AC-19; 4 (dieselbe
Apple-Kennung verbindet App-Konto und Claude-Zugang, Konto außerhalb der Tür bekommt kein Token) → AC-11, AC-12. Die übrigen AC sind
Schärfungen (Zustimmungsseite, Löschen, Schlüssel, Log, Wächter, Gesamtlauf).

## Prüfliste: Zuordnung der 30 Punkte

Quelle: `DOCS/claude-anmeldung-pruefliste.md` der Vorlage (30 Eigenheiten aus Loose Ends). Testnamen wie in der Vorlage, „umgebaut“ siehe
Testplan. „B2“ = Betriebsschritt für B2 (#296), in der Prüfliste als „Betrieb (B2)“ geführt (die Vorlage nannte ihn B2c).

| Nr | Eigenheit (kurz) | Hier gesichert |
|---|---|---|
| 1 | Verbinden-Knopf nur bei 401 mit `WWW-Authenticate` | Test: `oauth-resource.test.ts` › „mcp ohne token 401“, „ablehnungstabelle“; `main-doors.test.ts` (umgebaut) |
| 2 | CIMD nur mit `client_id_metadata_document_supported` und `none` | Test: `oauth-provider.test.ts` › „metadaten unter beiden pfaden“ |
| 3 | `code_challenge_methods_supported` genau `["S256"]`, PKCE Pflicht | Test: `oauth-provider.test.ts` › „metadaten unter beiden pfaden“, „ohne pkce abgelehnt“ |
| 4 | Rücksprung `https://claude.ai/api/mcp/auth_callback`, fremder abgelehnt | Test: `oauth-provider.test.ts` › „cimd und resource streng“; `anmeldung.test.ts` › „ende zu ende …“ (umgebaut) |
| 5 | CIMD-Adresse von claude.ai, `allowFetch` nur https auf `claude.ai` | Test: `oauth-provider.test.ts` › „cimd und resource streng“; `anmeldung.test.ts` › „ende zu ende …“. Betrieb (B2): genaue CIMD-Adresse, die claude.ai heute sendet, und ob ein Rücksprung unter `claude.com` kommt, am echten Lauf prüfen |
| 6 | `/token` form-urlencoded, Refresh rotiert, `invalid_grant` | Test: `oauth-provider.test.ts` › „refresh rotiert, altes invalid_grant“ (umgebaut), „code nur einmal“ |
| 7 | nur erster Eintrag von `authorization_servers`, Aussteller = Ursprung | Test: `oauth-resource.test.ts` › „metadaten dokument“; `oauth-provider.test.ts` › „metadaten unter beiden pfaden“ |
| 8 | `resource` = eingegebene URL, genau eine Ressource, sonst `invalid_target` | Test: `oauth-resource.test.ts` › „ressource folgt public url“; `oauth-provider.test.ts` › „cimd und resource streng“. Betrieb (B2): `PUBLIC_URL` gleich der in Claude eingetragenen Adresse, nginx reicht `/mcp` durch |
| 9 | `offline_access` wird gewährt, sonst kein Refresh-Token | Test: `anmeldung.test.ts` › „ende zu ende …“; `oauth-return.test.ts` › „zustimmung: zulassen erteilt das recht und fuehrt mit code zu claude zurueck“ |
| 10 | claude.ai hält Discovery etwa 5 Minuten im Cache | Betrieb (B2): nach jeder Änderung an Metadaten oder Adresse 5 Minuten warten |
| 11 | MCP-Revisionen 2025-03-26, 2025-06-18, 2025-11-25, Beginn mit `initialize` | Test: `anmeldung-rand.test.ts` › „mcp revisionen: initialize wird in allen drei Revisionen beantwortet“ (umgebaut). Ob claude.ai schon 2026-07-28 spricht, ist unbelegt: Folge-Issue |
| 12 | Zustimmungsseite nennt Host der `client_id`, nicht `client_name` | Test: `oauth-return.test.ts` › „zustimmung: nennt den host der client_id, nie den selbst gewaehlten client_name“, „zustimmung: die seite nennt den client, sagt was geht und was nicht, und hat die schutzkoepfe“ |
| 13 | Claude Code mit Loopback-Rücksprung scheitert (bekannt) | Test: `anmeldung-rand.test.ts` › „claude code: loopback-ruecksprung mit port wird abgelehnt, ohne weiterleitung“ |
| 14 | Abruf von 160.79.104.0/21, nur IPv4 | Betrieb (B2): Firewall und Ratenbegrenzung lassen das Netz durch, IPv4-Adresse unter der öffentlichen Adresse |
| 15 | fail2ban kann den Connector abschalten | Betrieb (B2): Sperrregeln nehmen 160.79.104.0/21 aus, nach dem Einrichten prüfen |
| 16 | keine WAF und keine Weiterleitung vor `/.well-known/*` | Test: `oauth-resource.test.ts` › „metadaten dokument“. Betrieb (B2): nginx reicht die Pfade direkt durch |
| 17 | `provider.proxy = true`, nginx setzt `Host` und `X-Forwarded-Proto` | Test: `anmeldung-rand.test.ts` › „proxy: x-forwarded-proto bestimmt das secure-cookie, der aussteller bleibt der konfigurierte origin“. Betrieb (B2): die zwei `proxy_set_header` |
| 18 | `/mcp` streamt (SSE): `proxy_buffering off`, HTTP 1.1, Lesezeit 3600 | Betrieb (B2): genau diese nginx-Einstellungen für `= /mcp` |
| 19 | User-Agents im nginx-Protokoll zeigen, wer ruft | Betrieb (B2): Zugriffsprotokoll mit User-Agent, ein vereinzeltes 400 auf der Interaktion ist kein Fehler (Nr. 29) |
| 20 | `devInteractions` aus, `getResourceServerInfo` ersetzt die Standardregeln | Test: `oauth-provider.test.ts` › „dev interactions aus“, „cimd und resource streng“ |
| 21 | Aussteller-Pfade zweigen vor dem Puffern des Körpers ab | Test: `oauth-provider.test.ts` › „vor bridge und im fehlerfenster“; `oauth-resource.test.ts` › „nicht ueberschreibbar“ |
| 22 | `id_token_signed_response_alg: ES256` | Test: `anmeldung-rand.test.ts` › „es256: der aussteller kennt nur ES256 und claudes dokument ohne angabe wird angenommen“; `oauth-provider.test.ts` › „schluessel aus der umgebung“ |
| 23 | `uid` im Pfad wird gegen das Interaktions-Cookie geprüft | Test: `oauth-interaction.test.ts` › „hinweg: ohne passendes cookie feste 400“; `oauth-return.test.ts` › „finish: ohne cookie und mit fremdem cookie 400 und ticket bleibt“, „finish: ticket einer anderen interaktion 400 und ticket bleibt“, „zustimmung: fremder oder fehlender origin, get, fremder cookie und fremde uid ergeben nichts“ |
| 24 | Fehlerobjekte nie loggen, nur feste Ereignisnamen | Test: `oauth-provider.test.ts` › „nichts im log, auch nicht beim fk fehler“; `oauth-return.test.ts` › „rueckweg: protokoll nur feste ereignisse ohne werte“, „finish: protokoll nur feste ereignisse ohne werte“ |
| 25 | `SameSite=Lax` trägt kein `form_post`: Zustand in der Datenbank, Ticket, 303 auf `finish` | Test: `oauth-interaction.test.ts` › „hinweg: zustand gehasht, mit ablauf, einmal einlösbar“; `oauth-return.test.ts` › „rueckweg: erfolg ergibt 303 auf finish mit ticket und legt konto an“, „rueckweg: ticket gehasht, gebunden, 60 sekunden, einmalig“; `anmeldung.test.ts` › „ende zu ende …“ |
| 26 | Einlösung des Web-Codes verlangt `redirect_uri` | Test: `apple-client.test.ts` › „redeem: redirect_uri nur mit option, leer wirft“ und „redeem: app-formular bytegleich ohne redirect_uri“ (schon in D2); `oauth-return.test.ts` › „rueckweg: erfolg ergibt 303 auf finish mit ticket und legt konto an“ |
| 27 | Services ID (Web) ist nicht die App-ID | Test: `apple.test.ts` › „config: web-id gleich app-id oder mit komma wirft“, „auth: web-token am app-weg abgelehnt“, „verify: app-token mit web-audiences abgelehnt, Standard unverändert“ (schon in D2). Betrieb (B2): im Apple-Portal Services ID mit verifizierter Domain und Rückweg-Adresse `<PUBLIC_URL>/oauth/apple/return` anlegen, als `APPLE_WEB_CLIENT_ID` eintragen |
| 28 | `referrer-policy: same-origin`, keine `form-action` in der CSP | Test: `oauth-return.test.ts` › „zustimmung: die seite nennt den client, sagt was geht und was nicht, und hat die schutzkoepfe“ |
| 29 | Safari und Link-Vorschau rufen die Interaktion ohne Cookie ein zweites Mal auf: 400 ohne Folgen | Test: `oauth-interaction.test.ts` › „hinweg: ohne passendes cookie feste 400“; `oauth-return.test.ts` › „finish: ohne cookie und mit fremdem cookie 400 und ticket bleibt“. Betrieb (B2): ein vereinzeltes 400 nicht als Fehler deuten |
| 30 | Zeitfenster „erstes Konto“ ohne Liste | **Entfällt (E6):** die Tür ist hier Pflicht, ohne `ALLOWED_APPLE_SUBS` startet der Dienst nicht. Gegentests: `config.test.ts` › „AC-5: als Prozess ohne ALLOWED_APPLE_SUBS endet der Dienst mit Exit 1 und nennt nur den Namen“ und `konto.test.ts` › „AC-5: start() ohne Tür wirft, bevor ein Port geöffnet wird“; `anmeldung.test.ts` › „tuer web: fremdes konto wird abgewiesen, nichts gespeichert“ (fremde Kennung bekommt über Web kein Token und hinterlässt nichts) |

Dazu die vier Zusagen unter der Tabelle der Vorlage („Zu Spec Abschnitt 2, 3 und 5“): Tür App, Tür Web, ein Konto für App und Claude,
Verbindung trennen — gedeckt durch AC-11, AC-12, AC-16; „`PUBLIC_URL` Pflicht“ — gedeckt durch `config.test.ts` (D1).
Die Prüfliste in diesem Repo übernimmt auch die „Betrieb (B2)“-Zeilen als Liste für #296.

## Test Plan

### Automated Tests (TDD RED)

Alle Tests laufen gegen echtes Postgres (eigenes Schema je Test), Apple ist ein Schein-Aussteller mit eigenem RSA-Paar und
Schein-`fetch`, claude.ai eine Schein-Gegenstelle im Prozess; Schlüssel entstehen zur Laufzeit. Reihenfolge des Rotwerdens: erst die
neuen und umgebauten Tests schreiben (rot, weil die Dateien fehlen), dann übernehmen (grün).

Übernahme **wortnah** (nur Namen und Texte für Restock): `oauth-adapter.test.ts` (14), `oauth-interaction.test.ts`, `oauth-return.test.ts`
(außer den unten Genannten), `oauth-provider.test.ts` (Scope `restock`, Name `restock`), `oauth-resource.test.ts` (ohne die Entfallenen),
`anmeldung.test.ts` („tuer app“, „tuer web“), `anmeldung-rand.test.ts` („claude code“, „proxy“, „es256“), Start-Helfer mit Tür-Liste und Kennungen für Restock.

**Umgebaut** (statt Werkzeugaufruf `initialize` bzw. `GET /app/ping`):

| Vorlage-Test | Umbau |
|---|---|
| `oauth-provider` › „voller durchlauf bis delivery_status“ | endet mit `initialize` und ausgestelltem Token |
| `oauth-provider` › „refresh rotiert, altes invalid_grant“ | prüft das neue Token mit `initialize` statt mit einem Werkzeug |
| `anmeldung` › „ende zu ende: dasselbe konto ueber app und web, claude liefert, app holt ab“ | ein Konto über App und Web, Ende mit `initialize` und `/app/ping`; kein Liefern, kein Abholen |
| `anmeldung` › „verbindung trennen: …“ | prüft 401 an `/app/ping` und `/mcp` und die Zeilenzahlen mit `OWN_TABLES` |
| `anmeldung-kreuz` › zwei Kreuz-Tests („gueltige app-sitzung an /mcp“, „claude-access- und refresh-token an den app-tueren“) | App-Türen sind `/app/ping`, `/auth/logout`, `/auth/delete` |
| `anmeldung-rand` › „mcp revisionen …“ | `serverInfo.name` ist `restock` |
| `main-doors` › „Türen im Betrieb …“ | nur `/mcp` (POST, GET) und `/app/ping` ohne Anmeldung 401; Titel angepasst |

**Mit Vermerk „folgt in D5 (#285)“** (kommen mit den Werkzeugen zurück, in D4 nicht übernommen): `oauth-resource` › „konto durchgereicht“,
„konten getrennt“; `anmeldung-kreuz` › „claude-token von A sieht und aendert nur A, app-sitzung von A holt nichts von B“.

**Entfallen:** `anmeldung` › „tuer ohne liste: erstes konto, danach nur noch dieses, ueber beide wege“ (E6, Gegentests siehe Nr. 30),
`accounts.test.ts` der Vorlage (Tür-Tests zum „ersten Konto“; D2 hat eigene), `oauth-resource` › „public url aus env“,
„prozess bricht bei falscher public url ab“, „prozess ohne public url, mit oauth schluesseln, endet mit 1“, „grenze“ (soweit sie `publicUrlFromEnv`
der Vorlage prüfen; durch `config.test.ts` aus D1 gedeckt; die Einzelprüfung, welche Tests der Vorlage genau `publicUrlFromEnv` betreffen,
erfolgt beim Übernehmen).

**Neu:** `server/test/pruefliste.test.ts` (AC-19); Ergänzungen in `testmodus.test.ts` (AC-18), `fixtures.ts`/`konto.test.ts` (AC-16),
`oauth-provider.test.ts` › „abhaengigkeit exakt gepinnt“ für die vier Versionen (AC-20).

Zusätzliche Tests aus der Vorlage, die ich in dieser Spec nicht einzeln einer AC zugeordnet habe (bleiben als Übernahme): `oauth-provider`
› „verifizierer streng“, „produkt-interaction meldet niemanden an“; `oauth-interaction` › „hinweg: consent bleibt feste 501“ (**offen:** ändert sich, weil die Zustimmungsseite hier
angeschlossen ist; wird beim Übernehmen gegen den Bestand der Vorlage abgeglichen), „hinweg: ohne apple-konfiguration oder web-id feste 501“,
„einhaengen: gesetzte interaktion hat vorrang“, „einhaengen: eine jwks-instanz je start“; `oauth-return` › die übrigen „rueckweg“-,
„finish“- und „zustimmung“-Tests.

## Umsetzungsreihenfolge

Jeder Schritt ist lauffähig; die Tests des Schritts sind vorher rot.

1. Abhängigkeiten (exakt), Migration `003_oauth.sql`, `oauth-adapter.ts` mit Test, `OWN_TABLES`, `deleteAccount`.
2. Schlüssel aus der Umgebung (`oauthKeysFromEnv`), Wächter-Listen in `testmodus.test.ts`, Versions-Test.
3. Aussteller (`oauth-provider.ts`), Einhängen vor `bridge()`, Fehlerfenster, 503 ohne Schlüssel und vor der Migration.
4. Hinweg zu Apple, Rückweg mit Ticket, Zustimmungsseite, Tür.
5. Ressourcen-Metadaten, Tür `/mcp`, `mcp.ts`, `ROUTES` + 2.
6. Durchgehende Tests (`anmeldung*`, `main-doors`).
7. Prüfliste (mit `pruefliste.test.ts`), Vertrag, `CLAUDE.md`, `server.yml` prüfen.

## Risiken und offene Grenzen

- **Mittel.** Viel Code auf einmal, aber wortnah aus einem Dienst in Betrieb. Größtes Einzelrisiko ist das Einhängen in `main.ts`
  (anderer Aufbau als in der Vorlage: Routentabelle `ROUTES` und Pflicht-Tür statt `doors()`).
- **Nichts gegen echtes Apple oder claude.ai geprüft.** Offen bis B2 (#296): die genaue CIMD-Adresse, die claude.ai heute sendet
  (Vorlage nennt `https://claude.ai/oauth/mcp-oauth-client-metadata`; `allowFetch` prüft ohnehin nur https und Host), ob ein Rücksprung
  unter `claude.com` kommt, ob claude.ai schon MCP 2026-07-28 spricht.
- **Gestrichene Kennung behält Token bis zum Ablauf** (Zugriff 1 h, Refresh 30 Tage, rotierend). Seit #310 beendet
  die Kontosperre beides sofort: `/mcp` 401, Erneuern `invalid_grant` (`claude-dienst-kontosperre.md`). Wie in D2.
- **Version des Ausstellers veraltet:** 9.13.3 gegen neueste 9.16.0 (CIMD Draft -03, `offline_access`-Regel); bewusst (E2), Folge-Issue.
- **Größere Image-Abhängigkeiten:** der Dienst hatte nur `pg`; `oidc-provider` und das MCP-SDK vergrößern das Image und die Angriffsfläche
  der Lieferkette (Versionen exakt gepinnt, Lock-Datei eingecheckt).
- **Zusammenspiel mit #283** (Sitzung `restock-b4`): `main.ts` (ein Eintrag in `ROUTES`), `fixtures.ts` (`OWN_TABLES`),
  `testmodus.test.ts` (Routenliste, dieselbe Zeile), `server.yml`, `CLAUDE.md`, Vertrag; Migrationsnummer siehe oben. Beim Nachziehen
  von Hand zusammenführen.
- **Einreichen hängt an #309 (D2)**, dessen Prüfung zuletzt einen roten Lauf zeigte.
- **Zustimmungstext vorläufig:** Wortlaut hängt an D5/D6 (siehe Zustimmungsseite).
- **`zod`-Abhängigkeit offen** (siehe Dependencies).
- **Feste Liste weiterer Programme (#375):** ChatGPT ist fest eingetragen und wird nicht abgerufen; ändert ChatGPT Kennung oder Rücksprung,
  ist es ausgesperrt, bis die Liste nachgezogen ist. Kein echter Lauf gegen ChatGPT (#376). Einzelheiten: `claude-dienst-ki-liste.md`.
- Nichts auf Hennings Geräten geprüft; kein App-Code berührt.

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine
- **Rationale:** Übernahme einer bewährten Lösung aus dem Healthy-Habits-Dienst mit den Entscheidungen E1 bis E6 der Analyse
  (`docs/context/feat-284-dienst-claude-anmeldung.md`); sie stehen in dieser Spec und im Vertrag. Keine neue Architektur.

## Changelog

- 2026-12-06: Initial spec created
- 2026-12-12: Verweise auf die feste Liste weiterer KI-Programme (ChatGPT, #375, `claude-dienst-ki-liste.md`)
- 2026-12-15: „Grant 30 Tage fest ab Zustimmung“ und die Bindung an die Browser-Sitzung überholt (#393, `claude-dienst-verbindungsdauer.md`)
