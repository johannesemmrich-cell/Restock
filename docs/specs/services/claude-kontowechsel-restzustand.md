---
entity_id: claude-kontowechsel-restzustand
type: bugfix
created: 2026-12-10
updated: 2026-12-16
status: draft
version: "1.0"
workflow: fix-347-loeschen-restzustand
tags: [bugfix, claude-verbindung, konto, ledger, issue-347, epic-279]
---

# Claude-Verbindung: Liste „von Claude angelegt“ gehört zu einem Konto (Issue #347)

## Approval

- [ ] Approved

Nichts Sichtbares ändert sich (kein Screen, keine Zeile, kein Text), deshalb keine Entwurfsvorschau und keine neue UI-Testklasse.
Analyse: `docs/context/fix-347-loeschen-restzustand.md`.

## GitHub Issue

- **Issue:** #347 (Epic #279), Art: Bugfix, Schwere niedrig.

## Purpose

Claude darf nur Artikel zurückziehen, die Claude über **dasselbe** Konto angelegt hat. Heute bleibt die lokale Liste dieser Artikel nach
„Konto löschen“ und nach der Anmeldung mit einer anderen Apple-ID liegen, und Claude des neuen Kontos darf die alten Einträge löschen.

## Source

- **File:** `SmartCart/Claude/OrderExecutor.swift` · **Identifier:** `struct OrderLedger`
- **File:** `SmartCart/Claude/AccountState.swift` · **Identifier:** `completeSignIn`, `deleteAccount`

Ursache: `AccountState` kennt `OrderLedger` nicht, `signOut` und `deleteAccount` leeren nur die Sitzungsablage, und `withdraw_item` prüft
allein `ledger.addedItems().contains(item.id)`.

## Dependencies

| Entität | Art | Zweck |
|---|---|---|
| `OrderLedger` | erweitert | Kontomerkmal, „Konto übernehmen“, „alles leeren“ |
| `AccountState` | geändert | ruft beides an genau zwei Stellen |
| `ClaudeService.account` | geändert | setzt das echte Ledger ein |
| Apples Identitätstoken (JWT, Feld `sub`) | nutzt | stabile Nutzerkennung je Entwicklerteam |
| `OrderExecutor` (`withdraw_item`), `TranscriptSender` (`addedByClaude`) | nutzen unverändert | lesen dieselbe Liste |
| Vertrag `docs/vertrag/claude-verbindung.md`, „Absender“ | ergänzt | hält die Regel fest |

## Lösung

| Ereignis | Liste „von Claude angelegt“ | Zeilen- und Ergebnis-Ledger | Kontomerkmal |
|---|---|---|---|
| Konto gelöscht (Dienst bestätigt) | leer | leer | weg |
| Löschen gescheitert (Netz, 5xx, Abbruch) | bleibt | bleibt | bleibt |
| Abmelden | bleibt | bleibt | bleibt |
| Sitzung beim Dienst unbekannt (401) | bleibt | bleibt | bleibt |
| Anmeldung, dieselbe Apple-ID | bleibt | bleibt | bleibt |
| Anmeldung, andere Apple-ID | leer | bleibt | neues Konto |
| Anmeldung, bisher kein Merkmal (Altbestand) | leer | bleibt | neues Konto |
| Anmeldung, Token ohne lesbares `sub` | leer | bleibt | weg |
| Anmeldung zugesagt, Speichern der Sitzung gescheitert, anderes Konto | leer | bleibt | weg |
| Anmeldung gescheitert (Dienst lehnt ab oder nicht erreichbar) | bleibt | bleibt | bleibt |

- **Kontomerkmal:** SHA-256 (Kleinbuchstaben-Hex) von `sub`, App-Gruppe, Schlüssel `claudeAddedItemsOwner`. Nie die Kennung selbst; weder
  `sub` noch Merkmal stehen je in einer Protokollzeile, und beides verlässt das Gerät über diesen Weg nicht.
- **Reihenfolge bei der Anmeldung:** Nach der Zusage des Dienstes und vor dem Speichern der Sitzung werden Liste und altes Merkmal entfernt. So
  sieht kein Auftrag und keine Abschrift des neuen Kontos die alte Liste. Das Merkmal des neuen Kontos folgt erst nach geglücktem Speichern,
  vor `signedIn` (#397, `claude-anmeldung-speichern.md`). Scheitert das Speichern, bleiben Liste und Merkmal weg: Das Konto gilt als
  unbekannt, und die nächste Anmeldung leert die Liste. Bei derselben Apple-ID bleibt in jedem Fall alles stehen.
- **Ledger beim Wechsel behalten:** ein ausgeführter, noch nicht gemeldeter Auftrag käme sonst nach erneuter Anmeldung ein zweites Mal zur
  Wirkung. Auftragskennungen sind eindeutig, ein fremdes Konto trifft sie nie.
- **Ledger beim Löschen leeren:** der Dienst hat alle Aufträge des Kontos gelöscht, keiner kommt mehr wieder.
- **Einsetzbar:** `AccountState` nimmt das Ledger als optionalen Parameter (Vorgabe `nil`), damit kein Test die echte App-Gruppe leert;
  `ClaudeService.account` setzt `OrderLedger()` ein, auch auf dem Debug-Weg.

### Vertrag (Absatz nach dem ersten Absatz von „Absender“, wörtlich)

„Die Liste gehört zu dem Konto, über das die Artikel kamen. Wird das Konto gelöscht, leert die App die Liste samt Zeilen- und
Ergebnis-Ledger. Abmelden und eine abgelaufene Sitzung ändern nichts. Meldet sich danach eine andere Apple-ID an, leert die App die Liste,
bevor die neue Sitzung gilt; die Artikel bleiben, gelten aber als Einträge des Nutzers, und Claude kann sie nicht mehr zurückziehen. Ist das
vorige Konto nicht bekannt, gilt es als ein anderes.“

### Alternativen (verworfen)

- Auch beim Abmelden leeren: einfacher, aber nach erneutem Anmelden mit derselben Apple-ID könnte Claude eigene Einträge nie mehr zurückziehen.
- Liste je Konto führen: mehr dauerhafter Zustand für den seltenen Weg A→B→A.
- Kontokennung vom Dienst liefern: Änderung an Vertrag und Dienst ohne zusätzlichen Nutzen.

## Scope

### Affected Files

| Datei | Änderung | Beschreibung |
|---|---|---|
| `SmartCart/Claude/OrderExecutor.swift` | MODIFY | `OrderLedger`: Merkmal, zwei Funktionen |
| `SmartCart/Claude/AccountState.swift` | MODIFY | optionales Ledger, zwei Aufrufe |
| `SmartCart/Claude/AccountWiring.swift` | MODIFY | echtes Ledger einsetzen (einsetzbar für Tests) |
| `RestockTests/AccountStateTests.swift`, `AccountWiringTests.swift`, `OrderExecutorItemsTests.swift` | MODIFY | Tests unten |
| `RestockTests/TranscriptResignInLiveTests.swift`, `scripts/run-claude-resignin-live.sh` | MODIFY | Durchlauf prüft zusätzlich die Liste |
| `scripts/run-claude-settings-walkthrough.sh` | MODIFY | Liste vor und nach „Konto löschen“ bzw. „Abmelden“ über die Oberfläche |
| `scripts/test_claude_folder_targets.py` | MODIFY | Vertragswortlaut, Zeilengrenze |
| `docs/vertrag/claude-verbindung.md` | MODIFY | Absatz oben |
| `docs/specs/services/claude-kontozustand.md`, `claude-auftraege-abholen.md`, `claude-auftraege-ergebnis-ledger.md` | MODIFY | Verweis auf diese Regel an den Stellen zu Abmelden und Kennungsliste |

### Estimated Changes

3 App-Dateien, etwa 45 Zeilen App-Code (Grenze 250).

## Side-Effects

- Neuer Schlüssel `claudeAddedItemsOwner` in den App-Gruppen-`UserDefaults`. Keine Berechtigung, kein `Info.plist`, kein `@Model`, kein
  CloudKit-Schema, keine Texte, keine Abhängigkeit, kein Dienst-Code.
- **Altbestand:** Wer schon verbunden ist, behält die Liste bis zur nächsten Anmeldung. Da das bisherige Konto unbekannt ist, wird sie dann
  einmal geleert, auch bei derselben Apple-ID. Folge: Claude kann diese älteren Einträge nicht mehr zurückziehen, nur der Nutzer selbst.
- Der Artikelbestand ändert sich in keinem Fall.

## Test Plan

### Automated Tests (TDD RED)

Eigene `UserDefaults`-Suite je Test, nie die App-Gruppe. Identitätstoken der Tests: JWT-Form mit `sub`, ohne gültige Unterschrift.

- [ ] F347-T1: GIVEN gefüllte Liste, beide Ledger und Merkmal WHEN Konto löschen mit 204 THEN sind alle vier Schlüssel leer.
- [ ] F347-T2: GIVEN dasselbe WHEN Löschen mit 503, offline, Abbruch oder 401 endet THEN sind alle vier Schlüssel unverändert.
- [ ] F347-T3: GIVEN Anmeldung als A, danach gefüllte Liste WHEN abmelden und als A anmelden THEN ist die Liste unverändert.
- [ ] F347-T4: GIVEN dasselbe WHEN abmelden und als B anmelden THEN ist die Liste leer, die Ledger sind unverändert.
- [ ] F347-T5: GIVEN gefüllte Liste ohne Merkmal WHEN als A angemeldet THEN ist die Liste leer; eine zweite Anmeldung als A leert nichts mehr.
- [ ] F347-T6: GIVEN Merkmal A WHEN das Token unlesbar ist (kein JWT, kein Base64, kein JSON, `sub` fehlt, leer oder keine Zeichenkette) THEN ist die Liste leer und das Merkmal weg.
- [ ] F347-T7: GIVEN Merkmal A WHEN die Anmeldung als B scheitert (401, 503, offline) THEN ist alles unverändert.
- [ ] F347-T8: GIVEN Merkmal A WHEN B sich anmeldet THEN ist die Liste schon beim Speichern der Sitzung leer.
- [ ] F347-T9: GIVEN Anmeldung THEN ist das Merkmal der SHA-256 von `sub`, und kein Wert der Ablage enthält `sub` im Klartext.
- [ ] F347-T10: GIVEN ein über A angelegter, offener Artikel WHEN B angemeldet ist und `withdraw_item` ausgeführt wird THEN `rejected/invalid` und der Artikel bleibt; GIVEN A meldet sich wieder an (ohne B dazwischen) THEN `done`.
- [ ] F347-T11: GIVEN `ClaudeService.account` auf dem Debug-Weg und auf dem normalen Weg WHEN Konto gelöscht bzw. angemeldet wird THEN wirkt es auf das eingesetzte Ledger.
- [ ] F347-T12 (`scripts/test_claude_folder_targets.py`): der Vertrag enthält den Absatz wörtlich.

### Durchlauf im Simulator (Pflicht, gegen `server/scripts/dev-up.sh`)

- [ ] F347-T13: Einstellungen → „Konto löschen“ über die Oberfläche: Liste und Ledger der App-Gruppe vorher gefüllt, nachher leer; „Abmelden“: nachher unverändert.
- [ ] F347-T14: Löschen bzw. 401 und neue Anmeldung mit echtem Kontozustand und echtem Dienst: Liste nach der Anmeldung des zweiten Kontos leer. Der Apple-Schritt ist ersetzt, weil der Simulator keine Apple-Anmeldung kann.

## Acceptance Criteria

- **AC-1:** Given ein Konto mit von Claude angelegten Artikeln / When der Nutzer „Konto löschen“ bestätigt und der Dienst zusagt / Then merkt sich die App nichts mehr davon, was Claude angelegt hat, und keine Auftragsergebnisse.
  - Test: F347-T1, F347-T13
- **AC-2:** Given das Löschen scheitert / When der Nutzer weiter angemeldet bleibt / Then ist die Liste unverändert und Claude kann eigene Einträge weiter zurückziehen.
  - Test: F347-T2
- **AC-3:** Given der Nutzer meldet sich ab / When er sich mit derselben Apple-ID wieder anmeldet / Then kann Claude seine früheren Einträge weiter zurückziehen.
  - Test: F347-T3, F347-T10, F347-T13
- **AC-4:** Given Artikel, die Claude über Konto A angelegt hat / When sich auf demselben iPhone Konto B anmeldet / Then lehnt die App das Zurückziehen dieser Artikel durch Claude ab und die Artikel bleiben stehen.
  - Test: F347-T4, F347-T8, F347-T10, F347-T14
- **AC-5:** Given das vorige Konto ist nicht bekannt oder das neue nicht erkennbar / When eine Anmeldung gelingt / Then wird die Liste geleert statt übernommen.
  - Test: F347-T5, F347-T6
- **AC-6:** Given ein Kontowechsel / When ein schon ausgeführter Auftrag erneut eintrifft / Then wirkt er nicht ein zweites Mal, weil die Ledger den Wechsel überstehen.
  - Test: F347-T4
- **AC-7:** Given eine gescheiterte Anmeldung / When der Dienst ablehnt oder nicht erreichbar ist / Then bleibt der gemerkte Stand unverändert.
  - Test: F347-T7
- **AC-8:** Given das gemerkte Konto / When man die lokale Ablage ansieht / Then steht dort nur ein Hash, nie die Apple-Kennung.
  - Test: F347-T9
- **AC-9:** Given der Vertrag zur Claude-Verbindung / When man „Absender“ liest / Then steht dort, was bei Abmelden, Löschen und Kontowechsel mit der Liste geschieht.
  - Test: F347-T12

## Definition of Done

- Alle Tests F347-T1 bis F347-T12 grün, vorher rot belegt; gesamte Unit-Suite und CI grün.
- Durchlauf F347-T13 und F347-T14 auf committetem Stand, Protokolle unter `docs/artifacts/fix-347-loeschen-restzustand/`.
- Vertrag und die genannten Specs ergänzt, Issue #347 geschlossen.

## Offene Grenzen

- A→B→A: A's Liste bleibt leer.
- Die Liste wird weiterhin nie gekürzt (nur Kennungen); nicht Teil dieses Issues.
- Geht die Bestätigung des Löschens verloren, endet der nächste Versuch mit 401 und die Liste bleibt bis zur nächsten Anmeldung; nur dieselbe Apple-ID behält sie dann.
- Ein Auftrag, der genau während Löschen oder Wechsel ausgeführt wird, kann einen einzelnen Eintrag nachtragen. Nach dem Löschen fängt ihn AC-5 bei der nächsten Anmeldung ab; beim Wechsel müsste die neue Anmeldung innerhalb eines einzigen Abrufs fertig werden (hingenommen).

## Changelog

- 2026-12-16: Merkmal des neuen Kontos erst nach geglücktem Speichern der Sitzung (#397, `claude-anmeldung-speichern.md`)
- 2026-12-10: Erstfassung
