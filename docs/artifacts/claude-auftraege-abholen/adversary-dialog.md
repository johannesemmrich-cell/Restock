# Adversary Dialog — claude-auftraege-abholen
Spec: docs/specs/services/claude-auftraege-abholen.md
Datum: 2026-12-07 18:23

## Checkliste
- [x] **AC-1:** (Lieferprobe) Given die beiden gültigen Beispiele `order-add_items-mit-laden.json` (1 Zeile) und `order-add_items.json` (4 Zeilen), zusammen fünf Zeilen (das Issue spricht von „fünf Zeilen aus `contracts/claude/`“; ein einzelnes Beispiel mit fünf Zeilen gibt es nicht) / When die App abholt / Then stehen die Artikel mit Menge und Einheit im richtigen Laden und je Auftrag ist ein Ergebnis `done` gemeldet (A6-T1, A6-T15).
- [x] **AC-2:** (höchstens einmal) Given dieselbe Auftrags- oder Zeilenkennung wird ein zweites Mal ausgeliefert (Rückholen nach 10 Minuten, zweites Gerät, Wiederholung, Absturz) / When die App sie ausführt / Then entsteht kein zweiter Artikel und das gemerkte Ergebnis wird geliefert (A6-T16, A6-T17, A6-T20, A6-T26).
- [x] **AC-3:** (`addedByClaude`) Given von Claude hinzugefügte Artikel / When sie angelegt sind / Then stehen ihre Kennungen in der Liste der App-Gruppe und erscheinen als `addedByClaude` in der Abschrift (A6-T20, A6-T21, A6-T37).
- [x] **AC-4:** (geteilter Laden) Given ein geteilter Laden / When ein Auftrag dort Artikel anlegt / Then reisen sie über den bestehenden Abgleich (genau ein Abgleich je betroffenem Laden), belegt mit `FakeSharedStoreDatabase` wie in `SharedStoreSchemaTests` (A6-T22).
- [x] **AC-5:** (Ablehnungen) Given ungültige Aufträge / When die App sie prüft / Then werden sie mit dem Grund aus dem Vertrag abgelehnt: `invalid` (Form verletzt, auch Art außerhalb der sechs) und `missing` (unbekannter oder deaktivierter Laden) für den Auftrag, `invalid` und `duplicate` je Zeile; bei jeder Ablehnung bleibt das Gerät unverändert (A6-T7 bis A6-T10, A6-T32).
- [x] **AC-6:** (Durchlauf) Given der lokale Dienst (`dev-up.sh`, Testmodus) und der Simulator `Restock-Validate-iMac` / When ein Auftrag per echtem MCP-Aufruf (`tools/call add_items` an `/mcp`) angelegt und die App geöffnet wird / Then ist der Artikel da und das Ergebnis beim Dienst `done`; Belegbilder und Protokoll unter `docs/artifacts/claude-auftraege-abholen/` (A6-T44: der Durchlauf im Simulator, Schritte 1 bis 8, als Pflicht-Nachweis; dazu A6-T41, A6-T42).
- [x] **AC-7:** (Client-Wege) Given `claimOrder` und `putResult` / When aufgerufen / Then `POST`, Bearer, `X-Device`, Erfolg bei `claim` nur 200 mit Körper oder 204, bei `result` nur 204, Fehler nach der Abbildung von `ServiceError` (409 ist `refused`), nie Token oder Kennung im Fehler (A6-T2 bis A6-T5).
- [x] **AC-8:** (Installations-Kennung) Given der Schlüsselbund / When ein Durchgang mit Sitzung läuft / Then wird die Kennung einmal angelegt und nie ersetzt, liegt unter eigenem Dienstnamen nur auf diesem Gerät (nach dem ersten Entsperren lesbar), und ist sie nicht lesbar, geht keine Anfrage hinaus (A6-T6, A6-T28, A6-T31).
- [x] **AC-9:** (Fehlerverhalten) Given die Tabelle „Fehlerverhalten des Abholens“ / When die jeweilige Antwort oder Lage eintritt / Then verhält sich die App genau so: 200, 204, 401, 409 beim Melden, 429, 5xx, Netzfehler, unlesbare Auftragskennung, scheiterndes Speichern, unlesbarer Auftrag mit und ohne lesbare Kennung, Obergrenze 15, parallele Läufe und fehlende Sitzung; nichts wird in einer Schleife wiederholt und nichts hält die App auf (A6-T8, A6-T19, A6-T23 bis A6-T31).
- [x] **AC-10:** (noch nicht ausführbare Art) Given eine der fünf anderen Arten / When abgeholt / Then wird nichts gemeldet und nichts geändert, der Durchgang läuft weiter und der Auftrag bleibt beim Dienst offen; eine Art außerhalb der sechs wird `rejected/invalid` gemeldet (A6-T32).
- [x] **AC-11:** (Auslöser und Reihenfolge) Given Start und Wechsel in den Vordergrund / When sie eintreten / Then wird erst gesendet, dann abgeholt; Speichern und iCloud-Import holen nie ab; nie zwei Läufe zugleich; ein Auslöser während eines Laufs führt zu genau einer weiteren Runde ohne Schleife (A6-T33 bis A6-T37).
- [x] **AC-12:** (Ledger) Given das Zeilen-Ledger / When Aufträge ausgeführt werden / Then liegt es in der App-Gruppe mit Ergebnis und Datum je Zeilenkennung, gilt 60 Tage (Vertrag: mindestens 30), und wird erst nach dem erfolgreichen Speichern geschrieben, in der Reihenfolge Kennungsliste, Ledger, mit den Folgen der Absturz-Tabelle (A6-T17, A6-T18, A6-T20).
- [x] **AC-13:** (Doppelte-Regel) Given offene Artikel / When eine Zeile ankommt / Then gilt der Schlüssel Laden plus `formalKey`, ohne Laden eine eigene Gruppe, im selben Auftrag meldet die zweite gleiche Zeile `duplicate` auf die erste, abgehakte Artikel zählen nicht, ein gleichnamiger Artikel in einem anderen Laden ist kein Doppel, nie unscharf (A6-T11 bis A6-T14).
- [x] **AC-14:** (Ausführung in einem Zug) Given ein `add_items`-Auftrag / When er ausgeführt wird / Then sind alle Prüfungen vor dem Schreiben erledigt, es gibt kein `await` zwischen Prüfen und Speichern, genau ein `save()`, bei einem Fehler `rollback()` und kein Ergebnis (A6-T19).
- [x] **AC-15:** (keine Abkürzungen) Given Ausführung und Schranken / When geprüft / Then gibt es keinen Mengenvorschlag, keine Preise von Claude, keine Korrektur-Merkung, kein Entwicklermodus-Tor (Schranken nur `RSClaudeEnabled` samt Adresse und die Sitzung); `developerMode` kommt nicht vor (A6-T15, A6-T38).
- [x] **AC-16:** (Protokoll) Given jede Protokollzeile in `OrderExecutor.swift` und `OrderPuller.swift` / When der Quelltext geprüft wird / Then enthält sie nur feste Fallnamen, Fehlertypen oder Statuscodes als Zahl, nie Auftragsinhalt, Zeilentext, Artikelnamen, Token, Adresse, Kennung oder Fehlertext (A6-T38).
- [x] **AC-17:** (nichts Neues an Daten und Argumenten) Given der Stand nach A6 / When geprüft / Then gibt es kein neues DEBUG-Launch-Argument, kein neues SwiftData-Feld, kein neues `@Model`, keinen CloudKit-Schema-Schritt, keine neue Berechtigung und keine Änderung an `SmartCartApp.swift`, `AccountWiring.swift` und `SmartCart/Models/` (A6-T38, A6-T39, Bestandstest `MirroredSchemaSnapshotTests`).
- [x] **AC-18:** (Herkunft) Given Zeile 1 beider neuer App-Dateien / When gelesen / Then nennt sie `loose-ends`, `df675ef` und die Anpassung; Zeile 1 der drei geänderten Dateien nennt #293 (A6-T39).
- [x] **AC-19:** (Umfang) Given der Diff / When mit `git diff --numstat origin/main -- SmartCart/` gezählt wird / Then höchstens 250 Zeilen App-Code (Schätzung 250), Funktionen höchstens 50 Zeilen, höchstens fünf App-Dateien; sonst anhalten und die Zahl nennen (A6-T39, Teil „Umfang“).
- [x] **AC-20:** (Projektdatei und Strukturtest) Given `project.pbxproj` und `scripts/test_claude_folder_targets.py` / When der Test läuft / Then stehen die neuen Dateien an den vier Stellen, App-Dateien nur im Ziel `Restock`, Testdateien nur in `RestockTests`, und der Strukturtest ist grün (A6-T39).
- [x] **AC-21:** (Vertrag) Given der Vertrag / When A6 fertig ist / Then enthält er die Ergänzungen (a) „Zustellung“, (b) „Befund `lastModified`“ mit „Aufgabe für A7 (#294)“ samt Begründung und (c) den Abschnitt „Verhalten der App beim Abholen“; `docs/context/projektwissen.md` verweist auf diese Spec; an #294 steht ein Kommentar mit der Aufgabe (A6-T40).
- [x] **AC-22:** (Dienst-Testmodus) Given `dev-up.sh` und `dev-fixture.ts` / When der Testmodus läuft / Then gibt es ein Zugriffs-Token für `/mcp` als `MCP_TOKEN` in der Zustandsdatei, die Schlüssel entstehen frisch und stehen nur dem Dienstprozess und dem Fixture zur Verfügung, es ändert sich kein Produktionsweg, und `server/scripts/test-local.sh` bleibt grün; ein nötiger Rückfall ist als Abweichung dokumentiert (A6-T41, A6-T42).
- [x] **AC-23:** (Bestand) Given die Bestandssuite / When sie läuft / Then ist sie grün, die angepassten A5-Tests zählen nach Pfad, und „Executed 0 tests“ gilt nicht als Grün (A6-T43).

## Dialog

### Runde 1
**Adversary:** Eigene Läufe: `scripts/test_claude_folder_targets.py` (15 Tests grün), `scripts/test_claude_contract.py` (8 grün). `test-run-output.txt` geprüft: 1040 Tests, 0 Fehlschläge, 1 übersprungen (`AccountLiveServiceTests.testT20`, Live-Test ohne Umgebung); alle 52 `testA6T…` liefen. Umfang: 238 hinzu, 10 weg, zusammen 248 von 250 Zeilen in fünf Dateien, längste Funktion rund 36 Zeilen. 22 von 23 Kriterien belegt, AC-6 ausstehend (Simulator-Durchlauf lief noch).

Belege je Datei:
Code reference: SmartCart/Claude/OrderExecutor.swift:47 (Formprüfung, `.skip` der fünf anderen Arten), :73 (Ledger vor dem Anlegen, `missing`), :76 (Doppelte-Regel), :97 (ein Speichern, `rollback`), :101 (Kennungsliste und Ledger nach dem Speichern)
Code reference: SmartCart/Claude/OrderPuller.swift:54 (Kennung im ersten `withSession`), :62 (nicht ausführbare Art zählt zur Obergrenze), :65 (409 beim Melden wird fallen gelassen), :73 (Fehlerabbildung)
Code reference: SmartCart/Claude/ServiceClient.swift:87 (`claimOrder`, `putResult`, `X-Device`)
Code reference: SmartCart/Claude/TranscriptSender.swift:61 (`addedByClaude` an die Abschrift)
Code reference: SmartCart/Claude/TranscriptTrigger.swift:118 (erst senden, dann abholen; Speichern und Import nie)

Befunde:
- F001 MEDIUM edge_case: `version` wird mit `as? Int == 1` gelesen; `true` oder `1.0` gingen durch die zweite Wand (OrderExecutor.swift:47, :49).
- F002 LOW edge_case: `rollback()` verwirft bei einem Speicherfehler auch fremde ungespeicherte Änderungen des Hauptkontexts (OrderExecutor.swift:97).
- F003 LOW edge_case: Ein dauerhaftes 4xx außer 409 beim Melden beendet jeden Durchgang an diesem Auftrag bis zum Verfall (OrderPuller.swift:63).
- F004 LOW edge_case: `claudeAddedItemIDs` wächst ohne Verfall (OrderExecutor.swift:26).
- F005 LOW anti_pattern: `set(nil)` würde bei einem Kodierfehler das Ledger löschen (OrderExecutor.swift:29); unerreichbar.
- F006 LOW anti_pattern: A6-T38 prüft nur einzeilige `logger.`-Aufrufe (RestockTests/OrderPullerTests.swift:824).
- F007 LOW edge_case: Dauer eines Durchgangs ist nur durch 15 Aufträge mal Zeitlimit begrenzt (TranscriptTrigger.swift:118).

Vorläufig AMBIGUOUS: AC-6 ausstehend, F001 offen.

**Implementierer:** AC-6: Durchlauf A6-T44 liegt vor (`durchlauf-simulator.txt`, `durchlauf-01` bis `-09.png`): echter `tools/call add_items` an `/mcp`, nach dem Vordergrundwechsel `done` mit drei Zeilen `added`, Abschrift mit Menge, Einheit, Laden und `addedByClaude: true`; zweite Auslieferung desselben Auftrags legt nichts an; Doppel meldet `duplicate`; `check_off` bleibt offen; Gegenproben ohne Argumente und nach Abmelden holen nichts ab. F001: nicht behoben, begründet: Der Dienst nimmt nur `version` 1 an (`const: 1`), `1.0` ist nach JSON Schema dieselbe Zahl, `true` erreicht die App nie; das Zeilenbudget steht bei 248 von 250. F002: wie die Vorlage Loose Ends. F003: Die Spec-Tabelle nennt den Ausgang ausdrücklich; ein 4xx dort wäre ein Programmierfehler, den Überspringen verdecken würde. F004, F005, F007: hingenommen. F006: genau ein einzeiliger Aufruf (OrderPuller.swift:45). Alle sieben stehen als hingenommene Grenzen in `docs/context/projektwissen.md` und sind für A7 (#294) vorgemerkt.

### Runde 2
**Adversary:** AC-6 nach eigener Sichtung von Protokoll und Bildern 01, 02, 04 belegt (Bilder passen zum Protokoll: „Alle Listen sind leer“ → „Lidl · 3“ → „Lidl · 4“ ohne doppelte Lasagneplatten). `git diff --stat HEAD -- SmartCart/`: genau die fünf Dateien, 248 Zeilen, unverändert seit Runde 1. F001 auf LOW herabgestuft und als dokumentierte Grenze akzeptiert; F002 bis F007 akzeptiert. Keine neuen Befunde. Dienst 437 von 437, `server/` seit dem Lauf unverändert. Bedingung: Die Unit-Suite läuft im Qualitätstor noch einmal; ein Fehlschlag dort kippt das Urteil.

**Implementierer:** Einverstanden. Das Qualitätstor fährt die Suite mit diesem Protokoll als Checkliste; die Vormerkung für A7 steht in `docs/context/projektwissen.md`.

## Herkunft der Vorbedingungen

- A6-T1: Läden mit fester Kennung und Kaufdatensätze werden im Test angelegt, damit die Zuordnung ohne `storeID` eindeutig ist; die Aufträge selbst sind die unveränderten Beispiele aus `contracts/claude/valid/` und laufen durch den echten Abholer und die echte Ausführung.
- A6-T20b: Die Absturzfenster werden durch Löschen der Schlüssel nachgestellt (einziger Weg ohne echten Absturz).
- A6-T37: echte Kette über `TranscriptTrigger.startForApp` mit eigenem Ledger und eigener Kennung statt App-Gruppe und Schlüsselbund.
- A6-T44 (Simulator): Läden per vorhandenem Säe-Argument, Sitzung und Adresse per vorhandenen Debug-Argumenten aus `dev-up.sh`; der Auftrag entsteht über den echten MCP-Weg, nichts am Ausgangszustand der Aufträge ist von Hand gesetzt. Für die zweite Auslieferung wurde das Ergebnis in der Datenbank zurückgesetzt (stellt das Rückholen nach 10 Minuten nach).

## Verdict

**VERIFIED** (23 von 23 Kriterien belegt, einschließlich des Simulator-Durchlaufs; sieben LOW-Befunde begründet hingenommen und dokumentiert; keine Regression)

## Geprüfte Dateien

- sha256:53f57d3178da53edd672a97667ce92db9c31af70a36b50a77f3a2301a2924e30  SmartCart/Claude/OrderExecutor.swift
- sha256:1adb734e75c5de4950a7a6ce092f764dda1eaea66344155c08991eda5f0f6b8e  SmartCart/Claude/OrderPuller.swift
- sha256:c31b0bf7a0b3b0a28611778f636c429f08ffd20174580c7ab33f75dfef685edf  SmartCart/Claude/ServiceClient.swift
- sha256:b53676f79520e048c807db0cd7a81d5be3ffbf815aaefe580593bd7abe5ed377  SmartCart/Claude/TranscriptSender.swift
- sha256:5a4645f5c1063f681ecddcdadb7b4e55c23c41a9a0068a0e343d0cc56759310b  SmartCart/Claude/TranscriptTrigger.swift

## Prüfbasis

- base: 61811a5d7b8bd6c059acb1aede3544b0061914d0
- blob:5849d424c7c4fea3ed980734b0cad6f3c954bbb1  SmartCart/Claude/OrderExecutor.swift
- blob:f419b85a647c99acea06cf6c8008bdf51b07416e  SmartCart/Claude/OrderPuller.swift
- blob:fc386bbed0ea642c8650d5fcb2f570887b0443b5  SmartCart/Claude/ServiceClient.swift
- blob:1452f3f8e4a2a02b036c72b070d189df6f877cfd  SmartCart/Claude/TranscriptSender.swift
- blob:71432339bfc6486c7995cd856ffe51bd9c4e2247  SmartCart/Claude/TranscriptTrigger.swift
- fp:0450c8507f41ca65f19953e99d32b457593e75605b569145f16f21197001c4c6  SmartCart/Claude/OrderExecutor.swift
- fp:6aa503b8c53a3542b5f664e08d01205982f1cb07e3361bfbdb4591b366a0f684  SmartCart/Claude/OrderPuller.swift
- fp:0999b396a008a0d7a0743d6127a79f8306c2db51def5619fb812edf02dcbd296  SmartCart/Claude/ServiceClient.swift
- fp:89e1515557e41fa9c59a716fba072e60a2062c77c02962f3398cfa32d85173ca  SmartCart/Claude/TranscriptSender.swift
- fp:004b9f78ea8c12eb2fde27fa06b6c7b9d02ef10696c156d9fba19c9e5528affb  SmartCart/Claude/TranscriptTrigger.swift
