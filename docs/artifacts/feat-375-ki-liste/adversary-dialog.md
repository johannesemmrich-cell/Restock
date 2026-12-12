# Adversary Dialog — feat-375-ki-liste
Spec: docs/specs/services/claude-dienst-ki-liste.md
Datum: 2026-12-12 22:20

## Checkliste
- [x] **Input:** Anmeldung mit `client_id` `https://chatgpt.com/oauth/client.json` und dem festen Rücksprung. **Output:** Zustimmungsseite, danach Code, Zugriffs- und
- [x] **Abgewiesen** ohne Abruf bei `chatgpt.com` und ohne Weiterleitung zu einem fremden Ziel: jede andere Adresse, jeder andere Rücksprung, jede Anmeldeart außer
- [x] **Side effects:** Zeilen in `oauth_records` wie bei Claude (nur Hashes); kein Netzabruf an `chatgpt.com`.
- [x] **AC-1 (ChatGPT bis zur Zustimmungsseite):** Given `client_id` `https://chatgpt.com/oauth/client.json`, Rücksprung `https://chatgpt.com/connector_platform_oauth_redirect`, `code_challenge` (S256) und `resource` = `<PUBLIC_URL>/mcp` / When `GET /oauth/auth` und Anmeldung des Kontos / Then die Zustimmungsseite erscheint und nennt den Host `chatgpt.com`. Test: `anmeldung-chatgpt.test.ts` › „chatgpt: voller durchlauf bis initialize“.
- [x] **AC-2 (Code-Tausch):** Given die Zustimmung zu ChatGPT / When „Zulassen“ und `POST /oauth/token` ohne Client-Geheimnis mit `code_verifier` / Then 200 mit Zugriffs- und Refresh-Token, das Zugriffs-Token öffnet `POST /mcp` (`initialize`) und der Code gilt nur einmal. Test: `anmeldung-chatgpt.test.ts` › „chatgpt: voller durchlauf bis initialize“.
- [x] **AC-3 (Erneuern und Widerruf):** Given ein Refresh-Token von ChatGPT / When Erneuern und danach `POST /oauth/token/revocation` / Then das neue Token gilt, das alte ergibt `invalid_grant`, nach dem Widerruf ergibt `/mcp` 401; ein Widerruf mit der Kennung von Claude lässt das Token von ChatGPT unberührt. Test: `anmeldung-chatgpt.test.ts` › „chatgpt: erneuern rotiert und widerruf wirkt“.
- [x] **AC-4 (kein Abruf bei chatgpt.com):** Given der Schein-`fetch` mit Zähler für jede geholte Adresse / When der ganze ChatGPT-Ablauf läuft / Then der Zähler für `chatgpt.com` bleibt 0 (der Dienst holt weder das Dokument noch dessen Schlüssel). Test: `anmeldung-chatgpt.test.ts` › „chatgpt: voller durchlauf bis initialize“.
- [x] **AC-5 (andere Adressen abgewiesen):** Given eine `client_id` auf `chatgpt.com` mit anderem Pfad, mit Query, mit Fragment, mit `http`, auf einer Unterdomäne oder `https://evil-chatgpt.com/oauth/client.json` / When `GET /oauth/auth` / Then abgelehnt ohne Abruf (Zähler 0) und ohne Weiterleitung zu einem fremden Ziel. Test: `anmeldung-chatgpt.test.ts` › „chatgpt: andere adressen werden nicht abgerufen“.
- [x] **AC-6 (Rücksprünge streng, auch kreuz):** Given ChatGPTs Kennung mit einem fremden oder mit Claudes Rücksprung und Claudes Kennung mit ChatGPTs Rücksprung / When `GET /oauth/auth` / Then abgelehnt, keine Weiterleitung, kein Code. Test: `anmeldung-chatgpt.test.ts` › „chatgpt: fremder ruecksprung und kreuz mit claude“.
- [x] **AC-7 (nur öffentliche Anmeldung, PKCE Pflicht):** Given ein Versuch mit JWT-Anmeldung (`client_assertion`, `private_key_jwt`) am Token-Weg und eine Anfrage an `/oauth/auth` ohne `code_challenge` / When gesendet / Then beides abgelehnt; der Dienst kennt für ChatGPT nur `none`. Test: `anmeldung-chatgpt.test.ts` › „chatgpt: nur none am token-weg, pkce pflicht“.
- [x] **AC-8 (statischer Eintrag gewinnt vor CIMD):** Given die feste Kennung von ChatGPT / When die Bibliothek den Client sucht / Then er kommt aus der Liste (Methode `none`, genau der feste Rücksprung, Grants `authorization_code` und `refresh_token`) und nicht aus einem Dokument; ändert ein Bibliotheks-Update die Suchreihenfolge, wird der Test rot. Test: `anmeldung-chatgpt.test.ts` › „chatgpt: statischer eintrag gewinnt vor cimd“.
- [x] **AC-9 (Claude unverändert):** Given die bestehenden Claude-Tests (`oauth-provider.test.ts`, `anmeldung*.test.ts`, `oauth-interaction.test.ts`, `pruefliste.test.ts`) / When `server/scripts/test-local.sh` läuft / Then alle grün und unverändert in ihrem Wortlaut; `allowFetch` lässt weiter nur `https` auf `claude.ai` zu und Claudes Rücksprung bleibt der einzige für Claude. Test: der Gesamtlauf; Gegentest für `claude.ai` in `oauth-provider.test.ts` › „cimd und resource streng“.
- [x] **AC-10 (Discovery unverändert):** Given beide Discovery-Pfade / When GET / Then `token_endpoint_auth_methods_supported` ist genau `["none"]`, `code_challenge_methods_supported` genau `["S256"]`, `client_id_metadata_document_supported: true`; die Liste von ChatGPT erscheint dort nicht. Test: `anmeldung-chatgpt.test.ts` › „chatgpt: discovery meldet nur none, claude unveraendert“.
- [x] **AC-11 (Vertrag nennt die Liste):** Given `docs/vertrag/claude-verbindung.md`, Abschnitt „Anmeldung von Claude (D4)“ / When gelesen / Then er nennt die Liste der zugelassenen Programme mit beiden Kennungen (CIMD-Adresse auf `claude.ai`, `https://chatgpt.com/oauth/client.json`) und beiden Rücksprüngen und sagt, dass jedes andere Programm abgewiesen wird. Test: `anmeldung-chatgpt.test.ts` › „chatgpt: vertrag nennt die liste“.
- [x] **AC-12 (Umfang und Prüfliste):** Given die Änderung / When geprüft / Then App-Code höchstens 250 Zeilen (erwartet rund 25), keine Änderung an iOS-App, Zustimmungstexten oder Datenschutztext, `docs/claude-anmeldung-pruefliste.md` hat weiter genau 30 Zeilen und `pruefliste.test.ts` ist grün. Test: `pruefliste.test.ts`; Zeilenzahl im Validierungslauf.

## Dialog

### Runde 1
**Adversary:** Volle Suite `bash server/scripts/test-local.sh`: 474 bestanden, 0 fehlgeschlagen, 0 übersprungen (test-run-output.txt); Typecheck grün. Diff: 37 Zeilen App-Code in `oauth-provider.ts` (AC-12, Grenze 250); Prüfliste hat 30 Tabellenzeilen, `pruefliste.test.ts` grün.
Gegentest `refuseClientSecrets` (temporäre Testdatei mit Wegwerf-Postgres, danach gelöscht), je Variante frischer Code für ChatGPT, Ergebnis am Token-Weg:
- Kontrolle ohne Zusatz: 200. `client_secret=x`: 400 invalid_request. `client_secret=` (leer): 400. `client%5Fsecret=x` (Prozent-Kodierung): 400. `client_assertion_type` allein: 400. `client_assertion` beim Refresh: 400.
- Chunked, Körper mitten im Parameternamen geteilt (`client_sec|ret`): 400. Chunked, Geheimnis am Ende: 400.
- `Authorization: Basic …`: 400 (client_id mismatch). JSON-Körper (mit und ohne Geheimnis): 400, die Bibliothek nimmt nur form-urlencoded.
- Charset `utf-16le` mit Geheimnis: 400; auch ohne Geheimnis 400 (die Bibliothek kann damit keine Anmeldung lesen), also kein Umgehungsweg über die Kodierung.
- Widerruf mit `client_secret`: 400; Widerruf ohne: 200. Introspection: 404 (nicht eingeschaltet), keine Fläche.
- Großschreibung `CLIENT_SECRET=x`: 200 (unbekannter Parameter, keine Client-Anmeldung, von der Bibliothek ignoriert). `client_secret` nur in der Query von POST /oauth/token: 200 (die Bibliothek liest Parameter nur aus dem Körper; keine Anmeldung).
**Implementierer:** keine Erwiderung nötig.

### Runde 2
**Adversary:** Zweiter Angriff auf Reihenfolge und Quellen: `STATIC_CLIENTS` wird vor Adapter/CIMD von der Bibliothek geholt (Test „statischer eintrag gewinnt vor cimd“ mit Schein-Dokument unter ChatGPTs Kennung, Zähler 0, kein Client-Datensatz im Adapter). Kreuz-Rücksprünge, fremde Adressen (Pfad, Query, Fragment, http, Unterdomäne, evil-chatgpt) laufen im Test grün. `allowFetch` unverändert (nur https auf claude.ai), Claude-Tests alle grün (474/474), Discovery-Test grün (`["none"]`, `["S256"]`). Kopie der Einträge (`map` + Spread) verhindert Verunreinigung durch die Bibliothek; Spread ist flach, `redirect_uris`-Array wird geteilt, die Bibliothek verändert es aber nicht (kein Befund). Eine Ausnahme im Body-Leser kommt als sauberes 400 invalid_request an, kein 500, kein Wert im Log.
Restpunkte (keine Findings mit Wirkung): F001 LOW unten.
**Implementierer:** keine Erwiderung nötig.

## Findings

Finding:
  ID: F001
  Severity: LOW
  Category: edge_case
  Code reference: server/src/oauth-provider.ts:125
  Description: Die Sperre prüft nur den Körper; Namen in anderer Schreibweise (`CLIENT_SECRET`) oder in der Query werden nicht abgewiesen. Die Bibliothek ignoriert sie als unbekannte Parameter, es entsteht keine Client-Anmeldung, das Token kommt wie ohne Geheimnis (200).
  Spec requirement: AC-7 — nur öffentliche Anmeldung
  Conflict: Kein Verstoß gegen das Schutzziel, nur Unterschied zum Wortlaut „abgelehnt“ bei Großschreibung; beobachtet, nicht ausnutzbar.
  Remediation: keine nötig; höchstens im Kommentar festhalten.

## Confirmations
Confirmation: AC-1 / AC-2 / AC-4 — Code reference: server/src/oauth-provider.ts:43 — Eintrag mit Methode none, festem Rücksprung; Test „voller durchlauf bis initialize“ grün, Zähler chatgpt.com 0. Status: CONFIRMED
Confirmation: AC-3 — Code reference: server/test/anmeldung-chatgpt.test.ts:208 — Rotation und Widerruf grün; Widerruf mit Claudes Kennung lässt Token unberührt. Status: CONFIRMED
Confirmation: AC-5 / AC-6 / AC-8 — Code reference: server/src/oauth-provider.ts:96 — statische Liste, strenger Rücksprung, Vorrang vor CIMD durch Test belegt. Status: CONFIRMED
Confirmation: AC-7 — Code reference: server/src/oauth-provider.ts:125 — eigene Gegentests Runde 1 (alle Geheimnis-Wege 400). Status: CONFIRMED
Confirmation: AC-9 / AC-10 — Code reference: server/src/oauth-provider.ts:160 — Gesamtlauf 474/474, Discovery unverändert. Status: CONFIRMED
Confirmation: AC-11 — Code reference: docs/vertrag/claude-verbindung.md:1 — Test „vertrag nennt die liste“ grün. Status: CONFIRMED
Confirmation: AC-12 — Code reference: docs/claude-anmeldung-pruefliste.md:16 — 30 Tabellenzeilen, pruefliste.test.ts grün, 37 Zeilen App-Code. Status: CONFIRMED
Confirmation: Tests — Code reference: server/test/anmeldung-chatgpt.test.ts:299 — Testdatei geprüft. Status: CONFIRMED

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`)

## Verdict

VERDICT: VERIFIED

## Geprüfte Dateien

- sha256:a5fdb875f01aa1d6c3ae90c3728beaa5feef1ec15ebcde11968158420e2fd186  server/src/oauth-provider.ts

## Prüfbasis

- base: 2af395bda710f1f96ac9d6b6acc010e94be0c6f8
- blob:0f38e9e2215def913b39278242a25cea7d0fe9e1  server/src/oauth-provider.ts
- fp:cb6f81892654015bdcf8ed9785d0a3900994845aa03069f7f6c9ce066f69abb7  server/src/oauth-provider.ts

## Geprüfte Dateien

- sha256:a5fdb875f01aa1d6c3ae90c3728beaa5feef1ec15ebcde11968158420e2fd186  server/src/oauth-provider.ts

## Prüfbasis

- base: 2af395bda710f1f96ac9d6b6acc010e94be0c6f8
- blob:0f38e9e2215def913b39278242a25cea7d0fe9e1  server/src/oauth-provider.ts
- fp:cb6f81892654015bdcf8ed9785d0a3900994845aa03069f7f6c9ce066f69abb7  server/src/oauth-provider.ts
