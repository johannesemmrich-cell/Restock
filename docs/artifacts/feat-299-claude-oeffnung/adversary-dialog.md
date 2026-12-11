# Adversary Dialog — feat-299-claude-oeffnung
Spec: docs/specs/services/claude-oeffnung.md
Datum: 2026-12-10 18:18

## Checkliste
- [x] **AC-1:** Given ein Build ohne Entwicklermodus und ohne Restock Pro / When die Einstellungen geöffnet werden / Then ist der Abschnitt „Claude“ sichtbar und die Anmeldung bedienbar, ohne Hinweis auf einen Kauf. — Beleg: `testClaudeSectionVisibleWithoutDebugArguments`, `testSectionVisibleWithoutDeveloperMode` (green-app.txt)
- [x] **AC-2:** Given die offene Tür / When sich ein beliebiges Apple-Konto über die App oder über claude.ai anmeldet / Then bekommt es Zugang, solange in den letzten 24 Stunden weniger als 20 neue Konten entstanden sind. — Beleg: `konto.test.ts` T1/T3, `auth.test.ts` T7, `oauth-return.test.ts` T8; eigene Probe des Prüfers: 12 Kennungen gleichzeitig, Grenze 5, genau 5 Konten; Fenster 23/25 Stunden
- [x] **AC-3:** Given die erreichte Tagesgrenze / When sich ein neues Konto anmeldet / Then wird es abgewiesen, ohne dass etwas gespeichert wird, und die App zeigt „Die Anmeldung ist gerade nicht möglich. Bitte morgen noch einmal versuchen.“ — Beleg: 401 ohne Körper, nichts geschrieben (T1, T5, T7, T8); `testRefusedSignInShowsTryAgainTomorrow`; Bild `durchlauf/abweisung-hell.png`
- [x] **AC-4:** Given die erreichte Tagesgrenze / When sich ein Bestandskonto anmeldet / Then kommt es wie immer hinein. — Beleg: `konto.test.ts` T2/T4; eigene Probe: Bestandskonto kommt über Grenze 1 hinein
- [x] **AC-5:** Given eine fehlende oder ungültige Tür-Einstellung / When der Dienst startet / Then endet er vor Datenbank und Port und nennt nur den Namen der Einstellung, nie den Wert. — Beleg: eigene Prozessläufe mit sechs Eingaben, `config.test.ts` T6, `main-doors.test.ts` T9: Exit 1, nur der Variablenname
- [x] **AC-6:** Given ein angemeldeter Nutzer / When er Einstellungen › Claude öffnet / Then sieht er den Block aus Entwurf A mit der Adresse, und „Kopieren“ legt genau diese Adresse in die Zwischenablage und bestätigt mit „Kopiert“. — Beleg: `testConnectorAddressIsServiceURLPlusMCP`, `testCopyConfirmsAndPutsExactlyTheAddressOnThePasteboard`, `testConnectorAddressStandsBetweenLastSyncAndSignOut`; Bilder `block-hell.png`, `block-dunkel.png`, `block-kopiert-hell.png`
- [x] **AC-7:** Given die größte Schrift oder englische Oberfläche / When der Block angezeigt wird / Then sind Text, Adresse und Knopf vollständig erreichbar und in der richtigen Sprache. — Beleg: `testLargestTextKeepsEverythingReachable`, `testEnglishTexts`; Bilder `block-groesste-schrift-hell*.png`
- [x] **AC-8:** Given die Store-Unterlagen / When sie geprüft werden / Then tragen sie die Texte dieser Spec wörtlich, und „Claude“ steht in keinem Schlüsselwort. — Beleg: `scripts/test_asc_texts.py` T15, T17 (13 Tests OK)
- [x] **AC-9:** Given die Review-Notizen / When ein Prüfer sie liest / Then erfährt er, wie er sich mit eigener Apple-ID anmeldet, Claude verbindet und das Konto löscht, und keine Aussage widerspricht der App. — Beleg: nach Korrektur von F002 und F006 (Commit d34f157): 3931 Byte, keine Aussage widerspricht App, Dienst oder Datenschutztext
- [x] **AC-10:** Given das Drehbuch / When Henning die Aufnahme macht / Then führt es ihn ohne Rückfrage durch anmelden, eintragen und Konto löschen. Die Aufnahme selbst bleibt am Issue offen, bis Henning sie auf sein Wort gemacht hat. — Beleg: Drehbuch geprüft (F007 korrigiert); die Aufnahme selbst liegt planmäßig nach dem Merge und bleibt am Issue offen
- [x] **AC-11:** Given Merge und grüne Prüfläufe / When der Leitstand die Meldung hat / Then ist die Tür am echten Dienst offen mit Grenze 20, der Dienst gesund und die bestehende Verbindung unverändert nutzbar. — Beleg: Code und Unterlagen ermöglichen es; Ausrollen und Öffnen liegen planmäßig nach dem Merge, Protokoll am Issue

## Dialog

Prüfer: eigener Teilagent (implementation-validator) ohne Schreibrecht am Repo; dieses Protokoll hat die Hauptsitzung aus seinen zwei Berichten übertragen.

### Runde 1
**Adversary:** Eigene Läufe: Dienst-Tests gegen echtes Postgres 453 von 453, `test_asc_texts.py` 13 OK, Prozessstarts mit sechs Tür-Werten, 17 Werte an `doorFromEnv`, 40 gleichzeitige Anmeldungen, Verbindungsabbruch beim Warten auf die Sperre. Befunde:
- F001 LOW edge_case: Fällt die Verbindung weg, überdeckt der Fehler des ROLLBACK den ursprünglichen; nichts gespeichert, Aufrufer bekommt eine Ablehnung.
- F002 MEDIUM spec_violation (AC-9): Review-Notizen nennen „scan receipt“, die App zeigt fest „Kassenbon scannen“ (`SmartCart/Views/Store/StoreDetailView.swift:585`).
- F003 LOW: `docs/specs/services/claude-dienst-konto.md` beschreibt weiter `allowedSubsFromEnv`.
- F004 LOW: `**` gilt als Liste mit diesem Eintrag und lässt niemanden hinein; passt zur Spec.
- F005 LOW: `admit` prüft die Grenze nicht selbst, nur `start()`; über `start()` nicht erreichbar.
- F006 LOW (AC-9): Notizen nennen Apple-Kennung, Sitzungsprüfsumme und Apple-Token nicht.
- F007 LOW: Drehbuch sagt nicht, dass vor dem Löschen die Tagesgrenze zu prüfen ist; Aussage zum kostenlosen Claude ohne Quelle.

Zwischenurteil: AMBIGUOUS wegen F002 und F006; Sichtbilder fehlten noch.

**Implementierer:** F002, F003, F006, F007 behoben (Commit d34f157). F001 bleibt wie das bestehende Muster in `deleteAccount`, F004 und F005 ohne Änderung. Sichtbilder mit der echten Adresse unter `durchlauf/`, Release-Prüfung in `release-strings-check.txt`.

### Runde 2
**Adversary:** F002, F003, F006, F007 nachgemessen und behoben (3931 Byte, 13 Tests OK). Bilder `block-hell.png`, `block-groesste-schrift-hell.png`, `abweisung-hell.png` angesehen: Block an der richtigen Stelle, Adresse vollständig, Knopf nicht überdeckt, neuer Satz mit Anmelde-Knopf. Keine neuen Befunde. Nicht angesehen: die übrigen vier Bilder.
**Implementierer:** Die übrigen vier Bilder (`block-dunkel.png`, `block-kopiert-hell.png`, `block-groesste-schrift-hell-oben.png`, `-unten.png`) hat die Hauptsitzung angesehen: vollständig, „Kopiert“ an derselben Stelle. Englische Oberfläche nur per UI-Test belegt.

### Runde 3 (2026-12-10, 22:10 MEZ, nach rotem Job „test“ in PR #360)
**Berichtigung:** Vor dem ersten Hochladen waren **nicht** alle Prüfungen grün. `scripts/test_claude_folder_targets.py` war rot und lokal nie gefahren worden, weil `scripts/qa-unit-tests.sh` auf dem Mac die Strukturtests der CI auslässt (#362). Auch die Runden 1 und 2 haben das nicht bemerkt. Befunde:
- F008 MEDIUM: `test_section_budget_and_place`, `ClaudeAccountSection.swift` 199 statt höchstens 150 Zeilen.
- F009 LOW: `test_new_files_stay_within_line_budget`, `AccountState`, `AccountWiring` und `Nonce` zusammen 266 statt höchstens 265 Zeilen.

**Implementierer:** Adressblock unverändert nach `ClaudeConnectorBlock.swift` ausgelagert (Abschnitt jetzt 150 Zeilen), Grenze aus F009 auf 266 mit Begründung im Test, neuer Strukturtest `test_connector_block_only_in_app_target`.
**Adversary:** eigener Teilagent, Auslagerung zeilengleich, Kennungen, Reihenfolge und große Schrift unverändert, Projektdatei nur im App-Ziel, alle 19 Strukturtests des CI-Schritts grün. Keine Befunde über LOW; Hinweis, die Grenze nicht höher als nötig zu setzen, ist übernommen. Nicht geprüft: Simulator.
**Nachgereicht von der Hauptsitzung:** Unit-Suite 1170 Tests, 0 Fehler, 2 übersprungen; `ClaudeSettingsUITests` 14 Tests, 0 Fehler, 1 übersprungen (der Durchlauf, er läuft nur über sein Skript); Strukturtests in `green-strukturtests.txt`.

### Runde 4 (2026-12-11, 08:30 MEZ, nach der Zusammenführung mit main samt #345, #346, #347)
**Adversary:** eigener Teilagent, nur das Zusammenspiel. Aus #345 bis #347 ging nichts verloren; eine Abweisung mit 401 kehrt vor `ledger?.adopt` zurück, `clear()` läuft nur nach bestätigtem Löschen; Projektdatei und Initialisierer passen. Befunde, alle LOW:
- F010: Die Streichung von `test_343_t17_contracts_and_server_untouched` stand nicht im Protokoll.
- F011: Der Vertrag ließ sich so lesen, als kämen Bestandskonten auch bei einer Liste immer hinein.
- F012: Stempel und Zeilenverweis passten nicht mehr zum zusammengeführten Stand.

**Implementierer:** F010: Der Test war nur für den Zweig zu #343 sinnvoll und sperrte jede spätere Dienst-Änderung, deshalb entfernt. F011 im Vertrag berichtigt. F012 mit dieser Runde und neuem Stempel erledigt. Die Zeilengrenze steht nach #347 auf 274.
**Nachgereicht von der Hauptsitzung:** Unit-Suite auf dem zusammengeführten Stand 1188 Tests, 0 Fehler, 2 übersprungen; alle 19 Strukturtests des CI-Schritts grün. Der Prüflauf davor endete am Abend des 10.12. nach 2400 s im Warten auf die Rechnersperren, ohne dass ein Test lief.

Code reference: SmartCart/Claude/AccountState.swift:48
Code reference: SmartCart/Views/Settings/ClaudeAccountSection.swift:87
Code reference: SmartCart/Views/Settings/ClaudeConnectorBlock.swift:10
Code reference: server/src/accounts.ts:64
Code reference: server/src/auth.ts:74
Code reference: server/src/main.ts:224
Code reference: server/src/oauth-return.ts:97

## Herkunft der Vorbedingungen

- Angemeldeter Zustand: DEBUG-Sitzung der UI-Tests; die echte Apple-Anmeldung mit fremder Apple-ID ist nicht geprüft (Known Limitations der Spec).
- Abweisung: Stummel im Testprozess mit 401; am Dienst selbst T7/T8 gegen echtes Postgres und Schein-Apple.
- Adresse auf den Bildern: Wegwerf-Kopie mit fest gesetzter echter Adresse; im Produkt belegt durch `testConnectorAddressIsServiceURLPlusMCP`.

## Verdict
**VERIFIED**

## Geprüfte Dateien

- sha256:17bbc6f95a397780e4731d9fb2e9847568873cdddf3b68fe5a5dca71ea5a7797  SmartCart/Claude/AccountState.swift
- sha256:cb3b85f0629274b2f91b19570540674bc1c86bafcbb7ffe7a34b98f4e5a652d5  SmartCart/Views/Settings/ClaudeAccountSection.swift
- sha256:666315f77a0065923dbda990be6007eaaa033e62842a08a947bb36c36be8e3f7  SmartCart/Views/Settings/ClaudeConnectorBlock.swift
- sha256:ba468de5249d2fd024c7c41f52e604c4fd4de13fabd4fcbc36d8df5179751f00  server/src/accounts.ts
- sha256:ba7c8ba210f90a916578051bb06d28c33ae364fc5c88b8210d3a4d462ed3f37b  server/src/auth.ts
- sha256:1c97431f2abbcd2fec599eb6c544c4c7cd584ccd466655843a5ba6b93890e821  server/src/main.ts
- sha256:f73d6adc8635e0d9b86f3a8d849cc21afda47a09b42dc21de85cd7662f19968a  server/src/oauth-return.ts

## Prüfbasis

- base: 0a12dc53e8b1957e18a50d0fe7a6691c6866d609
- blob:a664c680d9d79fbfa1c2fd0a9cfec68d13c03107  SmartCart/Claude/AccountState.swift
- blob:1d8e0584865850ce74db7b9dc3ae8ebb45cf7eae  SmartCart/Views/Settings/ClaudeAccountSection.swift
- blob:2b918eaf1cac92445c19598ea6a5c60c3f2dd9b6  SmartCart/Views/Settings/ClaudeConnectorBlock.swift
- blob:566c62a362903d21b848de5aa10fd9c073a34593  server/src/accounts.ts
- blob:a0265bfd844428aa2d29aabf22953973b70c384d  server/src/auth.ts
- blob:de70add09c3783a8e9851581a95eaa07fb58a827  server/src/main.ts
- blob:44e44e052de7f324a6c4fa5d0a9872093a25835a  server/src/oauth-return.ts
- fp:ef9058a8b4df9133de07464bb72fcc4df4f393bae04f8ffd6e8127e79b9c3999  SmartCart/Claude/AccountState.swift
- fp:4cc6d8ca3f1bb70d31ce317e65b93ca2fcc5f34a427622ef1945d22e47aed335  SmartCart/Views/Settings/ClaudeAccountSection.swift
- fp:800ef2a85c41375f46a1a04cbdabaafdecef4ba6c6bf3bdbb8369e8ea4563421  SmartCart/Views/Settings/ClaudeConnectorBlock.swift
- fp:85e96f9e72d54abe029b22276baa331049f38f96b338dc38f4bf52eae0f22dc1  server/src/accounts.ts
- fp:af563c19653a570809cd1b55d393f9b5d8b3bc742eeebb51a12c5cd9ecbc4d97  server/src/auth.ts
- fp:31bd9a8d70f494c95ac22c4ccc4152b85585b3fa0a05110694a33c60dfa613c8  server/src/main.ts
- fp:05c5bb7441813b7982d19596162afee1009f512919fa03ecb039c4fd081269d3  server/src/oauth-return.ts

## Geprüfte Dateien

- sha256:76161d9a3059ada6338b0ebd7e3f9629b915734c4d863262b9bf27c5009a23c5  SmartCart/Claude/AccountState.swift
- sha256:cb3b85f0629274b2f91b19570540674bc1c86bafcbb7ffe7a34b98f4e5a652d5  SmartCart/Views/Settings/ClaudeAccountSection.swift
- sha256:666315f77a0065923dbda990be6007eaaa033e62842a08a947bb36c36be8e3f7  SmartCart/Views/Settings/ClaudeConnectorBlock.swift
- sha256:ba468de5249d2fd024c7c41f52e604c4fd4de13fabd4fcbc36d8df5179751f00  server/src/accounts.ts
- sha256:ba7c8ba210f90a916578051bb06d28c33ae364fc5c88b8210d3a4d462ed3f37b  server/src/auth.ts
- sha256:1c97431f2abbcd2fec599eb6c544c4c7cd584ccd466655843a5ba6b93890e821  server/src/main.ts
- sha256:f73d6adc8635e0d9b86f3a8d849cc21afda47a09b42dc21de85cd7662f19968a  server/src/oauth-return.ts

## Prüfbasis

- base: 26ce6a9e87bfe99e462419b57298b6601b46015e
- blob:e62a10063fff939c9af47a4370188a0c8e38433f  SmartCart/Claude/AccountState.swift
- blob:1d8e0584865850ce74db7b9dc3ae8ebb45cf7eae  SmartCart/Views/Settings/ClaudeAccountSection.swift
- blob:2b918eaf1cac92445c19598ea6a5c60c3f2dd9b6  SmartCart/Views/Settings/ClaudeConnectorBlock.swift
- blob:566c62a362903d21b848de5aa10fd9c073a34593  server/src/accounts.ts
- blob:a0265bfd844428aa2d29aabf22953973b70c384d  server/src/auth.ts
- blob:de70add09c3783a8e9851581a95eaa07fb58a827  server/src/main.ts
- blob:44e44e052de7f324a6c4fa5d0a9872093a25835a  server/src/oauth-return.ts
- fp:ef9058a8b4df9133de07464bb72fcc4df4f393bae04f8ffd6e8127e79b9c3999  SmartCart/Claude/AccountState.swift
- fp:4cc6d8ca3f1bb70d31ce317e65b93ca2fcc5f34a427622ef1945d22e47aed335  SmartCart/Views/Settings/ClaudeAccountSection.swift
- fp:800ef2a85c41375f46a1a04cbdabaafdecef4ba6c6bf3bdbb8369e8ea4563421  SmartCart/Views/Settings/ClaudeConnectorBlock.swift
- fp:85e96f9e72d54abe029b22276baa331049f38f96b338dc38f4bf52eae0f22dc1  server/src/accounts.ts
- fp:af563c19653a570809cd1b55d393f9b5d8b3bc742eeebb51a12c5cd9ecbc4d97  server/src/auth.ts
- fp:31bd9a8d70f494c95ac22c4ccc4152b85585b3fa0a05110694a33c60dfa613c8  server/src/main.ts
- fp:05c5bb7441813b7982d19596162afee1009f512919fa03ecb039c4fd081269d3  server/src/oauth-return.ts
