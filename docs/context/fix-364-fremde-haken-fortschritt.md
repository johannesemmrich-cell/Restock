# Kontext: fix-364-fremde-haken-fortschritt (Issue #364)

## Auftrag
PO-Entscheidung 2026-12-12 (Kommentar am Issue): Haken anderer Mitglieder eines geteilten Ladens zählen im
Fortschritt der Ladenliste („x von y erledigt“) und in der Live-Anzeige mit und bekommen beim Preis-Eintragen
„vor … abgehakt“. Gefunden bei #346.

## Ursache (belegt)
- `SmartCart/Services/SyncCoordinator.swift:304-345` (`apply`): übernimmt `isCompleted`, setzt beim fremden
  Abhaken aber kein `completedDate` (Kommentar Z. 311-313 verweist bewusst auf #364). Beim Wiederöffnen wird
  `completedDate = nil` gesetzt (#346). Neu angelegte, schon abgehakte fremde Artikel (Z. 327-345) bekommen
  ebenfalls kein `completedDate`.
- `Store.recentlyCompletedItems` (`SmartCart/Models/Store.swift:742`) verlangt `completedDate` im Fenster von
  `recentCompletionWindow` = 3600 s.

## Wer `completedDate` liest
- `StoreDetailView.completionProgress` (Z. 97) und Zähltext (Z. 1018) über `recentlyCompletedItems`.
- `LiveActivityService.makeState` (Z. 261-280) über `recentlyCompletedItems`.
- `ActualPriceEntryView` (Z. 232): „vor …“ nur mit `completedDate`.
- `ReceiptScannerView.matchedItem` (Z. 225): jüngster abgehakter Artikel gleichen Namens, `completedDate ?? addedDate`.
- `ClaudeTranscript.selection` (Z. 145): Ersatz `completedDate ?? lastModified` (#346) – bleibt für Altbestand.
- `ShoppingItem.markPending` (Z. 437-458): löscht eigene `PurchaseRecord`s des Artikels mit `date >= completedDate`
  und ohne Bon-Preis. **Risiko:** setzt der Abgleich `completedDate` auf eine fremde Uhrzeit, kann ein Zurücknehmen
  auf diesem Gerät eigene ältere Kaufdatensätze treffen (Uhr des Absenders nachgehend). Kaufdatensätze entstehen
  nur bei eigenem `markCompleted`, nie beim Abgleich.

## Bestehende Tests
`RestockTests/SharedStoreMergeTests.swift`: `testRemoteCheckOffReachesClaudeTranscript` (prüft heute
ausdrücklich, dass `recentlyCompletedItems` leer bleibt — muss umgedreht werden), `testRemoteReopenForgetsOwnCheckOffDate`,
`testRemoteEchoKeepsOwnCheckOffDate` (eigenes Datum bleibt beim Echo), `testApplyLastWriteWinsPerItem`.
Helfer `remoteItem(...)`, `makeStore`, `makeItem`, In-Memory-Container ohne CloudKit.

## Ähnliche Lösung
#346 (ClaudeTranscript-Ersatzregel, `completedDate = nil` beim fremden Wiederöffnen).

## Spec
Sync-Merge: `docs/specs/ui-tests/test-98-durchgang-4-sync-merge.md`. Keine Schemaänderung (`completedDate`
existiert lokal, reist nicht mit dem Record `SharedStore`).

## Offene Fragen für die Analyse
1. Datum: Absenderzeit (`remote.lastModified`) oder Empfangszeit? Wirkung auf Fortschritt (verspätet ankommende
   Haken), „vor …“-Text und `markPending`-Risiko.
2. Echo/Folgeänderungen: nur beim Übergang offen → abgehakt (bzw. fehlendem Datum) setzen, sonst Datum behalten.
3. Altbestand: schon fremd abgehakte Artikel ohne Datum bleiben ohne (keine Migration).

## Analysis

**Art:** Bugfix (sichtbare Verhaltensänderung, PO-Entscheidung 2026-12-12). Kein neuer Screen, keine neuen Texte:
der Zähler, die Live-Anzeige und „vor … abgehakt“ zeigen nur zusätzlich fremde Haken. Entwurfsvorschau entfällt
(keine Umgestaltung, nur andere Zahlen in bestehender Anzeige).

**Root Cause:** `SyncCoordinator.apply` (Z. 309-313, Neuanlage Z. 324-345) setzt beim Übernehmen von
`isCompleted == true` kein `completedDate`; `Store.recentlyCompletedItems` (Z. 742-747) filtert ohne Datum heraus.

**Varianten (Plan-Bewertung, Sonnet):**

| | Datum | Risiko | App-Zeilen | Befund |
|---|---|---|---|---|
| A | Absenderzeit `remote.lastModified` | hoch | ~4 | Nachgehende Absenderuhr → `markPending` löscht eigene ältere echte Kaufdatensätze; vorgehende Uhr → Datum in der Zukunft zählt dauerhaft „gerade erledigt“ |
| B | Empfangszeit `Date()` | niedrig für Daten | ~3 | Erster Abgleich nach Beitritt/Offline gibt dem ganzen abgehakten Bestand „jetzt“ → Fortschritt „40 von 45“: ausgeschlossen |
| **C** | Absenderzeit, eingeklemmt | niedrig | ~8-10 | `max(min(remote.lastModified, now), jüngster eigener PurchaseRecord + 1 ms)`; `markPending` löscht nach fremdem Abhaken nie etwas |
| D | Absenderzeit + `markPending` nur bei eigenem `completedBy` | mittel | ~3 | Anzeigename nicht eindeutig/leer; ändert Kernlogik des Zurücknehmens |

**Empfehlung: C.** Regelweg (deterministisch, kein Modell). Rest-Abweichung: Haken eines Fremden mit nachgehender
Uhr erscheint „gerade eben“ — nur bei Uhrabweichung, unkritisch.
Alternative, die kippen würde: B, falls der PO „vor …“ als Empfangszeit akzeptiert und der Fortschritt nach
Offline-Phasen egal wäre (widerspricht der PO-Entscheidung „zählen im Fortschritt mit“ in sinnvoller Form).

**Regeln:**
1. Nur beim Übergang offen → abgehakt (`!local.isCompleted && remote.isCompleted`, vor der Zuweisung geprüft) und
   bei neu angelegten, schon abgehakten Artikeln (dort ohne Datensätze: `min(remote.lastModified, now)`).
2. Echo/Folgeänderungen an schon abgehakten Artikeln lassen das Datum unverändert.
3. Fremdes Wiederöffnen setzt weiter `completedDate = nil` (#346).
4. Altbestand ohne Datum bleibt ohne (keine Migration; `ClaudeTranscript`-Ersatzregel bleibt).

**Nebenwirkungen:** `ReceiptScannerView.matchedItem` wird genauer (Datum statt `addedDate`); `ClaudeTranscript`
Tie-Break-Hash ändert sich nur bei sonst gleichen Artikeln. Live-Anzeige rechnet über `onChange(pending.count)`
nach dem Speichern neu (Lücke „abhaken + neu anlegen gleichzeitig“ besteht schon heute, nicht Teil von #364).
Keine Schemaänderung, keine neuen Texte, keine neuen Berechtigungen.

**Betroffene Dateien:** `SmartCart/Services/SyncCoordinator.swift` (MODIFY, ggf. kleine Hilfsfunktion),
`RestockTests/SharedStoreMergeTests.swift` (MODIFY: `testRemoteCheckOffReachesClaudeTranscript` umdrehen, Milch
auf `hourAgo - 60`; neue Tests: Übergang setzt Datum, Neuanlage bekommt Datum, Zukunft auf jetzt begrenzt,
eigener Datensatz überlebt `markPending` nach fremdem Haken mit älterer Uhr, Notizänderung lässt Datum).
UI-Nachweis: Fortschritt im geteilten Laden nach fremdem Abhaken (Seed über echten Abgleich-Weg).

**Risiko:** Niedrig.
