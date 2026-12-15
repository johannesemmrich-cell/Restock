---
entity_id: claude-dienst-bibliotheken
type: chore
created: 2026-12-15
updated: 2026-12-15
status: draft
workflow: chore-315-bibliotheken
tags: [claude-verbindung, dienst, oidc-provider, mcp, cimd, pakete, issue-315, epic-279]
---

# Claude-Dienst: Anmelde-Bibliothek und MCP-Pakete aktualisieren (Issue #315, Schritt D4b)

## Approval

- [ ] Approved

Kein PO-Entwurf nötig: nichts Sichtbares ändert sich, kein App-Code. Quelle der Festlegungen und Messwerte:
`docs/context/chore-315-bibliotheken.md`. Nichts wird auf Hennings Geräten geprüft, nichts in App Store Connect.

## Purpose

Der Dienst soll auf den aktuellen Korrekturstand von `oidc-provider` (9.16.1) und der MCP-Pakete (2.5.0) gehoben werden, statt bei
9.13.3 und 2.4.0 zu bleiben. Der Anlass ist Epic #279, Schritt D4b: Die Anmeldung von Claude und ChatGPT soll auf der Fassung laufen,
die CIMD Draft -03 kennt, und die MCP-Revision 2026-07-28, die claude.ai sendet, soll im Test belegt sein. Die Änderung ist klein
(eine Codezeile), das Risiko hoch, weil sie die Anmeldung berührt.

## Source

- **File:** `server/src/oauth-provider.ts` (Zeile 116), dazu `server/package.json` und `server/package-lock.json`
- **Identifier:** `clientIdMetadataDocument.ack` (heute `draft-02`, künftig `draft-03`)

## Dependencies

| Entität | Art | Zweck |
|---|---|---|
| `oidc-provider` 9.16.1 | Paket, exakt gepinnt | Aussteller der Anmeldung; neu: CIMD Draft -03, Prüfung der Ressource vor der Rotation |
| `@types/oidc-provider` 9.16.1 | Paket, exakt gepinnt | Typen zum Aussteller |
| `@modelcontextprotocol/server` 2.5.0 | Paket, exakt gepinnt | `createMcpHandler`; bedient 2026-07-28 schon in 2.4.0 |
| `@modelcontextprotocol/client` 2.5.0 | Paket, exakt gepinnt | Gegenstelle in den Tests |
| `@opentelemetry/api` | neue transitive Abhängigkeit | mit 2.5.0 hinzugekommen; bleibt untätig, weil `openTelemetry` nicht eingeschaltet wird |
| `server/test/service.ts` (`service()`) | Testhilfe | echter Dienst gegen echtes Postgres, unverändert |
| `server/scripts/test-local.sh` | Testlauf | Homebrew-Postgres, unverändert (heute 488 Tests) |
| `docs/claude-anmeldung-pruefliste.md` | Doku | Nr. 2 und 11 werden nachgezogen; `pruefliste.test.ts` prüft sie |
| `docs/adr/0001-claude-verbindung.md` | ADR | Rahmen, unverändert |

Keine Migration, keine neue Umgebungsvariable, keine neue Route, kein App-Code.

## Lösung (Variante A)

1. **Vier Fassungen exakt pinnen** in `package.json` und Lock-Datei: `oidc-provider` 9.16.1, `@types/oidc-provider` 9.16.1,
   `@modelcontextprotocol/server` 2.5.0, `@modelcontextprotocol/client` 2.5.0.
2. **Einzige Codezeile:** in `server/src/oauth-provider.ts` `ack: "draft-03"` statt `draft-02`. Ohne diese Zeile startet der Aussteller
   nicht (gemessen: die meisten Tests rot).
3. **`legacy`-Verhalten bleibt.** `initialize` in 2025-03-26, 2025-06-18 und 2025-11-25 wird weiter beantwortet. Die Revision 2026-07-28
   wird ohne Zutun bedient.
4. **`openTelemetry` bleibt aus.**
5. **Tests** (siehe Test Plan): der Versions-Test wird auf die neuen Fassungen gesetzt, CIMD und Ressource-vor-Rotation werden neu
   belegt, MCP-Revision und `iss` werden als Bestandsschutz festgehalten.
6. **Doku:** Prüfliste, Vertrag, Projektwissen nachziehen.

Was sich für uns ändert (gemessen in einer Wegwerf-Kopie am 2026-12-15, Einzelheiten in der Analyse):

- CIMD Draft -03 lehnt neu ab: Dokument-Adresse ohne Pfad und `token_endpoint_auth_methods_supported` mit einem Verfahren mit geteiltem
  Geheimnis. Claudes echtes Dokument (nur `token_endpoint_auth_method: none`) bleibt gültig. ChatGPT steht in der festen Liste.
- `redirect_uri` darf bei S256 am Token-Weg fehlen; ein falscher Wert bleibt `invalid_grant`.
- Die Ressource wird vor der Rotation geprüft: ein Fehlgriff verbraucht das Refresh-Token nicht mehr.
- Nach Anheben und `draft-03` waren 487 von 488 Tests grün, rot nur der Versions-Test.

## Scope

### Affected Files

| Datei | Änderung | Inhalt |
|---|---|---|
| `server/package.json` | MODIFY | vier Fassungen exakt |
| `server/package-lock.json` | MODIFY | Lock zu den vier Fassungen, neu `@opentelemetry/api` |
| `server/src/oauth-provider.ts` | MODIFY | `ack: "draft-03"` (1 Zeile) |
| `server/test/oauth-provider.test.ts` | MODIFY | Versions-Test, „cimd und resource streng“, `iss`, Ressource vor Rotation |
| `server/test/anmeldung-rand.test.ts` | MODIFY | „mcp revisionen“: 2026-07-28 bedient und abgelehnt |
| `docs/claude-anmeldung-pruefliste.md` | MODIFY | Nr. 2 und 11 |
| `docs/vertrag/claude-verbindung.md` | MODIFY | kurzer Absatz: welche MCP-Revisionen der Dienst bedient |
| `docs/context/projektwissen.md` | MODIFY | Absatz mit Verweis; Satz „bewusst nicht auf 9.16.0“ korrigieren |

Alte Specs (`claude-dienst-anmeldung` u. a.) bleiben als Zeitstand unverändert. E2 aus #284 („bleibt bei 9.13.3“) war bis zu diesem
Issue befristet und ist durch diese Spec abgelöst.

### Estimated Changes

- Dateien: 8 (davon 1 Codezeile, 2 Paketdateien, 2 Testdateien, 3 Doku-Dateien); dazu das Artefakt unter
  `docs/artifacts/chore-315-bibliotheken/` (AC-9).
- App-Code des Dienstes: 1 Zeile. Tests grob +150 Zeilen, Doku grob +25/-5 Zeilen. Lock-Datei je nach npm.

## Side-Effects

- Bestehende Verbindungen: Token aus 9.13.3 gegen 9.16.1 und umgekehrt, gleiche Datenbank, gemessen: `/mcp` 200, Erneuern 200,
  danach `/mcp` 200, in beiden Richtungen. Der Rückweg auf `restock-server:08f244e` ist damit offen.
- `redirect_uri` am Token-Weg darf mit S256 fehlen: lockerer, geschützt durch PKCE.
- Clients mit CIMD-Dokument, das ein Verfahren mit geteiltem Geheimnis nennt oder ohne Pfad in der `client_id` kommt, werden jetzt
  abgelehnt. Claude und ChatGPT sind davon nicht betroffen (Claudes Dokument abgerufen am 2026-12-15).
- claude.ai hält Discovery-Dokumente etwa 5 Minuten im Cache; die Live-Prüfung wartet entsprechend.
- Tür `ALLOWED_APPLE_SUBS` und Kontogrenze `NEW_ACCOUNTS_PER_DAY` bleiben unverändert.

## Test Plan

### Automated Tests (TDD RED)

RED zuerst, soweit eine Änderung rot wird. T3 bis T5 sind Bestandsschutz und heute schon grün (2.4.0 bedient die Revision bereits,
9.13.3 sendet `iss` bereits); sie halten das Verhalten fest, sie beweisen keine Änderung. Bei T6 zeigt die RED-Phase, ob der Test heute
rot ist.

- [ ] #315-T1: GIVEN die Paketdatei WHEN der Test „abhaengigkeit exakt gepinnt“ läuft THEN verlangt er die vier Fassungen 9.16.1, 9.16.1,
  2.5.0, 2.5.0 exakt (RED heute).
- [ ] #315-T2: GIVEN „cimd und resource streng“ WHEN ein CIMD-Dokument `token_endpoint_auth_methods_supported` mit `client_secret_post`
  nennt oder die `client_id` ohne Pfad ist (`https://claude.ai`) THEN wird beides abgelehnt; Claudes Dokument (nur
  `token_endpoint_auth_method: none`) durchläuft den vollen Ablauf (RED heute, soweit die alte Fassung es annimmt).
- [ ] #315-T3: GIVEN `/mcp` mit gültigem Token WHEN `server/discover`, `tools/list` und `tools/call` `overview` mit `_meta`
  (`io.modelcontextprotocol/protocolVersion`, `/clientInfo`, `/clientCapabilities`) und den Köpfen `MCP-Protocol-Version`, `Mcp-Method`,
  `Mcp-Name` (bei `tools/call`) gesendet werden THEN 200 mit `supportedVersions ["2026-07-28"]`, die zehn Werkzeuge, bei `overview` 200
  (ohne Abschrift `transcript: missing`), jeweils `application/json` (Bestandsschutz).
- [ ] #315-T4: GIVEN `/mcp` mit gültigem Token WHEN Umschlag ohne Kopf oder Kopf gegen Umschlag THEN 400 `-32020`; Revision 2099-01-01
  THEN 400 `-32022` mit `supported ["2026-07-28"]`; Kopf ohne Umschlag THEN 400 `-32602`; `initialize` mit Kopf 2026-07-28 THEN 400
  `-32020`; `initialize` mit `protocolVersion` 2026-07-28 ohne Kopf THEN 200, ausgehandelt auf 2025-11-25; ohne gültiges Token THEN
  auch mit den neuen Köpfen 401 (Bestandsschutz).
- [ ] #315-T5: GIVEN ein Durchlauf der Autorisierung WHEN er mit Erfolg (`code`) und mit Fehler (`invalid_target`) zurückspringt THEN
  trägt der Rücksprung `iss` gleich dem Aussteller (Bestandsschutz).
- [ ] #315-T6: GIVEN ein Refresh-Token WHEN es mit fremder `resource` erneuert wird THEN `invalid_target` und das Token ist nicht
  verbraucht; WHEN danach mit richtiger Ressource erneuert wird THEN gelingt es (laut Analyse neu; die RED-Phase zeigt, ob heute rot).

Bestehend, muss grün bleiben: der gesamte Dienst-Lauf `server/scripts/test-local.sh` (heute 488 Tests) und `pruefliste.test.ts`.
Danach Typprüfung und Strukturtests.

Token-Wanderung alt nach neu und neu nach alt ist in einer Wegwerf-Kopie gemessen (`/mcp` 200, Erneuern 200, `/mcp` 200). Sie ist kein
dauerhafter Test, weil die alte Fassung nicht im Repo liegt; sie wird in der Validierung erneut gemessen (AC-9).

## Acceptance Criteria

- **AC-1:** Given `package.json` und Lock-Datei / When die Fassungen gelesen werden / Then stehen `oidc-provider` 9.16.1,
  `@types/oidc-provider` 9.16.1, `@modelcontextprotocol/server` und `/client` 2.5.0 exakt gepinnt, und `npm audit` meldet keinen Befund.
  Test: #315-T1
- **AC-2:** Given der Aussteller / When er startet / Then trägt `clientIdMetadataDocument.ack` den Wert `draft-03`, und der Dienst-Lauf
  ist vollständig grün. Test: #315-T1, gesamter Lauf `server/scripts/test-local.sh`
- **AC-3:** Given ein CIMD-Dokument mit einem Verfahren mit geteiltem Geheimnis oder eine `client_id` ohne Pfad / When der Client sich
  anmeldet / Then wird er abgelehnt; Claudes Dokument mit nur `none` durchläuft den vollen Ablauf. Test: #315-T2
- **AC-4:** Given `/mcp` mit gültigem Token / When Anfragen der Revision 2026-07-28 kommen / Then antworten `server/discover`,
  `tools/list` und `tools/call` mit 200 und `application/json` (Bestandsschutz). Test: #315-T3
- **AC-5:** Given fehlerhafte oder unbekannte Revisionsangaben / When sie `/mcp` erreichen / Then antwortet der Dienst 400 mit
  `-32020`, `-32022` oder `-32602` wie im Test Plan; `initialize` bleibt in den drei älteren Revisionen beantwortet; ohne gültiges Token
  bleibt es 401. Test: #315-T4
- **AC-6:** Given der Rücksprung der Autorisierung / When er Erfolg oder Fehler trägt / Then enthält er `iss` gleich dem Aussteller
  (Bestandsschutz). Test: #315-T5
- **AC-7:** Given ein Erneuern mit fremder `resource` / When es abgewiesen wird / Then ist das Refresh-Token nicht verbraucht, und ein
  Erneuern mit richtiger Ressource gelingt danach. Test: #315-T6
- **AC-8:** Given der Dienst / When er mit den neuen Paketen läuft / Then gibt es keine Migration, keine neue Umgebungsvariable, keinen
  App-Code, und `openTelemetry` ist nicht eingeschaltet. Test: Durchsicht der Änderung
- **AC-9:** Given ein Token aus der alten Fassung und eines aus der neuen, gleiche Datenbank / When jedes gegen die jeweils andere
  Fassung gebraucht wird / Then liefern `/mcp`, Erneuern und `/mcp` danach 200, in beiden Richtungen; die Messung liegt als Artefakt unter
  `docs/artifacts/chore-315-bibliotheken/`. Test: Messung in der Validierung (Wegwerf-Kopie), kein dauerhafter Test
- **AC-10:** Given die Doku / When #315 ausgeliefert ist / Then nennt die Prüfliste bei Nr. 2 und Nr. 11 die neuen Tests, dass claude.ai
  2026-07-28 sendet (belegt) und dass #315 erledigt ist; der Vertrag `docs/vertrag/claude-verbindung.md` hat einen kurzen Absatz zu den
  bedienten MCP-Revisionen; `docs/context/projektwissen.md` hat einen Absatz mit Verweis, und der Satz „bewusst nicht auf 9.16.0“ ist
  korrigiert. Test: Durchsicht, `pruefliste.test.ts`, `scripts/test_claude_contract.py`
- **AC-11 (nachgelagert):** Given der gemergte Stand / When er auf `rennwienix` ausgerollt ist (neuer `RS_COMMIT` über henemm-infra,
  Rückweg-Abbild `restock-server:08f244e`, `ALLOWED_APPLE_SUBS` und `NEW_ACCOUNTS_PER_DAY` unverändert) / Then funktionieren die
  bestehenden Verbindungen von Claude und ChatGPT ohne neues Verbinden, und die Anmeldung bei beiden ist live geprüft (bei claude.ai
  nach etwa 5 Minuten wegen des Discovery-Caches). Test: Live-Prüfung nach dem Ausrollen

## Alternativen

- **A (gewählt):** neueste Korrekturstände 9.16.1 und 2.5.0. Das Ziel des Issues ist die aktuelle Fassung; 9.16.1 ist nur ein Korrekturstand
  über 9.16.0 (einzelne ACR-Werte, Typ des festen Client-Adapters).
- **B:** genau 9.16.0 wie im Issue-Titel: gleiche Umstellung, zwei bekannte Fehler mehr. Verworfen.
- **C:** `legacy: "reject"` (nur noch 2026-07-28): schließt Programme aus, die mit `initialize` beginnen. Verworfen.
- **Kippen würde A**, wenn die Live-Anmeldung bei Claude oder ChatGPT nach dem Ausrollen scheitert: dann Rückweg auf `08f244e`.

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine (neue); folgt `docs/adr/0001-claude-verbindung.md`.
- **Rationale:** Paketpflege innerhalb der bestehenden Anmeldung, keine neue Schnittstelle, keine neue Entscheidung zur Architektur. Die
  Wahl zwischen den Korrekturständen ist eine Umsetzungsentscheidung.

## Offene Grenzen

- #393 (Verbindungen enden nach 14 Tagen mit der Browser-Sitzung) ist bewusst nicht Teil dieser Änderung; der Befund besteht in beiden
  Fassungen.
- Die Live-Anmeldung bei claude.ai und ChatGPT ist in den Tests nur nachgestellt; der Beleg folgt nach dem Ausrollen (AC-11).
- Der Healthy-Habits-Dienst bekommt ein eigenes Issue mit den Erkenntnissen (aus der Definition of Done von #315).
- `redirect_uri` darf mit S256 am Token-Weg jetzt fehlen: lockerer, PKCE schützt, ein falscher Wert bleibt `invalid_grant`.
- Nichts auf Hennings Geräten geprüft, nichts in App Store Connect.

## Definition of Done

- [ ] Alle Dienst-Tests grün (Mac und CI), Typprüfung grün, Strukturtests grün
- [ ] Doku (Prüfliste, Vertrag, Projektwissen) angepasst
- [ ] Messung der Token-Wanderung als Artefakt abgelegt
- [ ] Ausgerollt (neuer `RS_COMMIT` über henemm-infra), Rückweg `restock-server:08f244e` bereit
- [ ] Live geprüft: Anmeldung Claude und ChatGPT, bestehende Verbindungen ohne neues Verbinden
- [ ] Issue für den Healthy-Habits-Dienst angelegt

## Changelog

- 2026-12-15: angelegt (#315)
