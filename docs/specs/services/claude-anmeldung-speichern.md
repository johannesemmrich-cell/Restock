---
entity_id: claude-anmeldung-speichern
type: bugfix
created: 2026-12-16
updated: 2026-12-16
status: draft
version: "1.0"
workflow: fix-397-anmeldung-speichern
tags: [bugfix, claude-verbindung, konto, ledger, issue-397, epic-279]
---

# Claude-Verbindung: Gescheitertes Speichern der Anmeldung trennt Liste und Konto nicht mehr (Issue #397)

## Approval

- [ ] Approved

Nichts Sichtbares ändert sich (kein Screen, keine Zeile, kein Text), deshalb keine Entwurfsvorschau und keine neue UI-Testklasse.
Analyse: `docs/context/fix-397-anmeldung-speichern.md`. Nachstellung: `docs/artifacts/fix-397-anmeldung-speichern/nachstellung.txt`.

## GitHub Issue

- **Issue:** #397 (Epic #279), Nebenbefund aus #388, Regel aus #347. Art: Bugfix, Schwere niedrig (drei seltene Bedingungen zugleich).

## Purpose

Die Liste „von Claude angelegt“ gehört genau einem Konto (#347). Scheitert bei der Anmeldung mit Konto B das Speichern der Sitzung, während
in der Ablage noch das Token von A liegt, steht das Merkmal schon auf B. Nach dem Neustart arbeitet die App als A, dessen Einträge landen
unter B, und B darf sie zurückziehen. Dieser Fehlerweg wird geschlossen.

## Source

- **File:** `SmartCart/Claude/OrderExecutor.swift` · **Identifier:** `OrderLedger.adopt`
- **File:** `SmartCart/Claude/AccountState.swift` · **Identifier:** `completeSignIn`

Ursache: `completeSignIn` ruft `adopt` vor `store.save`, und `adopt` leert nicht nur die Liste, sondern setzt auch schon das Merkmal des neuen
Kontos. Leser der Liste (`withdraw_item`, `addedByClaude`) bleiben unverändert.

## Dependencies

| Entität | Art | Zweck |
|---|---|---|
| `OrderLedger` | geändert | `adopt` wird in zwei Schritte geteilt |
| `AccountState.completeSignIn` | geändert | ruft Schritt 1 vor, Schritt 2 nach `store.save` |
| Spec `claude-kontowechsel-restzustand` (#347) | ergänzt | Regel „vorheriges Konto unbekannt gilt als anderes“ trägt den Fehlerfall |
| `SessionStoring` (`save`) | nutzt unverändert | Zeitpunkt des Merkmals hängt am Erfolg von `save` |
| `OrderExecutor+Items.swift` (`withdraw_item`), `TranscriptSender` (`addedByClaude`) | nutzen unverändert | lesen dieselbe Liste |

## Lösung

`adopt` wird in zwei Schritte geteilt, ohne `await` dazwischen auf dem Hauptakteur:

1. **Vor `store.save`:** Gehört das Merkmal nicht nachweislich demselben Konto (anderes, unbekanntes oder unlesbares `sub`), erst die Liste,
   dann das Merkmal entfernen. Bei demselben Konto geschieht nichts.
2. **Nach geglücktem `save`, vor `status = .signedIn`:** Merkmal des neuen Kontos setzen. Ist das `sub` unlesbar, bleibt das Merkmal weg.

Beide Ledger bleiben unberührt. Die Entscheidung aus #347 „Liste ist vor dem Speichern leer“ bleibt; nur das Setzen des Merkmals wandert
hinter das Speichern.

| Ereignis | Liste | Ledger | Kontomerkmal |
|---|---|---|---|
| Anmeldung, dieselbe Apple-ID, Speichern glückt oder scheitert | bleibt | bleiben | bleibt |
| Anmeldung, anderes oder unbekanntes Konto, Speichern glückt | leer | bleiben | neues Konto |
| Anmeldung, anderes oder unbekanntes Konto, Speichern scheitert | leer | bleiben | weg („Konto unbekannt“) |
| Anmeldung, Token ohne lesbares `sub`, Speichern glückt oder scheitert | leer | bleiben | weg |

Scheitert `save`, bleibt „Konto unbekannt“, und die Regel aus #347 leert die Liste bei der nächsten Anmeldung.

**Prozessende zwischen den Schritten:** vor `save` steht Ablage A ohne Merkmal, nach `save` Ablage B ohne Merkmal. Beides ist sicher, weil
„kein Merkmal“ als anderes Konto zählt.

### Alternativen (verworfen)

- Im Fehlerzweig das Merkmal entfernen: bei Prozessende zwischen Merkmal und Speichern bleibt B bei Ablage A, der Fehler besteht weiter.
- `adopt` ganz nach `save`: Sitzung B mit Liste und Merkmal von A; widerspricht F347-T8.
- Bei Fehler die alte Sitzung leeren: das Leeren kann ebenso scheitern, und A würde ohne Abmeldung beim Dienst getrennt.

## Scope

### Affected Files

| Datei | Änderung | Beschreibung |
|---|---|---|
| `SmartCart/Claude/OrderExecutor.swift` | MODIFY | `OrderLedger.adopt` in zwei Funktionen teilen |
| `SmartCart/Claude/AccountState.swift` | MODIFY | `completeSignIn`: Schritt 1 vor, Schritt 2 nach `save` |
| `RestockTests/AccountStateTests.swift` | MODIFY | Tests F397-T1 bis T6 |
| `scripts/test_claude_folder_targets.py` | MODIFY | `MAX_A2_LINES` (451) nur um die nötigen Zeilen anheben, Begründungskommentar |
| `docs/specs/services/claude-kontowechsel-restzustand.md` | MODIFY | Tabellenzeile „Anmeldung zugesagt, Speichern der Sitzung gescheitert, anderes Konto: Liste leer, Ledger bleiben, Merkmal weg“; Absatz „Reihenfolge bei der Anmeldung“ |
| `docs/context/projektwissen.md` | MODIFY | höchstens ein Absatz mit Verweis auf diese Spec |
| `docs/artifacts/fix-397-anmeldung-speichern/nachweis.txt` | CREATE | Protokoll des Simulator-Nachweises |

### Estimated Changes

2 App-Dateien, etwa 15 Zeilen App-Code. Kein Vertragstext, kein Dienst-Code, kein neuer Schlüssel, kein sichtbarer Text.

## Side-Effects

- Kein neuer Schlüssel, keine Berechtigung, kein `@Model`, kein CloudKit-Schema, keine Abhängigkeit. Der Artikelbestand ändert sich nie.
- Normaler Kontowechsel und Anmeldung mit derselben Apple-ID verhalten sich nach außen wie bisher.
- Das Merkmal fehlt kurz zwischen Schritt 1 und 2 (ohne `await`, auf dem Hauptakteur); kein Lesezugriff kann dazwischenkommen.

## Test Plan

### Automated Tests (TDD RED)

Aufbau wie F347 (Suite je Test, `WatchingStore`, `failNext(save:)`).

- [ ] F397-T1 (heute rot): GIVEN Ablage mit Token A, beim Start unlesbar, Merkmal A WHEN B sich anmeldet und `save` scheitert THEN ist die Liste leer und das Merkmal weg.
- [ ] F397-T2 (heute rot): GIVEN der volle Ablauf aus T1 WHEN ein neuer `AccountState` auf derselben Ablage startet THEN ist er als A angemeldet; GIVEN ein Auftrag `add_items` legt einen Artikel an, A meldet sich ab und B meldet sich erfolgreich an THEN ist die Liste leer, `withdraw_item` ergibt `rejected/invalid` und der Artikel bleibt.
- [ ] F397-T3 (heute rot): GIVEN Merkmal A WHEN B sich anmeldet THEN sind beim Aufruf von `save` weder Liste noch Merkmal vorhanden, und nach geglückter Anmeldung steht das Merkmal von B.
- [ ] F397-T4 (sichert ab): GIVEN gefüllte Liste, Ledger und Merkmal A WHEN dieselbe Apple-ID sich anmeldet und `save` scheitert THEN sind alle vier Schlüssel unverändert.
- [ ] F397-T5 (sichert ab): GIVEN gefüllte Liste und Merkmal A WHEN das Token unlesbares `sub` hat und `save` scheitert THEN sind Liste und Merkmal weg, die Ledger bleiben.
- [ ] F397-T6 (sichert ab, hingenommene Grenze): GIVEN T1 ist abgelaufen WHEN A sich neu anmeldet THEN ist die Liste leer und danach das Merkmal A gesetzt.
- [ ] F397-T7: GIVEN die Änderung WHEN F347-T1 bis T12 laufen THEN bleiben sie unverändert grün; der Strukturtest `test_new_files_stay_within_line_budget` hält die angehobene Zeilengrenze.

### Nachweis im Simulator (Pflicht, keine manuellen Tests)

- [ ] F397-N1: Der Nachstellungsablauf aus `docs/artifacts/fix-397-anmeldung-speichern/nachstellung.txt` läuft im App-Prozess gegen den echten Schlüsselbund mit eingespielten Fehlerstatus noch einmal auf dem reparierten Stand. Protokoll `nachweis.txt` daneben: Liste ohne Artikel von A, Zurückziehen abgelehnt.
- [ ] F397-N2: `scripts/run-claude-resignin-live.sh` (normaler Kontowechsel gegen den Testdienst) läuft grün.

## Acceptance Criteria

- **AC-1:** Given Konto A hat Artikel über Claude angelegt und das Speichern der Anmeldung von Konto B scheitert / When die App neu startet und B sich später erfolgreich anmeldet / Then kann Claude die Artikel von A nicht zurückziehen und die Artikel bleiben stehen.
  - Test: F397-T1, F397-T2, F397-N1
- **AC-2:** Given ein normaler Kontowechsel von A zu B / When die Anmeldung gelingt / Then verhält sich die App wie bisher: Liste geleert, Merkmal von B gesetzt.
  - Test: F397-T3, F397-N2
- **AC-3:** Given derselbe Nutzer meldet sich mit derselben Apple-ID an / When das Speichern der Sitzung scheitert / Then verliert er nichts: Claude kann seine Einträge weiter zurückziehen.
  - Test: F397-T4
- **AC-4:** Given das neue Konto ist nicht erkennbar / When das Speichern scheitert / Then ist die Liste geleert statt übernommen.
  - Test: F397-T5
- **AC-5:** Given die Änderung ist ausgeliefert / When man den Umfang prüft / Then betrifft sie nur zwei App-Dateien mit etwa 15 Zeilen, ohne neuen Schlüssel und ohne sichtbaren Text.
  - Test: F397-T7
- **AC-6:** Given die Regeln aus #347 / When die bisherigen Tests laufen / Then bleiben sie unverändert grün.
  - Test: F397-T7

## Definition of Done

- F397-T1 bis T3 vorher rot belegt, danach alle Tests F397-T1 bis T7 grün; gesamte Unit-Suite und alle CI-Jobs sichtbar grün.
- F397-N1 und N2 auf committetem Stand, Protokoll `nachweis.txt` unter `docs/artifacts/fix-397-anmeldung-speichern/`.
- Spec zu #347 und `projektwissen.md` ergänzt, Issue #397 geschlossen.

## Offene Grenzen

- Kehrt A nach dem Fehlschlag durch eine neue Anmeldung zurück, ist die Liste leer: A verliert das Zurückziehen durch Claude (sichere Seite, hingenommen).
- Ein Teil-Erfolg von `save` im Schlüsselbund wird nicht gesondert geprüft; er ist sicher, weil das Merkmal dann fehlt.
- Alte Bestände, in denen der Fehler schon eingetreten ist, werden nicht repariert.

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine
- **Rationale:** Die Änderung verschiebt nur den Zeitpunkt eines Schreibzugriffs innerhalb der Regel aus #347 und nutzt deren Zustand „Konto unbekannt“. Es entsteht keine neue Struktur, Schnittstelle oder Abhängigkeit.

## Changelog

- 2026-12-16: Erstfassung
