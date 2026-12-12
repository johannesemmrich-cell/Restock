# Kontext: feat-375-ki-liste (Issue #375, Epic #359 S2)

## Auftrag

Der Dienst lässt neben Claude eine feste Liste weiterer KI-Programme an die MCP-Anmeldung. PO-Entscheidung 2026-12-12:
**nur ChatGPT zusätzlich**, kein offenes Registrieren (DCR). Kimi ist zurückgestellt (braucht DCR, Befund in
`docs/context/ki-assistenten-mcp.md`, Abschnitt Kimi; vermerkt in #376). Kein echter End-to-end-Test (#376).
Ausrollen nur über den üblichen Auslieferungsweg.

## Betroffene Stellen

- `server/src/oauth-provider.ts`: `allowFetch` lässt nur `https` auf `claude.ai` zu; `clientAuthMethods: ["none"]`;
  `issueRefreshToken` nur für `none`; Bibliothek `oidc-provider` 9.13.3 mit `clientIdMetadataDocument` (draft-02).
  Weitere Hooks der Bibliothek: `allowClient(ctx, client)` nach dem Bau des Clients (Rücksprünge prüfbar), `cacheDuration`.
- `server/test/oauth-provider.test.ts` (Test `cimd und resource streng`, Schein-Dokumente je URL, zählt geholte URLs),
  weitere Anmeldetests `anmeldung*.test.ts`, `oauth-interaction.test.ts` mit `claude.ai`-Kennungen.
- `docs/vertrag/claude-verbindung.md`, Abschnitt „Anmeldung von Claude (D4)“ (Zeilen ~669–690): nennt nur claude.ai,
  `redirect_uri` genau `https://claude.ai/api/mcp/auth_callback`.
- `docs/specs/services/claude-dienst-anmeldung.md` (Spec der Anmeldung).
- Zustimmungsseite (`oauth-consent.ts`) nennt den Antragsteller über den Host der `client_id`, nie über `client_name`:
  zeigt für ChatGPT also `chatgpt.com`; keine Textänderung nötig (Texte sind S4–S6, #377–#379).

## Befunde (2026-12-12)

1. **ChatGPT-Client-Dokument** (`https://chatgpt.com/oauth/client.json`, selbst abgerufen):
   `redirect_uris: ["https://chatgpt.com/connector_platform_oauth_redirect"]`, `token_endpoint_auth_method: "private_key_jwt"`,
   `token_endpoint_auth_methods_supported: ["none","private_key_jwt"]`, `grant_types` mit zusätzlich `jwt-bearer`,
   `jwks_uri: https://chatgpt.com/oauth/jwks.json`.
2. **Probe gegen die Bibliothek** (Skript im Scratchpad, echte Bibliothek, ES256-Schlüssel wie im Dienst):
   - Dokument unverändert, Dienst nur `none` → **abgelehnt**: `invalid_client_metadata: token_endpoint_auth_method must be 'none'`.
     Mit der heutigen Konfiguration käme ChatGPT also nicht einmal bis zur Anmeldung, selbst wenn `allowFetch` es zuließe.
   - Dienst `none` + `private_key_jwt` → angenommen, Client ist dann vertraulich (`private_key_jwt`), braucht Signaturprüfung
     gegen ChatGPTs JWKS (zweiter Abruf bei chatgpt.com), und `issueRefreshToken` gäbe heute kein Refresh-Token.
   - Dokument mit `token_endpoint_auth_method: "none"` → angenommen, `grant_types` auf `authorization_code`, `refresh_token`
     reduziert, Rücksprung wie im Dokument.
3. **OpenAI-Doku** (https://developers.openai.com/plugins/build/auth): ChatGPT wählt die Methode aus der Schnittmenge von
   `token_endpoint_auth_methods_supported` des Servers und seines Dokuments; das einzelne Feld ist nur „Vorzug während des
   Übergangs“. Unser Dienst meldet nur `none` → ChatGPT nimmt `none`.
4. **RFC 9207:** `oidc-provider` meldet `authorization_response_iss_parameter_supported: true` und setzt `iss` in Erfolgs- und
   Fehlerantworten (`actions/discovery.js`, `shared/authorization_error_handler.js`, `actions/authorization/respond.js`).
   Damit gilt für uns die feste Adresse `https://chatgpt.com/oauth/client.json` und der feste Rücksprung (kein `{callback_id}`).

## Lösungsrichtungen (für die Analyse)

- **A (Empfehlung):** Feste Liste zugelassener Programme in `oauth-provider.ts`: je Eintrag genaue Dokumentadresse bzw. Herkunft
  und erlaubte Rücksprünge. Für ChatGPT das geholte Dokument auf die öffentliche Anmeldung (`none`) festlegen (Dokument erlaubt sie
  ausdrücklich) und die Rücksprünge in `allowClient` gegen die Liste prüfen. Dienst bleibt „nur `none`“.
- **B:** `private_key_jwt` einschalten und ChatGPT als vertraulichen Client führen: mehr Fläche (JWKS-Abruf, Signaturprüfung,
  Refresh-Regel ändern), Wahl der Methode durch ChatGPT ungewiss, Claude-Pfad berührt.

## Risiken

- Sicherheit: Änderung an der Zulassung von OAuth-Clients → voller Prozess, Gegentests für jedes Programm außerhalb der Liste
  (andere Pfade auf chatgpt.com, `{callback_id}`-Dokumente, fremde Rücksprünge, Unterdomänen, `http`).
- Ein späteres Ändern von ChatGPTs Dokument (z. B. anderer Rücksprung) sperrt ChatGPT aus, bis die Liste nachgezogen ist.
- Kein echter Test gegen ChatGPT (#376); nichts auf Hennings Geräten.
