# Context: chore-315-bibliotheken (Issue #315, Epic #279, D4b)

## Auftrag
`oidc-provider`, `@types/oidc-provider`, `@modelcontextprotocol/server` und `/client` anheben, MCP-Revision 2026-07-28 im Test
belegen, Prüfliste und Vertrag nachziehen; danach Ausrollen auf `rennwienix` (Rückweg-Abbild `restock-server:08f244e`), Tür und
Kontogrenze unverändert, Anmeldung von Claude und ChatGPT live prüfen.

## Betroffene Stellen
- `server/package.json`, `server/package-lock.json`: vier Fassungen, exakt.
- `server/src/oauth-provider.ts`: `clientIdMetadataDocument.ack` (`draft-02`).
- Tests: `oauth-provider.test.ts` („abhaengigkeit exakt gepinnt“, „cimd und resource streng“), `anmeldung-rand.test.ts` („mcp revisionen“).
- `docs/claude-anmeldung-pruefliste.md` (Nr. 2, 11), `docs/vertrag/claude-verbindung.md`, `docs/context/projektwissen.md`.
- Ausrollen: `henemm-infra/scripts/deploy-restock.sh`, `RS_COMMIT`.

## Ausgangslage
- Server: `restock-server:08f244e` läuft, Abbild `82438df` liegt ebenfalls noch.
- 488 von 488 Dienst-Tests grün auf `9c99dd3`.

## Analyse (gemessen am 2026-12-15 in einer Wegwerf-Kopie)

### Fassungen
Seit dem Anlegen des Issues sind neuere erschienen: `oidc-provider` 9.16.1 (2026-12-07, zwei Korrekturen über 9.16.0: einzelne
ACR-Werte, Typ des festen Client-Adapters), `@types/oidc-provider` 9.16.1, MCP-Pakete 2.5.0 (2026-12-08). `npm audit`: 0 Befunde.

### Was sich für uns ändert
| Änderung | Wirkung hier |
|---|---|
| CIMD Draft -03 | `ack` muss `draft-03` heißen, sonst startet der Aussteller nicht (gemessen: die meisten Tests rot). Neu abgelehnt: Dokument-Adresse ohne Pfad, `token_endpoint_auth_methods_supported` mit einem Verfahren mit geteiltem Geheimnis. Claudes echtes Dokument (abgerufen 2026-12-15) trägt nur `token_endpoint_auth_method: none` und bleibt gültig. ChatGPT steht in der festen Liste, sein Dokument wird nicht abgerufen. |
| `offline_access` muss gewährt sein | betrifft nur die Vorgabe von `issueRefreshToken`; wir setzen eine eigene Regel. |
| `redirect_uri` darf bei S256 am Token-Weg fehlen | lockerer, Schutz ist PKCE; ein falscher Wert bleibt `invalid_grant`. |
| Prüfung der Ressource vor der Rotation | ein Fehlgriff verbraucht das Refresh-Token nicht mehr. |
| `iss` in der Autorisierungsantwort | sendet schon 9.13.3; bisher ohne Test. |
| MCP 2026-07-28 | `createMcpHandler` bedient sie schon in 2.4.0 ohne Zutun. Sie kennt kein `initialize`: Anfragen tragen die Revision in `_meta` und in den Köpfen `MCP-Protocol-Version`, `Mcp-Method`, `Mcp-Name`. `initialize` mit 2026-07-28 ohne Kopf wird auf 2025-11-25 ausgehandelt, mit Kopf 400 `-32020`. Unverändert zwischen 2.4.0 und 2.5.0. |
| MCP 2.5.0 | neue Abhängigkeit `@opentelemetry/api`; nur aktiv mit `openTelemetry: true`, das setzen wir nicht. |

Nach Anheben und `draft-03`: 487 von 488 grün, rot nur der Versions-Test.

### Bestehende Verbindungen und Rückweg
Token aus 9.13.3 gegen 9.16.1 und umgekehrt, gleiche Datenbank: `/mcp` 200, Erneuern 200, danach `/mcp` 200, in beiden Richtungen.
Keine Migration; der Rückweg auf `08f244e` ist damit offen.

### Nebenbefund
Verbindungen enden mit der Browser-Sitzung (14 Tage); besteht in beiden Fassungen. Eigenes Issue #393, nicht Teil dieser Änderung.

## Alternativen
- **A (gewählt):** neueste Korrekturstände 9.16.1 und 2.5.0. Das Ziel des Issues ist die aktuelle Fassung, und 9.16.1 ist nur ein Korrekturstand.
- **B:** genau 9.16.0 wie im Issue-Titel: gleiche Umstellung, zwei bekannte Fehler mehr.
- **C:** `legacy: "reject"` (nur noch 2026-07-28): schließt Programme aus, die mit `initialize` beginnen; verworfen.
Kippt: E2 aus #284 („bleibt bei 9.13.3“), dort ausdrücklich bis zu diesem Issue befristet.

## Risiken
- Live-Anmeldung bei claude.ai und ChatGPT ist im Test nur nachgestellt; der Beleg folgt nach dem Ausrollen.
- claude.ai hält Discovery-Dokumente etwa 5 Minuten im Cache.

## Umfang
App-Code des Dienstes: 1 Zeile, 2 Paketdateien. Rest Tests und Doku. Risiko hoch (Anmeldung): Gegenprüfung mit zwei Runden.
