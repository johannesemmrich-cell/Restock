# Adversary Dialog — chore-315-bibliotheken
Spec: docs/specs/services/claude-dienst-bibliotheken.md
Datum: 2026-12-15 12:22

## Checkliste
- [x] **AC-1:** Given `package.json` und Lock-Datei / When die Fassungen gelesen werden / Then stehen `oidc-provider` 9.16.1, `@types/oidc-provider` 9.16.1, `@modelcontextprotocol/server` und `/client` 2.5.0 exakt gepinnt, und `npm audit` meldet keinen Befund. Test: #315-T1
- [x] **AC-2:** Given der Aussteller / When er startet / Then trägt `clientIdMetadataDocument.ack` den Wert `draft-03`, und der Dienst-Lauf ist vollständig grün. Test: #315-T1, gesamter Lauf `server/scripts/test-local.sh`
- [x] **AC-3:** Given ein CIMD-Dokument mit einem Verfahren mit geteiltem Geheimnis oder eine `client_id` ohne Pfad / When der Client sich anmeldet / Then wird er abgelehnt; Claudes Dokument mit nur `none` durchläuft den vollen Ablauf. Test: #315-T2
- [x] **AC-4:** Given `/mcp` mit gültigem Token / When Anfragen der Revision 2026-07-28 kommen / Then antworten `server/discover`, `tools/list` und `tools/call` mit 200 und `application/json` (Bestandsschutz). Test: #315-T3
- [x] **AC-5:** Given fehlerhafte oder unbekannte Revisionsangaben / When sie `/mcp` erreichen / Then antwortet der Dienst 400 mit `-32020`, `-32022` oder `-32602` wie im Test Plan; `initialize` bleibt in den drei älteren Revisionen beantwortet; ohne gültiges Token bleibt es 401. Test: #315-T4
- [x] **AC-6:** Given der Rücksprung der Autorisierung / When er Erfolg oder Fehler trägt / Then enthält er `iss` gleich dem Aussteller (Bestandsschutz). Test: #315-T5
- [x] **AC-7:** Given ein Erneuern mit fremder `resource` / When es abgewiesen wird / Then ist das Refresh-Token nicht verbraucht, und ein Erneuern mit richtiger Ressource gelingt danach. Test: #315-T6
- [x] **AC-8:** Given der Dienst / When er mit den neuen Paketen läuft / Then gibt es keine Migration, keine neue Umgebungsvariable, keinen App-Code, und `openTelemetry` ist nicht eingeschaltet. Test: Durchsicht der Änderung
- [x] **AC-9:** Given ein Token aus der alten Fassung und eines aus der neuen, gleiche Datenbank / When jedes gegen die jeweils andere Fassung gebraucht wird / Then liefern `/mcp`, Erneuern und `/mcp` danach 200, in beiden Richtungen; die Messung liegt als Artefakt unter `docs/artifacts/chore-315-bibliotheken/`. Test: Messung in der Validierung (Wegwerf-Kopie), kein dauerhafter Test
- [x] **AC-10:** Given die Doku / When #315 ausgeliefert ist / Then nennt die Prüfliste bei Nr. 2 und Nr. 11 die neuen Tests, dass claude.ai 2026-07-28 sendet (belegt) und dass #315 erledigt ist; der Vertrag `docs/vertrag/claude-verbindung.md` hat einen kurzen Absatz zu den bedienten MCP-Revisionen; `docs/context/projektwissen.md` hat einen Absatz mit Verweis, und der Satz „bewusst nicht auf 9.16.0“ ist korrigiert. Test: Durchsicht, `pruefliste.test.ts`, `scripts/test_claude_contract.py`
- [ ] **AC-11 (nachgelagert):** Given der gemergte Stand / When er auf `rennwienix` ausgerollt ist (neuer `RS_COMMIT` über henemm-infra, Rückweg-Abbild `restock-server:08f244e`, `ALLOWED_APPLE_SUBS` und `NEW_ACCOUNTS_PER_DAY` unverändert) / Then funktionieren die bestehenden Verbindungen von Claude und ChatGPT ohne neues Verbinden, und die Anmeldung bei beiden ist live geprüft (bei claude.ai nach etwa 5 Minuten wegen des Discovery-Caches). Test: Live-Prüfung nach dem Ausrollen — NACHGELAGERT

## Dialog

### Runde 1
**Adversary:** Je Punkt der Checkliste ein eigener Beweis. Eigener Lauf `server/scripts/test-local.sh` am Stand 7e6b023: Typprüfung grün, 493 Tests, 493 bestanden, 0 fehlgeschlagen, 0 übersprungen (Spec nannte 488; plus die fünf neuen Tests T2 bis T6).

- AC-1. Frage: Stehen die vier Fassungen exakt, und ist `npm audit` leer? Beweis: `server/package.json` Zeilen 15 bis 23 (9.16.1, 9.16.1, 2.5.0, 2.5.0, ohne ^ oder ~); installierte und gelockte Fassung je Paket per `node -p` gelesen (oidc-provider 9.16.1/9.16.1, @types/oidc-provider 9.16.1/9.16.1, MCP server 2.5.0/2.5.0, client 2.5.0/2.5.0, core 2.5.0); `npm audit`: "found 0 vulnerabilities"; Test „abhaengigkeit exakt gepinnt“ (`server/test/oauth-provider.test.ts:625`) im Lauf grün. Ergebnis: bewiesen.
- AC-2. Frage: Trägt der Aussteller `draft-03`, und startet er nur damit? Beweis: Code reference: server/src/oauth-provider.ts:116 (`ack: "draft-03"`); `node_modules/oidc-provider/lib/helpers/features.js` nennt `version: 'draft-03'`. Gegenprobe in Wegwerf-Kopie (neue Pakete, `ack` zurück auf `draft-02`): 495 Tests, 120 rot, Meldung „implemented version not acknowledged ... 'draft-03'“. Gesamtlauf grün (siehe oben). Ergebnis: bewiesen.
- AC-3. Frage: Lehnt der Aussteller beide Fälle ab, und nimmt er Claudes Dokument? Beweis: Test `#315-T2` (`server/test/oauth-provider.test.ts:665`) im Lauf grün. Gegenprobe alte Pakete 9.13.3/2.4.0 mit `draft-02` und den neuen Tests: T2 rot („Rücksprung nach https://claude.ai/api/mcp/auth_callback?code=...“, das Dokument mit geteiltem Geheimnis wurde angenommen). Gegenprobe je Regel einzeln: nur die Pfadregel (`rawPath === '/'`) aus der neuen Bibliothek entfernt: T2 rot; nur die Regel für `token_endpoint_auth_methods_supported` entfernt: T2 rot. Beide Hälften sind also einzeln belegt. Ergebnis: bewiesen (Grenze: Claudes echtes Dokument ist nur durch eine Nachbildung im Test belegt, siehe F003).
- AC-4. Frage: Antworten discover, tools/list, tools/call mit 200 und application/json? Beweis: `#315-T3` (`server/test/anmeldung-rand.test.ts:108`) grün; läuft ebenso grün auf den alten Paketen (Bestandsschutz, wie die Spec sagt). Ergebnis: bewiesen.
- AC-5. Frage: 400 mit -32020/-32022/-32602, initialize in den älteren Revisionen, 401 ohne Token? Beweis: `#315-T4` (`server/test/anmeldung-rand.test.ts:123`) und „mcp revisionen: initialize wird in allen drei Revisionen beantwortet“ grün. Eigene Zusatzprobe (Umschlag 2026-07-28, Methoden `prompts/list`, `resources/list`, `ping`, `logging/setLevel`, `bogus/x`): alte und neue Fassung liefern byte-gleich 404 -32601; `tools/call` mit unbekanntem Werkzeug 200 -32602; initialize 2025-11-25 200. Ergebnis: bewiesen.
- AC-6. Frage: `iss` im Rücksprung bei Erfolg und Fehler? Beweis: `#315-T5` (`server/test/oauth-provider.test.ts:688`) grün, prüft auch `authorization_response_iss_parameter_supported: true`. Ergebnis: bewiesen (Bestandsschutz, auf alter Fassung ebenfalls grün).
- AC-7. Frage: Bleibt das Refresh-Token bei fremder Ressource unverbraucht? Beweis: `#315-T6` (`server/test/oauth-provider.test.ts:699`) grün; auf den alten Paketen rot mit „Refresh-Token verbraucht“. Quelltext: in 9.16.1 liegt `resolveAndApplyResource` und `assertResourceAuthorization` in `lib/actions/grants/refresh_token.js` vor dem Rotationsblock. Ergebnis: bewiesen.
- AC-8. Frage: Migration, Umgebungsvariable, App-Code, openTelemetry? Beweis: `git diff 9c99dd3 HEAD --stat`: keine Datei in `server/migrations`, keine in `SmartCart*`, in `server/src` nur oauth-provider.ts (eine Zeile); kein neues `process`-Env-Lesen im Diff; `grep openTelemetry server/src` leer. `@opentelemetry/api` 1.9.1 ist reguläre Abhängigkeit von `@modelcontextprotocol/server` 2.5.0, das Dockerfile nutzt `npm ci --omit=dev`, die Abhängigkeit wird also mitinstalliert. Ergebnis: bewiesen.
- AC-9. Frage: Ist die Messung aussagekräftig, lief alte gegen neue Fassung auf derselben Datenbank? Beweis Artefakt: `docs/artifacts/chore-315-bibliotheken/token-wanderung.txt` zeigt in vier Läufen 200/200/200, zwei Kopien mit oidc-provider 9.13.3 und 9.16.1. Mängel: Das Skript liegt nicht im Repo oder im Artefakt, die Kopien sind nicht mehr vorhanden; die letzte Spalte lautet in allen vier Läufen „mcp neu 200“, auch bei „neu -> alt“ und „alt -> alt“, also kann sie die Fassung nicht kennzeichnen; ob zwei Bibliotheksfassungen im selben Prozess oder je Test zwei Dienste mit demselben Schema liefen, ist nicht ablesbar (F001). Eigene Messung: zwei getrennte Prozesse je Richtung, ein Postgres, ein Schema `xcompat` (vor dem zweiten Prozess 5 Zeilen in `oauth_records`), Fassung je Prozess aus `node_modules/.../package.json` gedruckt. Alt (9.13.3/2.4.0) stellt aus, neu (9.16.1/2.5.0) nutzt: `/mcp` 200, Erneuern 200, `/mcp` danach 200, `expires_in` 3600, altes Refresh-Token danach `invalid_grant`. Neu stellt aus, alt nutzt: dasselbe, alles 200. Dazu alt/alt und neu/neu als Kontrolle: 200. Ergebnis: Anspruch bewiesen durch meine Messung; das Artefakt allein ist nur schwach (F001).
- AC-10. Frage: Stimmt die Doku mit dem Verhalten und der Spec? Beweis: Prüfliste Nr. 2 und Nr. 11 nennen die Tests T2, T3, T4, „claude.ai sendet 2026-07-28 (belegt)“ und „mit #315 erledigt“ (`docs/claude-anmeldung-pruefliste.md`); `docs/vertrag/claude-verbindung.md` hat den Absatz „MCP-Revisionen an /mcp (#315)“; `docs/context/projektwissen.md` hat den neuen Absatz „Anmelde-Bibliothek und MCP-Pakete“ und der Satz zu 9.13.3 lautet jetzt „blieb in #284 bewusst bei 9.13.3, seit #315 läuft 9.16.1“; `grep 9.16.0` in der Doku ohne Treffer außerhalb von Spec, Kontext und Artefakten. `pruefliste.test.ts` im Lauf grün, `scripts/test_claude_contract.py` 8 Tests OK. Inhaltlich stimmt die Aussage zu `redirect_uri` nur teilweise (F002). Ergebnis: bewiesen mit Anmerkung.
- AC-11. Nachgelagert, offen: Ausrollen und Live-Prüfung stehen aus, hier nicht prüfbar.

**Implementierer:** (nicht beteiligt, Kontextisolation)

### Runde 2
**Adversary:** Gezielte Brechversuche.

- Würden die neuen Tests bei zurückgenommener Änderung rot? Zurücknahme in Wegwerf-Kopien unter /private/tmp/claude-501/s/624533948259/scratchpad/adversary: (a) alte Pakete + `draft-02` + neue Tests: 488 von 493 bestanden; rot sind T2 und T6 (wie die Spec sagt) sowie drei Tests, die nur wegen der Kopie rot sind (Pfad zu `.git`, Dockerfile, `oauth-resource: grenze`); T3, T4, T5 grün (Bestandsschutz, behauptet die Spec selbst). (b) neue Pakete + `draft-02`: Dienst startet nicht, 120 rot. (c) T1 prüft nur `package.json` und Lock-Datei, nicht `node_modules`; wer nur die Pins zurücknimmt, wird gefangen, wer nur installiert, nicht (kein Befund, so in der Spec).
- Beweisen T3 bis T5 etwas über die Änderung? Nein, nur Bestandsschutz, in der Spec offen gesagt; sie laufen auch gegen 2.4.0 grün.
- Ändert der Sprung sonst etwas, das die Spec nicht nennt? Quelltext-Vergleich 9.13.3 gegen 9.16.1 (`npm pack`, Verzeichnisvergleich) und 2.4.0 gegen 2.5.0 plus Verhaltensprobe alt gegen neu auf demselben Test-Dienst:
  - Entdeckungsdokument `/.well-known/oauth-authorization-server`: Feld für Feld gleich. Antwortfelder des Token-Wegs gleich (`access_token,expires_in,refresh_token,scope,token_type`, 3600, Scope `restock`).
  - Laufzeiten und Speicherform: Zugriffs-Token 3600 s, Refresh-Token und Grant 2592000 s, Sitzung 1209600 s, `expiresWithSession` true, Schlüsselmengen der gespeicherten Zeilen gleich (Bibliothekslogik `RefreshTokenTTL` greift nicht, weil `ttl.RefreshToken` eine Zahl ist). Widerruf: 200, danach `/mcp` 401, in beiden gleich.
  - Fehlerantworten: gleich bis auf `client_id` gleich Aussteller am Token-Weg (alt 400 „metadata document fetch not allowed“, neu 401 „client authentication failed“) und am Autorisierungs-Weg weiter 400 `invalid_client` ohne Rücksprung (F004). `unsupported_grant_type`, `invalid_grant` für falsche `redirect_uri`, falsches Refresh-Token, `scope=foo`: gleich.
  - `redirect_uri` am Token-Weg: Mit einem einzigen eingetragenen Rücksprung (Testdokument) war das Weglassen schon in 9.13.3 erlaubt. Mit zwei Rücksprüngen (wie Claudes echtes Dokument laut Projektwissen: claude.ai und claude.com) war es in 9.13.3 `400 invalid_request`, neu `200`. Falscher Wert bleibt `invalid_grant`. Das ist die in der Spec genannte Lockerung, aber kein Test hält sie fest (F002).
  - Quelltext ohne Spec-Erwähnung: `actions/token.js` meldet ein nicht erlaubtes Grant jetzt als `unauthorized_client` statt `invalid_request`; `helpers/pkce.js` lehnt `code_verifier` ohne `code_challenge` ab (PKCE ist hier Pflicht, nicht erreichbar); Introspection und Userinfo gehärtet (beide nicht eingeschaltet bzw. abgeschaltet); neue Gewährungsprüfung `assertResourceAuthorization` und `access_denied` bei leerem Scope (unser Zustimmungsablauf gewährt `restock`; in allen Anmelde-Tests grün). `@modelcontextprotocol/server`: neue Import-Abhängigkeit `@opentelemetry/api` (untätig), `isNoHandlerResponse` ordnet „Method not found“ jetzt dem HTTP-Status der Leiter zu; Probe zeigt 404 bei alt und neu gleich, keine Verhaltensänderung für unseren Dienst.
- CIMD-Fehlerform: In 9.16.1 liefert ein ungültiges CIMD-Dokument `invalid_client` ohne Rücksprung (`allow_redirect=false`); T2 prüft genau das (400, `invalid_client`, kein Rücksprung). Die Spec fordert „abgelehnt“, kein Widerspruch.
- Nebenläufigkeit: gleichzeitiges Erneuern mit demselben Refresh-Token wurde nicht eigens gemessen; die Reihenfolge Ressourcenprüfung vor Rotation ändert nichts an der Atomarität des Verbrauchs (`consumed`-Markierung im Adapter unverändert), aber ein Lasttest fehlt (nicht geprüft).
- Passt die Doku? Prüfliste, Vertrag und Projektwissen stimmen mit dem gemessenen Verhalten, außer dass die Doku „darf fehlen“ als neu darstellt, was beim Testdokument mit einem Rücksprung schon vorher galt (F002, LOW).

**Implementierer:** (nicht beteiligt)

## Findings

Finding:
  ID: F001
  Severity: MEDIUM
  Category: spec_violation
  Code reference: docs/artifacts/chore-315-bibliotheken/token-wanderung.txt:16
  Description: Das Artefakt zu AC-9 ist nicht nachprüfbar und in sich uneinheitlich: Das Messskript und die beiden Kopien sind nicht abgelegt; die letzte Spalte lautet in allen vier Läufen „mcp neu 200“ (Zeile 16 „alt -> neu“, Zeile 23 „neu -> alt“, Zeile 30 „alt -> alt“, Zeile 37 „neu -> neu“), also auch dort, wo der zweite Dienst die alte Fassung ist; dass je Lauf zwei verschiedene Bibliotheksfassungen den Zugriff bedient haben, ist aus der Ausgabe nicht ablesbar.
  Spec requirement: AC-9 — die Messung liegt als Artefakt vor und belegt beide Richtungen auf derselben Datenbank.
  Conflict: Als alleiniger Beleg trägt das Artefakt die Aussage nicht; sie stimmt nur, weil meine eigene Messung (zwei Prozesse, ein Postgres, ein Schema, Fassungen aus den package.json gedruckt) alle vier Richtungen mit 200 bestätigt hat.
  Remediation: Messskript und Fassungskennung je Schritt ins Artefakt aufnehmen (gedruckte Fassung des ausstellenden und des nutzenden Prozesses) oder das Artefakt durch eine Messung mit getrennten Prozessen ersetzen; Beschriftung „mcp neu“ korrigieren.

Finding:
  ID: F002
  Severity: LOW
  Category: edge_case
  Code reference: server/node_modules/oidc-provider/lib/actions/grants/authorization_code.js:43
  Description: Das Weglassen von `redirect_uri` am Token-Weg (S256) ist neu nur für Clients mit mehr als einem eingetragenen Rücksprung (gemessen: 400 invalid_request in 9.13.3, 200 in 9.16.1; mit einem Rücksprung war es schon vorher 200). Kein Test hält das Weglassen oder den falschen Wert (`invalid_grant`) fest; die Doku stellt es als generell neu dar.
  Spec requirement: Side-Effects und Offene Grenzen — `redirect_uri` darf mit S256 am Token-Weg fehlen, ein falscher Wert bleibt `invalid_grant`.
  Conflict: Zugesichertes Verhalten ohne Test; Claudes echtes Dokument hat laut Projektwissen zwei Rücksprünge, der Fall ist also real.
  Remediation: Einen kleinen Test mit zwei Rücksprüngen ergänzen (ohne `redirect_uri` 200, mit fremdem Wert `invalid_grant`) oder die Doku als „nur bei mehreren Rücksprüngen neu“ präzisieren.

Finding:
  ID: F003
  Severity: LOW
  Category: edge_case
  Code reference: server/test/oauth-provider.test.ts:665
  Description: „Claudes Dokument gilt“ ist nur durch eine Nachbildung belegt (`cimd()` mit einem Rücksprung, `server/test/oauth-provider.test.ts:42`), nicht durch das echte Dokument; die Abfrage vom 2026-12-15 steht nur in der Spec. Ich habe das echte Dokument nicht abgerufen.
  Spec requirement: AC-3 — Claudes Dokument mit nur `none` durchläuft den vollen Ablauf.
  Conflict: Eine spätere Änderung des echten Dokuments (Pfad, Verfahrenliste) fällt nicht im Test, sondern erst live auf (AC-11).
  Remediation: Beim Ausrollen (AC-11) das echte Dokument gegen den Aussteller prüfen; optional eine Kopie des echten Dokuments als Test-Fixture ablegen.

Finding:
  ID: F004
  Severity: LOW
  Category: regression
  Code reference: server/node_modules/oidc-provider/lib/actions/token.js:62
  Description: Zwei in der Spec nicht genannte Änderungen der Fehlerantwort: nicht erlaubtes Grant am Token-Weg ergibt `unauthorized_client` statt `invalid_request`; `client_id` gleich Aussteller am Token-Weg ergibt 401 „client authentication failed“ statt 400. Beides betrifft keinen echten Client (beide verwenden erlaubte Grants).
  Spec requirement: Side-Effects (Vollständigkeit der Liste).
  Conflict: Liste der Änderungen unvollständig, ohne Auswirkung auf Claude oder ChatGPT.
  Remediation: Einen Satz in die Spec/Doku aufnehmen; kein Codeeingriff.

## Nicht geprüft

- AC-11 (Ausrollen auf `rennwienix`, Live-Anmeldung Claude und ChatGPT, Discovery-Cache von claude.ai): nachgelagert und ohne Zugriff auf den Live-Dienst.
- Das echte CIMD-Dokument von claude.ai und das von ChatGPT: nicht abgerufen, nur Nachbildungen.
- Gleichzeitiges Erneuern desselben Refresh-Tokens (Wettlauf) und Last.
- Die Änderungsprotokolle der Pakete: im Paket nicht enthalten; stattdessen Quelltext-Vergleich der heruntergeladenen Fassungen 9.13.3 und 2.4.0 mit den installierten. Der MCP-Vergleich beschränkt sich auf `createMcpHandler`, Netzwerkschicht und Verhaltensprobe, nicht auf jede Zeile.
- Typprüfung und Strukturtests der CI (Python-Strukturtests außer `test_claude_contract.py`), Docker-Image-Build, `npm ci --omit=dev` im Image.
- Mac-CI-Lauf; nur der lokale Lauf `test-local.sh` (Mac) wurde ausgeführt.

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`)

## Verdict

═══════════════════════════════════════
VERDICT: VERIFIED
═══════════════════════════════════════
Alle zehn nicht nachgelagerten Punkte sind bewiesen (AC-9 durch meine eigene Messung, das Artefakt allein ist schwach, F001). AC-11 ist offen.
Tests: 493 passed, 0 failed, 0 übersprungen
Edge cases: geprüft; keine Spezifikationsverletzung. Offene Befunde F001 (MEDIUM, Artefakt nachbessern), F002 bis F004 (LOW).
Regressions: keine gefunden (Entdeckungsdokument, Laufzeiten, Widerruf und Token-Felder alt gegen neu gleich).
Checklist: 10/10 Punkte bewiesen, AC-11 nachgelagert

## Confirmations

Confirmation:
  AC: AC-1
  Code reference: server/package.json:15
  Evidence: vier Fassungen exakt (9.16.1, 9.16.1, 2.5.0, 2.5.0), Lock gleich, npm audit leer
  Status: CONFIRMED

Confirmation:
  AC: AC-2
  Code reference: server/src/oauth-provider.ts:116
  Evidence: `ack: "draft-03"`; mit `draft-02` startet der Dienst nicht (120 Tests rot in der Wegwerf-Kopie); Gesamtlauf 493/493
  Status: CONFIRMED

Confirmation:
  AC: AC-3
  Code reference: server/test/oauth-provider.test.ts:665
  Evidence: T2 rot auf 9.13.3, grün auf 9.16.1; je Regel einzeln durch Ausbau in der Wegwerf-Kopie belegt
  Status: CONFIRMED

Confirmation:
  AC: AC-4
  Code reference: server/test/anmeldung-rand.test.ts:108
  Evidence: T3 grün, 200 und application/json für discover, tools/list, tools/call
  Status: CONFIRMED

Confirmation:
  AC: AC-5
  Code reference: server/test/anmeldung-rand.test.ts:123
  Evidence: T4 grün, -32020/-32022/-32602, initialize ausgehandelt, 401 ohne Token; Probe alt gegen neu gleich
  Status: CONFIRMED

Confirmation:
  AC: AC-6
  Code reference: server/test/oauth-provider.test.ts:688
  Evidence: T5 grün, `iss` bei Erfolg und Fehler gleich dem Aussteller
  Status: CONFIRMED

Confirmation:
  AC: AC-7
  Code reference: server/test/oauth-provider.test.ts:699
  Evidence: T6 rot auf 9.13.3 („Refresh-Token verbraucht“), grün auf 9.16.1
  Status: CONFIRMED

Confirmation:
  AC: AC-8
  Code reference: server/src/oauth-provider.ts:116
  Evidence: einzige Änderung in server/src; keine Migration, kein App-Code, kein openTelemetry
  Status: CONFIRMED

Confirmation:
  AC: AC-9
  Code reference: docs/artifacts/chore-315-bibliotheken/token-wanderung.txt:16
  Evidence: Artefakt zeigt 200/200/200 in vier Läufen; eigene Zwei-Prozess-Messung bestätigt beide Richtungen (siehe F001 zur Qualität des Artefakts)
  Status: CONFIRMED

Confirmation:
  AC: AC-10
  Code reference: docs/claude-anmeldung-pruefliste.md:17
  Evidence: Nr. 2 und Nr. 11, Vertrag, Projektwissen angepasst; pruefliste.test.ts und test_claude_contract.py grün
  Status: CONFIRMED

## Geprüfte Dateien

- sha256:2842097f1abfd340dec8b2d7cba3361e178b60a3386895b72dbe1eb95522107c  docs/artifacts/chore-315-bibliotheken/token-wanderung.txt
- sha256:a78216eaa8884b34fd7b6b2211618180194dc89749152f70f58b0115f91f1b9f  docs/claude-anmeldung-pruefliste.md
- sha256:ff21c46b060a8d23d98adf5be0e1aeb2ab897170fcdffd5daac676c273d286c4  server/node_modules/oidc-provider/lib/actions/grants/authorization_code.js
- sha256:2ff276d41915e7cd3976c8f3aa79617c2d4e5a98451f28db4156cdf0b2934676  server/node_modules/oidc-provider/lib/actions/token.js
- sha256:aacb7460483b6fdaa07a0c79cfd23aa92609e9181cd4866c003ee59cc9319f97  server/package.json
- sha256:e068cff48a7bfebf850cd22091bb415e92cc2b87c15d5010ddaf2b595c05ec3d  server/src/oauth-provider.ts
- sha256:3772a6d3c6fcabca536746177adf00008e1b747f4c3cdb37b540db548b2c0049  server/test/anmeldung-rand.test.ts
- sha256:ad61012cf3c3d193b8db8c96caca6b598c94f4341b265622949c981fcf9de89c  server/test/oauth-provider.test.ts

## Prüfbasis

- base: 9c99dd349ab5b3df1598acdadf93200f94d59620
- blob:504721c6a3f884957bcf3a79a7501df07e9065c1  docs/artifacts/chore-315-bibliotheken/token-wanderung.txt
- blob:c2a9e037db5cd69844928ad045aef8a2729247aa  docs/claude-anmeldung-pruefliste.md
- blob:77a7b757315657d90e3af8c76a65fae163fcaccb  server/node_modules/oidc-provider/lib/actions/grants/authorization_code.js
- blob:22911790e8bdcb89b51bafcad53eab42509cce67  server/node_modules/oidc-provider/lib/actions/token.js
- blob:544d51d7e343910954d50937249b19056b95f663  server/package.json
- blob:8d9d3854da41e771f9dde9db59e208f3d0e920c3  server/src/oauth-provider.ts
- blob:67e17e71a8ccbb9160c8f22aba99c2d01fb8c92a  server/test/anmeldung-rand.test.ts
- blob:1e4e13e44ec338b6c6c4d142aa14f7a277d6c56a  server/test/oauth-provider.test.ts
- fp:f54fa9b6a791127e662bfe76991b50fc4287b2caa7fcf6e9ccd74b4db9f8791d  docs/artifacts/chore-315-bibliotheken/token-wanderung.txt
- fp:2a8dac9c3e997c2ff93a16e5f09f56726b54990d29ce93d9f14475276276ccb8  docs/claude-anmeldung-pruefliste.md
- fp:ee8a4def51f3743132320468741c751cfe592c6afbbcb703765a7abe4f1f6f95  server/node_modules/oidc-provider/lib/actions/grants/authorization_code.js
- fp:7e35a562159c734d413c51ca044bbe76a91b247b932f0c54c5fff9116e7653fb  server/node_modules/oidc-provider/lib/actions/token.js
- fp:d4e7801adf0a9d01220ee1d31d62a31e0cb049835e9f3a628c23666f82e7fbd7  server/package.json
- fp:5227e66e36939f8907b254436df701ed88f7748b8e34c831e831b2a2b12ab9de  server/src/oauth-provider.ts
- fp:e134ccc25f77ebdadf0e435c0a04aa17aca8d673700ecd6ca50c34d0814d2089  server/test/anmeldung-rand.test.ts
- fp:7d0a402135a60178e6b8cb5da0b812e903f8da85d6ce2f72c7fed62e5bd9009f  server/test/oauth-provider.test.ts

### Nachtrag des Orchestrators zu den Befunden (2026-12-15)

- **F001 behoben:** `token-wanderung.txt` ist durch die Zwei-Prozess-Messung ersetzt, mit geladener Fassung je Prozess und Messskript.
- **F002 und F004 behoben:** `docs/context/projektwissen.md` nennt die Lockerung bei `redirect_uri` jetzt nur für mehrere Rücksprünge und die geänderte Fehlerantwort `unauthorized_client`.
- **F003 offen bis AC-11:** Claudes echtes Dokument prüft die Live-Anmeldung nach dem Ausrollen.

## Geprüfte Dateien

- sha256:01b569d862910fe7d721007d761b5af9b8ae52d242e307f60aa4fc36c45093fe  docs/artifacts/chore-315-bibliotheken/token-wanderung.txt
- sha256:a78216eaa8884b34fd7b6b2211618180194dc89749152f70f58b0115f91f1b9f  docs/claude-anmeldung-pruefliste.md
- sha256:ff21c46b060a8d23d98adf5be0e1aeb2ab897170fcdffd5daac676c273d286c4  server/node_modules/oidc-provider/lib/actions/grants/authorization_code.js
- sha256:2ff276d41915e7cd3976c8f3aa79617c2d4e5a98451f28db4156cdf0b2934676  server/node_modules/oidc-provider/lib/actions/token.js
- sha256:aacb7460483b6fdaa07a0c79cfd23aa92609e9181cd4866c003ee59cc9319f97  server/package.json
- sha256:e068cff48a7bfebf850cd22091bb415e92cc2b87c15d5010ddaf2b595c05ec3d  server/src/oauth-provider.ts
- sha256:3772a6d3c6fcabca536746177adf00008e1b747f4c3cdb37b540db548b2c0049  server/test/anmeldung-rand.test.ts
- sha256:ad61012cf3c3d193b8db8c96caca6b598c94f4341b265622949c981fcf9de89c  server/test/oauth-provider.test.ts

## Prüfbasis

- base: 9c99dd349ab5b3df1598acdadf93200f94d59620
- blob:17a5ead6f05da0d26aed772d0d24d3f263f1676d  docs/artifacts/chore-315-bibliotheken/token-wanderung.txt
- blob:c2a9e037db5cd69844928ad045aef8a2729247aa  docs/claude-anmeldung-pruefliste.md
- blob:77a7b757315657d90e3af8c76a65fae163fcaccb  server/node_modules/oidc-provider/lib/actions/grants/authorization_code.js
- blob:22911790e8bdcb89b51bafcad53eab42509cce67  server/node_modules/oidc-provider/lib/actions/token.js
- blob:544d51d7e343910954d50937249b19056b95f663  server/package.json
- blob:8d9d3854da41e771f9dde9db59e208f3d0e920c3  server/src/oauth-provider.ts
- blob:67e17e71a8ccbb9160c8f22aba99c2d01fb8c92a  server/test/anmeldung-rand.test.ts
- blob:1e4e13e44ec338b6c6c4d142aa14f7a277d6c56a  server/test/oauth-provider.test.ts
- fp:3d3dc1bd973168a2a09b84cdd5a2822d7bad1e4cf33ee195323b0fbe2e3f34c8  docs/artifacts/chore-315-bibliotheken/token-wanderung.txt
- fp:2a8dac9c3e997c2ff93a16e5f09f56726b54990d29ce93d9f14475276276ccb8  docs/claude-anmeldung-pruefliste.md
- fp:ee8a4def51f3743132320468741c751cfe592c6afbbcb703765a7abe4f1f6f95  server/node_modules/oidc-provider/lib/actions/grants/authorization_code.js
- fp:7e35a562159c734d413c51ca044bbe76a91b247b932f0c54c5fff9116e7653fb  server/node_modules/oidc-provider/lib/actions/token.js
- fp:d4e7801adf0a9d01220ee1d31d62a31e0cb049835e9f3a628c23666f82e7fbd7  server/package.json
- fp:5227e66e36939f8907b254436df701ed88f7748b8e34c831e831b2a2b12ab9de  server/src/oauth-provider.ts
- fp:e134ccc25f77ebdadf0e435c0a04aa17aca8d673700ecd6ca50c34d0814d2089  server/test/anmeldung-rand.test.ts
- fp:7d0a402135a60178e6b8cb5da0b812e903f8da85d6ce2f72c7fed62e5bd9009f  server/test/oauth-provider.test.ts
