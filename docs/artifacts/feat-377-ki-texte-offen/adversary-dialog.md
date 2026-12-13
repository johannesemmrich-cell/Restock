# Adversary Dialog — feat-377-ki-texte-offen
Spec: docs/specs/views/ki-texte-claude-chatgpt.md
Datum: 2026-12-13 15:12

## Checkliste
- [x] **AC-1:** GIVEN Einstellungen mit Kontozustand WHEN der Abschnitt gezeichnet wird THEN lautet die Überschrift „Claude und ChatGPT“ (englisch „Claude and ChatGPT“) und alle sechs geänderten Texte stehen wörtlich wie in der Tabelle „Texte“, in beiden Sprachen (T1, T2).
- [x] **AC-2:** GIVEN die App-Texte WHEN sie nach KI-Namen durchsucht werden THEN nennen sie genau Claude und ChatGPT, keine weitere KI (kein Kimi, Gemini, Mistral) und keine Menünamen oder Abo-Hinweise der Anbieter (T1, Wortlaut der Tabelle).
- [x] **AC-3:** GIVEN die Anleitung für die KI WHEN `initialize` sie liefert THEN ist sie unverändert, höchstens 2048 Byte, und enthält außer dem Feldnamen `addedByClaude` keinen Assistentennamen (T3, bestehende AC-10/AC-11 der Anleitung).
- [x] **AC-4:** GIVEN die übrigen Schlüssel `settings.claude.*` WHEN geprüft THEN sind sie unverändert, die Schlüsselmenge de/en ist gleich (T1, T4).
- [x] **AC-5:** GIVEN größte Schrift (AccessibilityXXXL) WHEN der Abschnitt angemeldet gezeigt wird THEN liegen Titel, Satz, Adresse und „Kopieren“ vollständig erreichbar im Fenster (bestehender Test der größten Schrift in `ClaudeSettingsUITests`, mit neuen Texten grün; T5-Bild).
- [x] **AC-6:** GIVEN die Änderung WHEN der Diff geprüft wird THEN gibt es keinen neuen Schlüssel, keinen geänderten Swift-Code in `SmartCart/`, keine Schema-, Rechte- oder Datenänderung, und `LegalView` sowie `docs/appstore/datenschutz.md` sind unberührt.
- [x] **AC-7:** Benutzen statt nur testen: GIVEN der fertige Stand WHEN die App im Simulator angemeldet geöffnet wird THEN belegen Bilder hell, dunkel und in größter Schrift aus einem echten Lauf die neuen Texte; Claude vermerkt je Bild „sichtbar, vollständig, lesbar“ in `durchlauf/befund.md` (T5).

## Dialog

### Runde 1
**Adversary:** Diff `git diff origin/main...HEAD` ausserhalb docs/: nur 5 Dateien (beide Localizable.strings, ClaudeAccountSectionTests.swift, ClaudeSettingsUITests.swift, server/test/mcp-anleitung.test.ts). Kein Diff in server/src, SmartCart/Views, SmartCart/Claude, docs/appstore. Die zwölf geänderten Zeilen je Sprache verglichen: Werte stimmen wörtlich mit der Spec-Tabelle überein (Überschrift, intro, signedIn, connect.title, connect.text, dialog.message, de und en). Suche in allen settings.claude.*-Werten nach connector/plugin/mcp/abo/subscri/kimi/gemini/mistral/openai/Menü: 0 Treffer. Schlüsselmenge de/en identisch (22, per diff geprüft). Anleitung: 1900 Byte, nach Entfernen von addedByClaude kein Name der sechs KI-Namen (direkt per node gegen src/anleitung.ts geprüft). Der Dienst-Test selbst lief nicht (kein DATABASE_URL, Postgres lokal nicht erreichbar), die Logik ist aber gleichwertig nachgestellt. Angriff: Skip in ui-targeted.txt? Ja, 1 übersprungen (testWalkthroughAgainstLocalService, läuft nur mit Dienst-Umgebung, wird im durchlauf/-Lauf ausgeführt, FAILED=0). Der Test der größten Schrift (testLargestTextKeepsEverythingReachable, Zeile 367) läuft nicht übersprungen.
**Implementierer:** (nicht beteiligt, Kontextisolation)

### Runde 2
**Adversary:** Bilder selbst angesehen: b-verbunden-dunkel.png (Überschrift CLAUDE UND CHATGPT, Titel, Text, Adresse, Kopieren, Hinweis vollständig, lesbar), b-verbunden-groesste-schrift-hell-verbinden.png (Titel mit Trennung „hin-zufügen“ und Satz vollständig, Adresse läuft unten aus dem Ausschnitt). Schwäche: Kein einzelnes Bild zeigt in größter Schrift zugleich Adresse und Kopieren; AC-5 stützt sich dafür auf den UI-Test (14 Tests, 0 Fehlschläge, 1 erwarteter Skip) plus Bildserie. befund.md vermerkt für jedes Bild „sichtbar, vollständig, lesbar“ und benennt den Ausschnitt ehrlich. Unit: green-targeted.txt 20 Tests, 0 Fehlschläge. Regressionen: Texte werden nur über die Schlüssel geladen, kein Swift-Aufrufer geändert; LegalView und datenschutz.md unberührt. Weitere Strings mit Claude ausserhalb settings.claude.* sind Scope-fremd (#378).
Finding F001: Severity LOW, Category anti_pattern,
  Code reference: SmartCart/Resources/en.lproj/Localizable.strings:563 (hint.signedIn endet „keeps of yours for this“, Spec-Wortlaut, holprig).
  Evidence: wörtlich laut Spec-Tabelle, daher kein Verstoss. Remediation: bei #378 sprachlich prüfen.
Finding F002: Severity LOW, Category edge_case,
  Code reference: RestockUITests/ClaudeSettingsUITests.swift:367 (kein Einzelbild zeigt Adresse und Kopieren in XXXL; Test deckt es ab). Remediation: optional ein weiteres Bild.
**Implementierer:** (nicht beteiligt)

### Bestätigungen
Confirmation: AC-1
  Code reference: SmartCart/Resources/de.lproj/Localizable.strings:552
  Evidence: sechs Werte wörtlich wie Tabelle.
  Status: CONFIRMED

Confirmation: AC-1
  Code reference: SmartCart/Resources/en.lproj/Localizable.strings:552
  Evidence: englische Werte wörtlich.
  Status: CONFIRMED

Confirmation: AC-1
  Code reference: RestockTests/ClaudeAccountSectionTests.swift:15
  Evidence: T1 vergleicht wörtlich, 20 Tests grün.
  Status: CONFIRMED

Confirmation: AC-2
  Code reference: SmartCart/Resources/de.lproj/Localizable.strings:552
  Evidence: nur Claude und ChatGPT, 0 Treffer für Menünamen, Abo, andere KI.
  Status: CONFIRMED

Confirmation: AC-3
  Code reference: server/test/mcp-anleitung.test.ts:65
  Evidence: server/src/anleitung.ts ohne Diff, 1900 Byte, kein Name ausser addedByClaude.
  Status: CONFIRMED

Confirmation: AC-3
  Code reference: server/src/anleitung.ts:15
  Evidence: einziges Vorkommen ist addedByClaude.
  Status: CONFIRMED

Confirmation: AC-4
  Code reference: SmartCart/Resources/en.lproj/Localizable.strings:560
  Evidence: übrige Werte im Diff unberührt, 22 Schlüssel de=en.
  Status: CONFIRMED

Confirmation: AC-5
  Code reference: RestockUITests/ClaudeSettingsUITests.swift:367
  Evidence: XXXL-Test grün in ui-targeted.txt, Bilder b-verbunden-groesste-*.
  Status: CONFIRMED

Confirmation: AC-6
  Code reference: server/test/mcp-anleitung.test.ts:64
  Evidence: Diff ausserhalb docs nur 5 Dateien, kein neuer Schlüssel, kein Swift in SmartCart/.
  Status: CONFIRMED

Confirmation: AC-7
  Code reference: docs/artifacts/feat-377-ki-texte-offen/durchlauf/befund.md:14
  Evidence: Bilder hell, dunkel, XXXL, en, Löschdialog; Stichproben angesehen, Befund stimmt.
  Status: CONFIRMED

Confirmation: AC-5
  Code reference: RestockUITests/ClaudeSettingsUITests.swift:404
  Evidence: englischer Lauf mit neuen Texten.
  Status: CONFIRMED


## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`). Reine Textänderung, keine Feldschreibstellen.

## Verdict

VERDICT: VERIFIED
Alle 7 ACs belegt; zwei LOW-Hinweise (englischer Wortlaut laut Spec, kein Einzelbild mit Adresse in XXXL). Dienst-Test lokal nicht ausführbar (kein Postgres), Logik direkt nachgestellt.

## Geprüfte Dateien

- sha256:ffbc1a679c394cde6875ff6fef43a0aeaa6b3b3cb2576040bf4c6c6a5e0e79c2  RestockTests/ClaudeAccountSectionTests.swift
- sha256:3f7e4c13e409d4460cb359e2ad57e712c347295958d5542987fc0fc992d3cf9e  RestockUITests/ClaudeSettingsUITests.swift
- sha256:650714b8dc38527f7a751115e2a350d335cd84e85004d7ef3bd7a239f5876831  SmartCart/Resources/de.lproj/Localizable.strings
- sha256:92dbcefc458a937e51fd1c156552cc3b7e72f9982ff9f1c36841fc21d8db049d  SmartCart/Resources/en.lproj/Localizable.strings
- sha256:c708d4d80c2b947663880c4a23c1e09c114a82ea06c70a69469314e8b6354b8f  docs/artifacts/feat-377-ki-texte-offen/durchlauf/befund.md
- sha256:eabecf01ed9558386afad1c4a84fc6bdd1185e977811744b7a63154da0bab455  server/src/anleitung.ts
- sha256:b3c5d0e950bc71854385a9f5ed7010f02208d8b552532d43f3390837088db5a6  server/test/mcp-anleitung.test.ts

## Prüfbasis

- base: c590f9fadb24dcee44460df38f9a33f3e84030e5
- blob:fd8926a1a59041641edbe3d80ef2cb51108b3bd4  RestockTests/ClaudeAccountSectionTests.swift
- blob:e4e814ce97e7c0c70c428cc5d26f1207ae35ec75  RestockUITests/ClaudeSettingsUITests.swift
- blob:f93e7b09bc1e6774f6286d1a0c3c30081fe82470  SmartCart/Resources/de.lproj/Localizable.strings
- blob:4838367e703c01e37bf6371f614166f5f2438e24  SmartCart/Resources/en.lproj/Localizable.strings
- blob:6904e6249d52ad799f10c1dd8d667df718da9427  docs/artifacts/feat-377-ki-texte-offen/durchlauf/befund.md
- blob:32b090cab6cba83d5cc36d298d43f197e63cb173  server/src/anleitung.ts
- blob:a0e4fcb3a4cc7c3f6fa7c1540ff8561b7a1a9e3c  server/test/mcp-anleitung.test.ts
- fp:a34a05e6f8aab4476790d363db70864a6626858428d914f806003ef21a924690  RestockTests/ClaudeAccountSectionTests.swift
- fp:f4e3dab9b84872ff154d9502c371019d42e3b0fa2065b3848a9264ae07936727  RestockUITests/ClaudeSettingsUITests.swift
- fp:a947fa06f598678ad2cec898302f704d00448d50b8ed6248ef12e5a3254f713f  SmartCart/Resources/de.lproj/Localizable.strings
- fp:562b8d955f9bb6b42c79c75d6debdee63164f8faeb2c051eb58fcbca26cde87e  SmartCart/Resources/en.lproj/Localizable.strings
- fp:7e887c23a07e1cd8240113c8e3e875bad21dfa6465979a73d6787fd8c9bcc5d0  docs/artifacts/feat-377-ki-texte-offen/durchlauf/befund.md
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  server/src/anleitung.ts
- fp:5f8fe74a086d1d1c8ab03a478d8d045f0999644db7fb35d9369eabd6fe4ed52a  server/test/mcp-anleitung.test.ts

## Geprüfte Dateien

- sha256:ffbc1a679c394cde6875ff6fef43a0aeaa6b3b3cb2576040bf4c6c6a5e0e79c2  RestockTests/ClaudeAccountSectionTests.swift
- sha256:3f7e4c13e409d4460cb359e2ad57e712c347295958d5542987fc0fc992d3cf9e  RestockUITests/ClaudeSettingsUITests.swift
- sha256:650714b8dc38527f7a751115e2a350d335cd84e85004d7ef3bd7a239f5876831  SmartCart/Resources/de.lproj/Localizable.strings
- sha256:92dbcefc458a937e51fd1c156552cc3b7e72f9982ff9f1c36841fc21d8db049d  SmartCart/Resources/en.lproj/Localizable.strings
- sha256:c708d4d80c2b947663880c4a23c1e09c114a82ea06c70a69469314e8b6354b8f  docs/artifacts/feat-377-ki-texte-offen/durchlauf/befund.md
- sha256:eabecf01ed9558386afad1c4a84fc6bdd1185e977811744b7a63154da0bab455  server/src/anleitung.ts
- sha256:b3c5d0e950bc71854385a9f5ed7010f02208d8b552532d43f3390837088db5a6  server/test/mcp-anleitung.test.ts

## Prüfbasis

- base: c590f9fadb24dcee44460df38f9a33f3e84030e5
- blob:fd8926a1a59041641edbe3d80ef2cb51108b3bd4  RestockTests/ClaudeAccountSectionTests.swift
- blob:e4e814ce97e7c0c70c428cc5d26f1207ae35ec75  RestockUITests/ClaudeSettingsUITests.swift
- blob:f93e7b09bc1e6774f6286d1a0c3c30081fe82470  SmartCart/Resources/de.lproj/Localizable.strings
- blob:4838367e703c01e37bf6371f614166f5f2438e24  SmartCart/Resources/en.lproj/Localizable.strings
- blob:6904e6249d52ad799f10c1dd8d667df718da9427  docs/artifacts/feat-377-ki-texte-offen/durchlauf/befund.md
- blob:32b090cab6cba83d5cc36d298d43f197e63cb173  server/src/anleitung.ts
- blob:a0e4fcb3a4cc7c3f6fa7c1540ff8561b7a1a9e3c  server/test/mcp-anleitung.test.ts
- fp:a34a05e6f8aab4476790d363db70864a6626858428d914f806003ef21a924690  RestockTests/ClaudeAccountSectionTests.swift
- fp:f4e3dab9b84872ff154d9502c371019d42e3b0fa2065b3848a9264ae07936727  RestockUITests/ClaudeSettingsUITests.swift
- fp:a947fa06f598678ad2cec898302f704d00448d50b8ed6248ef12e5a3254f713f  SmartCart/Resources/de.lproj/Localizable.strings
- fp:562b8d955f9bb6b42c79c75d6debdee63164f8faeb2c051eb58fcbca26cde87e  SmartCart/Resources/en.lproj/Localizable.strings
- fp:7e887c23a07e1cd8240113c8e3e875bad21dfa6465979a73d6787fd8c9bcc5d0  docs/artifacts/feat-377-ki-texte-offen/durchlauf/befund.md
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  server/src/anleitung.ts
- fp:5f8fe74a086d1d1c8ab03a478d8d045f0999644db7fb35d9369eabd6fe4ed52a  server/test/mcp-anleitung.test.ts
