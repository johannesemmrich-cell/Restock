---
entity_id: claude-abschrift-abgleich-erledigt
type: bugfix
created: 2026-12-11
updated: 2026-12-11
status: draft
version: "1.0"
workflow: fix-346-abgleich-erledigt
tags: [bugfix, claude-verbindung, abschrift, geteilte-laeden, issue-346, epic-279]
---

# Claude-Verbindung: von anderen Mitgliedern Abgehaktes steht unter „kürzlich erledigt“ (Issue #346)

## Approval

- [ ] Approved

In der App ändert sich nichts Sichtbares (kein Screen, keine Zeile, kein Text), deshalb keine Entwurfsvorschau und kein UI-Test.

## Purpose

Hakt ein anderes Mitglied eines geteilten Ladens einen Artikel ab, fehlt er in `recentlyCompleted` der Abschrift. Claude findet ihn
nicht und kann ihn nicht wieder öffnen. Danach steht er dort wie ein selbst abgehakter.

## Source

- **File:** `SmartCart/Claude/ClaudeTranscript.swift` · **Identifier:** `ClaudeTranscript.make` (`done`)
- **File:** `SmartCart/Services/SyncCoordinator.swift` · **Identifier:** `SyncCoordinator.apply`

Ursache: `apply` übernimmt `isCompleted`, setzt aber nie `completedDate` (`SyncCoordinator.swift:310`, `:336`); `make` verlangt
`completedDate` (`ClaudeTranscript.swift:89`).

## Lösung

1. `make`: Zeitpunkt des Abhakens ist `completedDate`, ohne diesen Wert `lastModified`. Beim Abhaken setzt das andere Gerät
   `lastModified` auf genau diesen Moment, und der Abgleich übernimmt den Wert.
2. `apply`: Öffnet ein anderes Mitglied einen Artikel wieder (`remote.isCompleted == false`), wird `completedDate` gelöscht, wie in
   `markPending()`. Sonst trüge ein später erneut fremd abgehakter Artikel das alte eigene Datum und fiele nach 7 Tagen heraus.

**Alternative, verworfen:** `completedDate` beim Abgleich setzen. Das ändert die App sichtbar: Fortschritt der Ladenliste und
Dynamic Island (`Store.recentlyCompletedItems`) zählten dann fremde Haken mit, „Preis eintragen“ zeigte ein Datum. Der Auftrag
schließt sichtbare Änderungen aus. Keine frühere Entscheidung (ADR) kippt.

Umfang: 2 App-Dateien, unter 10 Zeilen. Kein neues Feld, kein CloudKit-Schema-Schritt, keine Änderung am Dienst, keine neue
Berechtigung, kein neuer AppStorage-Schlüssel.

## Acceptance Criteria

- **AC-1:** Given ein geteilter Laden mit offenem Artikel / When der Abgleich ihn als abgehakt mit `lastModified` vor 1 Stunde liefert / Then enthält `recentlyCompleted` ihn mit `completedAt` gleich diesem Zeitpunkt, und `items` enthält ihn nicht.
  - Test: `SharedStoreMergeTests.testRemoteCheckOffReachesClaudeTranscript` (bekannter und neu angelegter Artikel)
- **AC-2:** Given ein per Abgleich abgehakter Artikel / When sein `lastModified` älter als 7 Tage ist / Then fehlt er in `recentlyCompleted`.
  - Test: `ClaudeTranscriptTests.testRecentlyCompletedWithoutDateUsesLastModified`
- **AC-3:** Given ein selbst abgehakter Artikel mit `completedDate`, der später bearbeitet wurde / When die Abschrift entsteht / Then gilt weiter `completedDate` als `completedAt`, nicht `lastModified`.
  - Test: `ClaudeTranscriptTests.testRecentlyCompletedWithoutDateUsesLastModified`
- **AC-4:** Given ein vor 8 Tagen selbst abgehakter Artikel / When ein anderes Mitglied ihn wieder öffnet und vor 1 Stunde erneut abhakt / Then steht er in `recentlyCompleted` mit dem neuen Zeitpunkt.
  - Test: `SharedStoreMergeTests.testRemoteReopenForgetsOwnCheckOffDate`
- **AC-5:** Given ein per Abgleich abgehakter Artikel / When der Abgleich fertig ist / Then bleibt `Store.recentlyCompletedItems` leer, die sichtbaren Zähler der App ändern sich nicht.
  - Test: `SharedStoreMergeTests.testRemoteCheckOffReachesClaudeTranscript`
- **AC-6:** Given ein per Abgleich abgehakter Artikel aus der Abschrift / When Claudes Auftrag `uncheck` mit dessen `lastModified` ausgeführt wird / Then ist er wieder offen.
  - Test: `OrderExecutorItemsTests.testClaudeReopensRemoteCheckOff`

## Scope

- **Dateien:** `SmartCart/Claude/ClaudeTranscript.swift`, `SmartCart/Services/SyncCoordinator.swift`, Tests `RestockTests/SharedStoreMergeTests.swift`,
  `RestockTests/ClaudeTranscriptTests.swift` und `RestockTests/OrderExecutorItemsTests.swift`, ein Satz im Vertrag `docs/vertrag/claude-verbindung.md`.
- **Nicht enthalten:** sichtbare Zähler der App, der Abgleich selbst (Felder, Schema), der Dienst.

## Test Plan

Alle Tests automatisiert in `RestockTests`, zuerst rot, dann grün; danach die volle Unit-Suite über `qa_gate.py --run`. Der Nachweis
fährt die Kette Abgleich → Abschrift → Auftrag `uncheck` mit einem In-Memory-Container.

## Definition of Done

Alle ACs grün, volle Unit-Suite grün, CI grün, Vertrag und Abschrift-Spec nennen die Regel, Issue #346 mit Nachweis geschlossen.

## Offene Grenzen

- Bearbeitet jemand einen fremd abgehakten Artikel nachträglich, gilt der Zeitpunkt der Bearbeitung als `completedAt`.
- Öffnen und erneutes Abhaken zwischen zwei Abgleichen ist nicht erkennbar; dann bleibt ein eigenes älteres Datum stehen.
- Geht die Uhr des anderen Geräts vor, erscheint der Artikel erst, wenn sein Zeitpunkt erreicht ist.
- Nach fremdem Wiederöffnen und erneutem fremdem Abhaken entfernt ein eigenes Zurücknehmen den früheren eigenen Kaufdatensatz nicht mehr.
- Kein Abgleich mit zwei echten iCloud-Konten, nichts auf Hennings Geräten geprüft.

## Changelog

- 2026-12-11: angelegt
