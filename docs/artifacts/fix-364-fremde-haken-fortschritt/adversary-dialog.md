# Adversary Dialog — fix-364-fremde-haken-fortschritt
Spec: docs/specs/services/sync-fremde-haken-datum.md
Datum: 2026-12-12 18:42

## Checkliste
- [x] **AC-1:** Hakt ein anderes Mitglied einen lokal offenen Artikel ab, setzt der Abgleich `completedDate` auf die Absenderzeit des Hakens (wenn sie nicht in der Zukunft und nicht vor dem jüngsten eigenen Kaufdatensatz liegt), und der Artikel steht in `Store.recentlyCompletedItems`.
- [x] **AC-2:** Ein neu angelegter, schon abgehakter fremder Artikel bekommt `completedDate = min(lastModified, jetzt)`; ein neu angelegter offener Artikel bekommt kein Datum.
- [x] **AC-3:** Liegt die Absenderzeit eines fremden Hakens in der Zukunft, ist `completedDate` höchstens die aktuelle Zeit (`now`), nie ein späteres Datum.
- [x] **AC-4:** Nach einem fremden Haken mit älterer Absenderuhr löscht `ShoppingItem.markPending` auf diesem Gerät keinen eigenen `PurchaseRecord`, weil `completedDate` mindestens 1 ms nach dem jüngsten eigenen Kaufdatensatz liegt.
- [x] **AC-5:** Echo und Folgeänderungen (Notiz, Menge, Kategorie) an einem schon abgehakten Artikel lassen `completedDate` unverändert, ein vorhandenes ebenso wie ein fehlendes.
- [x] **AC-6:** Öffnet ein anderes Mitglied einen abgehakten Artikel wieder, ist `completedDate` danach `nil` (Verhalten aus #346 bleibt).
- [x] **AC-7:** Der Fortschritt „x von y erledigt“ in der Ladenliste eines geteilten Ladens steigt nach einem fremden Abhaken, das über den echten Abgleich-Weg ankommt (UI-Test Y1), ohne neuen Text und ohne neue Berechtigung.
- [x] **AC-8:** Altbestand ohne `completedDate` wird nicht migriert; `ClaudeTranscript` nutzt dafür weiter `completedDate ?? lastModified`, und die Bestandstests `SharedStoreMergeTests` und `ClaudeTranscript*Tests` bleiben bis auf `testRemoteCheckOffReachesClaudeTranscript` unverändert grün.

## Dialog

### Runde 1
**Adversary:** Angriffe auf die Umsetzung (Diff 55722fc..HEAD, Tests gezielt gelaufen: SharedStoreMergeTests, ClaudeTranscriptTests, RemoteCheckOffProgressUITests im Simulator, 65 Tests, 0 Fehler, 0 übersprungen, EXIT 0).
1. Reihenfolge Datum vs. isCompleted: Der Übergang `!local.isCompleted && remote.isCompleted` wird vor der Zuweisung `local.isCompleted = remote.isCompleted` ausgewertet. Danach löscht `if !remote.isCompleted { completedDate = nil }` nur beim Öffnen. Kein Überschreiben.
2. Konflikt/Älterer Stand: `guard remote.lastModified >= local.lastModified else { continue }` steht vor beiden Zweigen. Ein älterer Remote-Stand wird komplett verworfen, auch sein Übergang; das ist das bestehende Last-write-wins und kein neues Fenster. Gleichstand (>=) wird übernommen und datiert.
3. Rundung 1 ms: `latestOwn.addingTimeInterval(0.001)`; Date ist Double (Auflösung um 1e-7 s bei 7e8), 1 ms wird nicht verschluckt. `markPending` vergleicht `$0.date >= completedDate`, der Datensatz liegt strikt darunter, wird nicht gelöscht. Test T5 bestätigt es.
4. Echo/Folgeänderung/Altbestand: Datum nur beim Übergang; Test testRemoteFollowUpEditKeepsRemoteCheckOffDate und testLegacyCompletedItemWithoutDateStaysWithoutDate grün.
5. Neuanlage: `if remote.isCompleted { item.completedDate = min(lastModified, now) }`, offene Artikel ohne Datum.
6. Aufrufer: apply-Aufrufe in SyncCoordinator.swift:105/:128 und StoreShareSheet.swift:408 unverändert, `now` hat Standardwert und steht vor `to:`; Build grün.
7. DEBUG-Seed: Funktion bei SmartCartApp.swift:412 liegt im `#if DEBUG`-Block (Z. 198 bis 996), im Release nicht vorhanden.
**Implementierer:** keine Rückfrage, Evidenz aus Code und Testlauf.

### Runde 2
**Adversary:** Gegenprobe auf Randfälle.
- Eigener Datensatz in der Zukunft: `latestOwn + 1 ms` könnte `now` überschreiten. Das setzt einen Datensatz mit Zukunftsdatum voraus (nur bei fehlerhafter lokaler Uhr). Folge: höchstens ein Datum minimal in der Zukunft; AC-3 spricht vom Absenderdatum, die Spec begründet die untere Klemme bewusst als vorrangig. Unkritisch (LOW, Hinweis, kein Befund).
- Wiederöffnen nach fremdem Haken, dann erneuter fremder Haken: zweiter Übergang datiert neu (neuer Stand), korrekt.
- Lokal abgehakt (eigenes Datum) und fremder Haken neuerer Stand: kein Übergang, Datum bleibt (Echo-Regel, AC-5).
- Remote geöffnet auf lokal offenem Artikel: kein Datum, nil bleibt.
- Y1 (UI, echter Abgleich-Weg über SyncCoordinator.shared.apply im Seed) bestätigt "1 von 3 erledigt".
- Keine Migration im Diff; Schema unverändert; keine neuen Texte.
**Implementierer:** Randfall Zukunftsdatensatz laut Spec in Kauf genommen.

## Bestätigungen
Confirmation:
  AC: AC-1
  Code reference: SmartCart/Services/SyncCoordinator.swift:318
  Evidence: Übergang offen->abgehakt setzt remoteCompletionDate (min(Absenderzeit, now), mindestens jüngster Datensatz+1 ms); testRemoteCheckOffOfOpenItemSetsSenderDate und testRemoteCheckOffReachesClaudeTranscript grün.
  Status: CONFIRMED

Confirmation:
  AC: AC-2
  Code reference: SmartCart/Services/SyncCoordinator.swift:352
  Evidence: Neuanlage abgehakt: min(lastModified, now); offen ohne Datum; testRemoteNewItemsGetDateOnlyWhenCompleted grün.
  Status: CONFIRMED

Confirmation:
  AC: AC-3
  Code reference: SmartCart/Services/SyncCoordinator.swift:275
  Evidence: `min(remote.lastModified, now)`; testRemoteCheckOffFromFutureClockIsClampedToNow grün.
  Status: CONFIRMED

Confirmation:
  AC: AC-4
  Code reference: SmartCart/Services/SyncCoordinator.swift:277
  Evidence: `max(sent, latestOwn.addingTimeInterval(0.001))` liegt über `>=`-Vergleich in markPending; testRemoteCheckOffWithLaggingClockKeepsOwnPurchaseRecordOnUndo grün.
  Status: CONFIRMED

Confirmation:
  AC: AC-5
  Code reference: SmartCart/Services/SyncCoordinator.swift:317
  Evidence: Datum nur im Übergangszweig; testRemoteFollowUpEditKeepsRemoteCheckOffDate, testRemoteEchoKeepsOwnCheckOffDate, testLegacyCompletedItemWithoutDateStaysWithoutDate grün.
  Status: CONFIRMED

Confirmation:
  AC: AC-6
  Code reference: SmartCart/Services/SyncCoordinator.swift:322
  Evidence: `if !remote.isCompleted { local.completedDate = nil }`; testRemoteReopenAfterRemoteCheckOffClearsDate und testRemoteReopenForgetsOwnCheckOffDate grün.
  Status: CONFIRMED

Confirmation:
  AC: AC-7
  Code reference: SmartCart/SmartCartApp.swift:436
  Evidence: Seed ruft den echten SyncCoordinator.shared.apply; UI-Test testRemoteCheckOffCountsInStoreProgress bestanden. Seed innerhalb #if DEBUG (SmartCartApp.swift:412).
  Status: CONFIRMED

Confirmation:
  AC: AC-8
  Code reference: SmartCart/Services/SyncCoordinator.swift:280
  Evidence: Keine Migration; apply-Signatur nur um `now` mit Standardwert erweitert; SharedStoreMergeTests und ClaudeTranscriptTests: 65 Tests, 0 Fehler.
  Status: CONFIRMED

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`). Eigene Prüfung des geschriebenen Felds `completedDate` in apply: Bedingung davor beim Abgleich ist der Übergang offen->abgehakt (Datum) oder remote offen (nil); Test für diesen Weg: testRemoteCheckOffOfOpenItemSetsSenderDate, testRemoteReopenAfterRemoteCheckOffClearsDate.

## Verdict

═══════════════════════════════════════
VERDICT: VERIFIED
═══════════════════════════════════════
Tests: 65 passed, 0 failed, 0 übersprungen (gezielt: SharedStoreMergeTests, ClaudeTranscriptTests, RemoteCheckOffProgressUITests)
Edge cases: All checked, none broken (Hinweis LOW: eigener Datensatz mit Zukunftsdatum könnte Datum minimal über now heben, laut Spec in Kauf genommen)
Regressions: None found
Checklist: 8/8 points proven

## Geprüfte Dateien

- sha256:342ccf63d38280fcd3e78b785d4acc9c83ecbe550753c4ec836bcf7d032c3a87  SmartCart/Services/SyncCoordinator.swift
- sha256:ac06e0af3fcb41ff5f77ce6e8a3c9b4dc2eeb0ff6192e60d4183203480a78cda  SmartCart/SmartCartApp.swift

## Prüfbasis

- base: 55722fc2a3766db20f0c2b80a696f608216cc8fc
- blob:dcbb3eeeebdcc96ba7352378dfa1b857d45c6ae5  SmartCart/Services/SyncCoordinator.swift
- blob:85bc1382269d28391d00527f906d99593dfa51f0  SmartCart/SmartCartApp.swift
- fp:06937d2e2ed145f76342f7aef755279d2c3fb9b1cd95c9a894bfa67f65e30077  SmartCart/Services/SyncCoordinator.swift
- fp:44c145fd201b81b4f9fdc6e88e959dc9febcf16705b81afaa07f1aebea972fa6  SmartCart/SmartCartApp.swift

## Geprüfte Dateien

- sha256:342ccf63d38280fcd3e78b785d4acc9c83ecbe550753c4ec836bcf7d032c3a87  SmartCart/Services/SyncCoordinator.swift
- sha256:ac06e0af3fcb41ff5f77ce6e8a3c9b4dc2eeb0ff6192e60d4183203480a78cda  SmartCart/SmartCartApp.swift

## Prüfbasis

- base: 55722fc2a3766db20f0c2b80a696f608216cc8fc
- blob:dcbb3eeeebdcc96ba7352378dfa1b857d45c6ae5  SmartCart/Services/SyncCoordinator.swift
- blob:85bc1382269d28391d00527f906d99593dfa51f0  SmartCart/SmartCartApp.swift
- fp:06937d2e2ed145f76342f7aef755279d2c3fb9b1cd95c9a894bfa67f65e30077  SmartCart/Services/SyncCoordinator.swift
- fp:44c145fd201b81b4f9fdc6e88e959dc9febcf16705b81afaa07f1aebea972fa6  SmartCart/SmartCartApp.swift
