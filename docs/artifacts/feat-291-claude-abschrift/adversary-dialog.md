# Adversary Dialog — feat-291-claude-abschrift
Spec: docs/specs/services/claude-abschrift.md
Datum: 2026-12-06 12:04

## Checkliste
- [x] Eingabe: Läden, alle Artikel, alle Kaufdatensätze, Zeitpunkt; optional Filterzustand, Kennungen „über Claude“, Kalender.
- [x] Ausgabe: `ClaudeTranscript`; `encode` liefert JSON mit sortierten Schlüsseln, das dem Schema entspricht.
- [x] Nebenwirkungen: keine. Das Banner zeigt dieselben Vorschläge wie vorher.
- [x] **AC-1:** Given App-Daten mit Läden, offenen, abgehakten und fälligen Artikeln / When `make` die Abschrift erzeugt und `encode` sie schreibt / Then hat jedes Objekt alle Pflicht- und nur erlaubte Schlüssel des Schemas, Zeitpunkte und Kennungen passen auf dessen Muster und die Schlüssel sind sortiert (Tests 4, 11).
- [x] **AC-2:** Given die gültigen Beispiele `contracts/claude/valid/transcript*.json` / When sie mit `decode` gelesen und mit `encode` geschrieben werden, und When `make` aus passenden App-Daten rechnet / Then entsteht dasselbe JSON, und `transcript.json` (ohne `dueSoon`) sowie `transcript-leer.json` entstehen aus den App-Daten (Tests 1–3).
- [x] **AC-3:** Given Kaufdatensätze mit fälligen Artikeln, davon einer ausgeblendet, einer mit „Hab noch“ verschoben, einer schon offen auf einer Liste und einer per ✕ verworfen / When `make` rechnet / Then enthält `dueSoon` nur die übrigen, aus `HabitService.dueSoonItems` und derselben Filterfunktion `bannerItems`, die auch das Banner nutzt (Tests 6, 7).
- [x] **AC-4:** Given Artikel mit Foto, Mitgliedernamen (`addedBy`, `completedBy`, `assignedTo`) und Bon-Preis / When die Abschrift geschrieben wird / Then enthält das JSON keinen dieser Werte und keinen passenden Schlüssel, je Feld ein eigener Test (Test 5).
- [x] **AC-5:** Given Artikel in einem Laden mit Gängen und in einem Laden ohne Gänge / When `make` rechnet / Then ist `category` der Gang bzw. „Sonstiges“ bzw. die angezeigte Kategorie, gleich der Anzeige in der Liste (Test 8).
- [x] **AC-6:** Given ein deaktivierter Laden mit Artikeln und abgehakte Artikel innerhalb und außerhalb von 7 Tagen / When `make` rechnet / Then fehlt der Laden samt Artikeln und `recentlyCompleted` enthält nur die Artikel der letzten 7 Tage, jüngste zuerst (Tests 9, 10).
- [x] **AC-7:** Given die Startseite mit Nachkauf-Banner / When `refreshDueSoon` die herausgelöste Regel nutzt / Then zeigt das Banner dieselben Vorschläge wie vorher (bestehende `ReplenishmentUITests` grün).

## Dialog

### Runde 1
**Adversary:** Prüfung aller Punkte der Checkliste am Code (Diff `debb7ce..HEAD`), an den Testbelegen
(`test-full-unit.txt`: 875 Unit-Tests, 0 Fehler, darin alle 15 `ClaudeTranscriptTests` „passed“; 10
`ReplenishmentUITests` „passed“, Zeilen 2328–2877) und am Strukturtest `python3 scripts/test_claude_contract.py`
(8 Tests, OK, selbst ausgeführt am 2026-12-06). Kein xcodebuild-Lauf durch mich (Auflage).

Fragen Runde 1:
1. Schreibt `make` irgendetwas? `BannerState.current()` und `ReplenishmentItemIdentity.current` werden gelesen — wird
   dabei geprunt oder migriert wie in `HomeView.refreshDueSoon()`?
2. Ist die Pending-Menge identisch mit der des Banners (aktive Läden inkl. pausierter + Artikel ohne Laden)?
3. `dueSince` = `calendar.startOfDay(...)` mit `Calendar.current`: welcher Wert steht bei einem Nutzer in Berlin im JSON?
4. Werden alle Schema-Grenzen eingehalten, wie Lösung Punkt 7 verspricht — auch `maxItems` und `name` der Läden und
   der fälligen Einträge (`minLength 1`)?
5. Kategorie: ist sie wirklich „gleich `ItemRow`“?

**Implementierer:** (Antworten aus Code und Testbelegen belegt; kein Live-Dialog mit der Implementierungssitzung)
1. Nein. `make` ruft nur lesende Funktionen: `HabitService.patterns`, `dueSoonItems`, `bannerItems`,
   `AssignmentService.assign`, `ReplenishmentItemIdentity.current` (Alias-Auflösung). `BannerState.current()` liest
   `ReplenishmentSnoozes().entries()` (HabitService.swift:518, nur `defaults.data`), `ReplenishmentBlocklist().keys`
   und den Schlüssel `dismissedReplenishments` (gleicher Schlüssel wie `@AppStorage` in HomeView.swift:87). Kein
   `prune`, kein `recordShown`, keine Migration. Dass ungeprunte Verschiebungen keinen Schaden machen, belegt
   `ConsumptionPattern.applying` (HabitService.swift:489–490: greift nur bei gleichem `purchaseKey`).
   Code reference: SmartCart/Claude/ClaudeTranscript.swift:50
2. Ja. HomeView bildet `pendingNames` aus `activeStores` (`@Query` nur `isActive`, pausierte also enthalten,
   HomeView.swift:29) plus `storelessPending` (`!isCompleted && store == nil`, HomeView.swift:33). `make` nimmt offene
   Artikel, deren Laden in `active` (nur `isActive`) liegt oder die keinen Laden haben (ClaudeTranscript.swift:78–82)
   und bildet daraus `pendingKeys` mit demselben `identity.key` (ClaudeTranscript.swift:94). Einziger Unterschied:
   Artikel mit leerem Namen fehlen in `open`; ihr Schlüssel `""` trifft kein Muster, also ohne Wirkung.
   Code reference: SmartCart/Views/Home/HomeView.swift:1664
3. Mit `Calendar.current` in Europe/Berlin liefert `startOfDay` 23:00 UTC des Vortags, das JSON trägt dann
   `"2026-12-03T23:00:00Z"` für einen ab dem 4.12. fälligen Artikel. Die Tests rechnen nur mit UTC-Kalender. → F001.
4. Texte ja (name/unit/category/note/emoji, Menge, Sekunden; Test `testSchemaLimitsAreKept` grün). Array-Grenzen
   (`stores` ≤ 100, `items` ≤ 2000, `recentlyCompleted` ≤ 500, `dueSoon` ≤ 200) werden nicht geklemmt; leerer
   Ladenname und leerer Name eines fälligen Musters werden nicht abgefangen. → F002, F003.
5. Auf Deutsch gleich (alle `category.*`-Texte in de.lproj sind wortgleich mit dem Schlüssel, per Skript geprüft).
   Abweichung nur in Englisch: `ItemRow` zeigt den rohen Gang-/Kategorienamen (ItemRow.swift:36–40), `make` übersetzt
   wie die Abschnittsüberschrift in `StoreDetailView` (StoreDetailView.swift:723–729). → F005 (LOW).

Code reference: SmartCart/Claude/ClaudeTranscript.swift:76
Code reference: SmartCart/Claude/ClaudeTranscript.swift:111
Code reference: SmartCart/Services/HabitService.swift:179
Code reference: SmartCart/Views/Home/HomeView.swift:1664
Code reference: RestockTests/ClaudeTranscriptTests.swift:277

### Runde 2
**Adversary:** Nachbohren an Randfällen:
1. Doppelte Laden-Kennungen: `Dictionary(uniqueKeysWithValues:)` stürzt bei gleicher `Store.id` ab.
2. Doppelte Artikel-Kennungen: `SyncCoordinator` setzt `item.id = remote.id` (SyncCoordinator.swift:331); zwei lokale
   Läden mit gleicher `shareID` (Duplikat-Klasse 1, StoreDuplicateService.swift:41) tragen dann gleiche Artikel-IDs.
3. Menge NaN / unendlich / 0 / negativ; Zeitpunkte mit Bruchteilen; 7-Tage-Grenze genau.
4. Gleichstand `sortIndex`: wählt `assign` für `dueSoon.storeID` denselben Laden wie das Banner?
5. Doku-Kommentar in HabitService: gehört der C3-Kommentar noch zu `notificationCandidates`?
6. `BannerState.current(defaults:)`: nutzt der Parameter alle drei Quellen?

**Implementierer:** (aus Code belegt)
1. `Store.id` wird nur per `UUID()` vergeben (Store.swift:133), explizit gesetzt nur im DEBUG-Seed
   (SmartCartApp.swift:684). Gleiches Muster schon in SyncCoordinator.swift:299. Praktisch nicht erreichbar → F006 LOW.
2. Trifft zu, Folge wäre eine doppelte `id` in `items` (Schema verbietet es nicht, `check`/`uncheck` nach Kennung
   wäre mehrdeutig). Ursache liegt im Duplikat-Zustand, nicht in A4 → in F006 vermerkt.
3. `quantityAmount > 0 ? min(x, 9999) : 1` (ClaudeTranscript.swift:120): NaN → 1, ∞ → 9999, 0/negativ → 1.
   `seconds` rundet ab (ClaudeTranscript.swift:144–146); `completedAt` ≤ `generatedAt` bleibt erhalten, weil beide
   abgerundet werden. Grenze `at >= weekAgo` inklusive, Test „Grenze“ (7 Tage − 1 h) grün. In Ordnung.
4. HomeView übergibt `activeStores` sortiert nur nach `sortIndex` (HomeView.swift:29, Reihenfolge bei Gleichstand
   unbestimmt), `make` nach `(sortIndex, name)`. Bei Gleichstand kann `assign` (Stufe „meistbesuchter Laden“) einen
   anderen Laden wählen als der Banner-Knopf. In der Spec unter Risiken genannt → in F006 vermerkt, LOW.
5. Nein: der neue `///`-Block wurde zwischen den C3-Kommentar und `notificationCandidates` gesetzt; beide Blöcke hängen
   jetzt an `bannerItems`, `notificationCandidates` ist unkommentiert (HabitService.swift:170–186) → F004 LOW.
6. Nein: `defaults` gilt nur für `dismissed`; `ReplenishmentSnoozes()` und `ReplenishmentBlocklist()` lesen immer
   `.standard` (ClaudeTranscript.swift:50–55). Heute ohne Folge (einziger Aufrufer ist der Standardwert) → F007 LOW.
   `BannerState.current()` hat keinen Test.

Code reference: SmartCart/Claude/ClaudeTranscript.swift:77
Code reference: SmartCart/Claude/ClaudeTranscript.swift:120
Code reference: SmartCart/Services/HabitService.swift:170
Code reference: RestockTests/ClaudeTranscriptTests.swift:365

### Findings

Finding:
  ID: F001
  Severity: MEDIUM
  Category: edge_case
  Status Runde 3: behoben für den gregorianischen Kalender (98a9351), Restfehler siehe F008
  Code reference: SmartCart/Claude/ClaudeTranscript.swift:113
  Description: `dueSince = calendar.startOfDay(for: estimatedNextPurchaseDate)` mit `Calendar.current`. In Europe/Berlin
    ergibt das Ortszeit-Mitternacht, kodiert als UTC: `2026-12-03T23:00:00Z` (Winter) bzw. `…T22:00:00Z` (Sommer) für
    einen ab dem 4.12. fälligen Artikel. Die Abschrift trägt keine Zeitzone; wer den Tag aus dem Datumsteil liest, liest
    einen Tag zu früh. Alle Tests rechnen mit UTC-Kalender (ClaudeTranscriptTests.swift:12–16, 296) und sehen das nicht.
  Spec requirement: Vertrag „`dueSince` (der Tag, ab dem der Nachkauf fällig ist)“, Beispiel `"2026-12-04T00:00:00Z"`;
    Spec Lösung 5 „Tagesbeginn … im übergebenen Kalender“.
  Conflict: Spec und Vertragsbeispiel legen zusammen nicht fest, ob „der Tag“ als UTC-Mitternacht des lokalen
    Kalendertags oder als lokaler Tagesbeginn-Zeitpunkt gemeint ist; die Umsetzung wählt Letzteres, das Beispiel
    suggeriert Ersteres. Für den Dienst/Claude ist das Ergebnis je nach Lesart um einen Tag verschoben.
  Remediation: Entscheiden und festschreiben. Empfehlung: lokalen Kalendertag (Jahr/Monat/Tag aus `calendar`) als
    UTC-Mitternacht kodieren (passt zum Beispiel, Datumsteil = Tag des Nutzers) und einen Test mit Kalender
    Europe/Berlin ergänzen; alternativ den Vertrag um den Satz „Zeitpunkt des lokalen Tagesbeginns“ ergänzen.

Finding:
  ID: F002
  Severity: MEDIUM
  Category: spec_violation
  Status Runde 3: behoben (98a9351)
  Code reference: SmartCart/Claude/ClaudeTranscript.swift:86
  Description: Keine der Listen wird auf die `maxItems` des Schemas begrenzt (`stores` 100, `items` 2000,
    `recentlyCompleted` 500, `dueSoon` 200). Ein Nutzer mit z. B. > 500 Haken in 7 Tagen (geteilter Laden, mehrere
    Mitglieder, Massenabhaken) erzeugt eine Abschrift, die der Dienst ganz abweist.
  Spec requirement: Lösung Punkt 7 „Schema-Grenzen werden eingehalten, damit der Dienst die Abschrift nie wegen
    App-Daten abweist“; AC-1 „hat jedes Objekt … des Schemas“.
  Conflict: Punkt 7 verspricht die Einhaltung der Schema-Grenzen, umgesetzt sind nur Text- und Zahlgrenzen.
  Remediation: `recentlyCompleted` nach der Sortierung auf 500 (jüngste behalten), `dueSoon` auf 200 kürzen; für
    `items`/`stores` entweder kürzen oder in der Spec ausdrücklich A5 zuweisen (Known Limitations), mit Test.

Finding:
  ID: F003
  Severity: LOW
  Category: edge_case
  Status Runde 3: behoben (98a9351)
  Code reference: SmartCart/Claude/ClaudeTranscript.swift:102
  Description: Ladenname und Name eines fälligen Musters (ClaudeTranscript.swift:109) werden gekürzt, aber ein leerer
    Wert (z. B. synchronisierter Ladenname `""`, SyncCoordinator.swift:309, oder ein Name nur aus Zeilenumbrüchen —
    StoreSetupView prüft nur `.whitespaces`) bleibt leer und verletzt `name.minLength 1`.
  Spec requirement: Lösung Punkt 7 (nie Abweisung wegen App-Daten); Schema `$defs/name`.
  Conflict: Nur Artikel mit leerem Namen werden ausgelassen.
  Remediation: Fällige Einträge mit leerem Namen auslassen; für Läden einen Ersatznamen oder Auslassen samt Artikeln
    festlegen.

Finding:
  ID: F004
  Severity: LOW
  Category: anti_pattern
  Status Runde 3: behoben (98a9351)
  Code reference: SmartCart/Services/HabitService.swift:182
  Description: Der neue Doku-Block für `bannerItems` steht direkt unter dem bestehenden C3-Kommentar von
    `notificationCandidates`; beide `///`-Blöcke gehören jetzt zu `bannerItems`, `notificationCandidates` hat keinen.
  Spec requirement: Code-Qualität (kein Drive-by-Schaden an bestehender Doku).
  Conflict: Bestehende Dokumentation wandert an die falsche Funktion.
  Remediation: `bannerItems` samt Kommentar über den C3-Kommentar setzen.

Finding:
  ID: F005
  Severity: LOW
  Category: edge_case
  Status Runde 3: offene Grenze (Spec/CLAUDE.md in /60)
  Code reference: SmartCart/Claude/ClaudeTranscript.swift:129
  Description: `category` übersetzt Gang- und feste Kategorienamen über `AssignmentService.displayCategory`; die
    Listenzeile `ItemRow` (ItemRow.swift:36–40) zeigt sie unübersetzt, die Abschnittsüberschrift (StoreDetailView.swift:
    723–729) übersetzt. Auf Deutsch identisch (geprüft), auf Englisch weicht die Abschrift von `ItemRow` ab.
  Spec requirement: AC-5 „gleich der Anzeige in der Liste“, Test 8 „gleich `ItemRow`“.
  Conflict: Nur in Englisch; die App selbst ist zwischen Zeile und Überschrift uneinheitlich.
  Remediation: In der Spec festhalten, dass die Abschrift der Abschnittsüberschrift folgt (Alternativen-Abschnitt
    deckt die englische Kategorie schon ab).

Finding:
  ID: F006
  Severity: LOW
  Category: edge_case
  Status Runde 3: (a) behoben (98a9351), (b)/(c) offene Grenze
  Code reference: SmartCart/Claude/ClaudeTranscript.swift:78
  Description: (a) `Dictionary(uniqueKeysWithValues:)` bricht bei zwei aktiven Läden mit gleicher `id` ab (praktisch
    nur DEBUG-Seed). (b) Doppelte Läden mit gleicher `shareID` können gleiche Artikel-IDs tragen
    (SyncCoordinator.swift:331) → doppelte `items[].id`. (c) Bei gleichem `sortIndex` kann `dueSoon.storeID` vom
    Banner-Knopf abweichen, weil HomeView nur nach `sortIndex` sortiert.
  Spec requirement: Risiken/Grenzfälle der Spec (c genannt), Vertrag „Kennungen“.
  Conflict: Absturz statt Abschrift im Fall (a); Mehrdeutigkeit in (b).
  Remediation: `Dictionary(_:uniquingKeysWith: { a, _ in a })`; (b)/(c) als offene Grenze im Issue vermerken.

Finding:
  ID: F007
  Severity: LOW
  Category: anti_pattern
  Status Runde 3: behoben (98a9351), ohne eigenen Test
  Code reference: SmartCart/Claude/ClaudeTranscript.swift:50
  Description: `BannerState.current(defaults:)` reicht `defaults` nur an `dismissed` weiter; Verschiebungen und Sperrliste
    lesen immer `.standard`. `current()` hat keinen Test.
  Spec requirement: Filterzustand „liest ihn wie das Banner“.
  Conflict: Heute ohne Folge (nur Standardwert genutzt), aber ein Test mit eigener Suite läse gemischten Zustand.
  Remediation: `ReplenishmentSnoozes(defaults: defaults)`, `ReplenishmentBlocklist(defaults: defaults)`.

### Confirmations

Confirmation:
  AC: Eingabe/Ausgabe/Nebenwirkungen
  Code reference: SmartCart/Claude/ClaudeTranscript.swift:67
  Evidence: Signatur `make(stores:items:records:now:banner:addedByClaude:calendar:)`; Rumpf ohne Schreibaufruf;
    `encode` mit `.sortedKeys`/`.iso8601` (Z. 148–153). Kein prune/recordShown/Migration (siehe Runde 1, Antwort 1).
  Status: CONFIRMED

Confirmation:
  AC: AC-1
  Code reference: RestockTests/ClaudeTranscriptTests.swift:217
  Evidence: `testGeneratedTranscriptMatchesSchema` und `testSchemaLimitsAreKept` prüfen gegen das Schema aus dem Repo
    (Pflicht-, erlaubte Schlüssel, Muster, Längen); der Prüfer selbst lehnt alle 9 ungültigen Beispiele ab
    (Z. 208); alle grün. Optionale `storeID`/`note` per `encodeIfPresent` weggelassen, nie `null`. Einschränkung: F002
    (`maxItems`) prüft der Testprüfer nicht.
  Status: CONFIRMED

Confirmation:
  AC: AC-2
  Code reference: RestockTests/ClaudeTranscriptTests.swift:185
  Evidence: Round-Trip beider gültigen Beispiele, Nachbau von `transcript.json` (ohne `dueSoon`) und
    `transcript-leer.json` aus App-Daten, grün. Item-Reihenfolge nach Kennung verglichen, weil der Vertrag sie nicht
    festlegt.
  Status: CONFIRMED

Confirmation:
  AC: AC-3
  Code reference: SmartCart/Services/HabitService.swift:179
  Evidence: `bannerItems` ist wortgleich mit dem vorherigen Inline-Filter; `make` (ClaudeTranscript.swift:91–96)
    und `HomeView.refreshDueSoon` (HomeView.swift:1664) rufen dieselbe Funktion. Tests 6/7 grün. Vorbehalt F001
    betrifft nur den Wert von `dueSince`, nicht die Auswahl.
  Status: CONFIRMED

Confirmation:
  AC: AC-4
  Code reference: SmartCart/Claude/ClaudeTranscript.swift:16
  Evidence: `ItemEntry`/`CompletedEntry` haben keine Felder für Foto, Mitglieder, Preis; drei getrennte Tests
    (Foto, Mitgliedernamen, Bon-Preis) grün.
  Status: CONFIRMED

Confirmation:
  AC: AC-5
  Code reference: SmartCart/Claude/ClaudeTranscript.swift:127
  Evidence: Gang über `stationName(of:)`, sonst „Sonstiges“; ohne Gänge `Store.displayCategory(of:)` mit
    Eigen-Prüfung, deckungsgleich mit StoreDetailView `categoryTitle`. Test 8 grün (de). Englisch siehe F005.
  Status: CONFIRMED

Confirmation:
  AC: AC-6
  Code reference: RestockTests/ClaudeTranscriptTests.swift:340
  Evidence: Deaktivierter Laden fehlt samt offenem und abgehaktem Artikel; Artikel ohne Laden ohne `storeID`;
    8 Tage alt fehlt, jüngste zuerst. Tests grün.
  Status: CONFIRMED

Confirmation:
  AC: AC-7
  Code reference: SmartCart/Views/Home/HomeView.swift:1664
  Evidence: Einzige Änderung in HomeView ist der Aufruf von `bannerItems` mit denselben Argumenten; prune, Metrik und
    Nachrichtenplanung unverändert. `ReplenishmentUITests` 10/10 grün (test-full-unit.txt Z. 2872–2877).
  Status: CONFIRMED

### Runde 3
**Adversary:** Nachprüfung auf Commit 98a9351 (`git diff b1c5c59..98a9351 -- SmartCart RestockTests`). Beleg
`test-fix-r1.txt`: 18 von 18 `ClaudeTranscriptTests` „passed“, „Executed 18 tests, with 0 failures“ (nur diese Klasse;
die volle Unit-Suite und `ReplenishmentUITests` wurden auf diesem Stand nicht erneut gefahren). Fragen:
1. `utcMidnight` (ClaudeTranscript.swift:147–151) nimmt `.year/.month/.day` aus dem übergebenen Kalender und setzt sie in
   einen gregorianischen UTC-Kalender. Was passiert, wenn `Calendar.current` nicht gregorianisch ist (iOS-Einstellung
   „Kalender: Buddhistisch/Japanisch/Islamisch“, Standard z. B. in Thailand)?
2. Die Läden werden auf 100 gekürzt (Z. 76–77). Artikel in Laden 101+ sind dann nicht „visible“ und fehlen auch in
   `allOpen` — weicht `pendingKeys` damit vom Banner ab?
3. Sind die neuen Grenzen `items` ≤ 2000 und `dueSoon` ≤ 200 getestet?

**Implementierer:** (aus Code und eigener Nachstellung belegt)
1. Nachgestellt mit einer Abschrift von `utcMidnight` (`swift` im Scratchpad, Eingabe 2026-12-04T10:00Z, Zeitzone
   Europe/Berlin): gregorianisch `2026-12-04T00:00:00Z`, buddhistisch `2569-12-04T00:00:00Z`, japanisch
   `0008-12-04T00:00:00Z`, islamisch `1448-06-24T00:00:00Z`. Alle passen auf das Zeitmuster des Schemas, der Dienst nimmt
   sie also an, aber der Tag ist um Jahrhunderte falsch. → F008. Korrektur nachgestellt: `var utc = calendar;
   utc.timeZone = UTC; utc.date(from: calendar.dateComponents([.era, .year, .month, .day], from: date))` liefert in allen
   vier Kalendern `2026-12-04T00:00:00Z` (23:30Z am 4.12. → `2026-12-05T00:00:00Z`, Berliner Tag korrekt).
2. Ja, nur ab 101 aktiven Läden: HomeView zählt deren offene Artikel in `pendingNames`, `make` nicht, die Abschrift
   könnte dann einen Nachkauf zeigen, den das Banner unterdrückt. → F009 LOW.
3. `testListsKeepSchemaMaxItems` (ClaudeTranscriptTests.swift:396) prüft nur `recentlyCompleted` (500, jüngste) und
   `stores` (100). `items`/`dueSoon` nur per Code (Z. 86, 98) — in F009 vermerkt.
Die übrigen Korrekturen sind am Code bestätigt: F002 (Z. 76–98), F003 (Z. 98 und 102, Test Z. 413), F004
(HabitService.swift:170–186: `bannerItems` mit eigenem Kommentar ab Z. 170, C3-Kommentar wieder über
`notificationCandidates` Z. 182–187), F006a (Z. 78 `uniquingKeysWith`), F007 (Z. 50–55). HomeView unverändert seit Runde 1
(HomeView.swift:1664).

Code reference: SmartCart/Claude/ClaudeTranscript.swift:147
Code reference: SmartCart/Claude/ClaudeTranscript.swift:76
Code reference: SmartCart/Services/HabitService.swift:174
Code reference: SmartCart/Views/Home/HomeView.swift:1664
Code reference: RestockTests/ClaudeTranscriptTests.swift:381

Finding:
  ID: F008
  Severity: HIGH
  Category: edge_case
  Status Runde 4: behoben (5f258bb)
  Code reference: SmartCart/Claude/ClaudeTranscript.swift:147
  Description: `utcMidnight` liest Jahr/Monat/Tag aus dem übergebenen Kalender (Standard `Calendar.current`) und baut
    daraus ein gregorianisches Datum. Bei nicht gregorianischem Systemkalender entsteht ein falsches Jahr bzw. falscher
    Monat: buddhistisch `2569-12-04T00:00:00Z`, japanisch `0008-12-04T00:00:00Z`, islamisch `1448-06-24T00:00:00Z`
    (nachgestellt). Das Schema-Muster lässt diese Werte durch; Claude bekäme einen sinnlosen `dueSince`.
  Spec requirement: Vertrag „`dueSince` (der Tag, ab dem der Nachkauf fällig ist)“; AC-3 (fällige Nachkäufe wie das Banner).
  Conflict: Der Tag ist nur bei gregorianischem Systemkalender richtig; der neue Test nutzt ausschließlich gregorianisch.
  Remediation: `var utc = calendar; utc.timeZone = TimeZone(identifier: "UTC")!` und Komponenten
    `[.era, .year, .month, .day]` (nachgestellt: liefert in allen vier Kalendern `2026-12-04T00:00:00Z`); Test mit
    `Calendar(identifier: .buddhist)` und `.japanese` (Zeitzone Europe/Berlin) ergänzen.

Finding:
  ID: F009
  Severity: LOW
  Category: edge_case
  Status Runde 4: Banner-Abweichung behoben (5f258bb); Grenzen items/dueSoon ohne Test = offene Grenze
  Code reference: SmartCart/Claude/ClaudeTranscript.swift:84
  Description: `allOpen` enthält nur Artikel „sichtbarer“ Läden, also der ersten 100. Ab 101 aktiven Läden fehlen deren
    offene Artikel in `pendingKeys`, HomeView zählt sie (HomeView.swift:1658–1660). Außerdem sind die Kappungen
    `items` 2000 und `dueSoon` 200 ohne Test.
  Spec requirement: AC-3 „dieselbe Filterfunktion … die auch das Banner nutzt“.
  Conflict: Nur theoretisch erreichbar (> 100 aktive Läden).
  Remediation: `pendingKeys` aus allen offenen Artikeln aktiver Läden und ohne Laden bilden, unabhängig von der
    100er-Kappung; Grenzen von `items`/`dueSoon` im Test ergänzen oder als offene Grenze führen.

### Runde 4
**Adversary:** Nachprüfung auf Commit 5f258bb (`git diff 98a9351..5f258bb -- SmartCart RestockTests`). Fragen:
1. Ist `utcMidnight` jetzt für jeden Gerätekalender richtig, auch an der Tagesgrenze?
2. Entspricht `pendingKeys(_:identity:)` genau der Menge der Startseite?
3. Belegt der Testlauf diesen Stand?

**Implementierer:** (aus Code, Nachstellung und Testbeleg)
1. `var utc = calendar; utc.timeZone = UTC; utc.date(from: calendar.dateComponents([.era, .year, .month, .day], …))`
   (ClaudeTranscript.swift:147–151) ist wörtlich die in Runde 3 nachgestellte Korrektur: gregorianisch, buddhistisch,
   japanisch und islamisch ergeben `2026-12-04T00:00:00Z`, 23:30Z am 4.12. ergibt den Berliner Tag `2026-12-05`.
   Test `testDueSinceIsLocalDayAsUTCMidnight` (ClaudeTranscriptTests.swift:381) prüft Europe/Berlin gregorianisch,
   buddhistisch und japanisch.
2. Ja. `items.filter { !$0.isCompleted && ($0.store?.isActive ?? true) }` (ClaudeTranscript.swift:154–156) = offene
   Artikel aktiver Läden plus ohne Laden, wie `activeStores.pendingItems + storelessPending` (HomeView.swift:1658–1660),
   unabhängig von der 100er-Grenze und vom leeren Namen. Test `testPendingItemBeyondStoreLimitSuppressesDueSuggestion`
   (ClaudeTranscriptTests.swift:404). `bannerItems` unverändert (HabitService.swift:174), C3-Kommentar an seinem Platz
   (HabitService.swift:182).
3. `test-run-output.txt` (Datei 12:18, Commit 12:18:59, die neuen Tests laufen darin mit): `Executed 879 tests, with 0
   failures` für RestockTests; `ClaudeTranscriptTests` 19 von 19 passed (die Datei hat 19 Tests — die Angabe „20“ des
   Orchestrators ist ein Zählfehler, kein fehlender Test); `ReplenishmentUITests` „Executed 10 tests, with 0 failures“.
   Strukturtest `scripts/test_claude_contract.py` 8/8 OK (Runde 1, Vertragsdateien seither unverändert).

Code reference: SmartCart/Claude/ClaudeTranscript.swift:154
Code reference: SmartCart/Claude/ClaudeTranscript.swift:96
Code reference: SmartCart/Services/HabitService.swift:174
Code reference: SmartCart/Views/Home/HomeView.swift:1664
Code reference: RestockTests/ClaudeTranscriptTests.swift:404

### Runde 5
**Adversary:** Nachtrag aus /60: AC-4 verlangt je ausgeschlossenem Feld einen eigenen Test. Geprüft wird
`git diff HEAD -- RestockTests` (nur Testcode, App-Code unverändert). Fragen:
1. Prüft jeder Einzeltest wirklich, dass der Artikel mit dem Mitgliedsnamen im JSON steht (sonst wäre „fehlt“ trivial)?
2. Wird `completedBy` an einem Artikel geprüft, der tatsächlich in `recentlyCompleted` landet?
3. Belegt der Lauf den Stand?

**Implementierer:** (aus Code und Testbeleg)
1. Ja. `assertMemberNameAbsent` (ClaudeTranscriptTests.swift:242) legt „Zahnpasta“ in einem geteilten Laden an, setzt
   genau ein Feld auf „Anna Mitglied“, verlangt `text.contains("Zahnpasta")` und dann, dass weder der Wert noch der
   Schlüssel `"<feld>"` (mit Anführungszeichen, damit `addedByClaude` erlaubt bleibt) noch `"members"` vorkommen.
   Drei Tests: `testAddedByIsNotInTranscript` (Z. 260), `testAssignedToIsNotInTranscript` (Z. 264),
   `testCompletedByIsNotInTranscript` (Z. 268).
2. Ja: bei `completed: true` ist `completedDate` eine Stunde vor `now`, also im 7-Tage-Fenster; der Name muss im JSON
   stehen (Z. 254), der Artikel steht damit in `recentlyCompleted`.
3. `test-ui-banner-final.txt`: `ClaudeTranscriptTests` „Executed 21 tests, with 0 failures“, alle 21 einzeln „passed“
   (Datei hat 21 Tests); `ReplenishmentUITests` „Executed 10 tests, with 0 failures“. Die volle Unit-Suite lief zuletzt
   auf 5f258bb (879/0); seitdem nur Testcode geändert, App-Code identisch (ClaudeTranscript.swift:67, HabitService.swift:174,
   HomeView.swift:1664 unverändert).

Code reference: RestockTests/ClaudeTranscriptTests.swift:242
Code reference: RestockTests/ClaudeTranscriptTests.swift:268
Code reference: SmartCart/Claude/ClaudeTranscript.swift:67
Code reference: SmartCart/Services/HabitService.swift:174
Code reference: SmartCart/Views/Home/HomeView.swift:1664

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`)

## Verdict

═══════════════════════════════════════
VERDICT: VERIFIED
═══════════════════════════════════════
The implementation withstood adversary testing (5 Runden).
Tests: RestockTests 879 bestanden, 0 fehlgeschlagen, 0 übersprungen (5f258bb); danach nur Testcode geändert:
  ClaudeTranscriptTests 21/21, ReplenishmentUITests 10/10 (test-ui-banner-final.txt); Strukturtest 8/8
AC-4: je Feld ein eigener Test (Foto, addedBy, assignedTo, completedBy, Bon-Preis)
Edge cases: F001–F004, F006a, F007, F008, F009 (Banner-Teil) behoben und am Code bzw. Test belegt
Regressions: keine (Banner-Filter wortgleich, HomeView nur Aufruf getauscht, ReplenishmentUITests grün)
Checklist: 10/10 points proven
Offene Grenzen (in /60 in Spec und CLAUDE.md festzuhalten): F005 (Kategorie in Englisch wie Abschnittsüberschrift,
  nicht wie ItemRow), F006b/c (doppelte Artikel-IDs bei Duplikat-Läden, Gleichstand sortIndex), F007 ohne eigenen Test,
  Grenzen items ≤ 2000 / dueSoon ≤ 200 ohne eigenen Test.

## Geprüfte Dateien

- sha256:cf6ef6a73c5702787f60d2e63d0e4e63432601235e12fb6b8274293004c0a018  RestockTests/ClaudeTranscriptTests.swift
- sha256:e7ac153dadf5b57d2d6ecb385a0645cb869688e4c604571b15b69c32a219d4a4  SmartCart/Claude/ClaudeTranscript.swift
- sha256:56cb37ab56dcd3ad8eb3a1942d576790439d9b1be175f0783fd4a3ad35e98dc3  SmartCart/Services/HabitService.swift
- sha256:2d79669f5f85cf15d95a8e2da4ab9a6eca1b84e479f7836c5f65d22c60a36848  SmartCart/Views/Home/HomeView.swift

## Prüfbasis

- base: debb7ce1071b4ec983789c309b246e58d30344b1
- blob:5b492bddd3ce95f7e60937670aee8fadb7ef863e  RestockTests/ClaudeTranscriptTests.swift
- blob:e5617e623c03922f0603c7f492bea158dd86c07d  SmartCart/Claude/ClaudeTranscript.swift
- blob:c8e8166a1214786d4acf8f3aa2ec6b29ac720bc7  SmartCart/Services/HabitService.swift
- blob:7716c993233cb0d397c1a08a90be18860abd0716  SmartCart/Views/Home/HomeView.swift
- fp:15226894062c23f9a6f82bfd45d55029a77a483d33ac7d9af54568f4213613cc  RestockTests/ClaudeTranscriptTests.swift
- fp:9aca26f26f5a97dbe44c938e23f6b6e576439239ee9a34d937b9f4b5d8d249a7  SmartCart/Claude/ClaudeTranscript.swift
- fp:39885cf384040389a8f5bd86e6f9d4b5a2979a3cdae8c9a5640721647bba3315  SmartCart/Services/HabitService.swift
- fp:0b32fca7c41a3aae406e68b113ebd635a879046e0b6a1b420a23292b8a8e733a  SmartCart/Views/Home/HomeView.swift
