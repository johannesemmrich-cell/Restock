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
