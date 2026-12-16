# Adversary Dialog — fix-389-geraetezeilen-aufraeumen
Spec: docs/specs/services/claude-dienst-geraete-aufraeumen.md
Datum: 2026-12-16 10:23

## Checkliste
- [x] **AC-1:** Given ein Konto, dessen letzte Sitzung abgelaufen ist, oder ein Konto ganz ohne Sitzung / When die Gerätezeile älter als eine Stunde ist und der Lauf kommt / Then ist die Weckadresse gelöscht. Test: #389-T1
- [x] **AC-2:** Given ein Konto mit gültiger Sitzung und kürzlich gemeldetem Gerät / When der Lauf kommt, auch wenn daneben abgelaufene Sitzungen liegen / Then bleibt die Weckadresse. Test: #389-T2
- [x] **AC-3:** Given ein Gerät, das sich seit über 90 Tagen nicht gemeldet hat, bei sonst aktivem Konto / When der Lauf kommt / Then wird nur dieses entfernt; ein Gerät knapp unter 90 Tagen bleibt. Test: #389-T3
- [x] **AC-4:** Given eine Neuanmeldung mit Geräteregistrierung während des Laufs / When der Lauf gleichzeitig läuft / Then geht die frische Zeile nicht verloren. Test: #389-T4
- [x] **AC-5:** Given der Lauf / When er fertig ist / Then hat sich nur `device_tokens` geändert, und ein zweiter Lauf entfernt nichts. Test: #389-T5
- [x] **AC-6:** Given ein entferntes Gerät / When die App es beim nächsten Start neu meldet / Then steht es wieder da. Test: #389-T6
- [x] **AC-7:** Given der Dienst / When er gestartet ist und danach im Takt / Then räumt er, ohne `ready` zu verzögern, und loggt je Lauf nur die Anzahl. Test: #389-T7
- [x] **AC-8:** Given ein gescheiterter Lauf / When der Dienst weiterläuft / Then bleibt er erreichbar, der nächste Lauf räumt, und nach dem Beenden läuft keiner mehr. Test: #389-T8
- [x] **AC-9:** Given der Vertrag / When #389 ausgeliefert ist / Then nennt er die zusätzlichen Löschgründe und den täglichen Lauf. Test: Durchsicht, `scripts/test_claude_contract.py`
- [ ] **AC-10 (nachgelagert):** Given der Dienst auf dem Server / When ausgerollt wurde / Then ist die Logzeile des ersten Laufs gelesen, die Gerätezeile des aktiven Kontos steht noch, und Claude- und ChatGPT-Verbindung antworten. Test: Live-Nachweis, im Issue protokolliert — NACHGELAGERT

## Dialog

Risiko hoch, zwei Runden. Prüfer: eigener Teilagent (implementation-validator). Vom Prüfer ausgeführt: `server/scripts/test-local.sh`,
`scripts/test_claude_contract.py`, Mutationsproben in einer Kopie. Nur gelesen: Spec, Diff, Migrationen 001/004, `resolveSession`.
Die Antworten „Implementierer“ stammen vom Orchestrator nach Durchsicht von Diff, Tests und Testausgaben.

### Runde 1

**Adversary:** Beweis je Punkt, und zwar ein Test, der bei falscher Regel rot wird. AC-1 bis AC-6: ein `DELETE` in `dropStaleDevices`,
Frist aus `SESSION_IDLE_DAYS`, dieselbe Bedingung und Datenbankuhr wie `resolveSession`. AC-7: Start im `then`-Zweig nach der Migration, nicht
abgewartet. AC-8: Fehler gefangen, fester Text, nach Abbruch keine Zeile. Ausgeführt: Typprüfung grün, 514 Tests, 514 bestanden,
0 gescheitert, 0 übersprungen; Vertragstest 8 OK.

**Implementierer:** Zuordnung: T1 bis T6 in `server/test/devices.test.ts`, T7 und T8 in `server/test/main.test.ts`, alle gegen echtes
Postgres mit zurückdatierten Zeilen. Vor der Umsetzung waren 11 davon rot (`test-red-output.txt`). AC-9: Vertragsabschnitte „Speichern“ und
„Gerät entfernen“ durchgesehen, beide Löschgründe, Stundenfrist und täglicher Lauf stehen dort. Drei Logprüfungen (`oauth-interaction`,
`oauth-provider`, `oauth-return`) kennen jetzt genau die neuen Ereignisse; sie stehen nicht in der Dateitabelle der Spec.

### Runde 2

**Adversary:** Gegenproben durch gezielte Veränderung des Codes (Kopie, Basislauf 27 von 27 grün):

- M1 Stundenfrist entfernt: beide T4-Tests rot.
- M2 `<=` zu `<` bei 90 Tagen: überlebt; Unterschied nur bei Gleichheit auf die Mikrosekunde (LOW).
- M3 Frist der Sitzung entfernt: T1 und T5 rot.
- M4 Regel (b) entfernt: T3 und T6 rot.
- M5 Regel (a) entfernt: T1, T2, T5, T7, T8 rot.
- N1 `await sweeping` im Herunterfahren entfernt: überlebt, 13 von 13 grün (LOW).
- N2 Fehlerzeile auch nach Abbruch: T8 „bricht die Verbindung … ab“ rot.

Offen: `close()` vor `ready` nur gelesen, nicht ausgeführt; ein Hook lehnte die Probe ab (LOW).

**Implementierer:** N1: `pool.end()` wartet selbst auf die laufende Abfrage, die Zeile ist eine zweite Sicherung und legt die Reihenfolge
fest; sie bleibt. `close()` vor `ready`: `stop` ist dann schon abgebrochen, `while (!signal.aborted)` lässt keinen Lauf beginnen; kein eigener
Test, hier ausdrücklich als nur gelesen vermerkt. M2: kein Handlungsbedarf.

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`)

## Verdict

VERDICT: VERIFIED

514 bestanden, 0 gescheitert, 0 übersprungen. AC-1 bis AC-9 bewiesen, AC-10 nachgelagert und offen. Keine Befunde über LOW.

Confirmation:
  AC: AC-1, AC-2, AC-3, AC-4, AC-5, AC-6
  Code reference: server/src/devices.ts:86
  Evidence: Ein DELETE mit Regel (a) und (b); Mutationen M1, M3, M4, M5 färben die zugehörigen Tests rot.
  Status: CONFIRMED

Confirmation:
  AC: AC-7, AC-8
  Code reference: server/src/main.ts:89
  Evidence: sweepDevices fängt Fehler, loggt festen Text, endet mit dem Signal; Start ohne await; Mutation N2 färbt T8 rot.
  Status: CONFIRMED

Confirmation:
  AC: AC-9
  Code reference: server/src/main.ts:54
  Evidence: docs/vertrag/claude-verbindung.md nennt Löschgründe und täglichen Lauf (Durchsicht), test_claude_contract.py 8 OK; sweepMs ohne Umgebungsvariable.
  Status: CONFIRMED

## Geprüfte Dateien

- sha256:bfbfaa55a0c37889368597b284ac3391a9e0496710161bd32dafd6e262f20b6a  server/src/devices.ts
- sha256:f1b4d94314fcf72214b233ce865b5ee3d88bcfb847d4409d175cba822c67c625  server/src/main.ts

## Prüfbasis

- base: 2027f1d80a25c9667a95be43876e42c733ecfb23
- blob:170b041e9044abdc096a51f57f293b04a0b6c10f  server/src/devices.ts
- blob:730a264557d61efb5c46f67c6067c29823417d67  server/src/main.ts
- fp:c29419bc0be5eb88acbfc4479cef72f56ca6e303b48143f703a3c5db54f70a60  server/src/devices.ts
- fp:90699b1cf38c9d04f6bbde276ee7ab8cc202c248f8d07a6e48b768954b3f9d07  server/src/main.ts
