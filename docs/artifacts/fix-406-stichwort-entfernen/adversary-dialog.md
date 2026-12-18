# Adversary Dialog — fix-406-stichwort-entfernen
Spec: docs/specs/views/station-keyword-remove-hint.md
Datum: 2026-12-18 10:26

## Checkliste
- [x] **AC-1:** Given ein Gang mit mindestens einem Stichwort / When die Gang-Detailansicht geöffnet wird / Then steht unter den Stichwörtern die Fußzeile „Zum Entfernen nach links wischen.“ mit der Accessibility-ID `stationSetup.keyword.removeHint`. (X4a)
- [x] **AC-2:** Given ein Gang ohne Stichwörter / When die Gang-Detailansicht geöffnet wird / Then ist die Fußzeile nicht vorhanden, und die Zeile „noch leer“ steht wie bisher da. (X4b)
- [x] **AC-3:** Given ein Gang mit genau einem Stichwort / When dieses Stichwort per Wischen nach links und „Löschen“ entfernt wird / Then verschwindet die Fußzeile, sobald die Liste leer ist. (X4c)
- [x] **AC-4:** Given eine sichtbare Eingabemeldung (Hinweis, Doppelt oder Ungültig) in der Stichwort-Section / When die Meldung angezeigt wird / Then bleibt die Fußzeile zugleich sichtbar, und die Meldungszeile behält ihre bisherigen IDs und Texte. (X4d)
- [x] **AC-5:** Given die deutsche und die englische Oberfläche / When der Schlüssel `station.setup.keyword.removeHint` aufgelöst wird / Then lautet er „Zum Entfernen nach links wischen.“ bzw. „Swipe left to remove.“ ohne Platzhalter, und `LocalizationKeyParityTests` bleibt grün.
- [x] **AC-6:** Given ein Stichwort in einem Gang / When es wie bisher per Wischen nach links und „Löschen“ entfernt wird / Then funktioniert das unverändert ohne Rückfrage; der bestehende Test X3 bleibt grün, und es gibt keinen zusätzlichen Knopf oder Modus zum Entfernen.
- [x] **AC-7:** Given die Änderung / When Modell, Logik und Speicherung betrachtet werden / Then sind `StoreCategories`, `Store`, `StationConfig`, Schema und CloudKit unberührt, und alle Bestandstests bleiben grün.

## Dialog

### Runde 1
**Adversary:** Diff origin/main...HEAD: 4 Code-Dateien (StationSetupView, de/en Localizable.strings, StationSetupExtrasUITests), kein Store/StoreCategories/StationConfig/Schema. Gruen-Lauf per grep: StationSetupExtrasUITests 14 Tests 0 Failures (green-targeted.txt:6825), LocalizationKeyParityTests 4/4 (green-targeted.txt:64).
Finding F001: Severity MEDIUM, Category edge_case. Code reference: RestockUITests/StationSetupExtrasUITests.swift:456. X4d zieht die Liste hoch, prueft am Ende aber nur `removeHint.exists` und `notice.exists`, nicht `isHittable`. Die Schleife bricht zwar bei isHittable ab, doch nach 4 Versuchen ohne Erfolg besteht der Test trotzdem, solange das Element im Baum steht (auch ausserhalb des sichtbaren Rands). Die Aussage "bleibt sichtbar" ist damit schwaecher als der Spec-Wortlaut (AC-4 "sichtbar"). Remediation: letzte Pruefung auf isHittable (oder frame innerhalb Fenster) umstellen.
Confirmation AC-1: Code reference SmartCart/Views/Store/StationSetupView.swift:675 - Footer nur bei `!station.keywords.isEmpty`, ID stationSetup.keyword.removeHint (Zeile 680); X4a prueft Label (Test Zeile 449).
Confirmation AC-2: Code reference SmartCart/Views/Store/StationSetupView.swift:683 - leerer Zweig EmptyView; "noch leer" (Zeile 646) unveraendert; X4b.
Confirmation AC-3: Code reference SmartCart/Views/Store/StationSetupView.swift:675 - Footer haengt reaktiv an station.keywords; X4c wartet auf Verschwinden.
Confirmation AC-4: Code reference SmartCart/Views/Store/StationSetupView.swift:672 - Meldungszeile (messageRow, messageID) unveraendert, Footer ist eigener Footer-Slot der Section.
Confirmation AC-5: Code reference SmartCart/Resources/de.lproj/Localizable.strings:476 und en.lproj/Localizable.strings:476 - Texte woertlich, kein Platzhalter, Parity 4/4.
Confirmation AC-6: Code reference SmartCart/Views/Store/StationSetupView.swift:652 - swipeActions/remove unveraendert (Diff enthaelt nur den Footer); kein neuer Knopf.
Confirmation AC-7: Code reference SmartCart/Views/Store/StationSetupView.swift:675 - git diff --name-only zeigt nur die 4 genannten Dateien; keine Modell-/Store-/Schema-Dateien.
**Implementierer:** (nicht beteiligt)

### Runde 2
**Adversary:** Nachgesetzt: Seiteneffekte. Footer wird per Text mit .font(.footnote)/.foregroundStyle(.secondary) selbst gestylt, ueberschreibt Systemstil (Sicht hell/dunkel laut Spec geprueft, Entwurf-PNGs vorhanden). Der Zweig `else { EmptyView() }` erzeugt keinen Leerraum. Keine weiteren Strings-Stellen (grep removeHint: nur 4 Treffer). Das onChange-scrollTo bezieht sich weiter auf die Meldungszeile; Footer unter Tastatur ist in der Spec als akzeptiertes Risiko genannt, daher kein Befund. Testkorrektur X4d schwaecht nur im oben genannten Punkt (F001); sie verlangt weiterhin Meldung und Hinweis zugleich im Baum. Zahlen selbst nachgezaehlt, nicht neu gelaufen (kein eigener Testlauf noetig).
Finding F002: Severity LOW, Category anti_pattern. Code reference: SmartCart/Views/Store/StationSetupView.swift:678. Fonts/Farbe manuell gesetzt statt Systemfooter; kann bei Dynamic Type abweichen. Remediation: optional entfernen, wenn Sichtpruefung identisch.
**Implementierer:** (nicht beteiligt)

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`)

## Nachtrag: Behebung F001 (Orchestrator, 2026-12-18)

- F001 behoben: X4d prüft den Hinweis jetzt mit `isHittable` statt `exists`. Die Meldung bleibt bei `exists` (nach dem Ziehen meldet XCUITest sie als nicht antippbar; AC-4 verlangt, dass sie neben dem Hinweis nicht verschwindet, Kommentar im Test).
- Beleg: Einzellauf X4 grün, `docs/artifacts/fix-406-stichwort-entfernen/green-x4-hittable.txt` (1 Test, 0 Fehlschläge).
- Code reference: RestockUITests/StationSetupExtrasUITests.swift:461
- F002 (LOW, eigener Footer-Stil) bewusst belassen: Spec schreibt `.footnote`/`.secondary` ausdrücklich vor; Sichtprüfung hell/dunkel in Phase 7.

## Verdict

VERDICT: VERIFIED

Code reference: RestockUITests/StationSetupExtrasUITests.swift:456
Code reference: SmartCart/Views/Store/StationSetupView.swift:675
Code reference: SmartCart/Resources/de.lproj/Localizable.strings:476

## Geprüfte Dateien

- sha256:5884892590d7258a9435e670c5790269cf74e66f2b027316ec8eb02b1a168230  RestockUITests/StationSetupExtrasUITests.swift
- sha256:2e837d8a72657ed5c185dfa88f46acaac46e64c9a24483f63cd2a2158c0927c7  SmartCart/Resources/de.lproj/Localizable.strings
- sha256:dbd1394169137b10b9dd1bdc54707c696d1a2a0e0b5db6a1f5d4a644be962e41  SmartCart/Views/Store/StationSetupView.swift

## Prüfbasis

- base: 5f75c3e27d6c7990bd4d876b61937576c2e4bef2
- blob:93880c87b032af4ed18b9d66c3cba0d1acc18007  RestockUITests/StationSetupExtrasUITests.swift
- blob:648f6aa6ba4561fdaec3bfbc1298e6bd51d54ca7  SmartCart/Resources/de.lproj/Localizable.strings
- blob:a09dfc3fecaed4a5a5c022b6ec51ecd9b18a154a  SmartCart/Views/Store/StationSetupView.swift
- fp:bd36e16625f722790d01e49dd2c3196f2d600ef31c178dbf4edbd9fe02140958  RestockUITests/StationSetupExtrasUITests.swift
- fp:3bf5911457b44d0b499f5b4976831139c64cda9b6fadd767f45b52f49c2a8d2e  SmartCart/Resources/de.lproj/Localizable.strings
- fp:f326983e582675f639ae8bb394cb67a933f3dc816f03b179635c9524dd0fb49f  SmartCart/Views/Store/StationSetupView.swift

## Geprüfte Dateien

- sha256:f5c9f011d78c9b1c6a9c696395efaa7c046cb2808cde17772bb1fc1a7fb6a1e6  RestockUITests/StationSetupExtrasUITests.swift
- sha256:2e837d8a72657ed5c185dfa88f46acaac46e64c9a24483f63cd2a2158c0927c7  SmartCart/Resources/de.lproj/Localizable.strings
- sha256:dbd1394169137b10b9dd1bdc54707c696d1a2a0e0b5db6a1f5d4a644be962e41  SmartCart/Views/Store/StationSetupView.swift

## Prüfbasis

- base: 5f75c3e27d6c7990bd4d876b61937576c2e4bef2
- blob:657530fbf4558d8f7af4fdcdfc052df14b91d0d2  RestockUITests/StationSetupExtrasUITests.swift
- blob:648f6aa6ba4561fdaec3bfbc1298e6bd51d54ca7  SmartCart/Resources/de.lproj/Localizable.strings
- blob:a09dfc3fecaed4a5a5c022b6ec51ecd9b18a154a  SmartCart/Views/Store/StationSetupView.swift
- fp:995e1f9be7875b31c61c9af1e6e4e13096d0f8e5a94efbef7854259c75e884d9  RestockUITests/StationSetupExtrasUITests.swift
- fp:3bf5911457b44d0b499f5b4976831139c64cda9b6fadd767f45b52f49c2a8d2e  SmartCart/Resources/de.lproj/Localizable.strings
- fp:f326983e582675f639ae8bb394cb67a933f3dc816f03b179635c9524dd0fb49f  SmartCart/Views/Store/StationSetupView.swift

## Geprüfte Dateien

- sha256:f5c9f011d78c9b1c6a9c696395efaa7c046cb2808cde17772bb1fc1a7fb6a1e6  RestockUITests/StationSetupExtrasUITests.swift
- sha256:2e837d8a72657ed5c185dfa88f46acaac46e64c9a24483f63cd2a2158c0927c7  SmartCart/Resources/de.lproj/Localizable.strings
- sha256:dbd1394169137b10b9dd1bdc54707c696d1a2a0e0b5db6a1f5d4a644be962e41  SmartCart/Views/Store/StationSetupView.swift

## Prüfbasis

- base: 5f75c3e27d6c7990bd4d876b61937576c2e4bef2
- blob:657530fbf4558d8f7af4fdcdfc052df14b91d0d2  RestockUITests/StationSetupExtrasUITests.swift
- blob:648f6aa6ba4561fdaec3bfbc1298e6bd51d54ca7  SmartCart/Resources/de.lproj/Localizable.strings
- blob:a09dfc3fecaed4a5a5c022b6ec51ecd9b18a154a  SmartCart/Views/Store/StationSetupView.swift
- fp:995e1f9be7875b31c61c9af1e6e4e13096d0f8e5a94efbef7854259c75e884d9  RestockUITests/StationSetupExtrasUITests.swift
- fp:3bf5911457b44d0b499f5b4976831139c64cda9b6fadd767f45b52f49c2a8d2e  SmartCart/Resources/de.lproj/Localizable.strings
- fp:f326983e582675f639ae8bb394cb67a933f3dc816f03b179635c9524dd0fb49f  SmartCart/Views/Store/StationSetupView.swift
