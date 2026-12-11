---
entity_id: claude-einstellungen
type: feature
created: 2026-12-07
updated: 2026-12-07
status: draft
workflow: feat-290-claude-einstellungen
tags: [feature, claude-verbindung, einstellungen, apple-anmeldung, ui, issue-290, epic-279]
---

# Claude-Verbindung A3: Einstellungsabschnitt „Claude“ (Issue #290)

## Approval

- [ ] Approved

Entwurf freigegeben vom PO am 2026-12-07 (Kommentar am Issue #290, „Entwurf freigegeben (PO, 2026-12-07)“): Entwurf A, „so wie in Loose Ends“; die Vorschau liegt unter `docs/artifacts/feat-290-claude-einstellungen/` (`entwurf.html`, `heute-*.png`, `entwurf-*.png`), die Alternative B (eine Zeile im Abschnitt „Entwickler“ mit Unterseite) ist verworfen. **Wichtigste Festlegung des PO:** Der Abschnitt hängt nicht am Entwicklermodus. Er ist sichtbar genau dann, wenn ein Kontozustand (`AccountState`) existiert, also bei eingeschaltetem Schalter `RSClaudeEnabled` mit gültiger Dienstadresse oder unter DEBUG mit den Debug-Argumenten aus A2, mit und ohne Entwicklermodus. Das ersetzt das ursprüngliche Kriterium des Issues „Ohne Entwicklermodus nicht sichtbar“ (und die Zeile „nur im Entwicklermodus“ im Lead der Entwurfsseite). Weitere Quellen: `docs/context/feat-290-claude-einstellungen.md` (Analysis), Vorgänger-Spec `docs/specs/services/claude-kontozustand.md` (A2).

## Purpose

Wer die Claude-Verbindung eingeschaltet hat, bekommt in den Einstellungen einen Abschnitt „Claude“: nicht verbunden mit dem Knopf „Mit Apple anmelden“ und einem Satz, was Restock dem Dienst zeigt, verbunden mit Stand, Letztem Abgleich, „Abmelden“ und „Konto löschen …“ (mit Rückfrage), und Fehler in Klartext. Die Ansicht zeichnet nur, was `AccountState` aus A2 entscheidet; sie sendet vor einem Tipp nichts.

## Source

Vorlage ist `henemm/loose-ends`, Stand `df675ef` (`LooseEnds/Views/AccountSection.swift`, Einbindung in `LooseEnds/Views/SettingsView.swift`, Zeilen ~225–237; lokal `/Users/hem/Developer/loose-ends`). Übernommen, nicht neu erfunden:

- die reine Funktion `layout(status:problem:)` mit `Layout` (Apple-Knopf sichtbar/aktiv, Fortschritt, Zeilen „verbunden“, `Hint`) und den vier Hinweisfällen `intro`, `signedIn`, `notAllowed`, `retryLater`;
- Apple-Knopf `SignInWithAppleButton` ohne Scopes, Nonce (gehasht) aus `beginSignIn()`, Abbruch und Fehler führen zu `cancelSignIn()`;
- Ersatzknopf mit Schein-Token für Tests und Durchlauf, weil Apples Dialog im Simulator unzuverlässig ist;
- `confirmationDialog` vor dem Löschen.

Abweichungen von der Vorlage (jeweils in Zeile 1 der neuen Datei genannt):

1. **Sichtbarkeit** hängt nur an `AccountState != nil`, nicht am Entwicklermodus (die Vorlage kennt keinen).
2. **Zeile „Letzter Abgleich“** ist neu (Vorlage hat keine); Feld `AccountState.lastSync: Date?`.
3. **Ersatzknopf** unter `#if DEBUG` und nur, wenn die Debug-Argumente aus A2 gesetzt sind (`ClaudeService.debugService(arguments:) != nil`), statt `ModelContainerFactory.isUITesting`.
4. Nur iPhone: keine `#if os(macOS)`-Zweige; Texte „Dieses iPhone“ (Restock läuft nur auf dem iPhone, `TARGETED_DEVICE_FAMILY = 1`), Listen statt Aufgaben; Texte über `String(localized:)` und `Localizable.strings` (Restock-Konvention), nicht über Katalog-Literale.
5. Protokollkategorie `com.johannesemmrich.Restock` / `account`.

## Dependencies

| Entität | Art | Zweck |
|---|---|---|
| `AccountState` (`.status`, `.lastProblem`, `beginSignIn`, `completeSignIn`, `cancelSignIn`, `signOut`, `deleteAccount`) | A2, `SmartCart/Claude/AccountState.swift` | alle Entscheidungen; A3 ergänzt nur `lastSync` |
| `ClaudeService.account(info:arguments:…)`, `ClaudeService.debugService(arguments:)` | A2, `AccountWiring.swift`, unverändert | liefert `AccountState?`; Debug-Weg für Tests |
| `SmartCartApp` (`@State account`) | A2 | A3 legt den Wert in die SwiftUI-Umgebung |
| `SettingsView` | Bestand | bindet den Abschnitt ein |
| `AuthenticationServices` (`SignInWithAppleButton`, `ASAuthorizationAppleIDRequest`) | System | echter Anmeldeknopf; Import nur in der neuen Section-Datei |
| `Observation`, SwiftUI-`Environment` mit Objekttyp | System (iOS 17+, Ziel iOS 18) | `@Environment(AccountState.self)` als Optional |
| `UITestWait`, `UITestLaunch` | Bestand, `RestockUITests/UITestWait.swift` | `waitUntilHittable()`, Start mit Gegenprobe |
| `server/scripts/dev-up.sh` | Dienst D2 (auf `main`) | nur für den Durchlauf, nie für Tests der CI |

## Scope

### Affected Files

| Datei | Änderung | Beschreibung |
|---|---|---|
| `SmartCart/Views/Settings/ClaudeAccountSection.swift` | CREATE | Zeilen, reine Funktionen `layout(status:problem:)`, `lastSyncText(_:now:…)`, Hinweistexte, Rückfrage, Apple-Knopf (einziger Ort mit `import AuthenticationServices`), DEBUG-Ersatzknopf; höchstens 150 Zeilen |
| `SmartCart/Views/Settings/SettingsView.swift` | MODIFY (~7) | `@Environment(AccountState.self) private var account: AccountState?` und der Abschnitt unmittelbar vor `if developerMode`, ohne Bedingung am Entwicklermodus |
| `SmartCart/SmartCartApp.swift` | MODIFY (~2) | `.environment(account)` an der Wurzelansicht |
| `SmartCart/Claude/AccountState.swift` | MODIFY (~6) | `private(set) var lastSync: Date?`, `func recordSync(at:)` (für A5 #292 und Tests), Zurücksetzen auf `nil` |
| `SmartCart/Resources/de.lproj/Localizable.strings`, `en.lproj/Localizable.strings` | MODIFY | 18 Schlüssel `settings.claude.*` je Sprache (je 18 Zeilen) |
| `Restock.xcodeproj/project.pbxproj` | MODIFY | neue App-Datei nur im Ziel `Restock`; zwei neue Testdateien (`RestockTests`, `RestockUITests`); von Hand: PBXBuildFile, PBXFileReference, PBXGroup, Sources-Phase |
| `scripts/test_claude_folder_targets.py` | MODIFY (Test) | T25 angepasst, Dateilisten ergänzt (siehe Test Plan) |
| `RestockTests/ClaudeAccountSectionTests.swift` | CREATE (Test) | `layout`, Hinweise, Zeittext, `lastSync` |
| `RestockUITests/ClaudeSettingsUITests.swift` | CREATE (Test) | Sichtbarkeit, Zustände, Rückfrage, Fehler, größte Schrift, Englisch, Durchlauf |

### Estimated Changes

- Dateien: 5 App-Dateien (Section, SettingsView, SmartCartApp, AccountState und die zwei Strings-Dateien als ein Sprachpaar gezählt), dazu Projektdatei, Strukturtest und zwei Testdateien. Das Dateilimit (4–5) wird durch das Sprachpaar und die Projektdatei knapp gestreift, nicht durch Funktionsumfang.
- App-Code: Section ≤ 150, Strings 36, SettingsView ~7, SmartCartApp ~2, AccountState ~6, zusammen rund 200, **harte Grenze 250 Zeilen** (Testcode zählt nicht). Über der Grenze: Arbeit unterbrechen und die Zahl nennen. Zählen vor dem Einbinden, nicht erst am Ende. Die drei Claude-Dateien aus A2 bleiben zusammen unter der bestehenden Grenze von 240 Zeilen (T24; Stand 228).

## Implementation Details

### Sichtbarkeit

`SmartCartApp` ergänzt `.environment(account)` an `OnboardingGate()` (Optional; `nil` heißt „kein Objekt in der Umgebung“). `SettingsView` liest `@Environment(AccountState.self) private var account: AccountState?` und zeigt, wenn der Wert nicht `nil` ist, einen eigenen `Section` mit Kopf „Claude“ (`settingsHeader`), den Zeilen aus `ClaudeAccountSection` und dem Hinweis als Fußzeile. Lage: letzter Abschnitt vor „Entwickler“, also nach „Support“ und vor `if developerMode`. Keine Bedingung am Entwicklermodus: der Abschnitt steht mit und ohne Entwicklermodus da, solange ein Kontozustand existiert; ohne Schalter und ohne Debug-Argumente fehlt er, auch im Entwicklermodus (keine Ersatzzeile, kein Zusatzzustand). Zeilenhintergrund `Color.surface` wie die Nachbarabschnitte.

### Zustände (reine Funktion `layout`)

| Zustand | Apple-Knopf | Fortschritt | Zeilen „verbunden“ | Hinweis |
|---|---|---|---|---|
| `signedOut` | sichtbar, aktiv | nein | nein | `intro` |
| `signingIn` | sichtbar, **nicht** aktiv | ja („Anmeldung läuft …“) | nein | `intro` |
| `signedIn` | nein | nein | ja | `signedIn`; mit `lastProblem == .retryLater` (gescheitertes Löschen) `retryLater` |
| `deleting` | nein | ja („Konto wird gelöscht …“) | nein | `signedIn` |
| `notAllowed` | sichtbar, aktiv | nein | nein | `notAllowed` |
| `retryLater` | sichtbar, aktiv | nein | nein | `retryLater` |

Der Apple-Knopf bleibt während `signingIn` in der Ansicht (damit Apples Dialog seine Antwort behält), ist aber gesperrt: kein Doppeltipp. Fortschrittszeilen und gesperrte Knöpfe verhindern auch bei `deleting` einen zweiten Aufruf (die Sperre selbst liegt in `AccountState`, A2).

### Zeilen und Rückfrage

Verbunden: „Mit Apple angemeldet · Dieses iPhone“ (`LabeledContent`), „Letzter Abgleich · <Text>“, „Abmelden“ (Textknopf in Akzentfarbe), „Konto löschen …“ (Textknopf in Akzentfarbe, öffnet `confirmationDialog` mit Titel, Nachricht, destruktivem „Konto löschen“ und „Abbrechen“; erst „Konto löschen“ ruft `deleteAccount()`). Abbrechen und Wegtippen senden nichts. In größter Schrift steht der Wert unter dem Titel (`LabeledContent` stapelt selbständig), nichts wird abgeschnitten.

### Letzter Abgleich

`AccountState.lastSync: Date?` (`private(set)`), gesetzt nur von `recordSync(at:)`, das `TranscriptSender` (A5, #292) nach jeder vom Dienst angenommenen Abschrift (204, Ausgang `done`) mit deren `generatedAt` ruft, solange die Sitzung dann noch `signedIn` ist; „unverändert, nicht gesendet“ und jeder Fehlschlag ändern nichts (Regel aus #333, `docs/specs/fast/fix-333-letzter-abgleich.md`). `lastSync` wird `nil` in `beginSignIn`, in `signOut` (auch ohne lesbares Token) und in jedem Zweig von `deleteAccount`, der `signedOut` ergibt; ein gescheitertes Löschen (`signedIn` mit `retryLater`) lässt es unberührt. Anzeige über die reine Funktion `ClaudeAccountSection.lastSyncText(_:now:calendar:locale:)`: `nil` → „noch keiner“ / „none yet“, sonst `DateFormatter` mit `doesRelativeDateFormatting`, `dateStyle = .medium`, `timeStyle = .short` in der übergebenen Sprache und Zeitzone (de: „Heute, 14:32“, en: „Today at 2:32 PM“; die Großschreibung bestimmt das System). Nach einem App-Start steht dort „noch keiner“, bis die erste Sendung angenommen ist (#333).

### Apple-Knopf und Ersatzknopf

Echter Knopf: `SignInWithAppleButton(.signIn, onRequest:, onCompletion:)`, Stil nach Farbschema, Höhe 44; `onRequest` setzt `requestedScopes = []` und `nonce = try account.beginSignIn()` (gehasht; ein Fehler wird nur mit Typnamen protokolliert); `onCompletion` reicht Identitäts-Token und Code als Text an `completeSignIn(identityToken:code:)`, bei fehlenden Teilen, Fehler oder Abbruch ruft es `cancelSignIn()`. Es werden weder Name noch Mail angefordert. Ersatzknopf (`#if DEBUG`, nur mit den Debug-Argumenten aus A2): normaler Knopf mit Symbol `apple.logo`, ruft `beginSignIn()` und `completeSignIn(identityToken: "UITEST-IDENTITY", code: "UITEST-CODE")`; im Release-Binary steht er nicht (`strings`-Beleg, die Zeichenketten `UITEST-IDENTITY`/`UITEST-CODE` dürfen nicht vorkommen). Beide Knöpfe tragen die Kennung `claude.appleButton`.

### Kennungen

`claude.appleButton`, `claude.progress`, `claude.signedInRow`, `claude.lastSyncRow`, `claude.signOut`, `claude.delete`, `claude.hint` (Fußzeile als eigenes `Text` mit Kennung).

### Texte (de / en, wörtlich)

Schlüssel-Präfix `settings.claude.`; Quelle ist der Freigabe-Kommentar des PO an Issue #290 vom 2026-12-07 (issuecomment-7473218801), wortgleich mit der Tabelle der Entwurfsseite (`docs/artifacts/feat-290-claude-einstellungen/entwurf.html`, Abschnitt „Texte“).

| Schlüssel | Deutsch | Englisch |
|---|---|---|
| `header` | Claude | Claude |
| `hint.intro` | Mit Apple anmelden, damit Claude deine offenen Einkaufslisten lesen und Artikel ergänzen kann. Restock zeigt dem Dienst deine Läden, offenen Artikel, kürzlich Erledigtes und fällige Nachkäufe, nie Preise, Bons, Fotos oder Kaufverlauf. Ohne Anmeldung verlässt nichts dieses iPhone. | Sign in with Apple so Claude can read your open shopping lists and add items. Restock shows the service your stores, open items, recently completed items and items due again, never prices, receipts, photos or purchase history. Without signing in, nothing leaves this iPhone. |
| `hint.signedIn` | Claude sieht deine offenen Listen. Abmelden trennt nur dieses iPhone. Konto löschen entfernt alles, was der Dienst für Claude von dir aufbewahrt. | Claude sees your open lists. Signing out disconnects only this iPhone. Deleting the account removes everything the service keeps of yours for Claude. |
| `hint.notAllowed` (seit #299) | Die Anmeldung ist gerade nicht möglich. Bitte morgen noch einmal versuchen. | Signing in isn’t possible right now. Please try again tomorrow. |
| `hint.retryLater` | Der Dienst ist gerade nicht erreichbar. Bitte später erneut versuchen. | The service can't be reached right now. Please try again later. |
| `row.signedIn` | Mit Apple angemeldet | Signed in with Apple |
| `row.place` | Dieses iPhone | This iPhone |
| `row.lastSync` | Letzter Abgleich | Last sync |
| `lastSync.none` | noch keiner | none yet |
| `signOut` | Abmelden | Sign out |
| `delete` | Konto löschen … | Delete account … |
| `progress.signingIn` | Anmeldung läuft … | Signing in … |
| `progress.deleting` | Konto wird gelöscht … | Deleting account … |
| `dialog.title` | Konto löschen? | Delete account? |
| `dialog.message` | Claude sieht deine Listen danach nicht mehr. Deine Listen in der App bleiben, wie sie sind. | Claude will no longer see your lists. Your lists in the app stay as they are. |
| `dialog.confirm` | Konto löschen | Delete account |
| `dialog.cancel` | Abbrechen | Cancel |
| `signInButton` | Mit Apple anmelden | Sign in with Apple |

`notAllowed` ist neutral formuliert, weil ein 401 bei der Anmeldung „ungültiges Token“ und „Ablehnung durch die Tür“ nicht unterscheidet (A2, offene Grenze). Der echte Apple-Knopf trägt Apples eigene, vom System lokalisierte Beschriftung; `signInButton` gilt nur für den Ersatzknopf.

### Wächter `scripts/test_claude_folder_targets.py`

T25 aus A2 wird angepasst: Das Verbot `.environment(…account` in `SmartCartApp.swift` fällt und wird zur Forderung (genau ein `.environment(account)`); das Verbot von `.environment(` im Ordner `SmartCart/Claude/`, von `withSession` und von `AuthenticationServices` in `SmartCart/Claude/` bleibt. Neu: `import AuthenticationServices` kommt in `SmartCart/` genau in `SmartCart/Views/Settings/ClaudeAccountSection.swift` vor. T21 (Zielzugehörigkeit) und die Dateilisten kennen die neue App-Datei und die zwei neuen Testdateien.

## Test Plan

### Automatisierte Tests (TDD RED)

`RestockTests/ClaudeAccountSectionTests.swift` (XCTest, `@MainActor`, Fake-Transport und `InMemorySessionStore` wie `AccountStateTests`):

- [ ] T1: GIVEN jeder der sechs Zustände WHEN `layout(status:problem:)` THEN entspricht das Ergebnis der Tabelle „Zustände“ (Knopf, Aktivität, Fortschritt, Zeilen, Hinweis); `signedIn` mit `problem == .retryLater` gibt `retryLater`, mit `nil` gibt `signedIn`; `signingIn` und `deleting` haben nie einen aktiven Apple-Knopf.
- [ ] T2: GIVEN die vier Hinweisfälle WHEN der Text je in de und en aufgelöst wird THEN gleicht er wörtlich der Tabelle „Texte“ (Schlüssel vorhanden, nicht der Schlüsselname selbst).
- [ ] T3: GIVEN `lastSyncText(nil, …)` THEN „noch keiner“ (de) bzw. „none yet“ (en); GIVEN ein Datum von heute 14:32 in fester Zeitzone und fester Sprache WHEN `lastSyncText` THEN enthält der Text „14:32“ (de) bzw. „2:32 PM“ (en) und das Wort „Heute“ bzw. „Today“; GIVEN ein Datum von gestern THEN ohne „Heute“.
- [ ] T4: GIVEN `AccountState` in `signedIn` mit `recordSync(at:)` WHEN `signOut`, `deleteAccount` (204), `deleteAccount` (401, Ablage leert sich) THEN ist `lastSync` jeweils `nil`; GIVEN `signedIn` mit `lastSync` WHEN `deleteAccount` scheitert (503) THEN bleibt `lastSync` erhalten und `lastProblem == .retryLater`; GIVEN `signedOut` mit altem Wert WHEN `beginSignIn` THEN `nil`.
- [ ] T5: GIVEN `AccountState` neu angelegt WHEN `lastSync` gelesen THEN `nil` (auch mit Token in der Ablage: der Start sendet nichts, setzt nichts).
- [ ] T6: GIVEN die Schlüssel `settings.claude.*` WHEN de und en verglichen werden THEN gleiche Schlüssel und Platzhalter (`LocalizationKeyParityTests` bleibt grün, neue Schlüssel in beiden Tabellen vorhanden).

`RestockUITests/ClaudeSettingsUITests.swift` (Start über `UITestLaunch.start`; Argumente `-hasCompletedOnboarding YES`, `-claudeDebugServiceForUITests http://127.0.0.1:9` (nicht lauschender Port: kein Netzverkehr zu einem echten Dienst, Anfragen scheitern als Transportfehler), `-claudeDebugSessionForUITests UITEST-TOKEN`; Einstellungen über das Zahnrad; Wischen bis zur Existenz über eine Hilfe wie `scrollUntilHittable`; kein Aufräum-Argument, weil nichts außerhalb des Prozesses entsteht; `-developerMode YES|NO` nur lesend gesetzt, die Klasse schreibt den Schlüssel nie):

- [ ] T7: GIVEN die Debug-Argumente und `-developerMode NO` WHEN Einstellungen THEN ist der Abschnitt „Claude“ sichtbar (`claude.signedInRow` existiert) und „Entwickler“ fehlt.
- [ ] T8: GIVEN die Debug-Argumente und `-developerMode YES` WHEN Einstellungen THEN sind „Claude“ und „Entwickler“ da, „Claude“ liegt oberhalb von „Entwickler“ (Rahmenvergleich `maxY`/`minY`).
- [ ] T9: GIVEN **keine** Debug-Argumente (kein Schalter) und `-developerMode YES` bzw. `NO` WHEN Einstellungen THEN fehlt jede Claude-Kennung (`claude.*` zählt 0, kein Kopf „Claude“).
- [ ] T10: GIVEN verbunden (Debug-Sitzung) WHEN die Zeilen gelesen werden THEN stehen „Mit Apple angemeldet“, „Dieses iPhone“, „Letzter Abgleich“ mit „noch keiner“, „Abmelden“ und „Konto löschen …“ im Fenster und antippbar (`waitUntilHittable()` liefert `matched`), der Hinweis `claude.hint` trägt den Satz `hint.signedIn`.
- [ ] T11: GIVEN verbunden WHEN „Konto löschen …“ getippt wird THEN erscheint die Rückfrage mit Titel „Konto löschen?“, den Knöpfen „Konto löschen“ und „Abbrechen“; „Abbrechen“ schließt sie, der Zustand bleibt „verbunden“ (T10-Zeilen weiter da), 0 Anfragen gehen hinaus (kein `lastProblem`-Text).
- [ ] T12: GIVEN verbunden und nicht lauschender Dienst WHEN „Konto löschen …“ → „Konto löschen“ THEN bleibt der Abschnitt verbunden und `claude.hint` zeigt „Der Dienst ist gerade nicht erreichbar. Bitte später erneut versuchen.“ (`lastProblem`); ohne Doppeltipp-Folge (genau eine Rückfrage, kein zweiter Dialog).
- [ ] T13: GIVEN verbunden WHEN „Abmelden“ getippt wird THEN erscheinen der Ersatzknopf (`claude.appleButton`) und der Satz `hint.intro`, die Zeilen „verbunden“ sind weg; WHEN der Ersatzknopf getippt wird THEN endet der Zustand (Transportfehler) mit dem Satz `hint.retryLater` und dem Knopf weiter aktiv (Fehlerfall in Klartext).
- [ ] T14: GIVEN `AccessibilityXXXL` (`-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL`) in den Zuständen verbunden, nicht verbunden und Fehler WHEN die Zeilen, der Hinweis und die Rückfrage geöffnet werden THEN liegt jede Zeile und jeder Knopf im Fenster und ist antippbar, der Hinweis ist vollständig im Fenster erreichbar (`claude.hint` nach Wischen mit endlichem, nicht leerem Rahmen), die Rückfrage-Knöpfe sind antippbar.
- [ ] T15: GIVEN `-AppleLanguages (en) -AppleLocale en_US` WHEN verbunden und nicht verbunden THEN stehen die englischen Texte der Tabelle („Signed in with Apple“, „This iPhone“, „Last sync“, „none yet“, „Sign out“, „Delete account …“, `hint.intro` englisch).
- [ ] T16: GIVEN die Umgebungsvariablen `TEST_RUNNER_RESTOCK_CLAUDE_UI_SERVICE`, `TEST_RUNNER_RESTOCK_CLAUDE_UI_TOKEN`, `TEST_RUNNER_RESTOCK_CLAUDE_UI_CASE` (`error`, `connected`, `logout`, `delete`) und `TEST_RUNNER_RESTOCK_CLAUDE_UI_SHOTS` (Ordner) WHEN der Durchlauf gegen `server/scripts/dev-up.sh` läuft THEN: `error` meldet sich ab, tippt den Ersatzknopf, der Dienst antwortet 503 und der Satz `hint.retryLater` steht da; `connected` zeigt den verbundenen Abschnitt; `logout` und `delete` führen Abmelden bzw. Löschen mit Rückfrage aus und enden in „nicht verbunden“; je Fall Bilder als `XCTAttachment`; ohne Umgebungswert überspringt sich der Test (`XCTSkip`), er ist kein Tor und läuft in CI nicht. Die Gegenprobe gegen den Dienst (`GET /app/ping` mit demselben Token danach 401) macht der Durchlauf-Ablauf außerhalb des Tests (siehe AC-13).

`scripts/test_claude_folder_targets.py` (Python, CI-Liste „Strukturtests (Python)“):

- [ ] T17: GIVEN `project.pbxproj` WHEN geparst THEN steht `ClaudeAccountSection.swift` nur in den Sources von `Restock`, `ClaudeAccountSectionTests.swift` nur in `RestockTests`, `ClaudeSettingsUITests.swift` nur in `RestockUITests`.
- [ ] T18: GIVEN `SmartCart/` WHEN durchsucht THEN steht `import AuthenticationServices` nur in `SmartCart/Views/Settings/ClaudeAccountSection.swift`, nie in `SmartCart/Claude/`; `withSession` und `.environment(` kommen in `SmartCart/Claude/` nicht vor; `SmartCartApp.swift` enthält genau ein `.environment(account)` und genau einen Aufruf `ClaudeService.account(`.
- [ ] T19: GIVEN die Section-Datei WHEN gezählt wird THEN höchstens 150 physische Zeilen; `SettingsView.swift` enthält den Abschnitt vor dem Block `if developerMode` und die Section-Datei enthält kein `developerMode`.
- [ ] T20: GIVEN alle `*.entitlements`, `project.yml`, `project.pbxproj` und `Info.plist`-Quellen WHEN durchsucht THEN kommt `applesignin` nirgends vor und es gibt keinen neuen Nutzungshinweis (T23 aus A2 bleibt grün).
  - Vermerk (2026-12-07): Das Verbot von `applesignin` (T20, T23 aus A2) ist durch #296 (B2) aufgehoben; das Recht steht seitdem nur im App-Ziel (`SmartCart/SmartCart.entitlements`), Spec `docs/specs/services/claude-dienst-inbetriebnahme.md`.

## Acceptance Criteria

- AC-1: GIVEN nicht verbunden (`signedOut`, `notAllowed`, `retryLater`) WHEN die Einstellungen offen sind THEN zeigt der Abschnitt „Claude“ den Apple-Anmeldeknopf und den Satz `hint.intro` (bzw. den Fehlersatz), und sonst nichts anderes (T1, T13, T15).
- AC-2: GIVEN verbunden (`signedIn`) WHEN die Einstellungen offen sind THEN zeigt der Abschnitt „Mit Apple angemeldet · Dieses iPhone“, „Letzter Abgleich“ („noch keiner“, bis eine Abschrift angenommen ist, danach deren `generatedAt` in der Form „Heute, 14:32“; Regel aus #333), „Abmelden“ und „Konto löschen …“ und den Satz `hint.signedIn` (T3, T10).
- AC-3: GIVEN „Konto löschen …“ WHEN getippt THEN fragt die App erst „Konto löschen?“ mit „Konto löschen“ und „Abbrechen“; erst die Bestätigung löscht, Abbrechen sendet nichts und ändert nichts (T11, T12).
- AC-4: GIVEN die Anmeldung scheitert mit `notAllowed` THEN steht „Die Anmeldung ist gerade nicht möglich. Bitte morgen noch einmal versuchen.“ (Wortlaut seit #299), mit `retryLater` THEN „Der Dienst ist gerade nicht erreichbar. Bitte später erneut versuchen.“; GIVEN das Löschen scheitert (`signedIn`, `lastProblem == .retryLater`) THEN bleibt der Zustand verbunden und derselbe Satz `retryLater` steht als Hinweis (T1, T2, T12, T13).
- AC-5: GIVEN `signingIn` oder `deleting` WHEN der Abschnitt gezeichnet wird THEN steht eine Fortschrittszeile („Anmeldung läuft …“ bzw. „Konto wird gelöscht …“) und der Anmeldeknopf ist gesperrt bzw. entfällt, es gibt keine Doppeltipp-Folge (zweite Anmeldung, zweite Löschung) (T1, T12).
- AC-6: GIVEN `AccountState` existiert (Schalter `RSClaudeEnabled` mit gültiger Adresse oder DEBUG-Argumente) WHEN die Einstellungen offen sind THEN ist der Abschnitt sichtbar, mit und ohne Entwicklermodus, oberhalb von „Entwickler“; GIVEN kein `AccountState` (ohne Schalter und ohne Debug-Argumente) THEN fehlt jede Claude-Zeile, auch im Entwicklermodus (T7, T8, T9). Das ersetzt das ursprüngliche Kriterium „Ohne Entwicklermodus nicht sichtbar“ (PO, 2026-12-07).
- AC-7: GIVEN die Texte WHEN de und en geprüft werden THEN stehen alle sichtbaren Texte wörtlich wie in der Tabelle „Texte“, in beiden `Localizable.strings` mit gleichen Schlüsseln (T2, T6, T15, `LocalizationKeyParityTests`).
- AC-8: GIVEN größte Schrift (`AccessibilityXXXL`) WHEN verbunden, nicht verbunden, im Fehlerfall und in der Rückfrage THEN liegt jede Zeile, jeder Knopf und der Hinweis im Fenster und ist antippbar bzw. vollständig erreichbar (T14).
- AC-9: GIVEN `AccountState.lastSync` WHEN Abmelden, Konto löschen (204 oder 401) oder eine neue Anmeldung geschieht THEN ist es `nil`; ein gescheitertes Löschen lässt es unberührt; nur `recordSync(at:)` setzt es (T4, T5).
- AC-10: GIVEN der Apple-Knopf WHEN er benutzt wird THEN fordert er keine Scopes an, sendet nur die gehashte Nonce an Apple und den Rohwert über `completeSignIn` an den Dienst, und jeder Abbruch oder Fehler ruft `cancelSignIn()` (Code-Prüfung gegen die Vorlage, Wächter T18 für den Import-Ort); vor einem Tipp wird nichts gesendet (T11: 0 Anfragen nach Abbrechen).
- AC-11: GIVEN der Release-Build WHEN er gebaut und per `strings` durchsucht wird THEN stehen die Zeichenketten `UITEST-IDENTITY` und `UITEST-CODE` nicht im Binary; Debug und Release (`xcodebuild build -configuration Release`) kompilieren; die Debug-Argumente haben weiter keinen Zustand und brauchen keinen Aufräumer (Beleg `docs/artifacts/feat-290-claude-einstellungen/release-strings-check.txt`).
- AC-12: GIVEN der Strukturtest WHEN er läuft THEN erzwingt er die Zielzugehörigkeit der neuen Dateien, den Import von `AuthenticationServices` nur in der Section-Datei, genau ein `.environment(account)`, die Zeilengrenzen (Section ≤ 150, A2-Dateien ≤ 240) und das Fehlen von `applesignin` (T17–T20). Der App-Code insgesamt bleibt unter 250 Zeilen (Beleg `git diff --numstat origin/main -- SmartCart`, im PR genannt).
- AC-13: Benutzen statt nur testen: GIVEN `server/scripts/dev-up.sh` läuft (je Fall ein Start, eine Sitzung je Start) WHEN der Durchlauf T16 im Simulator `Restock-Validate` mit den Argumenten `-claudeDebugServiceForUITests <SERVICE_URL>` und `-claudeDebugSessionForUITests <SESSION_TOKEN>` fährt THEN belegen Bilder (hell und dunkel, ein Bild in größter Schrift, ein Bild englisch) unter `docs/artifacts/feat-290-claude-einstellungen/durchlauf/`: (a) Fehlerfall: Abmelden, Ersatzknopf, der Testmodus antwortet auf `/auth/apple` mit 503, der Satz „Der Dienst ist gerade nicht erreichbar …“ steht da; (b) verbunden mit „Letzter Abgleich · noch keiner“ (seit #333: „Heute“ und Uhrzeit, der Testmodus nimmt die Abschrift an; Bilder unter `docs/artifacts/fix-333-letzter-abgleich/durchlauf/`); (c) Abmelden: danach `GET /app/ping` mit demselben Token 401; (d) Konto löschen mit Rückfrage: nach Bestätigung nicht verbunden und `ping` 401. Claude sieht sich jedes Bild an und vermerkt je Bild „sichtbar, vollständig, lesbar“ in `durchlauf/befund.md`; die Aufnahmen entstehen aus einem echten Lauf (`XCTAttachment`), nicht von Hand.
- AC-14: GIVEN die Änderung WHEN der Diff geprüft wird THEN gibt es keine Schema- und keine CloudKit-Änderung, kein neues Modellfeld, keinen neuen `@AppStorage`-Schlüssel, keine neuen Rechte in `Info.plist` oder den Entitlements, kein `applesignin`; die Bestandssuite (Unit und UI) bleibt grün bis auf die zwei bekannten zeitabhängigen `ConsumptionPatternTests`, falls sie im Zeitfenster der Zeitumstellung noch rot sind (Testzahl und Fehlschläge prüfen, kein Null-Test-Lauf).

## Alternativen

- **B: eine Zeile „Claude“ im Abschnitt „Entwickler“ mit Unterseite** (wie „iCloud-Abgleich“): spart Platz in der Übersicht, kostet einen Tipp mehr und hängt am Entwicklermodus. Verworfen vom PO (Entwurf A gewählt, Abschnitt unabhängig vom Entwicklermodus). Gekippt wird damit das ursprüngliche Issue-Kriterium „nur im Entwicklermodus“, keine ADR.
- **`AccountState` als Parameter durch `HomeView` zur `SettingsView` reichen** (8–12 Zeilen in drei Dateien) oder ein Wrapper (~25 Zeilen) statt `.environment`: mehr Code und mehr Dateien. Verworfen.
- **`lastSync` in `UserDefaults`**: eine zweite Quelle neben `AccountState`; verworfen. **Zeile erst ab A5 zeigen:** ließe das Kriterium „Letzter Abgleich“ ausfallen; verworfen.
- **Hinweiszeile statt Fehlen des Abschnitts bei Entwicklermodus ohne Schalter:** Zusatzzustand ohne Nutzen; verworfen.
- **Apple-Knopf erst mit der Fähigkeit bauen:** dann gäbe es keinen Durchlauf des Abschnitts; verworfen, der Knopf endet bis B2 mit „nicht verbunden“ (siehe offene Grenzen).

Keine frühere ADR wird gekippt.

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine
- **Rationale:** Die Ansicht folgt der Vorlage aus Loose Ends und der Zerlegung aus A2 (Entscheidungen in `AccountState`, Zeichnen in der Ansicht); `.environment` statt Parameterkette ist eine lokale Wahl, die Sichtbarkeitsregel (Kontozustand statt Entwicklermodus) hat der PO am Issue festgelegt.

## Offene Grenzen

- **Apple-Fähigkeit fehlt bewusst:** `com.apple.developer.applesignin` kommt erst mit B2 (#296, nur auf Wort des PO) in App-ID, Profil und Entitlements. Der echte Apple-Knopf endet bis dahin mit einem Apple-Fehler, `cancelSignIn()` und dem Zustand „nicht verbunden“; das ist kein Defekt von A3, sondern die dokumentierte Reihenfolge der Schritte.
- Die Apple-Anmeldung im Simulator ist unzuverlässig (Fehler 1000, Apple-Forum 837902); deshalb gibt es den DEBUG-Ersatzknopf. Der echte Knopf und Apples Dialog sind nicht automatisiert geprüft.
- „Letzter Abgleich“ zeigt nach einem App-Start „noch keiner“, bis die erste Abschrift angenommen ist; danach deren `generatedAt` (Regel aus #333, belegt durch U1 in `ClaudeSettingsUITests` und den Durchlauf T16 `connected`).
- `notAllowed` ist über den Testmodus des Dienstes nicht herstellbar (`/auth/apple` antwortet dort 503); seit #299 belegt ihn ein UI-Test mit einem Stummel, der 401 antwortet.
- Ein 401 bei der Anmeldung ist mehrdeutig (ungültiges Token oder Ablehnung durch die Tür), der Satz bleibt deshalb neutral; keine automatische Wiederholung bei `retryLater`.
- Die UI-Tests T7–T15 laufen mit einer nicht lauschenden Adresse und prüfen deshalb den Fehlerweg nur als Transportfehler; der echte Dienst (503, 401, 204) ist nur im Durchlauf (T16, AC-13) belegt, der kein Tor ist und in CI nicht läuft.
- Der Abschnitt zeigt keinen Kontonamen und keine Mail (die Anmeldung fordert keine Scopes an).
- Die Fußzeile trägt in `retryLater` nach gescheitertem Löschen denselben Satz wie nach gescheiterter Anmeldung; ein eigener Satz „Löschen fehlgeschlagen“ ist nicht vorgesehen (wie in der Vorlage).
- Zeilenbudget: knapp (rund 200 von 250); die Section-Datei darf 150 Zeilen nicht überschreiten, sonst wird die Arbeit unterbrochen und die Zahl genannt.
- Die Großschreibung von „Heute“ im Zeitwert bestimmt das System (`DateFormatter`), nicht die App.
- Nichts auf Hennings Geräten geprüft; Simulator und Rechner sind frei. Schwere Läufe nur mit den Sperren `/tmp/heavy-build.lock` und `/tmp/loose-ends-testlauf.lock` per `mkdir`.

## Definition of Done

- [ ] App-Build für den Simulator grün (Debug und Release)
- [ ] Tests T1–T6 und T17–T20 grün; UI-Tests T7–T15 grün (zweimal gemessen, kein Aussetzer); T16 als Durchlauf gefahren und protokolliert
- [ ] Belege unter `docs/artifacts/feat-290-claude-einstellungen/`: `release-strings-check.txt`, `durchlauf/` mit Bildern und `befund.md`
- [ ] Volle Unit-Suite ohne neue Fehlschläge; CI grün
- [ ] App-Code gezählt (`git diff --numstat origin/main -- SmartCart`), Zahl im PR genannt, höchstens 250
- [ ] Zeile 1 der Section-Datei nennt Herkunft (henemm/loose-ends, df675ef) und die Anpassungen; `CLAUDE.md` um einen Absatz zur Claude-Verbindung A3 ergänzt; Issue #290 kommentiert, #296 (B2) und #292 (A5, „Letzter Abgleich“ über `recordSync(at:)`) verwiesen

## Changelog

- 2026-12-07: Initiale Spec erstellt (Issue #290, Epic #279 A3), Entwurf A freigegeben, Sichtbarkeit nach Kontozustand statt Entwicklermodus.
- 2026-12-07: PO-Entscheidung in Phase 6 (Issue-Kommentar 7474361497): Rückfrage als `.alert` statt `confirmationDialog`, weil iOS 26/27 den Dialog am Listenknopf als Popover ohne „Abbrechen“ zeigt; Texte unverändert.
- 2026-12-10: Issue #299: Block mit der Connector-Adresse und „Kopieren“ zwischen „Letzter Abgleich“ und „Abmelden“, neuer Satz bei einer Abweisung (`docs/specs/services/claude-oeffnung.md`).
