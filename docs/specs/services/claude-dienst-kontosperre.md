---
entity_id: claude-dienst-kontosperre
type: feature
created: 2026-12-11
updated: 2026-12-11
status: draft
workflow: feat-310-konto-sperre
tags: [claude-verbindung, dienst, konto, sperre, tuer, issue-310, epic-279]
---

# Claude-Verbindung: Ein einzelnes Konto sperren und wieder freigeben (Issue #310)

## Approval

- [ ] Approved

Kein PO-Entwurf nötig: nichts Sichtbares ändert sich, kein App-Code. Quelle der Festlegungen: `docs/context/feat-310-konto-sperre.md`.
Nichts wird auf Hennings Geräten geprüft.

## Purpose

Seit #299 darf sich jeder mit Apple-Konto anmelden. Ein einzelnes Konto lässt sich heute nicht aussperren: Sitzung (90 Tage gleitend) und
Claude-Zugang (30 Tage rotierend) verlängern sich durch Nutzung, und nach dem Löschen der Sitzung meldet es sich neu an. Neu gibt es am
Konto ein Sperrfeld, das der Betreiber setzt und zurücknimmt. Es wirkt ab der nächsten Anfrage auf App, Claude und Neuanmeldung; Abmelden
und Konto löschen gehen weiter. Grenze der Zusage: Löscht ein gesperrter Nutzer sein Konto, ist auch die Sperre weg (siehe „Offene Grenzen“).

## Source

- **File:** `server/src/accounts.ts`
- **Identifier:** neu `isBlocked(pool, accountId)`, geändert `admit`

## Dependencies

| Entität | Art | Zweck |
|---|---|---|
| `server/migrations/007_account_block.sql` | neu | `accounts.blocked_at timestamptz`, leer = frei |
| `pingRoute`, `transcriptRoute`, `deviceRoute`, `claimRoute`/`resultRoute` | geändert | gesperrt → 403 |
| `findAccount`, `providerVerifier` (`oauth-provider.ts`) | geändert | gesperrt → kein Zugang für Claude |
| `/auth/logout`, `/auth/delete` (`auth.ts`) | unverändert | bleiben nutzbar |
| `AccountState`, `ServiceClient` (App) | unverändert | 403 ist „abgelehnt“, die Sitzung bleibt |

## Lösung

1. **Feld.** `ALTER TABLE accounts ADD COLUMN blocked_at timestamptz`. Kein Weg über HTTP setzt es; nur der Betreiber per Datenbank
   (`UPDATE accounts SET blocked_at = now() WHERE id = …`, Freigabe `= NULL`).
2. **App-Wege.** Direkt nach der gültigen Sitzung antworten alle `/app/*` einem gesperrten Konto mit 403, ohne Körper, `cache-control: no-store`,
   ohne Nutzdaten zu lesen oder zu schreiben. Ohne gültige Sitzung bleibt es 401. Keine andere Stelle der Prüfreihenfolge ändert sich.
3. **Claude.** `/mcp` antwortet 401 `invalid_token`; Erneuern des Zugangs ergibt `invalid_grant`; eine neue Verbindung endet mit `access_denied`.
4. **Neuanmeldung.** `admit` gibt für ein gesperrtes Konto `null`, bei offener Tür wie bei Liste (App 401, Log nur `account refused`).
5. **Freigabe.** Die bestehende Sitzung gilt sofort wieder, ebenso ein nicht abgelaufener Claude-Zugang. Hat Claude ihn nach `invalid_grant`
   verworfen, verbindet der Nutzer dort neu.
6. **Tür wieder als Liste.** Die Liste entscheidet weiter nur über das Anmelden. Bestehende Sitzungen bleiben. Wer auch sie beenden will, setzt
   `blocked_at` für alle Konten, deren Kennung nicht auf der Liste steht (ein Befehl, im Runbook).

## Abgleich mit dem Issue

| Kriterium des Issues | Hier |
|---|---|
| Konto nicht mehr in der Tür → `/app/*` 401 | **geändert:** gesperrtes Konto → 403. Bei offener Tür wäre das Original wirkungslos, bei einer Liste würfe es echte Nutzer hinaus; 401 nähme der App die Sitzung und damit „Konto löschen“ |
| `/auth/logout`, `/auth/delete` bleiben nutzbar | AC-4, AC-5, in der App belegt durch AC-9 |
| Wieder aufgenommene Kennung | AC-6: bestehende Sitzung gilt wieder |
| Specs D2/D3 und `CLAUDE.md` angepasst | AC-10 |

## Scope

### Affected Files

| Datei | Änderung |
|---|---|
| `server/migrations/007_account_block.sql` | CREATE |
| `server/src/accounts.ts`, `main.ts`, `app-routes.ts`, `app-device.ts`, `app-orders.ts`, `oauth-provider.ts` | MODIFY |
| `server/test/kontosperre.test.ts`, `server/test/oauth-provider.test.ts` (T3) | CREATE / MODIFY |
| `RestockTests/AccountLiveServiceTests.swift`, `scripts/run-claude-blocked-live.sh` | MODIFY / CREATE (nur Nachweis) |
| `docs/vertrag/claude-verbindung.md`, `CLAUDE.md`, Specs D2, D3, D4 | MODIFY |

### Estimated Changes

Dienst-Code rund 30 Zeilen in sechs Dateien (je Weg eine Zeile) plus Migration. App-Code: keiner.

## Side-Effects

- Je Anfrage an `/app/*` und `/mcp` eine zusätzliche Abfrage über den Primärschlüssel.
- Rückweg auf `fc3e16a` bleibt möglich (die ältere Fassung übergeht die Spalte); dann wirken Sperren nicht.
- Keine neue Umgebungsvariable, keine neue Route, keine neue Abhängigkeit, keine Logzeile mit Daten.

## Test Plan

### Automated Tests (TDD RED)

In `server/test/kontosperre.test.ts`, T3 in `server/test/oauth-provider.test.ts` (dort liegt der Aufbau des Ausstellers); gegen echtes Postgres und den echten Dienst über HTTP.

- [ ] #310-T1: GIVEN gesperrtes Konto mit Sitzung WHEN jeder Weg unter `/app/` aus `ROUTES` gerufen wird THEN 403 ohne Körper mit `no-store`; die Liste kommt aus `ROUTES`, ein neuer Weg ohne Sperre fällt auf.
- [ ] #310-T2: GIVEN gesperrtes Konto THEN Abschrift, Gerät und Auftrag sind unverändert; ein zweites, freies Konto bekommt auf denselben Wegen seine normale Antwort; unbekannte Sitzung bleibt 401.
- [ ] #310-T3: GIVEN echter Claude-Zugang aus dem Aussteller WHEN gesperrt THEN `/mcp` 401 und Erneuern `invalid_grant`; WHEN freigegeben THEN gelten derselbe Zugang und dasselbe Refresh-Token wieder.
- [ ] #310-T4: GIVEN gesperrtes Konto WHEN `admit` bei offener Tür und bei Liste THEN `null`, kein zweites Konto; ein freies Bestandskonto kommt hinein.
- [ ] #310-T5: GIVEN gesperrtes Konto WHEN `/auth/logout` THEN 204, die Sitzung und das Gerät sind weg; WHEN `/auth/delete` THEN 204, das Konto ist weg.
- [ ] #310-T6: GIVEN gesperrt und wieder freigegeben THEN dieselbe Sitzung liefert auf `/app/ping` 204.
- [ ] #310-T7: GIVEN der Dienst startet neu mit einer Liste ohne dieses Konto THEN bestehende Sitzung gilt weiter; nach dem Runbook-Befehl 403, das Konto auf der Liste bleibt frei.
- [ ] #310-T8: GIVEN eine mit 001 bis 006 angelegte Datenbank mit Konten WHEN 007 läuft THEN sind alle Konten frei.

### #310-T9: Live-Durchlauf im Simulator (Pflicht)

`scripts/run-claude-blocked-live.sh`: echter Dienst (`dev-up.sh`), Konto gesperrt, `AccountLiveServiceTests` im Simulator: Anfrage der App mit 403
abgelehnt, Kontozustand bleibt angemeldet, „Konto löschen“ gelingt; danach hat die Datenbank kein Konto mehr.

## Acceptance Criteria

- **AC-1:** Given ein gesperrtes Konto mit gültiger App-Sitzung / When die App irgendeinen Weg unter `/app/` ruft / Then antwortet der Dienst 403 ohne Körper und speichert und liefert nichts. Test: #310-T1, #310-T2
- **AC-2:** Given ein gesperrtes Konto mit Claude-Verbindung / When Claude liest, schreibt oder seinen Zugang erneuert / Then wird es abgewiesen (401 bzw. `invalid_grant`). Test: #310-T3
- **AC-3:** Given ein gesperrtes Konto / When es sich in der App oder über Claude neu anmeldet / Then entsteht kein Zugang, bei offener Tür wie bei einer Liste. Test: #310-T4
- **AC-4:** Given ein gesperrtes Konto / When der Nutzer sein Konto löscht / Then gelingt das mit 204 und alle Daten des Kontos sind weg. Test: #310-T5
- **AC-5:** Given ein gesperrtes Konto / When der Nutzer sich abmeldet / Then antwortet der Dienst 204 und Sitzung und Gerät sind weg. Test: #310-T5
- **AC-6:** Given ein wieder freigegebenes Konto / When App oder Claude mit dem bisherigen, nicht abgelaufenen Zugang anfragen / Then gilt er sofort wieder. Test: #310-T3, #310-T6
- **AC-7:** Given andere, nicht gesperrte Konten / When eines gesperrt wird oder der Dienst auf den neuen Stand geht / Then ändert sich für sie nichts. Test: #310-T2, #310-T7, #310-T8
- **AC-8:** Given die Tür wird von offen auf eine Liste gestellt / When ein bestehendes Konto nicht auf der Liste steht / Then bleibt seine Sitzung gültig, bis der Betreiber es sperrt; der Befehl dafür ist getestet. Test: #310-T7
- **AC-9:** Given die ausgelieferte App mit gesperrtem Konto / When sie beim Dienst anfragt / Then bleibt der Nutzer angemeldet und kann sein Konto in der App löschen. Test: #310-T9
- **AC-10:** Given die Doku / When #310 ausgeliefert ist / Then nennen Vertrag, `CLAUDE.md` und die Specs D2, D3 und D4 die Sperre statt der alten Lücke. Test: Durchsicht, `scripts/test_claude_contract.py`

## Alternativen

- **Tür je Anfrage** (Wortlaut des Issues): bei offener Tür wirkungslos, bei einer Liste trifft sie alle. Verworfen.
- **Gesperrte Kennungen in der Umgebung:** braucht Neustart und Eingriff in die Umgebungsdatei. Verworfen.
- **Prüfsumme der Kennung, die das Löschen überlebt:** schließt die Grenze unten, bricht aber die Zusage „Löschen entfernt alles“. Verworfen.

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine (neue); folgt `docs/adr/0001-claude-verbindung.md`.
- **Rationale:** Die Tür regelt das Anmelden, das Sperrfeld am Konto regelt den Zugang. Kippen würde das: ein Betreiber ohne Datenbankzugang
  (dann Verwaltungsweg) oder wiederkehrender Missbrauch durch Löschen und Neuanmelden.

## Offene Grenzen

- Löscht ein gesperrter Nutzer sein Konto, kann er sich bei offener Tür neu anmelden (ohne alte Daten, zählt zur Tagesgrenze). Dagegen hilft nur die Liste.
- Ist ein gesperrter Nutzer schon abgemeldet, kommt er zum Löschen nicht mehr hinein; dann löscht der Betreiber auf Anfrage.
- Die App zeigt die Sperre nicht an: der Stand altert still. In Claude muss nach längerer Sperre eventuell neu verbunden werden.
- Der Datenschutztext nennt als Kontodaten nur Kennung und Anlagezeitpunkt; der Sperrzeitpunkt kommt bei einem gesperrten Konto dazu. Vor der ersten echten Sperre im nächsten Textstand ergänzen.
- Eine Anfrage, die im Moment des Sperrens schon läuft, wird zu Ende geführt.
- Nichts gegen die echte Claude-Verbindung oder Hennings Geräte mit gesperrtem Konto geprüft.

## Definition of Done

- [ ] Alle Dienst-Tests grün (Mac und CI), Typprüfung grün, Strukturtests grün
- [ ] Live-Durchlauf #310-T9 belegt
- [ ] Runbook in henemm-infra nennt Sperren, Freigeben und den Listen-Befehl
- [ ] Ausgerollt nach Rückmeldung des Leitstands, Issue mit Begründung der Abweichung geschlossen

## Changelog

- 2026-12-11: angelegt (#310)
