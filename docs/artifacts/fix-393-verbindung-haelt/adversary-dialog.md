# Adversary Dialog — fix-393-verbindung-haelt
Spec: docs/specs/services/claude-dienst-verbindungsdauer.md
Datum: 2026-12-15 13:27

## Checkliste
- [x] **AC-1:** Given eine verbundene KI / When die Browser-Sitzung abgelaufen ist / Then liest und schreibt sie weiter und erneuert ihren Zugang. Test: #393-T1
- [x] **AC-2:** Given eine genutzte Verbindung / When die KI ihren Zugang erneuert / Then gilt die Verbindung ab diesem Zeitpunkt wieder 30 Tage, beliebig oft. Test: #393-T2, #393-T3
- [x] **AC-3:** Given eine Verbindung ohne Nutzung / When 30 Tage seit der letzten Erneuerung vergangen sind / Then ist sie beendet und muss neu verbunden werden. Test: #393-T4
- [x] **AC-4:** Given Konto gelöscht, Konto gesperrt oder Zugang vom Programm widerrufen / When die KI danach anfragt oder erneuert / Then wird sie sofort abgewiesen, und nichts verlängert oder belebt die Verbindung, auch nicht bei gleichzeitiger Erneuerung. Test: #393-T5, #393-T6
- [x] **AC-5:** Given eine Verbindung aus der Zeit vor der Änderung / When der Dienst auf den neuen Stand geht / Then läuft sie ohne neues Verbinden weiter, auch nach Ende ihrer Browser-Sitzung. Test: #393-T7, Nachweis an der Kopie und live
- [x] **AC-6:** Given ein verbundenes Konto / When sich der Nutzer in der App abmeldet / Then bleibt die Verbindung wie bisher bestehen. Test: #393-T8
- [x] **AC-7:** Given der Vertrag / When #393 ausgeliefert ist / Then nennt er Dauer, Verlängerung und was die Verbindung beendet. Test: Durchsicht, `scripts/test_claude_contract.py`
- [ ] **AC-8 (nachgelagert):** Given der Dienst auf dem Server / When vor dem 2026-12-26 ausgerollt wurde / Then trägt kein bestehendes Token mehr die Bindung, und die Verlängerung ist an einer echten Erneuerung abgelesen. Test: Live-Nachweis, im Issue protokolliert — NACHGELAGERT

Offen bis nach dem Ausrollen, nicht vorab beweisbar: AC-8 und der Live-Teil von AC-5.

## Dialog

### Runde 1
**Adversary:** Beweise verlangt für: Bindung bei allen Token gelöst; Verlängerung erst nach allen Prüfungen und vor dem Verbrauchen; Verlängerung auch beim Code; nie `grant.save()`; Migration ändert nur das Merkmal; T6 trifft einen früheren Zeitpunkt als den gemeldeten Wettlauf.
**Implementierer:**
- AC-1: `expiresWithSession` ist false, T1 grün (Sitzungszeilen gelöscht, `/mcp` 200, dreimal erneuert).
Code reference: server/src/oauth-provider.ts:113
- AC-2: T2 und T3 grün; `expires_at` und `payload.exp` kommen aus demselben Parameter.
Code reference: server/src/oauth-provider.ts:115
Code reference: server/src/oauth-adapter.ts:85
- AC-3: T4 grün, eine abgelaufene Zustimmung trifft das UPDATE nicht.
Code reference: server/src/oauth-adapter.ts:85
- AC-4: T5 und T6 grün; die Bibliothek fragt erst nach Programm, Ablauf, Zustimmung, Konto und Wiederverwendung.
Code reference: server/src/oauth-provider.ts:89
- AC-5: T7 grün; Kopie der echten Daten: vorher 3 gebundene Token, nachher 0, sonst 0 geänderte Zeilen, 2 nutzbare Refresh-Token ohne Sitzungszeile (`nachweis-kopie.txt`).
Code reference: server/migrations/008_token_ohne_sitzung.sql:5
- AC-6: T8 grün. AC-7: Abschnitt „Dauer der Verbindung“ im Vertrag, `scripts/test_claude_contract.py` 8 OK.

### Runde 2
**Adversary:** Eigene Wegwerf-Proben gegen echtes Postgres (danach gelöscht): Widerruf genau nach `extend`; fünf gleichzeitige Erneuerungen; Wiederverwendung bei einem Tag Rest; Migration mehrfach.
**Implementierer:**
- Widerruf nach `extend`, alles gelöscht: 500, danach keine Zustimmung und kein Token. Nur die Zustimmung gelöscht: 200, das Zugriffs-Token gilt höchstens 1 h, die nächste Erneuerung ergibt `invalid_grant`, 0 Zustimmungen. Nichts lebt wieder auf; das Fenster bestand schon vor #393.
- Fünf gleichzeitige Erneuerungen: einmal 200, viermal `invalid_grant`, danach widerrufen (Wiederverwendungsschutz der Bibliothek).
- Wiederverwendung: `invalid_grant`, Zustimmung weg, keine Verlängerung; neu verbinden geht.
- Zweiter und dritter Migrationslauf: ohne Wirkung.

## Befunde

Finding:
  ID: F001
  Severity: LOW
  Category: edge_case
Code reference: server/src/oauth-provider.ts:115
  Description: Vorbestehend. Widerruf zwischen `extend` und Speichern ergibt 500 oder ein höchstens 1 h gültiges Zugriffs-Token; nichts lebt wieder auf.
  Remediation: Keine nötig, als offene Grenze in der Spec genannt.

Finding:
  ID: F002
  Severity: LOW
  Category: edge_case
Code reference: server/src/oauth-provider.ts:119
  Description: Vorbestehend. Fehlt beim Code-Einlösen die Zustimmung, bleibt ein nie ausgeliefertes Zugriffs-Token bis zu 1 h liegen.
  Remediation: Keine nötig.

## Herkunft der Vorbedingungen

Kein Sprachprofil eingestellt. Neu geschrieben werden nur `expires_at` und `payload.exp` der Zustimmung, allein in `PgAdapter.extend`, auf den Wegen Code einlösen und Erneuern; belegt durch T2, T3, T4, T6.

## Verdict

VERDICT: VERIFIED

## Geprüfte Dateien

- sha256:49cdb511a2aec854cdcbdba7a37b5fc18e89f4c1a54ed7e04cf2b9dedecf1cf4  server/migrations/008_token_ohne_sitzung.sql
- sha256:0bf434bbe0c06e282ad12e22b5ef8005fd0c1e71c9f59094e6c1d0e7b23ebcb6  server/src/oauth-adapter.ts
- sha256:aa93e9b6a402ca3dc91a1b40cb866a7847a8574115ca974b8547d7bfe65867fa  server/src/oauth-provider.ts

## Prüfbasis

- base: 3ca79093766c390f9dcec71424ce574c40da932c
- blob:bced167bb542f24c652b9124566c06d2a2ec87ac  server/migrations/008_token_ohne_sitzung.sql
- blob:cb0f5fc394259f9cf24274d88c638f445b131dc5  server/src/oauth-adapter.ts
- blob:de17f6386c39cb8fbd9eb57695dfe13642020f65  server/src/oauth-provider.ts
- fp:958b5c5154d3fdf412e24008f7d5c428f227596707d35bab6877d21c77b58bc4  server/migrations/008_token_ohne_sitzung.sql
- fp:812504fff99ed6445d63c4ff4123e430c1eb46a5b094f146f104514c67a7d4c0  server/src/oauth-adapter.ts
- fp:243057523ac863325c434a3ab88dad52e4d7b67af715cee4278b1a0958537de2  server/src/oauth-provider.ts
