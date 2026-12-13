# Kontext: ChatGPT einmal echt an Restock anbinden (Issue #376, Epic #359 S3)

Stand 2026-12-13. Auftrag vom Leitstand Epic #279: Stand aus #381 (#375) ausrollen und live prüfen, alles für einen echten
ChatGPT-Lauf vorbereiten (Anmeldung, Liste lesen, einen Artikel eintragen, Ergebnis belegen), Anleitung für Henning in
Alltagssprache. Henning macht den Schritt in ChatGPT selbst. Kimi bleibt zurückgestellt.

## Ausrollen (erledigt 2026-12-13 05:49 UTC)

- henemm-infra#664 / PR #665: `RS_COMMIT` e7ee737 → 82438df (Restock#381). Keine Migration, nur `server/src/oauth-provider.ts`.
- Rückweg gesichert auf dem Server unter `/home/hem/backups/restock-376/` (Ordner 700, Dateien 600): Image-Abzug
  `restock-server-e7ee737.tar.gz` (93 MB), DB-Dump `restock-db-vor-82438df.dump` (`pg_restore -l` listet acht Tabellen).
  Das Image `restock-server:e7ee737` bleibt außerdem lokal liegen (Deploy entfernt nur das vorletzte, fc3e16a).
- Tür und Tagesgrenze unverändert: `restock/secrets/server.env` nicht angefasst.
- Live-Prüfung gegen `https://restock.henemm.com`:
  - `/health` 200, `migrated: true`; `POST /mcp` ohne Token 401.
  - Metadaten: `client_id_metadata_document_supported: true`, `authorization_response_iss_parameter_supported: true`,
    `token_endpoint_auth_methods_supported: ["none"]`, PKCE S256, kein `registration_endpoint` (kein DCR).
  - `GET /oauth/auth` mit `client_id=https://chatgpt.com/oauth/client.json`, Rücksprung
    `https://chatgpt.com/connector_platform_oauth_redirect`, PKCE, `resource=<PUBLIC_URL>/mcp` → 303 zur Anmeldeseite.
  - Gegenprobe fremde Kennung (`https://evil.example/client.json`) → 400.
  - Claude-Konnektor liest nach dem Ausrollen weiter (`overview` 200).

## Recherche: Darf ChatGPT Free eigene MCP-Verbindungen? (2026-12-13)

**Offiziell nicht belegt.** Henning meint, auch die kostenlose Version könne es.

- OpenAI-Hilfe „Connecting custom MCP servers in ChatGPT“ (https://help.openai.com/en/articles/12584461, „Updated: yesterday“):
  „Custom MCP server connections and full MCP support are available for ChatGPT Business and Enterprise/Edu customers … on
  ChatGPT web.“ Mobil: „No - web only.“ Entwicklermodus: „add a custom MCP server directly from Plugins. You don’t need to turn
  on Developer Mode first.“ Schreibaktionen: „including write actions“, ChatGPT fragt je nach Berechtigung nach.
- Entwicklerdoku (https://developers.openai.com/api/docs/guides/developer-mode, https://developers.openai.com/apps-sdk/deploy/connect-chatgpt):
  keine Planliste; Weg „ChatGPT Plugins → + → Add custom MCP server“; Authentifizierung „OAuth, No authentication, OAuth or no
  authentication“; ohne statische Zugangsdaten CIMD oder DCR; „Write actions by default require confirmation.“
- Forum, OpenAI-Mitarbeiter (https://community.openai.com/t/1402157, 2026-10-01): „all eligible users can now connect custom MCP
  servers“, ohne Definition von „eligible“; Nutzerstimme 2026-10-07: Entwicklermodus „for free account at least“ noch nötig
  (nicht offiziell).
- Drittquellen (Hatchable, tokenrip, usecarly u. a.) nennen Free durchweg als ausgeschlossen, bei Plus/Pro uneinig.

**Folge:** Henning versucht es mit seinem vorhandenen Konto. Fehlt bei ihm „Add custom MCP server“, ist das der Befund
(Einschränkung je Abo), nicht ein Fehler unseres Dienstes.

## Ablauf eines echten Laufs (aus Vertrag und Code)

1. ChatGPT (Web) → Plugins → + → Add custom MCP server: Name, URL `https://restock.henemm.com/mcp`, Authentifizierung OAuth,
   keine statischen Zugangsdaten. ChatGPT liest `/.well-known/oauth-protected-resource/mcp` und die Aussteller-Metadaten, wählt
   CIMD mit `https://chatgpt.com/oauth/client.json` (unser fest eingetragener Client, ohne Abruf).
2. Anmeldeseite des Dienstes → „Mit Apple anmelden“ (Web-Fluss, Services ID) → Zustimmung → Rücksprung zu ChatGPT mit `iss`.
3. Token-Tausch mit `none` + PKCE; danach `/mcp` mit Bearer.
4. Lesen: `overview`, `list_items`. Schreiben: `add_items` legt einen Auftrag ab; die App holt ihn ab und führt ihn aus;
   `get_order_result` zeigt `done`. Werkzeuge tragen `readOnlyHint` (lesen) bzw. `readOnlyHint: false` (schreiben) → ChatGPT
   fragt vor dem Eintragen nach.

## Beleg in der App

- Welche App den Auftrag ausführt: jede App-Instanz des Kontos, die Aufträge abholt. Die letzte Abschrift des Kontos
  (`generatedAt` 2026-12-12 16:04 UTC) kommt nicht aus einem Simulator dieses Rechners.
- Simulatoren auf dem MacBook Pro (2026-12-13): `iPhone 17 Pro` (9892DDA6, Abnahme-Gerät aus #296) und `iPhone 17` gebootet,
  beide **ohne Apple-ID/iCloud-Konto** (Accounts3.sqlite: nur iTunes/Feiertage), Restock in keinem installiert. Eine Anmeldung
  mit Apple im Simulator bräuchte Hennings Apple-ID samt Passwort im Simulator: das darf diese Sitzung nicht.
- Entscheidung des Leitstands (2026-12-13, Weg 1): Beleg über den Dienst – Auftrag in `orders` mit Ergebnis `done` plus
  Claude-Lesezugriff auf die neue Abschrift. Simulator mit Hennings Apple-ID wird nicht verwendet. Hennings App führt den
  Auftrag aus, wenn er sie selbst öffnet; diese Sitzung liest nur den Dienst und fasst kein Gerät an. Testartikel eindeutig
  „ChatGPT-Test 376“, Henning löscht ihn danach selbst (steht in der Anleitung). Free-Befund in die Anleitung: einfach
  versuchen, fehlt der Knopf, ist das der Befund.

## Übergabe an die Nachfolgesitzung (2026-12-13 06:00 UTC)

- Auftraggeber: Leitstand Epic #279, Meldeadresse `w2A:p3`; jede Phase in einem Satz melden (`herdr agent prompt w2A:p3 "#376 …"`).
  Am Ende Worktree wegräumen und den Arbeitsbereich w6Y mit `herdr workspace close` schließen. Keine Rückfragen an den PO.
- Zu liefern: (1) Anleitung in Alltagssprache für Henning (ChatGPT im Web → chatgpt.com/plugins → + → „Add custom MCP server“,
  Adresse `https://restock.henemm.com/mcp`, Anmeldung OAuth ohne feste Zugangsdaten, mit Apple anmelden, Liste lesen lassen,
  „ChatGPT-Test 376“ bei einem Laden eintragen lassen, Restock auf dem iPhone selbst öffnen, Artikel danach löschen; Free-Befund:
  einfach versuchen, fehlt der Knopf, ist das der Befund), Wortlaut als Kommentar in #376.
  (2) Prüfskript `scripts/check-chatgpt-lauf.sh`, nur lesend per `ssh rennwienix`: Image-Stand 82438df und `/health`;
  `oauth_records` je `model` mit `payload->>'clientId' = 'https://chatgpt.com/oauth/client.json'` seit einem Zeitpunkt (heute
  nur Claude-Einträge); `/var/log/nginx/access.log` (gemeinsames Log ohne Host-Feld, `hem` in `adm`) als Zusatz: Zeilen mit
  ChatGPT/OpenAI-User-Agent auf `/mcp`, `/oauth/token`; `orders` mit `kind='add_items'` und `doc::text ILIKE '%ChatGPT-Test 376%'`
  → `created_at`, `claimed_at`, `reported_at`, `result->>'outcome'`; `transcripts.generated_at` danach und ob die Abschrift den
  Namen enthält. DB-Zugriff `docker exec restock-db psql -U restock -d restock -Atc …`. Nie Token, `sub` oder Werte aus
  `server.env` ausgeben. Dazu Strukturtest (keine Schreib-SQL, keine Geheimnisse).
- Danach dem Leitstand „startklar“ melden. Nach Hennings Lauf: Skript fahren, Protokoll in #376.

## Kimi (zurückgestellt)

Unverändert gegenüber `docs/context/ki-assistenten-mcp.md`, Abschnitt Kimi: nur DCR, Rücksprung der App undokumentiert. Für
die spätere DCR-Entscheidung: Beim Anmeldeversuch mit einem Kimi-Konto im Zugriffsprotokoll des Dienstes beobachten, ob ein
`POST` auf einen Registrierungsweg kommt (heute 404, kein `registration_endpoint`) und welche `redirect_uri` die Kimi-App an
`/oauth/auth` schickt. Kein Kimi-Konto vorhanden, kein Versuch in diesem Schritt.

## Risiken

- ChatGPT wählt statt CIMD die Variante mit `callback_id` (`https://chatgpt.com/oauth/{callback_id}/client.json`) oder DCR:
  dann 400 bei `/oauth/auth` bzw. kein Registrierungsweg. Erkennbar im Zugriffsprotokoll von nginx/Dienst.
- ChatGPT erwartet `private_key_jwt` (Standard seines Dokuments): unser Dienst lehnt das am Token-Weg mit `invalid_request` ab.
- Plan von Henning erlaubt keine eigenen Server (siehe Recherche).
- Der eingetragene Artikel landet in Hennings echten Listen (über Abholung und iCloud); nach dem Beleg wieder zurückziehen
  (`withdraw_item`, nur eigene Einträge).

## Analysis

Stand 2026-12-13, Phase 2 (Nachfolgesitzung). Art: Feature (Werkzeug + Anleitung), keine App-Änderung, nichts Sichtbares in
der App → keine Entwurfsvorschau nötig.

### Problem in zwei Sätzen

Der Dienst lässt ChatGPT seit dem Ausrollen von 82438df technisch zu, belegt ist aber nur die Anmeldeseite, kein echter Lauf.
Henning soll den Lauf in ChatGPT selbst machen; dafür braucht es eine verständliche Anleitung und ein nur lesendes Prüfskript,
das hinterher Anmeldung, Lesen, Eintragen und Ausführung in der App am Dienst belegt (oder die Stelle zeigt, an der es hing).

### Befunde (lesend am Server, 2026-12-13)

- `restock-server:82438df` läuft, `restock-db` postgres 18.7.
- `oauth_records` mit ChatGPT-clientId: 0 (Nulllinie vor dem Lauf). `orders` mit „ChatGPT-Test 376“: 0.
- nginx-Zugriffsprotokoll lesbar für `hem` (Gruppe `adm`); 4 Altzeilen mit „chatgpt|openai“ vor dem Lauf, das Skript filtert
  daher ab einem Zeitpunkt und auf Restock-Pfade.
- Schema: `oauth_records(model, payload, account_id, created_at, consumed_at)`, `orders(kind, doc, created_at, claimed_at,
  reported_at, result)`, `transcripts(account_id, doc, generated_at)` (Migrationen 003, 005, 006).
- Vorbild für die Skriptform: `scripts/run-claude-*.sh`. Strukturtests stehen in `.github/workflows/ci.yml` im Schritt
  „Strukturtests (Python)“; der neue gehört in diese Liste.

### Betroffene Dateien

| Datei | Art | Zweck |
|---|---|---|
| `scripts/check-chatgpt-lauf.sh` | CREATE | nur lesendes Prüfskript über `ssh rennwienix` (Parameter: Zeitpunkt „seit“, Testname) |
| `scripts/test_check_chatgpt_lauf.py` | CREATE | Strukturtest: nur SELECT, keine Schreib-SQL, keine Geheimnis-Dateien, keine Ausgabe von Tokens, Kontokennung oder ganzem Payload |
| `.github/workflows/ci.yml` | MODIFY | neuen Strukturtest in die Liste |
| Issue #376 | Kommentar | Anleitung für Henning wörtlich, nach dem Lauf das Protokoll |

App-Code: 0 Zeilen. Skript ca. 80–110 Zeilen, Test ca. 60 Zeilen.

### Ausgabe des Skripts (je Schritt ja/nein mit Zeit)

1. Dienststand: Image-Tag, `/health`.
2. Verbunden/angemeldet: `oauth_records` je `model` mit ChatGPT-clientId seit T (nur Anzahl und erste/letzte Zeit).
3. Zugriffsprotokoll: Zeilen seit T auf `/.well-known/oauth-*`, `/oauth/*`, `/mcp` mit ChatGPT/OpenAI-Kennung, nur Methode,
   Pfad ohne Query, Status, Zeit.
4. Gelesen: `POST /mcp` 200 durch ChatGPT + Hennings Bericht, dass ChatGPT die Liste zeigt (welches Werkzeug lief, protokolliert
   der Dienst nicht).
5. Eingetragen: `orders` `add_items` mit Testname seit T → `created_at`, `claimed_at`, `reported_at`, `outcome`.
6. In der App angekommen: `transcripts.generated_at` nach `reported_at` und Abschrift enthält den Testnamen.

### Alternativen

- **A (Empfehlung): Prüfskript + Anleitung**, wie oben. Wiederholbar für die nächste KI, Nachweis vom Werkzeug statt von Hand.
- **B: Abfragen einmal von Hand nach Hennings Lauf.** Weniger Aufwand, aber nicht wiederholbar, Nachweis handgesetzt. Verworfen.
- **C: Werkzeugaufrufe im Dienst protokollieren** (Werkzeug, Client), damit „gelesen“ exakt belegt ist. Ändert Dienstcode und
  Datenschutztext → eigenes Issue, falls Zugriffsprotokoll + Bericht nicht reichen.
- Kippende Entscheidung: ADR-0001 (nur CIMD, kein DCR). Wählt ChatGPT DCR oder die `callback_id`-Kennung, zeigt das Skript
  400/404 am Anmeldeweg; dann geht die DCR-Frage zum PO (wie bei Kimi), nicht in diesen Workflow.

### Risiken (ergänzt)

- Hennings Abo erlaubt keinen eigenen MCP-Server (offiziell nur Business/Enterprise/Edu): Befund, kein Fehler.
- Token-Weg mit anderer Client-Authentisierung → 400 auf `/oauth/token`, im Skript sichtbar.
- nginx-Log ohne Host-Feld → Filter zusätzlich auf Restock-Pfade.

### Scope

Innerhalb der Grenzen (kein App-Code, ≤ 4 Dateien). Issue #376 bleibt nach diesem Workflow offen, solange Kimi zurückgestellt
ist (AC „je KI ein Protokoll“); dieser Workflow liefert das ChatGPT-Protokoll.

### Empfehlung

Variante A. Reihenfolge: Spec → Strukturtest rot → Skript → Lauf des Skripts gegen den Server (Nulllinie: alles „nein“ seit
jetzt) → Anleitung als Kommentar in #376 → Leitstand „startklar“.
