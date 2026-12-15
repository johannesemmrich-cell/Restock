---
entity_id: claude-dienst-verbindungsdauer
type: bugfix
created: 2026-12-15
updated: 2026-12-15
status: draft
workflow: fix-393-verbindung-haelt
tags: [claude-verbindung, dienst, oauth, verbindungsdauer, issue-393, epic-279]
---

# Claude-Verbindung: Eine genutzte Verbindung hält (Issue #393)

## Approval

- [ ] Approved

Kein Entwurf nötig: nichts Sichtbares ändert sich, kein App-Code. Quelle der Festlegungen: `docs/context/fix-393-verbindung-haelt.md` und die
PO-Entscheidung vom 2026-12-15 samt Klarstellung des Leitstands im Issue. Nichts wird auf Hennings Geräten geprüft.

## Purpose

Wer Claude oder ChatGPT mit Restock verbindet, muss heute spätestens 14 Tage nach der Anmeldung im Browser neu verbinden, auch bei täglicher
Nutzung. Künftig hält die Verbindung, solange sie genutzt wird: Jede Erneuerung des Zugangs verlängert sie auf 30 Tage ab diesem Zeitpunkt.
Sie endet nach 30 Tagen ohne Nutzung und sofort beim Konto löschen, bei Kontosperre und beim Widerruf durch das Programm. Abmelden in der App
beendet sie nicht (unverändert). Die zwei bestehenden Verbindungen laufen ohne neues Verbinden weiter. **Frist:** ausgerollt und live belegt vor dem 2026-12-26.

## Source

- **File:** `server/src/oauth-provider.ts`
- **Identifier:** `configuration` (`expiresWithSession`, `rotateRefreshToken`, `issueRefreshToken`), neu `PgAdapter.extend` (`oauth-adapter.ts`)

## Dependencies

| Entität | Art | Zweck |
|---|---|---|
| `oidc-provider` 9.16.1 | unverändert | Aussteller; liest `expiresWithSession` und die Zustimmung (`Grant`) |
| `oauth_records` | Daten geändert | Migration 008 löst bestehende Token von der Browser-Sitzung |
| `findAccount`, `providerVerifier` | unverändert | Kontosperre wirkt sofort |
| `deleteAccount` | unverändert | entfernt Zustimmung und Token |
| henemm-infra `docs/restock-runbook.md`, `scripts/deploy-restock.sh` | benutzt | Ausrollen mit Rückweg-Abbild |

## Ursache

1. `expiresWithSession` ist nicht gesetzt. Die Vorgabe der Bibliothek bindet Code, Zugriffs- und Refresh-Token an die Browser-Sitzung (14 Tage);
   das Merkmal steht im Payload und wandert beim Erneuern mit.
2. Die Zustimmung (`Grant`) endet 30 Tage nach dem Verbinden. Erneuern liest sie nur, nichts verlängert sie.

## Lösung

1. **Bindung lösen.** `expiresWithSession: async () => false`.
2. **Zustimmung verlängern.** Vor jeder Ausgabe eines Refresh-Tokens (Code einlösen: `issueRefreshToken`; Erneuern: `rotateRefreshToken`) setzt der
   Dienst die Zustimmung (`ctx.oidc.entities.Grant`) auf 30 Tage ab jetzt: `expires_at` und `payload.exp` gemeinsam, Zeit aus der Uhr des Dienstes.
   Es ist ein reines `UPDATE` auf eine vorhandene, nicht abgelaufene Zeile. `grant.save()` ist verboten: Es würde eine gleichzeitig widerrufene
   Zustimmung neu anlegen. Trifft das `UPDATE` keine Zeile, antwortet der Dienst `invalid_grant`, und das alte Token wird nicht verbraucht.
   Beide Stellen liegen in der Bibliothek nach der Prüfung von Konto, Programm, Ablauf und Wiederverwendung; ein abgewiesener Versuch verlängert nichts.
3. **Bestehende Verbindungen.** Migration 008 entfernt `expiresWithSession` aus dem Payload aller Zeilen der Modelle `AuthorizationCode`,
   `AccessToken` und `RefreshToken`; sonst ändert sie nichts. Ihre Zustimmung (bis 2027-01-11 und 2027-01-12) verlängert die nächste Erneuerung.
4. **Vertrag.** `docs/vertrag/claude-verbindung.md` nennt die geltende Dauer und was die Verbindung beendet.

## Scope

### Affected Files

| Datei | Änderung |
|---|---|
| `server/src/oauth-provider.ts`, `server/src/oauth-adapter.ts` | MODIFY |
| `server/migrations/008_token_ohne_sitzung.sql` | CREATE |
| `server/test/oauth-provider.test.ts` | MODIFY (neue Tests) |
| `server/test/kontosperre.test.ts` | MODIFY (#310-T8 erwartet 007 als letzte Migration) |
| `docs/vertrag/claude-verbindung.md`, `docs/specs/services/claude-dienst-anmeldung.md`, `docs/context/projektwissen.md` | MODIFY |

### Estimated Changes

Dienst-Code rund 40 Zeilen in zwei Dateien plus Migration (rund 8 Zeilen). App-Code: keiner.

## Side-Effects

- Je Erneuerung ein zusätzliches `UPDATE` über den Primärschlüssel.
- Das Ende der Browser-Sitzung beendet keine Verbindung mehr. Verbindet jemand dasselbe Programm neu, bleibt die alte Verbindung bis zu
  30 Tage ohne Nutzung bestehen, statt sofort zu enden.
- Keine neue Umgebungsvariable, Route, Abhängigkeit oder Logzeile. Tür und Kontogrenze bleiben.
- **Rückweg** auf das Abbild `3ca7909` bleibt möglich: Es übergeht Migration 008, umgestellte Token gelten dort weiter. Dort neu angelegte
  Verbindungen tragen die Bindung wieder.

## Test Plan

### Automated Tests (TDD RED)

In `server/test/oauth-provider.test.ts` gegen echtes Postgres und den echten Dienst über HTTP. Die Bibliothek benutzt `Date.now()`; gealtert wird
durch Zurückdatieren der Zeilen (`expires_at`, `payload.exp`, `payload.iat`).

- [ ] #393-T1: GIVEN eine neue Verbindung WHEN die Zeile der Browser-Sitzung fehlt THEN antwortet `/mcp` 200 und die Erneuerung gelingt, auch mehrfach. Heute: 401 und `invalid_grant`.
- [ ] #393-T2: GIVEN eine Verbindung, deren Zustimmung nur noch einen Tag gilt WHEN erneuert wird THEN enden `expires_at` und `payload.exp` der Zustimmung 30 Tage nach jetzt, und eine weitere Erneuerung nach dem alten Ende gelingt. Heute: Ende unverändert.
- [ ] #393-T3: GIVEN eine bestehende Zustimmung mit einem Tag Rest WHEN ein neuer Code dazu eingelöst wird THEN gilt sie wieder 30 Tage.
- [ ] #393-T4: GIVEN 30 Tage ohne Erneuerung WHEN erneuert wird THEN `invalid_grant`, und die Zustimmung bleibt abgelaufen.
- [ ] #393-T5: GIVEN ein gesperrtes Konto, ein gelöschtes Konto, ein widerrufenes und ein schon verbrauchtes Refresh-Token WHEN erneuert wird THEN `invalid_grant`, `/mcp` 401 und keine Verlängerung.
- [ ] #393-T6: GIVEN die Zustimmung verschwindet zwischen Prüfung und Verlängerung WHEN erneuert wird THEN `invalid_grant`, es entsteht keine neue Zustimmung, das alte Token bleibt unverbraucht.
- [ ] #393-T7: GIVEN eine mit 001 bis 007 angelegte Datenbank mit gebundenen Token ohne Sitzungszeile WHEN 008 läuft THEN ist das Merkmal bei allen drei Modellen weg, alles andere unverändert, und Erneuerung und `/mcp` gelingen ohne neues Verbinden.
- [ ] #393-T8: GIVEN eine verbundene App-Sitzung WHEN die App sich abmeldet THEN bleibt die Verbindung bestehen und lässt sich erneuern.

### Nachweis vor und nach dem Ausrollen (Pflicht)

- **Kopie:** Sicherung der echten Datenbank auf dem Server in eine Wegwerf-Datenbank einspielen, 008 anwenden, Sitzungszeilen löschen. Geprüft wird nur
  mit Zahlen und Daten, dass kein Token die Bindung mehr trägt. Keine Kennungen, keine Token ausgeben; die Kopie danach löschen.
- **Live:** Nach dem Ausrollen Bindung bei null Token; nach der nächsten Erneuerung endet die Zustimmung rund 30 Tage später; `/mcp` antwortet der
  bestehenden Verbindung ohne neues Verbinden. Nach dem 2026-12-27 einmal nachlesen, dass beide Verbindungen die Sitzung überlebt haben.

## Acceptance Criteria

- **AC-1:** Given eine verbundene KI / When die Browser-Sitzung abgelaufen ist / Then liest und schreibt sie weiter und erneuert ihren Zugang. Test: #393-T1
- **AC-2:** Given eine genutzte Verbindung / When die KI ihren Zugang erneuert / Then gilt die Verbindung ab diesem Zeitpunkt wieder 30 Tage, beliebig oft. Test: #393-T2, #393-T3
- **AC-3:** Given eine Verbindung ohne Nutzung / When 30 Tage seit der letzten Erneuerung vergangen sind / Then ist sie beendet und muss neu verbunden werden. Test: #393-T4
- **AC-4:** Given Konto gelöscht, Konto gesperrt oder Zugang vom Programm widerrufen / When die KI danach anfragt oder erneuert / Then wird sie sofort abgewiesen, und nichts verlängert oder belebt die Verbindung, auch nicht bei gleichzeitiger Erneuerung. Test: #393-T5, #393-T6
- **AC-5:** Given eine Verbindung aus der Zeit vor der Änderung / When der Dienst auf den neuen Stand geht / Then läuft sie ohne neues Verbinden weiter, auch nach Ende ihrer Browser-Sitzung. Test: #393-T7, Nachweis an der Kopie und live
- **AC-6:** Given ein verbundenes Konto / When sich der Nutzer in der App abmeldet / Then bleibt die Verbindung wie bisher bestehen. Test: #393-T8
- **AC-7:** Given der Vertrag / When #393 ausgeliefert ist / Then nennt er Dauer, Verlängerung und was die Verbindung beendet. Test: Durchsicht, `scripts/test_claude_contract.py`
- **AC-8 (nachgelagert):** Given der Dienst auf dem Server / When vor dem 2026-12-26 ausgerollt wurde / Then trägt kein bestehendes Token mehr die Bindung, und die Verlängerung ist an einer echten Erneuerung abgelesen. Test: Live-Nachweis, im Issue protokolliert

## Alternativen

- **Merkmal beim Lesen weglassen statt Migration:** keine Datenänderung, aber dauerhafter Sondercode in der Ablage. Verworfen.
- **Sehr lange Zustimmung (etwa 10 Jahre) statt Verlängerung:** einfacher, lässt ungenutzte Zustimmungen jahrelang liegen und hilft den zwei bestehenden nicht. Verworfen.
- **Längere Browser-Sitzung:** verlängert nur das Cookie, heilt die Ursache nicht. Verworfen.
- **Fest 30 Tage ab Verbinden:** vom PO verworfen. **Abmelden trennt alles:** vom Leitstand verworfen, widerspricht dem App-Text.

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine (neue); folgt `docs/adr/0001-claude-verbindung.md`.
- **Rationale:** Kippt die Festlegung „Grant 30 Tage fest ab Zustimmung“ aus `claude-dienst-anmeldung.md` (D4, #284). Neu bewerten, falls die
  Bibliothek eine gleitende Zustimmung selbst anbietet oder der PO eine Höchstdauer will.

## Offene Grenzen

- Ein gestohlenes Refresh-Token lebt mit der Nutzung weiter; Schutz bleibt die Rotation mit Erkennung der Wiederverwendung.
- Eine Höchstdauer gibt es nicht. Eine einzelne Verbindung kann der Nutzer nicht in Restock beenden, nur im Programm oder durch Konto löschen.
- Ob das Programm beim Trennen widerruft, liegt bei ihm; sonst endet die Verbindung nach 30 Tagen ohne Nutzung.
- Erneuert das alte Abbild während des Wechsels noch ein Token nach der Migration, trägt es die Bindung wieder; deshalb nach dem Wechsel zählen und bei
  Bedarf den Befehl aus 008 wiederholen.
- Widerruft das Programm genau zwischen Verlängerung und Ausgabe der neuen Token, kann ein Zugriffs-Token noch höchstens 1 h gelten; die
  Verbindung lebt nicht wieder auf. Das Fenster bestand schon vorher (Befund F001 der Prüfung).
- Healthy Habits und Loose Ends haben denselben Code; je ein eigenes Issue, nicht Teil dieser Änderung.

## Definition of Done

- [ ] Alle Dienst-Tests grün (Mac und CI), Typprüfung grün, Strukturtests grün
- [ ] Nachweis an der Kopie, dann ausgerollt mit Rückweg-Abbild und live belegt vor dem 2026-12-26
- [ ] Issues für Healthy Habits und Loose Ends angelegt
- [ ] Nachlesen nach dem 2026-12-27 vermerkt

## Changelog

- 2026-12-15: angelegt (#393)
- 2026-12-15: AC-8 als nachgelagert gekennzeichnet (Inhalt unverändert, erst nach dem Ausrollen belegbar); Restfenster beim Widerruf genannt.
  Befund an der Kopie: Die Vorgabe der Bibliothek bindet nur Token ohne `offline_access`. Von den zwei bestehenden Verbindungen ist deshalb
  eine gebunden (Ende 2026-12-27), die andere wäre mit ihrer Zustimmung am 2027-01-11 abgelaufen. Die Lösung deckt beide ab.
