# Adversary Dialog — feat-327-kategorie-suche
Spec: docs/specs/services/assignment-service-keyword-index.md
Datum: 2026-12-07 08:44

## Checkliste
- [x] **AC-1:** Given der feste Namensbestand (Preiskatalog, alle Stichwörter und Endungen, Stichwort-Paare, Namen der bestehenden Kategorie-Tests, Sonderzeichen, NFD, Großschreibung, leerer Name) / When Referenzfassung im Testziel und Index im Simulator laufen / Then sind `bestFoodMatch`, `nonFoodMatch` (Stichwort, Kategorie, Ladentyp), die drei Mengen-Treffer, `category(for:)` und der Ladentyp aus `assignDetailed` für jeden Namen gleich (KI-T1 bis KI-T3, KI-T8).
- [x] **AC-2:** Given alle Stichwörter und Mengen / When der Bestandstest läuft / Then ist jedes Stichwort nicht leer, kleingeschrieben, in NFC, ein Skalar je Zeichen und höchstens 27 Zeichen lang (KI-T4).
- [x] **AC-3:** Given 1000 verschiedene Namen / When `category(for:)` für alle läuft / Then dauert es im Debug-Build unter 1 s, feste Schwelle (KI-T5).
- [x] **AC-4:** Given Namen mit Zeichen der Klassen Mn, Mc, Me, Cf, Hangul-Jamo oder nicht in NFC / When der Index befragt wird / Then wird der lineare Rückfallweg genommen und liefert das alte Ergebnis (KI-T6).
- [x] **AC-5:** Given die unveränderte und die geänderte Fassung / When je Aufruf in Debug und Release gemessen wird / Then stehen Vorher- und Nachher-Werte im Beleg; Ausgangswerte: 7,0 ms Debug und 3,3 ms Release je Aufruf.
- [x] **AC-6:** Given der Stand des Zweigs `feat-292-abschrift-senden` mit dieser Änderung in einer Wegwerf-Kopie / When A5-T18 läuft / Then steht das Ergebnis im Beleg und ist der Sitzung von #292 gemeldet; Test und Grenze (1 s) bleiben unverändert. Reicht es nicht unter 1 s, wird der Rest in `ClaudeTranscript.category(of:)` gemessen und gemeldet; er ist nicht Teil von #327.
- [x] **AC-7:** Given die gesamte Bestandssuite und der Release-Bau / When sie laufen / Then sind alle Tests grün (Testzahl und Fehlschläge geprüft, nicht nur „TEST SUCCEEDED“) und der Release-Bau ist grün; Signaturen, Typen und Sichtbarkeit der Listen sind unverändert.
- [x] **AC-8:** Given ein Prozess (App, Widget, Teilen-Erweiterung) / When mehrfach kategorisiert wird / Then baut sich der Index genau einmal auf (`static let shared`, `private init`; KI-T7 schlägt bei Aufbau je Aufruf an); Aufbauzeit und Speicher (Erwartung rund 3,5 MB, Grenze im Widget rund 30 MB) stehen als Messwert im Beleg.

## Dialog

### Runde 1
**Adversary:**
Sieben Angriffe gegen die Umsetzung, nur aus der Spec abgeleitet:
1. Laufen Index und alte Suche bei gleich langen oder überlappenden Stichwörtern auseinander?
2. Kann der Index Treffer auslassen (Mehrbyte-Zeichen, Kleinschreibung mit Längenänderung wie „İ“/„ẞ“, Voll-/Halbbreite)?
3. Ist die Testkorrektur zum Kelvin-Zeichen (U+212A) ein aufgeweichter Test?
4. Ist die zusätzliche Hilfsfunktion `storeTypeFlags` gleichwertig zu den drei alten Mengen-Prüfungen?
5. Nebenläufigkeit beim ersten Zugriff auf den Index?
6. Projekteintrag in allen Zielen, Umfang (±250 Zeilen), Funktionslänge (≤ 50 Zeilen)?
7. Passt der Gesamtlauf zeitlich zu den aktuellen Quellen, ist es ein echtes Grün?

**Implementierer:**
1. Nein. `beats` wählt das längere Stichwort, bei gleicher Länge die frühere Listenposition; doppelte Stichwörter behalten den ersten Eintrag. Jeder Kandidat wird mit `nameLower.contains(keyword)` bestätigt, der Index kann also nichts Falsches hinzufügen. Code reference: SmartCart/Services/KeywordIndex.swift:124, Code reference: SmartCart/Services/KeywordIndex.swift:104
2. Nur bei Namen, die nicht in NFC sind oder Mn/Mc/Me/Cf/Hangul-Jamo enthalten; genau diese schickt `isIndexable` auf den linearen Weg. Code reference: SmartCart/Services/KeywordIndex.swift:78
3. Echte Korrektur: `"\u{212A}äse".lowercased()` ist „käse“ (Skalare 6b e4 73 65) und damit indexierbar. Der neue Test prüft zusätzlich die Gleichheit mit der Referenz auf dem Indexweg, die ungekleinerte Form bleibt im Nicht-indexierbar-Test. RestockTests/KeywordIndexLookupTests.swift:65
4. Ja. Gleiche Reihenfolge in `category(for:)`, in `assignDetailed` weiterhin nur bei `mappedGroup == nil`; Rückfall `linearContainsAny` wortgleich. Code reference: SmartCart/Services/AssignmentService+Category.swift:532, Code reference: SmartCart/Services/AssignmentService.swift:196
5. `static let shared` mit `private init`; 64 gleichzeitige Erstzugriffe unter ThreadSanitizer (-O, 5 Läufe) ohne Meldung. Code reference: SmartCart/Services/KeywordIndex.swift:31
6. `KeywordIndex.swift` steht in App, Widget, Teilen-Erweiterung und Testziel. App-Code 127 Zeilen neu plus +36/−9, längste Funktion `init` mit rund 38 Zeilen. Signaturen von `bestFoodMatch`/`nonFoodMatch` unverändert. Code reference: SmartCart/Services/AssignmentService+Category.swift:526, Code reference: SmartCart/Services/AssignmentService+NonFoodCategories.swift:912
7. Lauf von 08:41:38, letzte Quelländerung 08:38:06. „Executed 953 tests, with 1 test skipped and 0 failures“, `** TEST SUCCEEDED **`; übersprungen ist `AccountLiveServiceTests.testT20` (`XCTSkip` ohne lokalen Dienst, ohne Bezug zu #327). Release-Bau `BUILD SUCCEEDED`. docs/artifacts/feat-327-kategorie-suche/test-run-output.txt

### Runde 2
**Adversary:**
Eigener, unabhängiger Lauf: swiftc-Programm (-O) aus `KeywordIndex.swift`, den AssignmentService-Dateien und `KeywordReference.swift`; ruft `bestFoodMatch`, `nonFoodMatch`, `storeTypeFlags` und `category(for:)` direkt auf und vergleicht je Name mit `KeywordReference.outcome`/`flags`. Bestand: 5200 Stichwörter in je sechs Formen, Zufallsnamen aus 1 bis 5 Teilen (Stichwörter, Anfänge, Überlappungen, „İ“, „ẞ“, Kelvin, Å, Ω, Voll-/Halbbreite, Thai/Lao, Hautfarben, Flaggen, ZWJ-Emoji, Zeilenumbrüche), leerer Name, Namen mit 1800 und 3000 Zeichen. Hält die Gleichheit?

**Implementierer:**
Ja, überall `bad=0`: Lauf A (Startwert 99, 40.000 Zufallsnamen), Läufe B bis D (Startwerte 11, 12, 13, je 15.000), Stichwort-Schleife 31.204 Namen; zusammen rund 147.000 Namen, davon rund 14 bis 15 % über den Rückfallweg. Gegenprobe: mit umgekehrter Gleichstandsregel (`>` statt `<`) meldet das Programm sofort Abweichungen, es ist also nicht blind. Nicht erbracht: Namen mit 120.000 und 200.000 Zeichen (lineare Referenz zu langsam, Lauf abgebrochen); Gleichheit ist bis 3000 Zeichen belegt. Messwerte zu AC-5, AC-6, AC-8: docs/artifacts/feat-327-kategorie-suche/messwerte.md

Befunde (alle LOW, kein Eingriff in den Code nötig):
- F001 LOW anti_pattern: `contains` je Kandidat auf dem ganzen Namen; Zeitverhalten bei extrem langen Namen nicht gemessen. Evidence: SmartCart/Services/KeywordIndex.swift:104. Remediation: keine, Namen über 1000 Zeichen kommen nicht vor.
- F002 LOW anti_pattern: `storeTypeFlags(forLowercased:)` stand nicht namentlich in der Spec. Evidence: SmartCart/Services/AssignmentService+Category.swift:532. Remediation: Satz in der Spec ergänzt (Changelog 2026-12-07).
- F003 LOW edge_case: Vorher-Werte der Messung (rund 2 ms Debug) liegen unter den Ausgangswerten der Spec (7,0 ms); Nachher-Werte davon unberührt. Evidence: messwerte.md, Abschnitt AC-5. Remediation: im Issue offen nennen.
- F004 LOW edge_case: A5-T18 wurde auf einem Zwischenstand von #292 gemessen (committeter Zweig plus Arbeitsstand 08:40 Uhr MEZ). Evidence: messwerte.md, Abschnitt AC-6. Remediation: nach dem Merge der Sitzung von #292 melden, sie wiederholt den Test auf ihrem echten Stand.

## Fundstellen

Code reference: SmartCart/Services/AssignmentService+Category.swift:526
Code reference: SmartCart/Services/AssignmentService+Category.swift:532
Code reference: SmartCart/Services/AssignmentService+NonFoodCategories.swift:912
Code reference: SmartCart/Services/AssignmentService.swift:196
Code reference: SmartCart/Services/KeywordIndex.swift:31
Code reference: SmartCart/Services/KeywordIndex.swift:78
Code reference: SmartCart/Services/KeywordIndex.swift:104
Code reference: SmartCart/Services/KeywordIndex.swift:124

## Herkunft der Vorbedingungen

Keine gesäten Vorbedingungen: Die Prüfungen laufen gegen die echten Stichwortlisten und den Preiskatalog der App; der Gegenprüfer hat seine Namen selbst erzeugt und die Referenzfassung unabhängig von den Tests aufgerufen.

## Verdict
**VERIFIED**

Der Index liefert für rund 147.000 erzeugte Namen exakt die Ergebnisse der linearen Referenz, die Gegenprobe mit eingebautem Fehler schlägt an, die Suite ist mit 953 Tests, 0 Fehlschlägen und grünem Release-Bau belegt. Checkliste 8/8, Befunde F001 bis F004 nur LOW.

## Geprüfte Dateien

- sha256:fb4b7a4dc3fb0483de87b11319fd6d567cc1478e6a7f9804383189e9813e4eb9  SmartCart/Services/AssignmentService+Category.swift
- sha256:a943083ee522f93dc01a04b358ed738363f42bfd7fca7282f0c3cc4cf850146d  SmartCart/Services/AssignmentService+NonFoodCategories.swift
- sha256:c90f897f13182ca2aa7a733892a2fa132861e7fc301cf61fac438eeeae9ef08a  SmartCart/Services/AssignmentService.swift
- sha256:ee6659649b9e111d82c60022cff3542f55b5e86a5b59012b2d79da02045c0125  SmartCart/Services/KeywordIndex.swift

## Prüfbasis

- base: d26e7e4e368c692728f13d740fca490e2ac431c8
- blob:dceee3c334d4995999ad516d2c26f8c227f77edf  SmartCart/Services/AssignmentService+Category.swift
- blob:4cddf58f76d679a568cdbff100725633716c75f7  SmartCart/Services/AssignmentService+NonFoodCategories.swift
- blob:57b18957095e40124dd421e149bf50610a868d85  SmartCart/Services/AssignmentService.swift
- blob:aa002a54e71278a04c0c87ec07213a19f1c8bcdc  SmartCart/Services/KeywordIndex.swift
- fp:ffa791f5b2aa9d10430f1ea3aec07d2f52b0a033ed034b7ee88b99abf52fe897  SmartCart/Services/AssignmentService+Category.swift
- fp:c3695e139a83f6a0b0dad4c493dca975b050e5d6a8ccd3cb8591d345ce0c4b0d  SmartCart/Services/AssignmentService+NonFoodCategories.swift
- fp:bbfcec17670d5189198d6ccd4a7f024cb78ae76b74457c4780e2e8af0fe354b7  SmartCart/Services/AssignmentService.swift
- fp:d537651cf6bfbff143cbd31bb11643506ac5f545891e0e9c2caaf4f74ad38b51  SmartCart/Services/KeywordIndex.swift
