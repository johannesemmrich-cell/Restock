# Adversary Dialog — fix-345-einheit-schreibweise
Spec: docs/specs/fast/fix-345-einheit-schreibweise.md
Datum: 2026-12-11 03:18

## Checkliste
- [x] **Input:** Auftrag `update_item` mit `fields.unit` in beliebiger Schreibweise.
- [x] **Output:** `done` nur bei wirklicher Änderung, sonst `rejected`/`invalid`.
- [x] **Side effects:** keine neuen; kein neues Feld, kein Schema-Schritt, keine Änderung an Dienst oder Oberfläche.
- [x] **AC-1:** Given ein Artikel mit Einheit „EL“ / When ein Auftrag `unit: "EL"` oder `unit: "el"` ausgeführt wird / Then ist das Ergebnis `invalid`, und Einheit und `lastModified` bleiben unverändert
- [x] **AC-2:** Given ein Artikel ohne Einheit / When ein Auftrag `unit: "EL"` bzw. `unit: "Dosen"` ausgeführt wird / Then steht die Einheit genau so am Artikel, wie die Schnell-Eingabe sie behält
- [x] **AC-3:** Given ein Artikel mit Einheit „EL“ / When ein Auftrag `unit: "el"` und eine neue Menge nennt / Then ändert sich nur die Menge, und die Einheit bleibt „EL“
- [x] **AC-4:** Given ein Artikel mit anderer Einheit / When ein Auftrag `unit: "G"` oder `unit: "KG"` ausgeführt wird / Then wird das Maßkürzel klein gespeichert („g“, „kg“), damit der Vergleich in der Zeile weiter greift

## Dialog

### Runde 1
**Adversary:** Ist die Einheit wirklich nur bei echter Änderung ein `done`? Gegenprobe: gleiche Einheit in anderer Schreibweise ("el","El","EL" bei "EL"), leere Einheit bei leerem Artikel, Maßkürzel "KG" bei "kg", Menge plus gleiche Einheit.
**Implementierer:** Code reference: SmartCart/Claude/OrderExecutor+Items.swift:58-61 liefert `nil` (keine Änderung), sobald `named.lowercased() == item.unit.lowercased()`; leer gegen leer ist gleich, also keine Änderung (wie vorher). Test Code reference: RestockTests/OrderExecutorItemsTests.swift:477 (`testA7E345_TheSameUnitInAnotherSpellingIsNoChange`) prüft "EL","el","El" gegen "EL": `invalid`, Einheit, Container, Speichern und Abgleich unverändert; rot vorher (test-red-output.txt Zeilen 5-9), grün danach (green-targeted.txt: 57 Tests, 0 Fehler). AC-1 und Output bewiesen. Mit Menge 7 und "el": `changed` enthält quantity/amount, nicht unit, Einheit bleibt "EL" (AC-3, Zeile 58-67: bei `unit == nil` wird die Einheit nicht angefasst).
**Adversary:** Neue Einheit und Maßkürzel: wird "Dosen" wie die Schnell-Eingabe gespeichert, "G"/"KG"/"cL" klein? Was ist mit Preisneuberechnung?
**Implementierer:** `testA7E345_ANewUnitKeepsTheQuickAddSpelling` vergleicht "EL","Dosen","Gramm" mit `QuickAddParser.parse(...)` und prüft alle sieben Maßkürzel in Großschreibung gegen die Klein-Form; `testA7F002` unverändert grün. Maßkürzel-Menge im Code (Zeile 57) deckt genau `kg g mg l ml cl dl`. Preis: `applyPriceEdit` (EditItemView.swift:450) wird mit `oldUnit` aufgerufen; Zweig "Einheit geändert" greift nur bei `oldUnit != item.unit`. Eine reine Schreibweisenänderung kann nicht mehr dorthin gelangen (unit == nil), und `PriceEstimator.resolve`/`unitDivisor` (ShoppingItem.swift:627) sowie `PriceCatalog.perUnitPrice` (PriceCatalog.swift:271) vergleichen mit `lowercased()`, "EL"/"Dosen" ändern also keine Preise gegenüber "el". Kein Befund. AC-2, AC-4 belegt.

### Runde 2
**Adversary:** Andere Stellen mit exaktem Einheitenvergleich, die nun anders greifen? Aufrufer ohne `now`? Altbestand? Abschrift?
**Implementierer:** Exakte Vergleiche im App-Code: ItemRow.swift:46 (`unit == "g"`), ReceiptScannerView.swift:276 (`!= "g"`), AIPriceEstimationService:165-168 (`kg`,`l`,`stk`, eigene Daten): alle betreffen nur Maßkürzel, die `update_item` weiter klein schreibt; `unitBucket` (ShoppingItem.swift:388) und `QuantityStepperField:17` normalisieren mit `lowercased()`. Quick-Add selbst erhält die Schreibweise ("200G" bleibt "G"), `update_item` normalisiert Maßkürzel also strenger; das ist Spec-Entscheidung AC-4. Aufrufer: `update(_:_:at:)` hat zwei Aufrufer, `fits` (ohne `now`, nur Prüfung, Zeile 46) und die Ausführung (Zeile 24, mit `now`); beide gehen durch dieselbe `unit`-Berechnung vor jeder Schreibung, `guard changes, let now` liefert ohne `now` nur `changes`, also keine Abweichung zwischen Prüfung und Ausführung. Altbestand "KG"/"G" mit Auftrag "kg"/"g": keine Änderung (Known Limitation). Altbestand "kg" mit Auftrag "KG": keine Änderung. Leere Einheit auf "EL"-Artikel: `named=""` ungleich "el", gilt nicht als Maßkürzel, wird `""` gesetzt (Einheit entfernt, Preis neu). Der Validator (OrderExecutor.swift:145) erlaubt leer oder bekannte Einheit (case-insensitiv) bis 20 Zeichen, sonst `invalid`; Leerraum-Varianten (" EL") sind unbekannt und `invalid`. Abschrift: Einheit steht jetzt als "EL" statt "el", genau wie nach einer Schnell-Eingabe; auf Serverseite war kein Vergleich nötig (keine Treffer für Einheit-Normalisierung im Repo-Server, `unit` darf frei sein). Texte: Vertrag (claude-verbindung.md Zeile 322) und Spec Auftragsausführung (Zeile 148-149, Changelog 408) nennen "wie genannt, Maßkürzel klein, nur andere Schreibweise keine Änderung" und passen zum Code; Test `testA7T12b` erwartet jetzt "Dose".
**Adversary (offen):** Die Beweisdatei green-full.log heißt "full", ist aber ein Lauf mit `-only-testing:RestockTests/OrderExecutorItemsTests` (57 Tests). Die Definition of Done verlangt "volle Unit-Suite grün".
**Implementierer:** Bestätigt, kein Gesamtlauf vorhanden. Die Änderung berührt nur `update(_:_:at:)`; Aufrufer und Vergleiche oben zeigen kein Risiko außerhalb der Klasse. Befund F001 (MEDIUM, Nachweis) bleibt: ein voller Unit-Lauf ist vor dem Schließen nachzureichen.

### Runde 3
**Adversary:** F001 verlangte einen vollen Unit-Lauf. test-run-output.txt: Gesamtlauf RestockTests ohne Klassenfilter, 1187 Tests, 2 übersprungen, 0 Fehlschläge, TEST SUCCEEDED (Zeilen 3100-3110); 1185 Test Cases passed.
**Implementierer:** Die 2 übersprungenen Tests sind live-/umgebungsabhängig (u. a. TranscriptResignInLiveTests, braucht lokalen Dienst) und stehen nicht im Zusammenhang mit update_item; die 57 OrderExecutorItems-Tests laufen im Gesamtlauf grün mit. F001 ist erledigt.

## Findings

Finding:
  ID: F001
  Severity: MEDIUM
  Category: spec_violation
  Code reference: RestockTests/OrderExecutorItemsTests.swift:477
  Description: Der als "green-full.log" benannte Lauf umfasst nur `OrderExecutorItemsTests` (57 Tests, Aufruf mit `-only-testing:RestockTests/OrderExecutorItemsTests`), keine volle Suite.
  Spec requirement: Definition of Done — "volle Unit-Suite grün"
  Conflict: Für die Gesamtsuite liegt kein Nachweis vor. Code-Risiko ist nach Aufruferprüfung gering (nur eine private Funktion, zwei Aufrufer in derselben Datei).
  Status: ERLEDIGT in Runde 3 (voller Lauf 1187 Tests, 0 Fehlschläge, 2 übersprungen).
  Remediation: Vollen Unit-Lauf über scripts/qa-unit-tests.sh fahren (Hauptsitzung) und das Log in docs/artifacts ablegen.

## Confirmations

Confirmation:
  AC: AC-1
  Code reference: SmartCart/Claude/OrderExecutor+Items.swift:60
  Evidence: gleiche Einheit ohne Rücksicht auf Schreibweise gibt nil, kein changes, `invalid`; Test Zeile 477 rot vorher, grün danach.
  Status: CONFIRMED

Confirmation:
  AC: AC-2
  Code reference: SmartCart/Claude/OrderExecutor+Items.swift:60
  Evidence: nicht-Maßkürzel werden als `named` übernommen; Test gleicht mit QuickAddParser.parse ab.
  Status: CONFIRMED

Confirmation:
  AC: AC-3
  Code reference: SmartCart/Claude/OrderExecutor+Items.swift:68
  Evidence: `if let unit { item.unit = unit }` schreibt bei gleicher Einheit nichts; Menge ändert sich, Einheit bleibt "EL".
  Status: CONFIRMED

Confirmation:
  AC: AC-4
  Code reference: SmartCart/Claude/OrderExecutor+Items.swift:57
  Evidence: Maßkürzel-Menge gibt `lower`; Test prüft G, KG, Mg, L, ML, cL, DL; testA7F002 grün.
  Status: CONFIRMED

Confirmation:
  AC: Input/Output/Side effects
  Code reference: RestockTests/OrderExecutorItemsTests.swift:500
  Evidence: Diff berührt nur eine private Funktion, Tests und zwei Textstellen; kein Schema, kein Dienst, keine Oberfläche (git diff --stat efb9e74..HEAD). Output `done` nur bei Änderung (Zeile 62-63).
  Status: CONFIRMED

## Herkunft der Vorbedingungen

Kein Sprachprofil konfiguriert (`precondition_origins.default_lang`); keine Tabelle angehängt. Eigene Prüfung: `item.unit` wird in Produktion von EditItemView.save, QuickAdd, ReceiptScannerView (setzt "g") und CommunityPriceService (unitOverride) geschrieben; Bedingung davor jeweils Nutzeraktion bzw. Lernen aus Bon/Community; der Auftragsweg (OrderExecutor+Items.swift:68) schreibt nur nach bestandener Prüfung `changes`. Test für diesen Weg: `testA7E345_TheSameUnitInAnotherSpellingIsNoChange` und `testA7E345_ANewUnitKeepsTheQuickAddSpelling`.

## Verdict
**VERIFIED**
Alle 7 Punkte belegt; voller Lauf 1187 Tests, 0 Fehlschläge, 2 übersprungen (live/umgebungsabhängig, ohne Bezug); F001 erledigt.

## Geprüfte Dateien

- sha256:c5f54386c71fd30dc0a7ccefec60a30b08fba2fb178ec55184f00187431cd6d4  RestockTests/OrderExecutorItemsTests.swift
- sha256:8aceb9c1b3849bde250f98ba5b0f305fa95182aafc3d04e8a0c6967edc2a4956  SmartCart/Claude/OrderExecutor+Items.swift

## Prüfbasis

- base: efb9e74a11471ad2a2c7c7e40871790f8b74607f
- blob:f856b7098ca5d6e8de3014488fa0f4a0c0306ca0  RestockTests/OrderExecutorItemsTests.swift
- blob:ea0021497bb858503c601cd5dd32a16a06ab6e77  SmartCart/Claude/OrderExecutor+Items.swift
- fp:c9587829d1bb8899ee68510929f3760f3e0b63a46ab666f2985b75be6d057bca  RestockTests/OrderExecutorItemsTests.swift
- fp:2ff9560d8316f3365c52d258062f3ba8288abfc73c05e4b24f51d811d4e10aeb  SmartCart/Claude/OrderExecutor+Items.swift
