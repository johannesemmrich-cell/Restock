# Adversary Dialog — fix-346-abgleich-erledigt
Spec: docs/specs/fast/fix-346-abgleich-erledigt.md
Datum: 2026-12-11 01:51

## Checkliste
- [x] **AC-1:** Given ein geteilter Laden mit offenem Artikel / When der Abgleich ihn als abgehakt mit `lastModified` vor 1 Stunde liefert / Then enthält `recentlyCompleted` ihn mit `completedAt` gleich diesem Zeitpunkt, und `items` enthält ihn nicht.
- [x] **AC-2:** Given ein per Abgleich abgehakter Artikel / When sein `lastModified` älter als 7 Tage ist / Then fehlt er in `recentlyCompleted`.
- [x] **AC-3:** Given ein selbst abgehakter Artikel mit `completedDate`, der später bearbeitet wurde / When die Abschrift entsteht / Then gilt weiter `completedDate` als `completedAt`, nicht `lastModified`.
- [x] **AC-4:** Given ein vor 8 Tagen selbst abgehakter Artikel / When ein anderes Mitglied ihn wieder öffnet und vor 1 Stunde erneut abhakt / Then steht er in `recentlyCompleted` mit dem neuen Zeitpunkt.
- [x] **AC-5:** Given ein per Abgleich abgehakter Artikel / When der Abgleich fertig ist / Then bleibt `Store.recentlyCompletedItems` leer, die sichtbaren Zähler der App ändern sich nicht.
- [x] **AC-6:** Given ein per Abgleich abgehakter Artikel aus der Abschrift / When Claudes Auftrag `uncheck` mit dessen `lastModified` ausgeführt wird / Then ist er wieder offen.

## Dialog

### Runde 1
**Adversary:** Diff gelesen (`git diff d5e525d -- SmartCart RestockTests docs/...`: 2 App-Zeilenblöcke, 3 Testdateien, 2 Docs). Angriffe: (a) alle Leser von `completedDate` per grep in SmartCart/, SmartCartWidgets/, RestockShareExtension/: nur `Store.swift:744` (recentlyCompletedItems), `ReceiptScannerView.swift:225`, `ActualPriceEntryView.swift:232`, `ShoppingItem.swift:445` (markPending) und `ClaudeTranscript.swift:90`. Kein Leser in Widgets oder Teilen-Erweiterung (nur ein Kommentar in ShoppingListWidget.swift:127). (b) Wege zu isCompleted ohne completedDate: `SyncCoordinator.swift:310`/`:339` (Abgleich, gewollt), Demo-Seed `SmartCartApp.swift:496` (nur Testdaten), Altbestand aus Abgleich vor #346; jeder lokale Weg läuft über `markCompleted()` (`ShoppingItem.swift:415`, setzt Datum). (c) `markPending()` mit nil-Datum: `if let completedDate` überspringt die Kaufdatensatz-Entfernung, setzt isCompleted/completedBy zurück, kein Absturz. (d) Schema: `completedAt` ist `seconds(at)` im Fenster [now-7d, now], `lastModified` immer gesetzt (nicht optional); Kennungen sind je Artikel eindeutig (SwiftData-id), ein Artikel steht entweder in `items` (offen) oder `recentlyCompleted`, also keine Doppelung und kein neues Pflichtfeld-Loch.
**Implementierer:** (aus Code/Test belegt) AC-1/AC-5: `SharedStoreMergeTests.testRemoteCheckOffReachesClaudeTranscript` prüft completedAt = lastModified, items leer, `Store.recentlyCompletedItems` leer (Store.swift:744 liest weiter nur completedDate, unverändert). AC-2/AC-3: `ClaudeTranscriptTests.testRecentlyCompletedWithoutDateUsesLastModified` (Fremd alt fehlt, Eigen mit späterer Bearbeitung behält completedDate, Eigen alt fehlt). AC-4: `testRemoteReopenForgetsOwnCheckOffDate`, Gegenprobe `testRemoteEchoKeepsOwnCheckOffDate`. AC-6: `OrderExecutorItemsTests.testClaudeReopensRemoteCheckOff` fährt Abgleich → make → uncheck. Lauf: green-targeted.txt, 103 Tests, 0 Fehler (nicht von mir neu gefahren, keine xcodebuild-Läufe gewünscht).

### Runde 2
**Adversary:** Zweiter Angriff auf Grenzen. (1) Systemseitige `lastModified`-Änderungen: `Store.swift:454`, `:615`, `:636` (Kategorie umbenennen, zusammenführen, löschen) setzen `lastModified` auf ALLE Artikel der Kategorie, auch abgehakte, ohne isCompleted-Filter. Ein fremd abgehaktes oder altes datumloses Stück, das älter als 7 Tage ist, taucht danach mit frischem `completedAt` in `recentlyCompleted` auf. Eigene Haken mit completedDate sind nicht betroffen. Die Spec nennt nur „bearbeitet jemand nachträglich“, nicht diese stille Systemursache (F001). (2) Uhrenabweichung nach hinten/vorn: `at <= now` und `>= weekAgo` bleiben erhalten, keine Schema-Verletzung. (3) Fremdes Wiederöffnen löscht das Datum nur bei `lastModified`-Gewinn des Remote (Guard `SyncCoordinator.swift:308`); ältere Remote-Stände fassen nichts an. (4) Beim Wiederöffnen bleibt ein eigener PurchaseRecord stehen; Wirkung nur im in der Spec genannten vierten Punkt. (5) Neu angelegter Remote-Artikel (else-Zweig `SyncCoordinator.swift:325`) lässt completedDate nil, `lastModified` aus Remote: AC-1 deckt das ab. (6) Altbestand: dateulose Haken der letzten 7 Tage erscheinen jetzt einmalig, gewollt.
**Implementierer:** F001 ist ein Randfall ohne Datenverlust und ohne Schema-Verstoß (Eintrag bleibt gültig, Claude kann ihn nur fälschlich als „kürzlich“ sehen); als offene Grenze nachtragen oder in den Kategorie-Schleifen abgehakte Artikel ausnehmen (Änderung am Abgleichsverhalten, hier nicht Teil des Auftrags). Sonst nichts zu belegen.

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`).

Geschriebene Felder dieser Änderung: `completedDate` (Produktions-Schreibstellen: `ShoppingItem.swift:416` setzt, `:456` und neu `SyncCoordinator.swift:313` löschen).
- Bedingung davor: `:416` nur beim lokalen Abhaken (`markCompleted`); `:456` beim lokalen Zurücksetzen; `SyncCoordinator.swift:313` nur wenn ein Remote-Stand mit `lastModified >= local` den Artikel offen liefert (`!remote.isCompleted`).
- Test für diesen Weg: `SharedStoreMergeTests.testRemoteReopenForgetsOwnCheckOffDate` (Löschen beim fremden Öffnen), `testRemoteEchoKeepsOwnCheckOffDate` (Echo, weiter abgehakt lässt das Datum); `ClaudeTranscriptTests.testRecentlyCompletedWithoutDateUsesLastModified` für den Lesepfad.


### Findings
Finding:
  ID: F001
  Severity: LOW
  Category: edge_case
  Code reference: SmartCart/Models/Store.swift:454
  Description: Kategorie umbenennen/zusammenführen/löschen (Store.swift:454, :615, :636) setzt `lastModified` aller Artikel der Kategorie, auch abgehakter.
  Spec requirement: AC-2 — per Abgleich abgehakte Artikel älter als 7 Tage fehlen in `recentlyCompleted`
  Conflict: Ein dateuloser (fremd oder alt) abgehakter Artikel springt durch so eine Verwaltungsaktion zurück ins 7-Tage-Fenster; Spec-Grenzen nennen nur manuelles Bearbeiten.
  Remediation: Als offene Grenze in der Spec ergänzen (Wirkung gering: Eintrag bleibt schemagültig, `uncheck` funktioniert).

### Confirmations
Confirmation:
  AC: AC-1
  Code reference: SmartCart/Claude/ClaudeTranscript.swift:90
  Evidence: `completedDate ?? lastModified` ist `completedAt`; Test testRemoteCheckOffReachesClaudeTranscript.
  Status: CONFIRMED

Confirmation:
  AC: AC-2
  Code reference: SmartCart/Claude/ClaudeTranscript.swift:91
  Evidence: Fensterprüfung `at >= weekAgo, at <= now` gilt für beide Datumsquellen; Test "Fremd alt" fehlt.
  Status: CONFIRMED

Confirmation:
  AC: AC-3
  Code reference: SmartCart/Claude/ClaudeTranscript.swift:90
  Evidence: `completedDate` hat Vorrang vor lastModified; Test "Eigen" mit späterer Bearbeitung.
  Status: CONFIRMED

Confirmation:
  AC: AC-4
  Code reference: SmartCart/Services/SyncCoordinator.swift:313
  Evidence: `if !remote.isCompleted { local.completedDate = nil }` im Zweig nach dem lastModified-Guard; Test testRemoteReopenForgetsOwnCheckOffDate.
  Status: CONFIRMED

Confirmation:
  AC: AC-5
  Code reference: SmartCart/Models/Store.swift:744
  Evidence: `recentlyCompletedItems` liest nur completedDate, das der Abgleich beim Abhaken nicht setzt (SyncCoordinator.swift:310/:339); Test prüft leer.
  Status: CONFIRMED

Confirmation:
  AC: AC-6
  Code reference: SmartCart/Claude/OrderExecutor+Items.swift:23
  Evidence: `uncheck` ruft markPending (nil-Datum sicher, ShoppingItem.swift:445 `if let`); Kette getestet in testClaudeReopensRemoteCheckOff.
  Status: CONFIRMED

Confirmation:
  AC: Dateiabdeckung
  Code reference: SmartCart/Services/SyncCoordinator.swift:310
  Evidence: Beide geänderten App-Dateien und Tests geprüft (ClaudeTranscript.swift, SyncCoordinator.swift, RestockTests/SharedStoreMergeTests.swift, RestockTests/ClaudeTranscriptTests.swift, RestockTests/OrderExecutorItemsTests.swift).
  Status: CONFIRMED

## Verdict

**VERIFIED**

Mit einem LOW-Hinweis F001. Tests: laut green-targeted.txt 103 bestanden, 0 Fehler; volle Suite läuft der Aufrufer per qa_gate.py.

## Geprüfte Dateien

- sha256:399e68dc73b0a444773f2f7303a1c445f7c2cfab9cf763343392d3ee58ae46b3  SmartCart/Claude/ClaudeTranscript.swift
- sha256:a0b9dc327e84454e26fadda5648282d6df5b29b64709e3cd4af9319677fcce35  SmartCart/Claude/OrderExecutor+Items.swift
- sha256:e63183a3a6a66bf7cdf5fae9c920ea2fcbb3477c92edf37aaeade33d926c4276  SmartCart/Models/Store.swift
- sha256:1041f55f488f62c60b1a3b01d218a457a9b69cf1150480305664950404cd2f2e  SmartCart/Services/SyncCoordinator.swift

## Prüfbasis

- base: d5e525dd1ddfa9c0a5cd86747f057c2f000b5be6
- blob:9a8838aeb4a2645c5cc11da1269fbc72e618c6eb  SmartCart/Claude/ClaudeTranscript.swift
- blob:36397c1742a6670ca6a33de5f6d81ef6ef76c629  SmartCart/Claude/OrderExecutor+Items.swift
- blob:feee86615d5c3d9556eae1d233b4f549198cc488  SmartCart/Models/Store.swift
- blob:3ea2630eaa96fa604a56091b9a0983a25a2d622b  SmartCart/Services/SyncCoordinator.swift
- fp:4b1a7e324d14bcd2b44ed4cc4aef7604efbf2f2a96a75f1ee5d32caaa34a6061  SmartCart/Claude/ClaudeTranscript.swift
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  SmartCart/Claude/OrderExecutor+Items.swift
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  SmartCart/Models/Store.swift
- fp:231fe14fea410c8c46a9edf31f541bbdc8b854595a4f1a6f6bdab380e9adf6e1  SmartCart/Services/SyncCoordinator.swift

## Geprüfte Dateien

- sha256:399e68dc73b0a444773f2f7303a1c445f7c2cfab9cf763343392d3ee58ae46b3  SmartCart/Claude/ClaudeTranscript.swift
- sha256:a0b9dc327e84454e26fadda5648282d6df5b29b64709e3cd4af9319677fcce35  SmartCart/Claude/OrderExecutor+Items.swift
- sha256:e63183a3a6a66bf7cdf5fae9c920ea2fcbb3477c92edf37aaeade33d926c4276  SmartCart/Models/Store.swift
- sha256:1041f55f488f62c60b1a3b01d218a457a9b69cf1150480305664950404cd2f2e  SmartCart/Services/SyncCoordinator.swift

## Prüfbasis

- base: d5e525dd1ddfa9c0a5cd86747f057c2f000b5be6
- blob:9a8838aeb4a2645c5cc11da1269fbc72e618c6eb  SmartCart/Claude/ClaudeTranscript.swift
- blob:36397c1742a6670ca6a33de5f6d81ef6ef76c629  SmartCart/Claude/OrderExecutor+Items.swift
- blob:feee86615d5c3d9556eae1d233b4f549198cc488  SmartCart/Models/Store.swift
- blob:3ea2630eaa96fa604a56091b9a0983a25a2d622b  SmartCart/Services/SyncCoordinator.swift
- fp:4b1a7e324d14bcd2b44ed4cc4aef7604efbf2f2a96a75f1ee5d32caaa34a6061  SmartCart/Claude/ClaudeTranscript.swift
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  SmartCart/Claude/OrderExecutor+Items.swift
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  SmartCart/Models/Store.swift
- fp:231fe14fea410c8c46a9edf31f541bbdc8b854595a4f1a6f6bdab380e9adf6e1  SmartCart/Services/SyncCoordinator.swift

## Geprüfte Dateien

- sha256:399e68dc73b0a444773f2f7303a1c445f7c2cfab9cf763343392d3ee58ae46b3  SmartCart/Claude/ClaudeTranscript.swift
- sha256:a0b9dc327e84454e26fadda5648282d6df5b29b64709e3cd4af9319677fcce35  SmartCart/Claude/OrderExecutor+Items.swift
- sha256:e63183a3a6a66bf7cdf5fae9c920ea2fcbb3477c92edf37aaeade33d926c4276  SmartCart/Models/Store.swift
- sha256:1041f55f488f62c60b1a3b01d218a457a9b69cf1150480305664950404cd2f2e  SmartCart/Services/SyncCoordinator.swift

## Prüfbasis

- base: d5e525dd1ddfa9c0a5cd86747f057c2f000b5be6
- blob:9a8838aeb4a2645c5cc11da1269fbc72e618c6eb  SmartCart/Claude/ClaudeTranscript.swift
- blob:36397c1742a6670ca6a33de5f6d81ef6ef76c629  SmartCart/Claude/OrderExecutor+Items.swift
- blob:feee86615d5c3d9556eae1d233b4f549198cc488  SmartCart/Models/Store.swift
- blob:3ea2630eaa96fa604a56091b9a0983a25a2d622b  SmartCart/Services/SyncCoordinator.swift
- fp:4b1a7e324d14bcd2b44ed4cc4aef7604efbf2f2a96a75f1ee5d32caaa34a6061  SmartCart/Claude/ClaudeTranscript.swift
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  SmartCart/Claude/OrderExecutor+Items.swift
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  SmartCart/Models/Store.swift
- fp:231fe14fea410c8c46a9edf31f541bbdc8b854595a4f1a6f6bdab380e9adf6e1  SmartCart/Services/SyncCoordinator.swift
