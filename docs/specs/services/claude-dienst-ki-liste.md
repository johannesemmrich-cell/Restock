---
entity_id: claude-dienst-ki-liste
type: feature
created: 2026-12-12
updated: 2026-12-12
status: draft
workflow: feat-375-ki-liste
tags: [feature, server, node, oauth, mcp, claude-verbindung]
---

# Claude-Verbindung: feste Liste weiterer KI-Programme an der Anmeldung, vorerst ChatGPT (Issue #375, Epic #359 S2)

## Approval

- [ ] Approved

Offenlegung für die Freigabe:

1. **Kleine Änderung im Dienst (`server/`), kein App-Code.** Rund 20 bis 30 Zeilen in `oauth-provider.ts`, rund 100 Zeilen Test, dazu Vertrag und
   Verweise. Die Grenze von 250 Zeilen App-Code ist nicht berührt.
2. **Sicherheitsrelevant:** die Zulassung von OAuth-Clients ändert sich. Deshalb stehen die Gegentests (alles außerhalb der Liste bleibt
   abgewiesen) als eigene Kriterien in dieser Spec.
3. **Entscheidung des Product Owners vom 2026-12-12:** nur ChatGPT zusätzlich zu Claude, kein offenes Registrieren (DCR), Kimi
   zurückgestellt (#376). Gewählt ist Variante C der Analyse (`docs/context/feat-375-ki-liste.md`): ChatGPT als **fest eingetragener** Client.
4. **Alternative, die eine Entscheidung kippen würde:** DCR mit fester Rücksprungliste (für Gemini, Mistral, Kimi nötig). Sie widerspricht der
   Entscheidung „kein offenes Registrieren“ und kommt erst mit dem Kontotest #376 wieder auf den Tisch.
5. **Restrisiko, ehrlich:** Es gibt keinen echten Lauf gegen ChatGPT (kein Konto, #376). Offen bleibt, ob ChatGPT wirklich die öffentliche
   Anmeldung (`none`) wählt und ob es mit der festen Kennung `https://chatgpt.com/oauth/client.json` ohne Abruf zurechtkommt. Beides folgt aus der
   Doku von OpenAI und aus dem Befund der Analyse, ist aber nicht am echten Programm geprüft. Ändert ChatGPT sein Dokument (etwa den Rücksprung),
   ist ChatGPT ausgesperrt, bis die Liste nachgezogen ist.
6. **Nichts auf Hennings Geräten geprüft.** Alles läuft im Prozess gegen Schein-Gegenstellen. Ausgerollt wird nur über den üblichen Weg (`server.yml`).

## Purpose

Der Dienst lässt neben Claude genau ein weiteres KI-Programm an die MCP-Anmeldung: ChatGPT. Die zugelassenen Programme stehen als benannte,
feste Liste in `server/src/oauth-provider.ts`; jedes andere Programm wird wie bisher schon vor jedem Abruf abgewiesen. ChatGPT kommt bis zur
Zustimmungsseite, tauscht den Code, erneuert sein Token und kann es widerrufen, ohne dass der Dienst bei `chatgpt.com` etwas abruft.

## Source

- **File:** `server/src/oauth-provider.ts`
- **Identifier:** `configuration` (neuer Eintrag `clients` aus einer benannten Liste fest eingetragener Programme), `allowFetch` (unverändert für Claude)

## Dependencies

| Entity | Type | Purpose |
|--------|------|---------|
| `claude-dienst-anmeldung` (D4, #284) | Spec, Basis | Aussteller, Zustimmungsseite, Token-Wege, Tür; bleibt gültig, bekommt einen Verweis |
| `oidc-provider` 9.13.3 | npm, Laufzeit, exakt | `Client.find` sucht zuerst statische Clients (`configuration.clients`), dann den Adapter, erst danach CIMD (`lib/models/client.js`, Zeilen 572 bis 613) |
| `server/scripts/test-local.sh` | Skript | Tests gegen echtes Postgres (eigenes Schema je Test) |
| `server/test/oauth-provider.test.ts`, `anmeldung*.test.ts`, `oauth-interaction.test.ts` | Tests | Claude-Verhalten, bleibt unverändert grün; Vorbild für Hilfen (Schein-Dokumente, Zähler geholter Adressen) |
| `docs/vertrag/claude-verbindung.md`, Abschnitt „Anmeldung von Claude (D4)“ | Vertrag | nennt künftig die Liste mit beiden Kennungen und Rücksprüngen |
| `docs/claude-anmeldung-pruefliste.md` mit `server/test/pruefliste.test.ts` | Prüfliste | genau 30 Zeilen; jeder genannte Test muss als `test("…")` in der genannten Datei stehen |
| ChatGPT (`chatgpt.com`) | Gegenstelle | nur als Schein-Gegenstelle im Test; echter Lauf offen (#376) |

## Scope

### Nicht-Scope

- Offenes Registrieren (DCR), Kimi, Gemini, Mistral und jedes weitere Programm (#376).
- Vertraulicher Client mit `private_key_jwt` (Variante B der Analyse), Abruf des ChatGPT-Dokuments oder seiner Schlüssel.
- Texte der Zustimmungsseite (#377 bis #379), Datenschutztext, iOS-App. Die Seite nennt den Antragsteller über den Host der `client_id`, für ChatGPT also
  `chatgpt.com`; das ist ohne Änderung richtig.
- Echter Lauf gegen ChatGPT (#376), nginx und Betrieb (B2, #296).

### Affected Files

| File | Change Type | Description |
|------|-------------|-------------|
| `server/src/oauth-provider.ts` | MODIFY | benannte Liste fest eingetragener Programme (ChatGPT), `clients` der Konfiguration aus der Liste, Kommentar zu `allowFetch`; `allowFetch`, `clientAuthMethods`, `issueRefreshToken` bleiben |
| `server/test/anmeldung-chatgpt.test.ts` | CREATE | Ablauf für ChatGPT, Gegentests, Vorrang des statischen Eintrags, Discovery |
| `docs/vertrag/claude-verbindung.md` | MODIFY | Abschnitt D4: Liste mit beiden Kennungen und Rücksprüngen, Zeilen zu `/oauth/auth` und Metadaten |
| `docs/specs/services/claude-dienst-anmeldung.md` | MODIFY | Verweis auf diese Spec bei den HTTP-Wegen (`/oauth/auth`), AC-1 und AC-5 und den Risiken; Claude-Zusagen bleiben |
| `docs/claude-anmeldung-pruefliste.md` | MODIFY (klein) | Nr. 4 und Nr. 5 nennen zusätzlich den ChatGPT-Test; weiter genau 30 Zeilen |

### Estimated Changes

- Files: 5 (1 neu)
- LoC: App-Code rund +25/-2, Test rund +100, Doku rund +30/-3

## Implementation Details

### Die Liste

Eine benannte Konstante in `oauth-provider.ts` führt die fest eingetragenen Programme. Der Eintrag für ChatGPT:

- `client_id`: `https://chatgpt.com/oauth/client.json`
- `token_endpoint_auth_method`: `none` (der Dienst kennt nur diese Methode)
- `redirect_uris`: genau `["https://chatgpt.com/connector_platform_oauth_redirect"]`
- `grant_types`: `authorization_code` und `refresh_token`; `response_types`: `code`

Die Liste geht als `clients` in die Konfiguration. Die Bibliothek findet statische Clients vor dem Adapter und vor CIMD, also kein Abruf bei
`chatgpt.com`. Jede andere Adresse auf `chatgpt.com` (anderer Pfad, Query, Fragment, Unterdomäne, `evil-chatgpt.com`, `http`) ist kein statischer
Eintrag und von `allowFetch` nicht zugelassen, wird also abgelehnt, ohne dass etwas abgerufen wird.

### Was gleich bleibt

Claude bleibt über CIMD: `allowFetch` lässt nur `https` auf `claude.ai` zu, der Rücksprung bleibt `https://claude.ai/api/mcp/auth_callback`.
`clientAuthMethods` bleibt `["none"]`, PKCE bleibt Pflicht, die Discovery-Dokumente bleiben unverändert (`token_endpoint_auth_methods_supported`
genau `["none"]`, `client_id_metadata_document_supported: true`). `issueRefreshToken` bleibt (`none` und erlaubter Grant), also bekommt ChatGPT ein
Refresh-Token; der Widerruf (`allowedPolicy` je `clientId`) gilt unverändert, ebenso das Löschen des Kontos (Grants hängen am Konto).

### Warum die Rücksprünge bei beiden fest sind

`oidc-provider` meldet `authorization_response_iss_parameter_supported: true` und setzt `iss` in Antworten (RFC 9207). Damit gelten für ChatGPT eine feste
Adresse und ein fester Rücksprung (kein `{callback_id}`). Eine Kennung wird nur mit den Rücksprüngen ihres eigenen Eintrags angenommen: ChatGPTs Rücksprung
mit Claudes Kennung und umgekehrt scheitert schon in der Bibliothek, weil `redirect_uri` gegen den jeweiligen Client geprüft wird.

### Ablauf für ChatGPT (Test, Schein-Gegenstelle)

`GET /oauth/auth` mit `client_id` = feste Kennung, dem festen Rücksprung, `code_challenge` (S256) und `resource` = `<PUBLIC_URL>/mcp` führt zur Interaktion
und mit angemeldetem Konto zur Zustimmungsseite (Host `chatgpt.com`). „Zulassen“ liefert einen Code an den festen Rücksprung. `POST /oauth/token` ohne
Client-Geheimnis tauscht ihn gegen Zugriffs- und Refresh-Token; das Zugriffs-Token öffnet `/mcp`. Erneuern rotiert, das alte Token ergibt `invalid_grant`.
`POST /oauth/token/revocation` mit der Kennung von ChatGPT beendet das Token; mit einer anderen Kennung bleibt es unberührt.

## Expected Behavior

- **Input:** Anmeldung mit `client_id` `https://chatgpt.com/oauth/client.json` und dem festen Rücksprung. **Output:** Zustimmungsseite, danach Code, Zugriffs- und
  Refresh-Token wie bei Claude.
- **Abgewiesen** ohne Abruf bei `chatgpt.com` und ohne Weiterleitung zu einem fremden Ziel: jede andere Adresse, jeder andere Rücksprung, jede Anmeldeart außer
  `none`, jede Anfrage ohne PKCE.
- **Side effects:** Zeilen in `oauth_records` wie bei Claude (nur Hashes); kein Netzabruf an `chatgpt.com`.

## Test Plan

### Automated Tests (TDD RED)

Alle Tests in `server/test/anmeldung-chatgpt.test.ts`, gegen echtes Postgres, mit Schein-Gegenstellen und einem Zähler für jede vom Aussteller geholte Adresse
(Schein-`fetch`); Schlüssel entstehen zur Laufzeit. Rot vor der Umsetzung, weil die Liste fehlt.

- [ ] Test `chatgpt: voller durchlauf bis initialize`: GIVEN ChatGPT-Kennung und -Rücksprung mit PKCE WHEN Anmeldung, Zustimmung, Code-Tausch THEN Zustimmungsseite nennt `chatgpt.com`, Token öffnen `/mcp` (`initialize`), Zähler der geholten Adressen 0.
- [ ] Test `chatgpt: erneuern rotiert und widerruf wirkt`: GIVEN ein Refresh-Token von ChatGPT WHEN erneuern und widerrufen THEN neues Token gilt, altes `invalid_grant`, nach Widerruf 401 an `/mcp`; Widerruf mit Claude-Kennung ohne Wirkung.
- [ ] Test `chatgpt: andere adressen werden nicht abgerufen`: GIVEN Kennungen mit anderem Pfad, Query, Fragment, `http`, Unterdomäne, `evil-chatgpt.com` WHEN `/oauth/auth` THEN `invalid_client`, Zähler 0, keine Weiterleitung.
- [ ] Test `chatgpt: fremder ruecksprung und kreuz mit claude`: GIVEN ChatGPT-Kennung mit fremdem, mit Claudes und Claudes Kennung mit ChatGPTs Rücksprung WHEN `/oauth/auth` THEN abgelehnt ohne Weiterleitung.
- [ ] Test `chatgpt: nur none am token-weg, pkce pflicht`: GIVEN `client_assertion` (JWT) bzw. Anfrage ohne `code_challenge` WHEN `/oauth/token` bzw. `/oauth/auth` THEN abgelehnt.
- [ ] Test `chatgpt: statischer eintrag gewinnt vor cimd`: GIVEN die feste Kennung WHEN der Client gesucht wird THEN er stammt aus der Liste (Rücksprung, Methode `none`), nicht aus einem Dokument; fällt bei einem Bibliotheks-Update auf.
- [ ] Test `chatgpt: discovery meldet nur none, claude unveraendert`: GIVEN beide Discovery-Pfade WHEN GET THEN `token_endpoint_auth_methods_supported` genau `["none"]`; die bestehenden Claude-Tests laufen unverändert grün.
- [ ] Test `chatgpt: vertrag nennt die liste`: GIVEN `docs/vertrag/claude-verbindung.md` WHEN Quelltest THEN Abschnitt D4 enthält beide Kennungen und beide Rücksprünge.

## Definition of Done

- Typprüfung und alle Tests des Dienstes grün gegen echtes Postgres (`server/scripts/test-local.sh`), `server.yml` grün.
- AC-1 bis AC-12 durch die genannten Tests belegt; Prüfliste weiter mit 30 Zeilen, Testnamen wörtlich übereinstimmend (`pruefliste.test.ts` grün).
- Vertrag (Abschnitt D4) und `claude-dienst-anmeldung.md` nennen die Liste; Ausrollen nur über `server.yml`.
- Restrisiko (kein echter Lauf gegen ChatGPT) im Issue #375 und in #376 vermerkt.

## Acceptance Criteria

- **AC-1 (ChatGPT bis zur Zustimmungsseite):** Given `client_id` `https://chatgpt.com/oauth/client.json`, Rücksprung `https://chatgpt.com/connector_platform_oauth_redirect`, `code_challenge` (S256) und `resource` = `<PUBLIC_URL>/mcp` / When `GET /oauth/auth` und Anmeldung des Kontos / Then die Zustimmungsseite erscheint und nennt den Host `chatgpt.com`. Test: `anmeldung-chatgpt.test.ts` › „chatgpt: voller durchlauf bis initialize“.
- **AC-2 (Code-Tausch):** Given die Zustimmung zu ChatGPT / When „Zulassen“ und `POST /oauth/token` ohne Client-Geheimnis mit `code_verifier` / Then 200 mit Zugriffs- und Refresh-Token, das Zugriffs-Token öffnet `POST /mcp` (`initialize`) und der Code gilt nur einmal. Test: `anmeldung-chatgpt.test.ts` › „chatgpt: voller durchlauf bis initialize“.
- **AC-3 (Erneuern und Widerruf):** Given ein Refresh-Token von ChatGPT / When Erneuern und danach `POST /oauth/token/revocation` / Then das neue Token gilt, das alte ergibt `invalid_grant`, nach dem Widerruf ergibt `/mcp` 401; ein Widerruf mit der Kennung von Claude lässt das Token von ChatGPT unberührt. Test: `anmeldung-chatgpt.test.ts` › „chatgpt: erneuern rotiert und widerruf wirkt“.
- **AC-4 (kein Abruf bei chatgpt.com):** Given der Schein-`fetch` mit Zähler für jede geholte Adresse / When der ganze ChatGPT-Ablauf läuft / Then der Zähler für `chatgpt.com` bleibt 0 (der Dienst holt weder das Dokument noch dessen Schlüssel). Test: `anmeldung-chatgpt.test.ts` › „chatgpt: voller durchlauf bis initialize“.
- **AC-5 (andere Adressen abgewiesen):** Given eine `client_id` auf `chatgpt.com` mit anderem Pfad, mit Query, mit Fragment, mit `http`, auf einer Unterdomäne oder `https://evil-chatgpt.com/oauth/client.json` / When `GET /oauth/auth` / Then abgelehnt ohne Abruf (Zähler 0) und ohne Weiterleitung zu einem fremden Ziel. Test: `anmeldung-chatgpt.test.ts` › „chatgpt: andere adressen werden nicht abgerufen“.
- **AC-6 (Rücksprünge streng, auch kreuz):** Given ChatGPTs Kennung mit einem fremden oder mit Claudes Rücksprung und Claudes Kennung mit ChatGPTs Rücksprung / When `GET /oauth/auth` / Then abgelehnt, keine Weiterleitung, kein Code. Test: `anmeldung-chatgpt.test.ts` › „chatgpt: fremder ruecksprung und kreuz mit claude“.
- **AC-7 (nur öffentliche Anmeldung, PKCE Pflicht):** Given ein Versuch mit JWT-Anmeldung (`client_assertion`, `private_key_jwt`) am Token-Weg und eine Anfrage an `/oauth/auth` ohne `code_challenge` / When gesendet / Then beides abgelehnt; der Dienst kennt für ChatGPT nur `none`. Test: `anmeldung-chatgpt.test.ts` › „chatgpt: nur none am token-weg, pkce pflicht“.
- **AC-8 (statischer Eintrag gewinnt vor CIMD):** Given die feste Kennung von ChatGPT / When die Bibliothek den Client sucht / Then er kommt aus der Liste (Methode `none`, genau der feste Rücksprung, Grants `authorization_code` und `refresh_token`) und nicht aus einem Dokument; ändert ein Bibliotheks-Update die Suchreihenfolge, wird der Test rot. Test: `anmeldung-chatgpt.test.ts` › „chatgpt: statischer eintrag gewinnt vor cimd“.
- **AC-9 (Claude unverändert):** Given die bestehenden Claude-Tests (`oauth-provider.test.ts`, `anmeldung*.test.ts`, `oauth-interaction.test.ts`, `pruefliste.test.ts`) / When `server/scripts/test-local.sh` läuft / Then alle grün und unverändert in ihrem Wortlaut; `allowFetch` lässt weiter nur `https` auf `claude.ai` zu und Claudes Rücksprung bleibt der einzige für Claude. Test: der Gesamtlauf; Gegentest für `claude.ai` in `oauth-provider.test.ts` › „cimd und resource streng“.
- **AC-10 (Discovery unverändert):** Given beide Discovery-Pfade / When GET / Then `token_endpoint_auth_methods_supported` ist genau `["none"]`, `code_challenge_methods_supported` genau `["S256"]`, `client_id_metadata_document_supported: true`; die Liste von ChatGPT erscheint dort nicht. Test: `anmeldung-chatgpt.test.ts` › „chatgpt: discovery meldet nur none, claude unveraendert“.
- **AC-11 (Vertrag nennt die Liste):** Given `docs/vertrag/claude-verbindung.md`, Abschnitt „Anmeldung von Claude (D4)“ / When gelesen / Then er nennt die Liste der zugelassenen Programme mit beiden Kennungen (CIMD-Adresse auf `claude.ai`, `https://chatgpt.com/oauth/client.json`) und beiden Rücksprüngen und sagt, dass jedes andere Programm abgewiesen wird. Test: `anmeldung-chatgpt.test.ts` › „chatgpt: vertrag nennt die liste“.
- **AC-12 (Umfang und Prüfliste):** Given die Änderung / When geprüft / Then App-Code höchstens 250 Zeilen (erwartet rund 25), keine Änderung an iOS-App, Zustimmungstexten oder Datenschutztext, `docs/claude-anmeldung-pruefliste.md` hat weiter genau 30 Zeilen und `pruefliste.test.ts` ist grün. Test: `pruefliste.test.ts`; Zeilenzahl im Validierungslauf.

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine
- **Rationale:** Kleine Erweiterung der bestehenden Anmeldung (D4) um eine benannte Liste; die Wahl zwischen CIMD mit Umschreiben, vertraulichem Client
  und fest eingetragenem Client steht mit Begründung in `docs/context/feat-375-ki-liste.md` und in dieser Spec. Keine neue Architektur, kein neuer Netzabruf.

## Changelog

- 2026-12-12: Initial spec created
