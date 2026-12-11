# Adversary Dialog — feat-310-konto-sperre
Spec: docs/specs/services/claude-dienst-kontosperre.md
Datum: 2026-12-11 18:44

## Checkliste
- [x] **AC-1:** Given ein gesperrtes Konto mit gültiger App-Sitzung / When die App irgendeinen Weg unter `/app/` ruft / Then antwortet der Dienst 403 ohne Körper und speichert und liefert nichts. Test: #310-T1, #310-T2
- [x] **AC-2:** Given ein gesperrtes Konto mit Claude-Verbindung / When Claude liest, schreibt oder seinen Zugang erneuert / Then wird es abgewiesen (401 bzw. `invalid_grant`). Test: #310-T3
- [x] **AC-3:** Given ein gesperrtes Konto / When es sich in der App oder über Claude neu anmeldet / Then entsteht kein Zugang, bei offener Tür wie bei einer Liste. Test: #310-T4
- [x] **AC-4:** Given ein gesperrtes Konto / When der Nutzer sein Konto löscht / Then gelingt das mit 204 und alle Daten des Kontos sind weg. Test: #310-T5
- [x] **AC-5:** Given ein gesperrtes Konto / When der Nutzer sich abmeldet / Then antwortet der Dienst 204 und Sitzung und Gerät sind weg. Test: #310-T5
- [x] **AC-6:** Given ein wieder freigegebenes Konto / When App oder Claude mit dem bisherigen, nicht abgelaufenen Zugang anfragen / Then gilt er sofort wieder. Test: #310-T3, #310-T6
- [x] **AC-7:** Given andere, nicht gesperrte Konten / When eines gesperrt wird oder der Dienst auf den neuen Stand geht / Then ändert sich für sie nichts. Test: #310-T2, #310-T7, #310-T8
- [x] **AC-8:** Given die Tür wird von offen auf eine Liste gestellt / When ein bestehendes Konto nicht auf der Liste steht / Then bleibt seine Sitzung gültig, bis der Betreiber es sperrt; der Befehl dafür ist getestet. Test: #310-T7
- [x] **AC-9:** Given die ausgelieferte App mit gesperrtem Konto / When sie beim Dienst anfragt / Then bleibt der Nutzer angemeldet und kann sein Konto in der App löschen. Test: #310-T9
- [x] **AC-10:** Given die Doku / When #310 ausgeliefert ist / Then nennen Vertrag, `CLAUDE.md` und die Specs D2, D3 und D4 die Sperre statt der alten Lücke. Test: Durchsicht, `scripts/test_claude_contract.py`

## Dialog

### Runde 1
**Adversary:** Dienst-Suite `server/scripts/test-local.sh` (Typpruefung + `npm test`): 466 Tests, 466 bestanden, 0 fehlgeschlagen, 0 uebersprungen (`test-run-output.txt`); `scripts/test_claude_contract.py` 8 Tests OK. Diff gelesen (6 Dienst-Dateien, Migration 007, Tests). Jeden Weg gesucht, ueber den ein gesperrtes Konto lesen, schreiben oder Zugang bekommen koennte:
- `/app/*`: alle fuenf Routen in `ROUTES` pruefen `isBlocked` direkt nach `resolveSession`; T1 leitet die Liste aus `ROUTES` ab und faellt bei neuem Weg auf. Reihenfolge: transcript 503, 401, 403, 405; ping 401, 403, 405; device 405, 401, 403, 400; orders 503, 405, 401, 403, 400. Alle Reihenfolgen vor dem Eingriff unveraendert (405 vor 401 bei device/orders gab es schon vorher), keine Nutzdaten gelesen.
- `/mcp`: `authenticate` laeuft je Anfrage und je Methode vor dem Handler (`mcpRoute`), der Handler ist zustandslos; GET und DELETE haben keinen eigenen Weg am Verifier vorbei. Eine laufende Anfrage wird zu Ende gefuehrt (dokumentiert).
- Aussteller: `findAccount` liefert fuer gesperrte Konten `undefined`. Quellcode oidc-provider: Refresh (`validateAccount`) -> `invalid_grant`; Sitzung des Ausstellers im Browser (`loadAccount`) -> kein Konto, neue Anmeldung noetig, dort `admit` null.
- Code-Einloesung nach Sperre (eigene Wegwerf-Probe, entfernt): Code vor der Sperre ausgestellt, danach eingeloest -> 400 `invalid_grant`, kein Token; erneute Verbindung mit bestehender Aussteller-Sitzung -> kein Code (die dokumentierte 500 im Testaufbau).
- Anmeldung: `admit` prueft nach `admitOpen`/`findOrCreate` `isBlocked`; Liste wird vorher geprueft; neues Konto kann nicht gesperrt sein; T4b belegt App und Claude ohne Zeilen-Aenderung.
- Abmelden/Loeschen: `auth.ts` unveraendert, `resolveSession` ignoriert die Sperre bewusst (T5); `deleteAccount` raeumt auch OAuth-Records (CASCADE).
- Freie Konten: Antworten gleich (T2 vergleicht freies Konto je Weg); Migration `ADD COLUMN blocked_at timestamptz` ohne Default, T8 bestaetigt alle Konten frei; CI-Test `test -f 007` ergaenzt.
**Implementierer:** (nicht beteiligt, Adversary-Lauf allein)

### Runde 2
**Adversary:** Nachgesetzt auf Randfaelle: (1) Sperre zwischen Apple-Anmeldung und Zustimmungsseite: Ticket nennt das Konto, `interactionFinished` -> Resume ohne Konto -> 500 oder erneute Anmeldung, nie ein Code; Zustimmung `decideConsent` ebenso: ein gespeicherter Grant ohne Konto ist bei Code-Einloesung und Refresh wirkungslos. Kein Zugang. (2) Wecksignal: ein vor der Sperre geplanter Weckruf (`apns.ts`, im Speicher) kann nach der Sperre noch eine stille Benachrichtigung ohne Daten senden; die App bekommt danach 403. Kein Datenabfluss, siehe F001 (LOW). (3) Doku: Vertrag 205/482/704, CLAUDE.md 89, Specs D2 (konto), D3 (abschrift), D4 (anmeldung), D6 (auftraege) nennen die Sperre und passen zu den Pruefreihenfolgen im Code; `test_claude_contract.py` gruen. (4) Runbook liegt ausserhalb dieses Repos (henemm-infra), laut DoD noch offen, nicht pruefbar. (5) T9 laut `durchlauf/lauf-protokoll.txt`: 403 fuer beide Anfragen, angemeldet geblieben, Loeschen gelungen, Datenbank 0/0/0, FAILED=0; nicht selbst wiederholt (kein Simulator).
**Implementierer:** (nicht beteiligt)

### Befunde

Finding:
  id: F001
  severity: LOW
  category: edge_case
  description: Ein vor der Sperre geplanter Weckruf (stille Benachrichtigung, im Speicher geplant) kann nach der Sperre noch an die Geraete des Kontos gehen. Er traegt keine Daten; die App wird danach mit 403 abgelehnt. Im Spec nicht ausdruecklich unter "Offene Grenzen" genannt.
  evidence: server/src/apns.ts:179 (spaeterer Weckruf liest das Geraet erneut, prueft die Sperre nicht)
  remediation: Optional unter "Offene Grenzen" im Spec erwaehnen; kein Code noetig.

Finding:
  id: F002
  severity: LOW
  category: spec_violation
  description: Spec Loesung 3 sagt "eine neue Verbindung endet mit access_denied". Im Produktweg gilt das (T4b). Ein Code, der vor der Sperre ausgestellt wurde, endet am Token-Endpunkt mit invalid_grant, nicht access_denied; kein Zugang entsteht. Wortlaut ungenau, Wirkung richtig.
  evidence: server/src/oauth-provider.ts:70 (findAccount undefined -> invalid_grant aus oidc-provider)
  remediation: Spec-Satz um "bzw. invalid_grant bei einem vor der Sperre ausgestellten Code" ergaenzen.

## Checkliste mit Beweis

Confirmation:
  AC: AC-1
  Code reference: server/src/app-routes.ts:32
  Evidence: 403 nach gueltiger Sitzung vor Methode und Koerper; ebenso server/src/main.ts:172 (ping), server/src/app-device.ts:52, server/src/app-orders.ts:36. T1 (alle ROUTES-Wege, leer, no-store) und T2 (Zeilen unveraendert) gruen.
  Status: CONFIRMED

Confirmation:
  AC: AC-2
  Code reference: server/src/oauth-provider.ts:144
  Evidence: Verifier wirft invalid_token bei gesperrtem Konto (/mcp bei jeder Methode); findAccount (Zeile 70) liefert undefined, Refresh invalid_grant; T3 gruen, Probe Code-Einloesung nach Sperre invalid_grant.
  Status: CONFIRMED

Confirmation:
  AC: AC-3
  Code reference: server/src/accounts.ts:66
  Evidence: admit gibt fuer gesperrte Konten null (offene Tuer wie Liste); T4 und T4b (App 401, Claude access_denied, Zeilen unveraendert) gruen.
  Status: CONFIRMED

Confirmation:
  AC: AC-4
  Code reference: server/src/accounts.ts:42
  Evidence: isBlocked wird in auth.ts nicht gerufen, resolveSession ignoriert die Sperre; T5 /auth/delete 204, keine Reste.
  Status: CONFIRMED

Confirmation:
  AC: AC-5
  Code reference: server/src/accounts.ts:40
  Evidence: Kommentar und Verhalten: Abmelden bleibt; T5 /auth/logout 204, Sitzung und Geraet weg, danach 401.
  Status: CONFIRMED

Confirmation:
  AC: AC-6
  Code reference: server/src/oauth-provider.ts:70
  Evidence: Sperre ist ein Feld, kein Loeschen von Records; T6 (Sitzung 204 nach Freigabe) und T3 (gleicher Zugang und gleiches Refresh-Token gelten wieder) gruen.
  Status: CONFIRMED

Confirmation:
  AC: AC-7
  Code reference: server/src/app-device.ts:52
  Evidence: Pruefung je Konto ueber Primaerschluessel; T2 freies Konto gleiche Antworten, T7 Liste/Runbook-Befehl trifft nur Nicht-Listen-Konten, T8 Migration laesst alle frei.
  Status: CONFIRMED

Confirmation:
  AC: AC-8
  Code reference: server/src/main.ts:172
  Evidence: Liste entscheidet nur in admit; bestehende Sitzung gilt weiter (T7 204), nach blockAllBut 403, Konto der Liste frei.
  Status: CONFIRMED

Confirmation:
  AC: AC-9
  Code reference: server/src/app-orders.ts:36
  Evidence: 403 statt 401 erhaelt die Sitzung; Beleg nur ueber das Protokoll des Live-Durchlaufs (lauf-protokoll.txt: OK, FAILED=0), von mir nicht wiederholt (kein Simulator erlaubt).
  Status: CONFIRMED

Confirmation:
  AC: AC-10
  Code reference: server/src/accounts.ts:61
  Evidence: Vertrag, CLAUDE.md, Specs D2/D3/D4/D6 nennen die Sperre und stimmen mit dem Code ueberein; test_claude_contract.py OK. Runbook ausserhalb des Repos nicht pruefbar.
  Status: CONFIRMED

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`). Einziges neues Feld `accounts.blocked_at`: Produktionscode schreibt es nirgends (nur der Betreiber per SQL); Tests setzen es mit denselben SQL-Befehlen wie das Runbook.

## Verdict
**VERIFIED**
Tests: 466 bestanden, 0 fehlgeschlagen, 0 uebersprungen (Dienst); 8 Strukturtests OK. Befunde nur LOW (F001, F002), kein Zugang fuer gesperrte Konten gefunden.

## Geprüfte Dateien

- sha256:2c3b40e914e20d5bdfa0caa255b2a4a43e815fb7648f9c7d533ff90f721ad821  server/src/accounts.ts
- sha256:cb8a5ecbafe2dbf64650521c29933304132cfa9b35886fe1bd43830a274415f7  server/src/app-device.ts
- sha256:0bfae2f62159d7cb9747cc636d6b3ba67bf0bd2e6e03f4e9079ddda126bc5807  server/src/app-orders.ts
- sha256:1c6eeacc2fd799e440647e43372df24aeb467df3880dfe9663119f44869a294f  server/src/app-routes.ts
- sha256:bf8e352b1ce305fccb16d7fd623b0a3b1430da5a407a737ca67edc6e9cf9aa61  server/src/main.ts
- sha256:c160abe05c429df49e18acd0677d42c42a3588ed792c2482a08c1742f242452f  server/src/oauth-provider.ts

## Prüfbasis

- base: fc3e16a1a27ff4d87151493222930b3ca714fb5e
- blob:6eb5d0516aed7753d558a4bb2a7d5e051862a58f  server/src/accounts.ts
- blob:3ad04d14f6c31f94bf761cff0ecdd961b99b6c9e  server/src/app-device.ts
- blob:15d02275d6aed851dbfc04cab3ff58e51cf91424  server/src/app-orders.ts
- blob:e854ac7ccc73492d6e6630bef05026218db77815  server/src/app-routes.ts
- blob:6646d4c4beb2dee77e42551b2dc1e63081b5a90d  server/src/main.ts
- blob:19506458de155a34134cb13b34384e1f2d42abb5  server/src/oauth-provider.ts
- fp:b5f30a959236af53241ce8d7743765e5f585f791063a38601ad3ad9994ba6a26  server/src/accounts.ts
- fp:93bec9410872b9e41f0c453a72fc50ef6631ded687d87ff95eb36300d644653e  server/src/app-device.ts
- fp:dabdbd09ce55bf019e74e8fb0d9f37baf4d0fe7ef4584d25483dbcb14534f422  server/src/app-orders.ts
- fp:dfc0851ee5c5e70be8d36b001f7ce19c2d38d03bca8d9cc7baada4eaced71d64  server/src/app-routes.ts
- fp:551c917987e5738665ac6684b1e3e5aada4c692eded4a2d649df7a5bd18004c3  server/src/main.ts
- fp:0b4bec2caab6f5d3cee0e1bf546e14ee38f0713ba7612cc3961bff0b71d22a13  server/src/oauth-provider.ts
