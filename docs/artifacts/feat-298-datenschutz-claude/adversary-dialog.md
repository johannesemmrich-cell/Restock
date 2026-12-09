# Adversary Dialog — feat-298-datenschutz-claude
Spec: docs/specs/views/datenschutz-claude-verbindung.md
Datum: 2026-12-09 20:31

## Checkliste
- [x] **AC-1:** Die Datenschutzerklärung in der App (`LegalView.privacyPolicy`) enthält einen eigenen Abschnitt "Verbindung zu Claude (freiwillig)", der Konto, Abschrift, Aufträge, Kennung der Installation, Weckruf mit Push-Token (Gerätetoken), Ort (Hetzner Online GmbH, Deutschland), Verantwortlicher des Dienstes (HENEMM GmbH in Abschnitt 1), Server-Protokolle (14 Tage, Art. 6 Abs. 1 lit. f DSGVO), Sicherungen (höchstens 30 Tage) und Löschen nennt. Nachweis: Unit-Test 1 und UI-Durchlauf (Einstellungen, Rechtliches, Datenschutzerklärung öffnen, neuen Abschnitt sehen, Aufnahme als Anhang).
- [x] **AC-2:** Der Text behauptet nicht mehr, alle Daten blieben ausschließlich lokal; er sagt stattdessen, dass es einen eigenen Dienst nur für die freiwillige Verbindung zu Claude gibt. Nachweis: Unit-Test 2 und `grep -c "ausschließlich lokal" SmartCart/Views/Settings/LegalView.swift docs/appstore/datenschutz.md` liefert 0 je Datei; englisch Test 8.
- [x] **AC-3:** Das Privacy-Manifest und die Angaben für App Store Connect stimmen mit dem überein, was der Dienst speichert: DeviceID verknüpft, UserID, OtherUserContent, PurchaseHistory verknüpft, kein Tracking, Zweck App-Funktionalität; die Fragebogen-Liste liegt als Issue-Kommentar vor. Nachweis: Unit-Test 3 und der Issue-Kommentar (Lieferung 1).
- [x] **AC-4:** Die Datenschutzseite und der App-Text sind wortgleich und tragen den Stand Dezember 2026; der Text für die Datenschutzseite (de und en) ist als Issue-Kommentar geliefert. Nachweis: `python3 scripts/test_asc_texts.py` grün (Test 6), Unit-Test 4, Test 8 und Lieferung 2.
- [x] **AC-5:** Die Aussagen über Abschrift, Aufträge, Weckruf und Löschen stimmen mit den Restock-Fakten überein: Abschrift mit Notiz, Menge, Kategorie, dringend, Läden, kürzlich Erledigtem (7 Tage), fälligen Nachkäufen; Aufträge für die Ausführung verfallen nach 7 Tagen und bleiben bis zur Kontolöschung gespeichert; "Abmelden" löscht das Gerätetoken dieses Geräts; Wo ohne Aussage zur Auftragsverarbeitung. Nachweis: Review jeder Aussage gegen die Belegtabelle der Kontextdatei (Zeile je Aussage), Unit-Test 1.
- [x] **AC-6:** Der neue Text bleibt in der Darstellung sauber: nur Absätze `**Titel**\nText`, keine Zeile mit "- ", die Zählung 18 Aufzählungspunkte und die Nutzungsbedingungen (Stand Oktober 2026) bleiben unverändert. Nachweis: Unit-Test 5 und Test 4.
- [x] **AC-7:** Scope und Freigabe: Der Diff enthält App-Code nur im Textliteral und in der Manifest-Zeile (5 Dateien aus der Scope-Tabelle), keine Änderung an `docs/specs/appstore/app-store-auftritt.md`, `docs/appstore/{de,en}.md`, `ci.yml`, `project.pbxproj`, Server oder Vertrag; der Wortlaut wird erst nach Hennings datierter Freigabe eingebaut (Changelog-Eintrag). Nachweis: `git diff --stat` gegen `origin/main`, Changelog.

## Dialog

### Runde 1
**Adversary:** Maschineller Vergleich: jeder Absatz des Spec-Entwurfs (de Z. 86-151, en Z. 163-226) wurde als Teilstring in LegalView.swift bzw. datenschutz.md (## Deutsch / ## English) gesucht; null fehlende Absaetze (Skript im Scratchpad). `python3 scripts/test_asc_texts.py`: 10 Tests OK. `xcodebuild test -only-testing:RestockTests/PrivacyManifestTests` (Restock-Validate-272, unter beiden Sperren): 21 Tests, 0 Fehler, TEST SUCCEEDED (docs/artifacts/feat-298-datenschutz-claude/adversary-test-run.txt).

- AC-1 PROVEN.
Code reference: SmartCart/Views/Settings/LegalView.swift:193 (Abschnitt "Verbindung zu Claude (freiwillig)" nach Open Prices Z. 190, vor "In-App-Kaeufe" Z. 229), Z. 164 (HENEMM GmbH in Abschnitt 1), Z. 218 (Server-Protokolle 14 Tage, Art. 6 lit. f), Z. 221 (Sicherungen 30 Tage).
- AC-2 PROVEN.
Code reference: SmartCart/Views/Settings/LegalView.swift:173 (ohne "ausschliesslich", Satz zum eigenen Dienst). grep -c "ausschließlich lokal" = 0 in LegalView.swift und datenschutz.md; "exclusively locally" 0.
- AC-3 PROVEN.
Code reference: SmartCart/PrivacyInfo.xcprivacy:85 (DeviceID Linked true, Tracking false, AppFunctionality). plistlib: UserID, OtherUserContent, PurchaseHistory, PhotosorVideos, CoarseLocation, Name unveraendert true/false, NSPrivacyTracking false. Fragebogen-Liste als Kommentar "Lieferung 1" an #298 vorhanden (gh issue view 298 --comments).
- AC-4 PROVEN.
Code reference: SmartCart/Views/Settings/LegalView.swift:152 (Stand: Dezember 2026); test_asc_texts.py gruen; Kommentar "Lieferung 2" an #298 mit de und en.
- AC-5 PROVEN (Stichproben gegen Server/App).
Code reference: SmartCart/Views/Settings/LegalView.swift:205 (Weckruf: 10 Geraete, 15 Min.). Belege: server/src/devices.ts:10 MAX_DEVICES = 10; server/src/apns.ts:23 MIN_GAP_MS = 15 min; server/src/accounts.ts:27 SESSION_IDLE_DAYS = 90; SmartCart/Claude/AccountState.swift:80 signOut ruft client.logout mit X-Device. Wortlaut wortgleich zum Spec-Entwurf (maschinell).
- AC-6 PROVEN.
Code reference: SmartCart/Views/Settings/LegalView.swift:277 (Nutzungsbedingungen weiter Oktober 2026). Keine "- "-Zeile im neuen Abschnitt (Z. 193-228); die einzigen "- "-Zeilen sind die 18 Altpunkte (Z. 252-257 u. a.); PrivacyManifestTests inkl. 18-Punkte-Test gruen.
- AC-7 PROVEN.
Code reference: SmartCart/Views/Settings/LegalView.swift:151
git diff --stat 436c93d..HEAD: nur PrivacyManifestTests, DynamicTypeUITests, PrivacyInfo.xcprivacy, LegalView.swift, datenschutz.md, Artefakte, Briefing, Kontext, Spec; keine Aenderung an app-store-auftritt.md, docs/appstore/{de,en}.md, ci.yml, project.pbxproj, server/, Vertrag. Changelog Z. 303 der Spec traegt die Freigabe.

Versuche zu brechen: (a) DynamicTypeUITests-Aenderung: alt BEGINSWITH "Johannes Emmrich" AND CONTAINS Eichenaue; neu BEGINSWITH "Fuer die App:" AND CONTAINS Name AND CONTAINS Eichenaue AND NOT CONTAINS "2. Welche Daten": gleiche oder strengere Pruefung, nicht schwaecher (Name bleibt Pflicht). Der Test wuerde ein falsch geschnittenes Textelement weiter fangen. (b) Neuer UI-Test prueft nur Existenz des Titels per BEGINSWITH, nicht Inhalt; akzeptabel laut Spec Test 7. (c) Spec-interner Widerspruch: englischer Abschnitt 1 verweist auf "Connection to Claude (optional)", der Abschnitt heisst "(voluntary)"; wortgleich zum freigegebenen Entwurf uebernommen, Verweis laeuft ins Leere.
**Implementierer:** keine Antwort (isolierte Pruefung).

### Runde 2
**Adversary:** Zweiter Angriff auf Randfaelle. (1) Zusage "Abmelden loescht das Geraetetoken dieses Geraets" (de Abschnitt Loeschen und Weckruf): AccountState.signOut raeumt lokal zuerst, ruft dann den Dienst; bei Netzfehler wird nur geloggt, bei fehlendem Geraetekennzeichen (try? device()) wird ohne X-Device abgemeldet. Dann bleibt das Token beim Dienst bis zur Kontoloeschung. Der Text sagt es unbedingt; Best-Effort-Verhalten ist nicht erwaehnt. (2) Manifest: Name-Typ bleibt vorhanden (alt), nicht in der Fragebogen-Liste (nur "neu oder geaendert"), keine Abweichung zur Spec. (3) Zeichensatz: Swift-Literal nutzt typografische Anfuehrungszeichen, kein Escaping-Problem; maschineller Vergleich fand beide Fassungen gleich. (4) Approval-Kasten der Spec zeigt "[ ] Approved" und "Freigabe steht aus", Changelog Z. 303 traegt die datierte Freigabe; Dokumentenstand nicht nachgezogen, kein Codeproblem.
**Implementierer:** keine Antwort.

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`)

## Verdict

Findings (alle nicht blockierend):
- F001 LOW edge_case
Code reference: SmartCart/Claude/AccountState.swift:80
signOut loescht das Geraetetoken nur, wenn der Dienst erreichbar ist und die Geraetekennung lesbar ist (Fehler wird verschluckt); der freigegebene Text sagt unbedingt "loescht das Geraetetoken". Remediation: Text bei Gelegenheit mit "versucht" relativieren oder Token-Loeschung bei Fehler nachholen (Rechtstext, nur nach Freigabe).
- F002 LOW spec_violation (Spec-intern)
Code reference: docs/appstore/datenschutz.md:143 (englischer Abschnitt 1 verweist auf "Connection to Claude (optional)", Abschnitt heisst "(voluntary)"). Wortgleich zur Spec uebernommen; Spec und Text bei naechster Freigabe angleichen.

Tests: 21 passed, 0 failed (PrivacyManifestTests); test_asc_texts.py 10 OK.

VERDICT: VERIFIED

## Geprüfte Dateien

- sha256:87ad822bca3ed0de1b7c9151a6cca49d3c17e7bafc9e58a212312c73c2ce4032  SmartCart/Claude/AccountState.swift
- sha256:4d5b1a852fc36203e5611003c1eb8533e6bf96b658ee4158dd0262d01394943d  SmartCart/PrivacyInfo.xcprivacy
- sha256:f048fd7ac57e99d7a5a32bfa073b1684ed99bd2a8b64c75aa31d3c28744bab9b  SmartCart/Views/Settings/LegalView.swift
- sha256:142e04fe122d8265120ee56d45d64357bf904312a276631dc86c68bd71f1dc43  docs/appstore/datenschutz.md

## Prüfbasis

- base: 436c93d88d6e4b2bcae73af50bd92dcb817b01d1
- blob:589bd8e4691534a59801544941a5c3463f05588a  SmartCart/Claude/AccountState.swift
- blob:f63a8629151555af0f61ff790f9c3edb6f5fdddc  SmartCart/PrivacyInfo.xcprivacy
- blob:fe2edbb9970bb2fcfaea5d3f4b90d3fa3baac4e2  SmartCart/Views/Settings/LegalView.swift
- blob:99fe8cea7e08cca140ad6850f3a547554bea1eba  docs/appstore/datenschutz.md
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  SmartCart/Claude/AccountState.swift
- fp:fa81dfb648a431bc9a10378e1da8593ed6393492ba544300798ed2cc4b5639ea  SmartCart/PrivacyInfo.xcprivacy
- fp:321eadb592474f8679c679e6ac72829672db0a054e77aa856e21861b1318d998  SmartCart/Views/Settings/LegalView.swift
- fp:143372a0ac4b7ade9d8df9b737b39b5ab02e1521757fb0dcb12f72118a9e243b  docs/appstore/datenschutz.md

## Geprüfte Dateien

- sha256:87ad822bca3ed0de1b7c9151a6cca49d3c17e7bafc9e58a212312c73c2ce4032  SmartCart/Claude/AccountState.swift
- sha256:4d5b1a852fc36203e5611003c1eb8533e6bf96b658ee4158dd0262d01394943d  SmartCart/PrivacyInfo.xcprivacy
- sha256:f048fd7ac57e99d7a5a32bfa073b1684ed99bd2a8b64c75aa31d3c28744bab9b  SmartCart/Views/Settings/LegalView.swift
- sha256:142e04fe122d8265120ee56d45d64357bf904312a276631dc86c68bd71f1dc43  docs/appstore/datenschutz.md

## Prüfbasis

- base: 436c93d88d6e4b2bcae73af50bd92dcb817b01d1
- blob:589bd8e4691534a59801544941a5c3463f05588a  SmartCart/Claude/AccountState.swift
- blob:f63a8629151555af0f61ff790f9c3edb6f5fdddc  SmartCart/PrivacyInfo.xcprivacy
- blob:fe2edbb9970bb2fcfaea5d3f4b90d3fa3baac4e2  SmartCart/Views/Settings/LegalView.swift
- blob:99fe8cea7e08cca140ad6850f3a547554bea1eba  docs/appstore/datenschutz.md
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  SmartCart/Claude/AccountState.swift
- fp:fa81dfb648a431bc9a10378e1da8593ed6393492ba544300798ed2cc4b5639ea  SmartCart/PrivacyInfo.xcprivacy
- fp:321eadb592474f8679c679e6ac72829672db0a054e77aa856e21861b1318d998  SmartCart/Views/Settings/LegalView.swift
- fp:143372a0ac4b7ade9d8df9b737b39b5ab02e1521757fb0dcb12f72118a9e243b  docs/appstore/datenschutz.md
