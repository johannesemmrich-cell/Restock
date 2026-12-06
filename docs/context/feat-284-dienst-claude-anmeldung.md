# Kontext: #284 (Epic #279, Schritt D4) – Dienst: Anmeldung von Claude

Stand 2026-12-06. Zweig `feat/284-dienst-claude-anmeldung`, aufgebaut auf `feat/282-dienst-konto` (PR #309, D2).

## Auftrag

claude.ai kann den Konnektor verbinden: OAuth 2.1 (PKCE, CIMD, `offline_access`), Anmeldung mit Apple im Browser, eigene
Zustimmungsseite, Token für Claude. Vorlage vollständig übernehmen, jede Eigenheit der Prüfliste mit einem Test sichern.

## Vorlage (henemm/Meditationstimer @ d3888a1, dort aus loose-ends @ 24a6da6)

| Datei der Vorlage | Zeilen | Rolle | Anpassung für Restock |
|---|---|---|---|
| `server/src/oauth-provider.ts` | 158 | Aussteller (oidc-provider 9.13.3): CIMD nur von claude.ai, PKCE S256, opake Token, Refresh rotiert, eine Ressource | Scope `restock` statt `habits` |
| `server/src/oauth-adapter.ts` | 103 | Speicher des Ausstellers auf einer Tabelle, Kennungen nur als SHA-256 | keine |
| `server/src/oauth-resource.ts` | 50 | Ressourcen-Metadaten (RFC 9728), Tür mit `WWW-Authenticate` | `publicUrlFromEnv` gibt es schon in `config.ts` (Pflicht), entfällt hier |
| `server/src/oauth-interaction.ts` | 171 | Hinweg zu Apple (Zustand in der Datenbank), Abschluss mit Ticket | keine |
| `server/src/oauth-return.ts` | 152 | Apples `form_post`, Ticket, 303 auf `finish` | `allowedSubs` ist Pflicht (Tür von D2) |
| `server/src/oauth-consent.ts` | 116 | Zustimmungsseite, nennt den Host der `client_id` | Seitentext für Restock |
| `server/migrations/005_accounts.sql` (Teil `oauth_records`) | 17 | Tabelle des Ausstellers | eigene Migration `004_oauth.sql` (003 nimmt #283) |
| `server/src/main.ts` (Teile `mountIssuer`, `interactionFor`, `returnFor`, `mcpRoute`, `rejectAll`) | – | Einhängen vor der Brücke, Fehlerfenster, feste Ereignisnamen im Log | in die Routentabelle von D1/D2 einpassen |
| `server/src/accounts.ts` (`deleteAccount`) | – | räumt OAuth-Zeilen, die nur über `grant_id` am Konto hängen | eine Zeile ergänzen |
| `DOCS/claude-anmeldung-pruefliste.md` | 56 | 30 Eigenheiten, je Test oder Betriebsschritt | nach `docs/claude-anmeldung-pruefliste.md`, Zuordnung auf Restock-Tests, Betrieb = B2 (#296) |
| Tests `oauth-*.test.ts` (5), `anmeldung*.test.ts` (3), `main-doors.test.ts` | rund 3 760 | sichern die Eigenheiten | übernehmen; Stellen, die MCP-Werkzeuge oder Lieferungen von Healthy Habits brauchen, anpassen |

## Was im Restock-Dienst schon liegt (D1, D2)

- `apple.ts`, `apple-client.ts` (mit `authorizeUrl`, `appleReturnUrl`, `redirectUri` beim Einlösen), `apple-jwks.ts`,
  `apple-vault.ts`, `auth.ts`, `health.ts`, `migrate.ts`: bis auf die Kopfzeile wortgleich mit der Vorlage.
- `accounts.ts`: Tür nur als Pflicht-Liste (`admit(pool, sub, allowed)`), kein „erstes Konto“. `ALLOWED_APPLE_SUBS` fehlt →
  Dienst startet nicht.
- `config.ts`: `PUBLIC_URL` ist Pflicht.
- `main.ts`: Routentabelle `ROUTES` (`/health`, `/app/ping`, `/auth/*`), noch kein Zweig für den Aussteller.
- Migrationen `001_accounts.sql`, `002_apple_tokens.sql`.
- Abhängigkeiten: nur `pg`. Neu nötig: `oidc-provider` 9.13.3, `@types/oidc-provider` 9.13.1 und
  `@modelcontextprotocol/server` 2.4.0 (liefert `requireBearerAuth` und die Fehlerarten der Tür).
- Tests laufen ohne Docker über `server/scripts/test-local.sh` (Wegwerf-Postgres aus Homebrew).

## Unterschiede zur Vorlage, die die Übernahme berühren

1. **Kein MCP in D4.** `/mcp` mit Werkzeugen kommt in D5 (#285). Die Vorlage prüft mehrere Eigenheiten über Werkzeugaufrufe
   (voller Durchlauf bis `delivery_status`, Ende-zu-Ende „Claude liefert, App holt ab“, Nr. 11 `initialize` in drei Revisionen).
2. **Tür ist Pflicht.** Nr. 30 der Prüfliste (Zeitfenster „erstes Konto“) gibt es hier nicht; an ihre Stelle tritt die Zusage
   aus D2 (ohne Liste kein Start), zu belegen über die bestehenden Tests und den Web-Weg.
3. **Routentabelle statt `doors()`.** `testmodus.test.ts` hält die Liste der erreichbaren Wege fest.
4. **Parallel #283** (Sitzung `restock-b4`, w17): nimmt `003_transcripts.sql`, fasst `main.ts` (ein Eintrag in `ROUTES`),
   `accounts.ts` (Kommentar), `test/fixtures.ts`, `testmodus.test.ts`, Dockerfile, `server.yml`, CLAUDE.md an. Abgestimmt am
   2026-12-06: #284 nimmt `004`, erweitert `RouteDeps` nur additiv.

## Risiken

- Größe: rund 750 Zeilen Dienst-Code und 3 700 Zeilen Tests. Die 250-Zeilen-Grenze des Epics gilt für App-Code; hier ist es
  eine Übernahme, die Abweichungen von der Vorlage bleiben klein und werden je Datei in Zeile 1 benannt.
- Echte Anmeldung gegen Apple und claude.ai ist erst in B2 (#296) möglich; D4 belegt alles im Prozess mit Schein-Apple und
  Schein-claude.ai.
- Keine Geheimnisse: Testschlüssel werden zur Laufzeit erzeugt, `test/secrets.test.ts` aus D2 prüft das Repo.

## Analysis

Stand 2026-12-06. Art: Feature (Übernahme). Quellen: Vorlage `henemm/Meditationstimer` @ d3888a1 (Abzug gelesen), Bestand
`server/` dieses Zweigs, Vertrag und Specs D1/D2, Web-Recherche vom 2026-12-06.

### Recherche (Stand der Schnittstellen)

| Punkt | Stand | Folge für D4 |
|---|---|---|
| claude.ai Custom Connector | Rücksprung `https://claude.ai/api/mcp/auth_callback`; CIMD nur bei `client_id_metadata_document_supported: true` und `none`; S256; 401 mit `WWW-Authenticate` + `resource_metadata`; nur erster Eintrag von `authorization_servers`; Refresh rotiert, `invalid_grant`; Abruf aus 160.79.104.0/21. Quelle: https://claude.com/docs/connectors/building/authentication.md | deckt sich mit der Prüfliste, keine Abweichung |
| `offline_access` | gehört in die Metadaten des Ausstellers, nicht in die Scopes der Ressource oder die 401-Antwort (MCP-Spec) | Vorlage hält das ein (Ressource nennt nur ihren Scope); als Test festhalten |
| MCP-Revisionen | 2026-07-28 ist „current“ (zustandslos, kein `initialize`, `iss` nach RFC 9207 empfohlen, DCR veraltet). Ob claude.ai sie spricht, ist unbelegt. Quelle: https://modelcontextprotocol.io/specification/versioning | D4 sichert die drei Revisionen der Prüfliste (Nr. 11); 2026-07-28 und `iss` gehen ins Folge-Issue |
| `oidc-provider` | neueste 9.16.0 (2026-12-01); 9.15.0 hebt CIMD auf Draft -03 (`ack` ändert sich), 9.16.0 verlangt gewährtes `offline_access` für Refresh-Token; keine Advisories. Quelle: https://github.com/panva/node-oidc-provider/blob/main/CHANGELOG.md | D4 bleibt bei 9.13.3 (siehe E2) |
| `@modelcontextprotocol/server` | 2.4.0 ist die neueste | wie Vorlage |
| Apple im Web (`form_post`) | nichts Neues gefunden (nur Suchtreffer, keine Apple-Aussage) | wie Vorlage |

Nicht belegt: die genaue CIMD-Adresse, die claude.ai heute sendet (Vorlage und ihr Betrieb nennen
`https://claude.ai/oauth/mcp-oauth-client-metadata`; `allowFetch` prüft ohnehin nur https + Host claude.ai), und ob eine
Rücksprung-Adresse unter claude.com kommt. Beides sind Betriebspunkte für B2 (#296).

### Entscheidungen

| Nr | Frage | Varianten | Entscheidung |
|---|---|---|---|
| E1 | Was liegt in D4 hinter `/mcp`? | (a) nur Tür, dahinter 404/501: Nr. 11 ohne Test · (b) kleinster MCP-Handler ohne Werkzeuge, rund 25 Zeilen: 29 von 30 Punkten mit Test oder Betriebsschritt · (c) `/mcp` erst in D5: Nr. 1, 8, 11 ohne Test | **(b)**: `src/mcp.ts` mit `createMcpHandler(() => new McpServer({ name: "restock", version }))`, keine Werkzeuge. Nur so wird ein ausgestelltes Token an der echten Tür geprüft. D5 (#285) hängt die Werkzeuge an. |
| E2 | Bibliotheksversion | (a) 9.13.3 exakt wie Vorlage, im Betrieb erprobt, Tests passen · (b) 9.16.0: 3–6 Tests mit offenem Ausgang, Fehler nicht von Übernahmefehlern zu trennen | **(a)**. Aktualisierung (9.16.0, Draft -03, MCP 2026-07-28, `iss`) als ein Folge-Issue für beide Dienste. |
| E3 | Migrationsnummer | `migrate.ts` verweigert Lücken, 004 ohne 003 startet nicht. (a) auf dem Zweig `003_oauth.sql`, beim Nachziehen nach #283 in `004` umbenennen · (b) Zweig auf `feat/283` umhängen · (c) Platzhalter-003 | **(a)**. Nichts ist ausgerollt, die Umbenennung ist folgenlos; eine Doppelnummer lehnt `migrate.ts` laut ab. Kein Test nennt die Nummer fest. Ist #283 beim Einreichen noch nicht auf main, bleibt es nach Absprache bei 003 und #283 nimmt 004. |
| E4 | Feste Listen in `testmodus.test.ts`, `ROUTES` | (a) Listen bewusst erweitern · (b) Wächter lockern | **(a)**: Aussteller-Pfade (`/oauth/*`, zwei Discovery-Dokumente) zweigen wie in der Vorlage vor `bridge()` ab und stehen nicht in `ROUTES`; `/mcp` und der Metadatenpfad der Ressource werden Einträge 6 und 7; `OAUTH_COOKIE_KEYS`, `OAUTH_SIGNING_JWK` in `allowedNames`; `oauthKeysFromEnv` in die erlaubten `process.env`-Empfänger; in `oauth-provider.ts` Literalzugriff `env.OAUTH_…` statt `env[KONSTANTE]`. |
| E5 | Vorlage-Tests, die Werkzeuge, Lieferungen oder Abschriften brauchen | streichen · alle umbauen · gemischt | **gemischt**: umbauen auf `initialize` bzw. `/app/ping`: „voller durchlauf“, „refresh rotiert“, Kern von „ende zu ende“ (ein Konto über App und Web), „verbindung trennen“, zwei Kreuz-Tests, „mcp revisionen“, `main-doors`. Mit Vermerk „folgt in D5 (#285)“: `oauth-resource` „konto durchgereicht“, „konten getrennt“, Kreuz-Test „Token von A sieht nur A“. Entfällt: „tuer ohne liste: erstes konto“ und `publicUrlFromEnv`-Test der Vorlage (durch `config.test.ts` aus D1 gedeckt). |
| E6 | Prüfliste Nr. 30 (Zeitfenster erstes Konto) | – | gibt es hier nicht (Tür ist Pflicht). Zeile bleibt mit Vermerk und den Gegentests: Start ohne Liste scheitert (`konto.test.ts`), fremde Kennung bekommt über Web kein Token und hinterlässt nichts (`anmeldung.test.ts`). |

Geprüfter Einwand der Bewertung: `createSession`/`findOrCreate` kommen in den sechs `oauth-*.ts` der Vorlage nicht vor
(grep), der Wächter in `testmodus.test.ts` und die Image-Prüfung in `server.yml` bleiben unberührt.

### Betroffene Dateien

| Datei | Art | Inhalt |
|---|---|---|
| `server/src/oauth-adapter.ts`, `oauth-consent.ts`, `oauth-interaction.ts`, `oauth-provider.ts`, `oauth-resource.ts`, `oauth-return.ts` | neu (Übernahme, rund 750 Zeilen) | Zeile 1 nennt Herkunft und Anpassung. Anpassungen: Scope `restock`, Seitentext, `allowedSubs` Pflicht, kein `publicUrlFromEnv`, Literalzugriff auf die zwei Umgebungsnamen |
| `server/src/mcp.ts` | neu (rund 25 Zeilen) | Handler ohne Werkzeuge |
| `server/migrations/003_oauth.sql` (später 004) | neu | Tabelle `oauth_records` wortgleich |
| `server/src/main.ts` | ändern | `StartOptions.oauth`, `isIssuerPath` vor `bridge()`, `mountIssuer`, `interactionFor`, `returnFor`, `mcpRoute`, Tür `bearerGate`, `ROUTES` + 2, `RouteDeps` nur additiv, Schlüssel aus der Umgebung, Kopfkommentar |
| `server/src/accounts.ts` | ändern (1 Anweisung) | `deleteAccount` räumt OAuth-Zeilen, die nur über `grant_id` am Konto hängen |
| `server/package.json`, `package-lock.json` | ändern | `oidc-provider` 9.13.3, `@modelcontextprotocol/server` 2.4.0; dev: `@types/oidc-provider` 9.13.1, `@modelcontextprotocol/client` 2.4.0 |
| `server/test/oauth-*.test.ts` (5), `anmeldung*.test.ts` (3), `main-doors.test.ts` | neu (Übernahme, 117 Tests in der Vorlage) | Start-Helfer mit Tür-Liste, Kennungen und Texte für Restock, Umbauten nach E5 |
| `server/test/fixtures.ts`, `testmodus.test.ts`, `konto.test.ts` | ändern | `OWN_TABLES` + `oauth_records` samt Füllung; Listen nach E4 |
| `.github/workflows/server.yml`, `server/scripts/dev-up.sh` | prüfen, klein ändern | Image-Prüfung kennt die neuen Abhängigkeiten; `dev-up.sh` entfernt die OAuth-Namen schon |
| `docs/claude-anmeldung-pruefliste.md` | neu | 30 Zeilen, je Test in diesem Repo, Betriebsschritt B2 (#296) oder Vermerk |
| `docs/vertrag/claude-verbindung.md`, `CLAUDE.md`, `docs/specs/services/claude-dienst-anmeldung.md` | ändern / neu | Wege der Anmeldung, Absatz D4, Spec |

Überschneidung mit #283 (Zweig `feat/283-dienst-abschrift`, Stand der Abstimmung 2026-12-06): `main.ts` (ein
`ROUTES`-Eintrag), `fixtures.ts` (`OWN_TABLES`), `testmodus.test.ts` (Routenliste), `server.yml`, `CLAUDE.md`, Vertrag.
#283 fasst `accounts.ts`, `package.json` und die Lock-Datei nicht an. Die Routenliste in `testmodus.test.ts` ändern beide
in derselben Zeile; beim Nachziehen von Hand zusammenführen.

### Reihenfolge (jeder Schritt lauffähig)

1. Abhängigkeiten, Migration, `oauth-adapter.ts` mit Test, `OWN_TABLES`, `deleteAccount`.
2. Schlüssel aus der Umgebung, Wächter-Listen, Versions-Test.
3. Aussteller (`oauth-provider.ts`), Einhängen vor `bridge()`, Fehlerfenster, 503 ohne Schlüssel und vor der Migration.
4. Hinweg zu Apple, Rückweg mit Ticket, Zustimmungsseite, Tür.
5. Ressourcen-Metadaten, Tür `/mcp`, `mcp.ts`, `ROUTES`.
6. Durchgehende Tests (`anmeldung*`, `main-doors`).
7. Prüfliste, Vertrag, CLAUDE.md, `server.yml`.

### Risiken

- **Mittel.** Viel Code auf einmal, aber wortnah aus einem Dienst in Betrieb; die Abweichungen sind wenige und einzeln
  benannt. Größtes Einzelrisiko ist das Einhängen in `main.ts` (anderer Aufbau als in der Vorlage: Routentabelle, Pflicht-Tür).
- Echte Gegenstellen (Apple, claude.ai) erst in B2 (#296); D4 prüft gegen Schein-Apple und Schein-claude.ai im Prozess.
- Einreichen hängt an #309 (D2), dessen Prüfung derzeit einen roten Lauf zeigt, und an der Reihenfolge mit #283.
- Neue Laufzeit-Abhängigkeiten (`oidc-provider`, MCP-SDK) vergrößern das Image; der Dienst hatte bisher nur `pg`.
- Bekannte Grenze aus D2 gilt auch hier: Wird eine Kennung aus der Tür gestrichen, bleiben ihre Claude-Token bis zum Ablauf
  gültig (Access 1 h, Refresh 30 Tage); wirksam sperrt nur das Löschen des Kontos. Die Tür je Anfrage ist Issue #310.

### Folgearbeit (ein Issue, nicht Teil von D4)

Aussteller aktualisieren, für beide Dienste: `oidc-provider` 9.16.0 (CIMD Draft -03, `offline_access`-Regel), MCP-Revision
2026-07-28 (zustandslos), `iss` in der Antwort (RFC 9207).
