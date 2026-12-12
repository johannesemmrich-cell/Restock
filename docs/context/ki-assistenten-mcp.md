# Andere KI-Assistenten an der Restock-Verbindung (Recherche, Stand 2026-12-12)

Issue #374 (Epic #359). Frage: Welche KI-Assistenten außer Claude nehmen eine eigene MCP-Adresse wie die von Restock an, wie melden sie sich an, dürfen sie schreiben, welches Abo braucht es? Gilt gleich für Loose Ends (dieselbe Sperre in `server/src/oauth-provider.ts`, `allowFetch` nur `claude.ai`).

**Ausgangslage unseres Dienstes:** OAuth 2.1 mit PKCE S256, öffentliche Clients (`none`), Ressource `<PUBLIC_URL>/mcp`, Anmeldung des Programms **nur** über ein Client-Dokument (CIMD, `client_id` ist eine `https`-Adresse), geholt nur von `claude.ai`. Keine dynamische Registrierung (DCR, RFC 7591), keine fest eingetragenen Clients. Refresh-Token rotieren.

Keine der Quellseiten trug ein festes Datum; alle am 2026-12-12 gelesen. Vor Gebrauch erneut prüfen.

## ChatGPT (OpenAI)

| Punkt | Befund | Quelle |
|---|---|---|
| Anmeldearten | CIMD, DCR oder vordefinierter Client; CIMD ist „preferred“, wenn der Server `client_id_metadata_document_supported: true` meldet | https://developers.openai.com/plugins/build/auth |
| Client-Dokument | `https://chatgpt.com/oauth/client.json` (bei Servern mit RFC 9207, also `iss` in der Autorisierungsantwort), sonst `https://chatgpt.com/oauth/{callback_id}/client.json` | ebd.; Dokument am 2026-12-12 selbst abgerufen |
| Rücksprung | `https://chatgpt.com/connector_platform_oauth_redirect` (mit RFC 9207), sonst `https://chatgpt.com/connector/oauth/{callback_id}` | ebd. und `client.json` |
| Token-Anmeldung | Dokument nennt `private_key_jwt` als Standard, `none` als unterstützt; die Doku sagt, `none` gehe bei CIMD | `client.json`, Auth-Seite |
| Ressource, PKCE | sendet `resource`, verlangt S256, liest `/.well-known/oauth-protected-resource` | Auth-Seite |
| Wer darf eigene Server anlegen | Hilfe-Center: „Business and Enterprise/Edu customers on ChatGPT web“, nur Web, nicht mobil; Entwicklermodus nicht mehr nötig | https://help.openai.com/en/articles/12584461 |
| Schreiben | ja; ChatGPT fragt je nach Berechtigung und Lage nach, riskante Aktionen können gesperrt sein | ebd. |

Widersprüche: Ein Beitrag eines OpenAI-Mitarbeiters (https://community.openai.com/t/1402157, 2026-10-01) sagt „all eligible users“ ohne Abo-Liste; Drittquellen nennen für Plus/Pro nur Lesen. Ob Privatkunden (Free, Plus, Pro) eigene Server anlegen dürfen, ist **nicht offiziell belegt**.

**Folge für uns:** technisch fast passend. Nötig: `chatgpt.com` als Herkunft des Client-Dokuments zulassen (genau die Adresse `https://chatgpt.com/oauth/client.json`), Rücksprung `https://chatgpt.com/connector_platform_oauth_redirect`, `iss` in der Autorisierungsantwort sicherstellen, `none` als Token-Anmeldung gegen ein Dokument mit Standard `private_key_jwt` prüfen. Test braucht ein Business-Konto (oder den Nachweis, dass Plus genügt).

## Gemini (Google)

| Punkt | Befund | Quelle |
|---|---|---|
| Wer darf | 18+, **nur USA**, privates Google-Konto (nicht Arbeit/Schule), Gemini-Verlauf an, nur Englisch; Einrichtung nur im Web, Nutzung danach auch mobil; kein Abo genannt | https://support.google.com/gemini/answer/17209137 |
| Anmeldearten | DCR („For now … relies on Dynamic Client Registration“, `registration_endpoint` Pflichtfeld) oder Client-ID/Secret von Hand unter „Advanced features“; CIMD wird nicht unterstützt (nur in Fehlertexten erwähnt) | https://developers.google.com/connected-apps/mcp/oauth |
| Rücksprung | `https://oauth-redirect.googleusercontent.com/r/*` und `/a/*` (Platzhalterpfade, je Verbindung) | ebd. |
| Refresh-Token | soll **nicht** rotieren | ebd. |
| Schreiben | fragt derzeit vor jeder Schreibaktion | Support-Seite |
| Gemini Enterprise | eigenes Produkt, Admin richtet ein, Rücksprung `https://vertexaisearch.cloud.google.com/oauth-redirect` | https://docs.cloud.google.com/gemini/enterprise/docs/connectors/custom-mcp-server/set-up-custom-mcp-server |

Risiken: Forenberichte (Aug–Okt 2026) über Anmeldungen, die nach dem Rücksprung hängen bleiben (https://discuss.ai.google.dev/t/177327).

**Folge für uns:** passt nicht ohne Umbau. Bräuchte DCR oder fest eingetragene Clients samt Platzhalter-Rücksprung, und keine rotierenden Refresh-Token. Für deutsche Nutzer derzeit gar nicht verfügbar.

## Mistral Le Chat

| Punkt | Befund | Quelle |
|---|---|---|
| Wer darf | eigene MCP-Verbindungen, nur Administrator; bei Free und Pro ist der Kontoinhaber Administrator | https://docs.mistral.ai/le-chat/knowledge-integrations/connectors/mcp-connectors |
| Anmeldearten | keine, Bearer/Basic oder „OAuth 2.1 (with dynamic client registration)“; CIMD nicht erwähnt | ebd. |
| Rücksprung | nicht dokumentiert | – |
| Schreiben | Werkzeuge als Lesen/Schreiben eingeteilt, Schreiben standardmäßig mit Nachfrage | ebd. |

**Folge für uns:** nur mit DCR möglich; Rücksprung erst bei einer Registrierung beobachtbar.

## Weitere (kurz)

- **Grok (xAI):** eigene Verbindungen „available to all Grok users“ (https://docs.grok.com/grok/connectors); Anmeldeart nicht dokumentiert.
- **Perplexity:** eigene Verbindungen in bezahlten Abos laut Drittquellen, offizielle Seite nicht gefunden; Anmeldung laut Drittquelle mit Client-ID/Secret von Hand.
- **Microsoft Copilot (privat):** keine eigenen MCP-Adressen in offiziellen Quellen.

## Empfehlung

**ChatGPT als einzige zweite KI** in die feste Liste (S2 #375): Es spricht schon die Anmeldeart unseres Dienstes (CIMD), die Änderung bleibt eine Erweiterung der Liste um genau eine Dokumentadresse und einen Rücksprung, ohne offenes Registrieren. Gemini und Mistral bleiben draußen, bis sie CIMD können oder der PO DCR beschließt. Vor S3 (#376) muss geklärt sein, welches ChatGPT-Konto testet (Business sicher, Plus unbelegt).

**Alternative:** DCR mit fester Liste erlaubter Rücksprung-Adressen (Google, Mistral, ChatGPT) bauen. Deckt Gemini und Mistral mit ab, kippt aber die Entscheidung „kein offenes Registrieren“ (#359, Schritt 2) und den Grundsatz aus Epic #279, die Anmeldung wie Loose Ends zu halten; dazu kämen nicht rotierende Refresh-Token für Gemini. Lohnt erst, wenn Gemini die Verbindung auch außerhalb der USA anbietet.

Texte (S4–S6) nennen danach nur ChatGPT und Claude, mit der Einschränkung „ChatGPT je nach Abo“.
