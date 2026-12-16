---
entity_id: claude-dienst-geraete-aufraeumen
type: bugfix
created: 2026-12-16
updated: 2026-12-16
status: draft
workflow: fix-389-geraetezeilen-aufraeumen
tags: [claude-verbindung, dienst, geraete, weckruf, aufraeumen, issue-389, epic-279]
---

# Claude-Dienst: Gerätezeilen ohne gültige Sitzung aufräumen (Issue #389)

## Approval

- [ ] Approved

Kein Entwurf nötig: nichts Sichtbares ändert sich, kein App-Code. Quelle der Festlegungen: `docs/context/fix-389-geraetezeilen-aufraeumen.md`
und die Vorgaben des Leitstands (Epic #279). Nichts wird auf Hennings Geräten geprüft. #388 läuft parallel in der App und wird nicht berührt.

## Purpose

Der Dienst speichert je Gerät eine Weckadresse (`device_tokens`). Nach Zeit räumt bisher nichts auf: Meldet sich ein Gerät offline ab und kommt erst
nach über 90 Tagen wieder, oder wird die App nach dem Abmelden gelöscht, bleibt die Zeile unbegrenzt liegen. Künftig entfernt der Dienst täglich
Gerätezeilen, deren Konto keine gültige Sitzung mehr hat, und Zeilen, die sich seit 90 Tagen nicht gemeldet haben. Andere Daten bleiben unberührt.

## Source

- **File:** `server/src/devices.ts`, `server/src/main.ts`
- **Identifier:** neu `dropStaleDevices(pool)`; `StartOptions`, `start`, `shutdown`

## Dependencies

| Entität | Art | Zweck |
|---|---|---|
| `SESSION_IDLE_DAYS` (`accounts.ts`) | unverändert | einzige Quelle der Frist (90 Tage), keine zweite Zahl |
| `sessions`, `device_tokens` | Daten | `sessions.last_used_at` bestimmt die Gültigkeit; gelöscht wird nur in `device_tokens` |
| `putDevice` (`devices.ts`) | unverändert | setzt `updated_at = now()` bei jeder Meldung; Lebenszeichen und Wettlauf-Partner |
| `migrateWithRetry`, `shutdown`, `AbortController stop` (`main.ts`) | benutzt | Start nach der Migration, Ende des Takts |
| Postgres-Uhr | benutzt | gleiche Zeitquelle wie `resolveSession` |
| henemm-infra `docs/restock-runbook.md`, `scripts/deploy-restock.sh` | benutzt | Ausrollen mit Rückweg-Abbild |

## Ursache

1. Eine Gerätezeile verschwindet nur durch Abmelden mit gültiger Sitzung und `X-Device`, Kontolöschung, APNs-Ungültigkeit, Verdrängung über
   10 Geräte oder Neuregistrierung desselben Tokens. `logout` kennt bei abgelaufener Sitzung das Konto nicht mehr und lässt die Zeile stehen.
2. `sessions` und `device_tokens` hängen nur über das Konto zusammen; welche Sitzung zu welchem Gerät gehört, ist nicht gespeichert. Die Regel
   „Konto ohne gültige Sitzung“ allein ließe die Zeile eines alten Geräts stehen, solange ein zweites Gerät desselben Kontos aktiv ist.
3. Der Dienst kennt bisher keinen Zeitgeber.

## Lösung

1. **Regel.** `dropStaleDevices(pool): Promise<number>` setzt genau ein `DELETE` ab und liefert die Anzahl. Weg ist eine Zeile, wenn
   (a) ihr Konto keine Sitzung mit `last_used_at` innerhalb `SESSION_IDLE_DAYS` hat **und** `updated_at` älter als 1 Stunde ist, oder
   (b) `updated_at` älter als `SESSION_IDLE_DAYS` ist. Zeit: Datenbankuhr wie `resolveSession`. Die App meldet ihr Gerät bei jedem Start mit
   Anmeldung neu, `updated_at` ist also ein brauchbares Lebenszeichen; `last_woken_at` ist keines (es hält fest, was der Dienst gesendet hat).
2. **Wettlauf.** Eine Neuanmeldung mit Registrierung während des Laufs darf ihre frische Zeile nicht verlieren. Postgres prüft nach dem Warten auf
   die Zeilensperre die Zeile neu, die Unterabfrage auf `sessions` aber mit altem Stand; deshalb gilt (a) nur für Zeilen über einer Stunde.
3. **Takt.** Nach gelungener Migration läuft ein Lauf sofort, danach alle 24 Stunden. Der erste Lauf verzögert `ready` nicht und kann es nicht
   scheitern lassen. Neues optionales Feld in `StartOptions` (Vorgabe 24 h) nur, damit Tests den Takt verkürzen; keine Umgebungsvariable.
4. **Fehler und Log.** Ein Fehler wird mit festem Text geloggt und beendet weder Takt noch Dienst. Je gelungenem Lauf eine Logzeile nur mit der
   Anzahl (auch 0, dient als Live-Nachweis); keine Kennung, kein Token.
5. **Ende.** Der vorhandene `AbortController stop` beendet den Takt. Nach `close()` läuft kein Lauf mehr und es entsteht keine Fehlerzeile.
6. **Unverändert.** Logout, Routen, Migrationen, Abhängigkeiten.
7. **Doku.** Vertrag `docs/vertrag/claude-verbindung.md`: Abschnitt „Gerät entfernen“ („nur über Abmelden“ stimmt nicht mehr) und „Speichern“;
   `docs/context/projektwissen.md` ein Absatz.

## Scope

### Affected Files

| Datei | Änderung |
|---|---|
| `server/src/devices.ts`, `server/src/main.ts` | MODIFY |
| `server/test/devices.test.ts`, `server/test/main.test.ts` | MODIFY (neue Tests) |
| `docs/vertrag/claude-verbindung.md`, `docs/context/projektwissen.md` | MODIFY |

### Estimated Changes

Dienst-Code rund 35 Zeilen in zwei Dateien. Keine Migration. App-Code: keiner. `docs/specs/services/claude-abmelden-nachholen.md` bleibt unberührt.

## Side-Effects

- Täglich ein `DELETE` auf eine kleine Tabelle; mehrfaches Laufen (mehrere Dienste) ist idempotent und schadet nicht.
- Der Dienst löscht künftig eher als bisher zugesagt, nie später. Eine zu Unrecht entfernte Zeile entsteht beim nächsten App-Start von selbst neu.
- Keine neue Umgebungsvariable (`testmodus.test.ts` hält die Liste fest), Route, Abhängigkeit oder Migration. Tür und Kontogrenze unverändert.
- **Rückweg** auf das Abbild `restock-server:5dafb87` ist ohne Einschränkung möglich, da es keine Migration gibt.

## Test Plan

### Automated Tests (TDD RED)

`server/test/devices.test.ts` und `server/test/main.test.ts` gegen echtes Postgres; gealtert wird durch Zurückdatieren der Zeilen
(`updated_at`, `sessions.last_used_at`).

- [ ] #389-T1: GIVEN ein Konto, dessen letzte Sitzung abgelaufen ist, und eine Gerätezeile älter als 1 h WHEN der Lauf läuft THEN ist die Zeile weg; ebenso bei einem Konto ganz ohne Sitzung. Heute: Zeile bleibt, `dropStaleDevices` fehlt.
- [ ] #389-T2: GIVEN ein Konto mit gültiger Sitzung und kürzlich gemeldetem Gerät, daneben abgelaufene Sitzungen WHEN der Lauf läuft THEN bleibt die Zeile.
- [ ] #389-T3: GIVEN eine gültige Sitzung und ein zweites Gerät seit über 90 Tagen nicht gemeldet WHEN der Lauf läuft THEN ist nur dieses weg; ein Gerät knapp unter 90 Tagen bleibt. Heute: beide bleiben.
- [ ] #389-T4: GIVEN eine Zeile unter 1 h ohne gültige Sitzung WHEN der Lauf läuft THEN bleibt sie. GIVEN `putDevice` in offener Transaktion bzw. unter Zeilensperre, während der Lauf wartet WHEN die Transaktion endet THEN steht die neu gemeldete Zeile noch.
- [ ] #389-T5: GIVEN Konten, Sitzungen, Aufträge, Abschrift und `oauth_records` WHEN der Lauf läuft THEN ändert sich nur `device_tokens`, und ein zweiter Lauf liefert 0.
- [ ] #389-T6: GIVEN ein entferntes Gerät WHEN es sich per `POST /app/device` neu meldet THEN steht es wieder da.
- [ ] #389-T7: GIVEN der Dienst mit kurzem Takt und einer abgelaufenen Zeile WHEN er startet THEN ist sie nach dem Start weg und eine später gealterte im Takt ebenfalls; die Logzeile enthält nur die Anzahl, keine Kennung und kein Token. Heute: nichts läuft.
- [ ] #389-T8: GIVEN ein Lauf scheitert (Datenbankfehler) WHEN der Dienst weiterläuft THEN antwortet `/health` 200, der nächste Lauf räumt, und der Fehler steht mit festem Text im Log. GIVEN `close()` WHEN weitere Takte vergehen THEN läuft kein Lauf mehr und keine Fehlerzeile entsteht.

## Acceptance Criteria

- **AC-1:** Given ein Konto, dessen letzte Sitzung abgelaufen ist, oder ein Konto ganz ohne Sitzung / When die Gerätezeile älter als eine Stunde ist und der Lauf kommt / Then ist die Weckadresse gelöscht. Test: #389-T1
- **AC-2:** Given ein Konto mit gültiger Sitzung und kürzlich gemeldetem Gerät / When der Lauf kommt, auch wenn daneben abgelaufene Sitzungen liegen / Then bleibt die Weckadresse. Test: #389-T2
- **AC-3:** Given ein Gerät, das sich seit über 90 Tagen nicht gemeldet hat, bei sonst aktivem Konto / When der Lauf kommt / Then wird nur dieses entfernt; ein Gerät knapp unter 90 Tagen bleibt. Test: #389-T3
- **AC-4:** Given eine Neuanmeldung mit Geräteregistrierung während des Laufs / When der Lauf gleichzeitig läuft / Then geht die frische Zeile nicht verloren. Test: #389-T4
- **AC-5:** Given der Lauf / When er fertig ist / Then hat sich nur `device_tokens` geändert, und ein zweiter Lauf entfernt nichts. Test: #389-T5
- **AC-6:** Given ein entferntes Gerät / When die App es beim nächsten Start neu meldet / Then steht es wieder da. Test: #389-T6
- **AC-7:** Given der Dienst / When er gestartet ist und danach im Takt / Then räumt er, ohne `ready` zu verzögern, und loggt je Lauf nur die Anzahl. Test: #389-T7
- **AC-8:** Given ein gescheiterter Lauf / When der Dienst weiterläuft / Then bleibt er erreichbar, der nächste Lauf räumt, und nach dem Beenden läuft keiner mehr. Test: #389-T8
- **AC-9:** Given der Vertrag / When #389 ausgeliefert ist / Then nennt er die zusätzlichen Löschgründe und den täglichen Lauf. Test: Durchsicht, `scripts/test_claude_contract.py`
- **AC-10 (nachgelagert):** Given der Dienst auf dem Server / When ausgerollt wurde / Then ist die Logzeile des ersten Laufs gelesen, die Gerätezeile des aktiven Kontos steht noch, und Claude- und ChatGPT-Verbindung antworten. Test: Live-Nachweis, im Issue protokolliert

## Alternativen

- **B, beim Schreiben aufräumen (Muster `cleanup` in `oauth-adapter.ts`):** ein ungenutzter Dienst räumt nie, gerade der Fall ohne Zugriffe ist der Anlass. Verworfen.
- **C, Cronjob auf dem Server:** Skript, Cron und Heartbeat in einem anderen Repo, nur von Hand testbar. Verworfen; bliebe Rückfall, falls der Dienst je mehrfach liefe.
- **Nur Regel (a):** lässt die Zeile eines alten Geräts liegen, solange ein zweites Gerät desselben Kontos aktiv ist. Verworfen.
- **Sitzung am Gerät speichern:** wäre genau, braucht aber eine Migration und ändert den Vertrag. Verworfen.

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine (neue); folgt `docs/adr/0001-claude-verbindung.md`.
- **Rationale:** Keine frühere Festlegung wird gekippt; der Dienst bekommt nur einen Aufräumlauf für eine wiederherstellbare Weckadresse.

## Offene Grenzen

- Die Löschung kommt bis zu 90 Tage plus einen Tag nach der letzten Nutzung, nicht sofort.
- Bei einem Konto mit weiterem aktivem Gerät zählt die letzte Meldung des alten Geräts (Regel b).
- Ein Gerät, dessen App über 90 Tage ohne Neustart läuft, verliert den Weckruf bis zum nächsten Start; Aufträge kommen beim Öffnen trotzdem.
- Abgelaufene Sitzungszeilen selbst bleiben liegen.
- Die Datenschutzerklärung nennt den zusätzlichen, früheren Löschgrund nicht; das entscheidet der Leitstand getrennt, es ist App-Text.
- Sicherungen halten gelöschte Zeilen bis zu 30 Tage.

## Definition of Done

- [ ] Alle Dienst-Tests grün (Mac und CI), Typprüfung grün, Strukturtests grün, `scripts/test_claude_contract.py` grün
- [ ] Alle CI-Jobs sichtbar grün vor dem Merge
- [ ] Ausgerollt mit Rückweg-Abbild `restock-server:5dafb87`, Claude- und ChatGPT-Verbindung live geprüft, Logzeile des ersten Laufs gelesen
- [ ] Vertrag und `projektwissen.md` aktualisiert; Phasen und ABSCHLUSS an den Leitstand gemeldet, Worktree weggeräumt

## Changelog

- 2026-12-16: angelegt (#389)
