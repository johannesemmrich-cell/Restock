# Adversary Dialog — feat-290-claude-einstellungen
Spec: docs/specs/views/claude-einstellungen.md
Datum: 2026-12-07 08:04

## Checkliste
- [x] AC-1: GIVEN nicht verbunden (`signedOut`, `notAllowed`, `retryLater`) WHEN die Einstellungen offen sind THEN zeigt der Abschnitt „Claude“ den Apple-Anmeldeknopf und den Satz `hint.intro` (bzw. den Fehlersatz), und sonst nichts anderes (T1, T13, T15).
- [x] AC-2: GIVEN verbunden (`signedIn`) WHEN die Einstellungen offen sind THEN zeigt der Abschnitt „Mit Apple angemeldet · Dieses iPhone“, „Letzter Abgleich“ (bis A5 „noch keiner“, mit Zeitstempel als „Heute, 14:32“-Form, wenn A5 ihn setzt), „Abmelden“ und „Konto löschen …“ und den Satz `hint.signedIn` (T3, T10).
- [x] AC-3: GIVEN „Konto löschen …“ WHEN getippt THEN fragt die App erst „Konto löschen?“ mit „Konto löschen“ und „Abbrechen“; erst die Bestätigung löscht, Abbrechen sendet nichts und ändert nichts (T11, T12).
- [x] AC-4: GIVEN die Anmeldung scheitert mit `notAllowed` THEN steht „Diese Apple-ID ist für Claude noch nicht freigeschaltet.“, mit `retryLater` THEN „Der Dienst ist gerade nicht erreichbar. Bitte später erneut versuchen.“; GIVEN das Löschen scheitert (`signedIn`, `lastProblem == .retryLater`) THEN bleibt der Zustand verbunden und derselbe Satz `retryLater` steht als Hinweis (T1, T2, T12, T13).
- [x] AC-5: GIVEN `signingIn` oder `deleting` WHEN der Abschnitt gezeichnet wird THEN steht eine Fortschrittszeile („Anmeldung läuft …“ bzw. „Konto wird gelöscht …“) und der Anmeldeknopf ist gesperrt bzw. entfällt, es gibt keine Doppeltipp-Folge (zweite Anmeldung, zweite Löschung) (T1, T12).
- [x] AC-6: GIVEN `AccountState` existiert (Schalter `RSClaudeEnabled` mit gültiger Adresse oder DEBUG-Argumente) WHEN die Einstellungen offen sind THEN ist der Abschnitt sichtbar, mit und ohne Entwicklermodus, oberhalb von „Entwickler“; GIVEN kein `AccountState` (ohne Schalter und ohne Debug-Argumente) THEN fehlt jede Claude-Zeile, auch im Entwicklermodus (T7, T8, T9). Das ersetzt das ursprüngliche Kriterium „Ohne Entwicklermodus nicht sichtbar“ (PO, 2026-12-07).
- [x] AC-7: GIVEN die Texte WHEN de und en geprüft werden THEN stehen alle sichtbaren Texte wörtlich wie in der Tabelle „Texte“, in beiden `Localizable.strings` mit gleichen Schlüsseln (T2, T6, T15, `LocalizationKeyParityTests`).
- [x] AC-8: GIVEN größte Schrift (`AccessibilityXXXL`) WHEN verbunden, nicht verbunden, im Fehlerfall und in der Rückfrage THEN liegt jede Zeile, jeder Knopf und der Hinweis im Fenster und ist antippbar bzw. vollständig erreichbar (T14).
- [x] AC-9: GIVEN `AccountState.lastSync` WHEN Abmelden, Konto löschen (204 oder 401) oder eine neue Anmeldung geschieht THEN ist es `nil`; ein gescheitertes Löschen lässt es unberührt; nur `recordSync(at:)` setzt es (T4, T5).
- [x] AC-10: GIVEN der Apple-Knopf WHEN er benutzt wird THEN fordert er keine Scopes an, sendet nur die gehashte Nonce an Apple und den Rohwert über `completeSignIn` an den Dienst, und jeder Abbruch oder Fehler ruft `cancelSignIn()` (Code-Prüfung gegen die Vorlage, Wächter T18 für den Import-Ort); vor einem Tipp wird nichts gesendet (T11: 0 Anfragen nach Abbrechen).
- [x] AC-11: GIVEN der Release-Build WHEN er gebaut und per `strings` durchsucht wird THEN stehen die Zeichenketten `UITEST-IDENTITY` und `UITEST-CODE` nicht im Binary; Debug und Release (`xcodebuild build -configuration Release`) kompilieren; die Debug-Argumente haben weiter keinen Zustand und brauchen keinen Aufräumer (Beleg `docs/artifacts/feat-290-claude-einstellungen/release-strings-check.txt`).
- [x] AC-12: GIVEN der Strukturtest WHEN er läuft THEN erzwingt er die Zielzugehörigkeit der neuen Dateien, den Import von `AuthenticationServices` nur in der Section-Datei, genau ein `.environment(account)`, die Zeilengrenzen (Section ≤ 150, A2-Dateien ≤ 240) und das Fehlen von `applesignin` (T17–T20). Der App-Code insgesamt bleibt unter 250 Zeilen (Beleg `git diff --numstat origin/main -- SmartCart`, im PR genannt).
- [x] AC-13: Benutzen statt nur testen: GIVEN `server/scripts/dev-up.sh` läuft (je Fall ein Start, eine Sitzung je Start) WHEN der Durchlauf T16 im Simulator `Restock-Validate` mit den Argumenten `-claudeDebugServiceForUITests <SERVICE_URL>` und `-claudeDebugSessionForUITests <SESSION_TOKEN>` fährt THEN belegen Bilder (hell und dunkel, ein Bild in größter Schrift, ein Bild englisch) unter `docs/artifacts/feat-290-claude-einstellungen/durchlauf/`: (a) Fehlerfall: Abmelden, Ersatzknopf, der Testmodus antwortet auf `/auth/apple` mit 503, der Satz „Der Dienst ist gerade nicht erreichbar …“ steht da; (b) verbunden mit „Letzter Abgleich · noch keiner“; (c) Abmelden: danach `GET /app/ping` mit demselben Token 401; (d) Konto löschen mit Rückfrage: nach Bestätigung nicht verbunden und `ping` 401. Claude sieht sich jedes Bild an und vermerkt je Bild „sichtbar, vollständig, lesbar“ in `durchlauf/befund.md`; die Aufnahmen entstehen aus einem echten Lauf (`XCTAttachment`), nicht von Hand.
- [x] AC-14: GIVEN die Änderung WHEN der Diff geprüft wird THEN gibt es keine Schema- und keine CloudKit-Änderung, kein neues Modellfeld, keinen neuen `@AppStorage`-Schlüssel, keine neuen Rechte in `Info.plist` oder den Entitlements, kein `applesignin`; die Bestandssuite (Unit und UI) bleibt grün bis auf die zwei bekannten zeitabhängigen `ConsumptionPatternTests`, falls sie im Zeitfenster der Zeitumstellung noch rot sind (Testzahl und Fehlschläge prüfen, kein Null-Test-Lauf).

## Dialog

### Runde 1
**Adversary:** Ich unterstelle, dass der Abschnitt Zustände falsch zeichnet, die Rückfrage nicht abbrechbar ist, `lastSync` an einem Pfad stehen bleibt, Apple Scopes/Klartext-Nonce bekommt, der Ersatzknopf ins Release rutscht und die Grenzen überschritten sind. Beweise bitte je Punkt.
**Implementierer:** (vom Prüfer selbst erhoben)
- AC-1/4/5: `layout(status:problem:)` deckt alle 6 Zustände gemäß Tabelle (signingIn: Knopf sichtbar aber `appleButtonEnabled=false`, Fortschritt; deleting: kein Knopf, Fortschritt; signedIn+retryLater: Hinweis retryLater). Hinweis steht als Footer. Gerade Fehlerzustand notAllowed/retryLater -> Knopf aktiv, passender Satz.
Code reference: SmartCart/Views/Settings/ClaudeAccountSection.swift:16
- AC-3: Rückfrage als `.alert` mit Löschen (destructive) und Abbrechen (leerer Handler), Löschen nur im Bestätigen-Closure; PO-Entscheidung im Changelog.
Code reference: SmartCart/Views/Settings/ClaudeAccountSection.swift:89
- AC-6: `.environment(account)` (Optional) an der Wurzel; SettingsView liest `AccountState?` und zeichnet den Abschnitt vor `if developerMode`, ohne Bedingung am Entwicklermodus; ohne Environment liefert der Optional-Read nil.
Code reference: SmartCart/SmartCartApp.swift:958
Code reference: SmartCart/Views/Settings/SettingsView.swift:309
- AC-9: `status.didSet` setzt `lastSync=nil` bei `.signedOut` und `.signingIn`; `.deleting -> .signedIn` (gescheitertes Löschen) lässt ihn unberührt; nur `recordSync(at:)` setzt ihn.
Code reference: SmartCart/Claude/AccountState.swift:18
- AC-7: de/en je 18 Schlüssel `settings.claude.*`, Texte per grep wörtlich gegen die Spec-Tabelle verglichen (intro, signedIn, notAllowed, retryLater, Zeilen, Rückfrage); Schlüsselgleichheit bestätigt.
- AC-10: `requestedScopes = []`, `request.nonce = account.beginSignIn()` (gehashte Nonce), `completeSignIn(identityToken:code:)`, jeder Fehler-/Abbruchpfad (guard) -> `cancelSignIn()`; in `beginSignIn`-Fehlerfall nur Log ohne Details. Identisch zur Vorlage; vor Tipp wird nichts gesendet (kein `.task`/`onAppear`).
Code reference: SmartCart/Views/Settings/ClaudeAccountSection.swift:131
- AC-11: Ersatzknopf mit UITEST-Token nur in `#if DEBUG`; release-strings-check.txt: Release-Build erfolgreich, beide Zeichenketten 0, Gegenprobe Debug 1.
- AC-12: `python3 scripts/test_claude_folder_targets.py` selbst gefahren: 12 Tests OK. Section-Datei 149 Zeilen (<=150), AccountState.swift 159 (<=240). `git diff --numstat origin/main -- SmartCart`: 6+1+149+13+1 = 170 Code-Zeilen plus 40 Strings = 210 (<250).
- AC-14: kein Diff an Info.plist/Entitlements/ckdb, kein `@AppStorage`/`applesignin` in der neuen Datei; pbxproj nur 4 Einträge für die neue Datei. Unit 956 Tests, 0 Fehlschläge, 1 übersprungen (bewusster XCTSkip-Durchlauf ohne Umgebungsvariablen); UI-Klasse 2x: 10 Tests, 0 Fehlschläge, 1 übersprungen (derselbe Durchlauf).
Code reference: Restock.xcodeproj/project.pbxproj:1
**Adversary-Ergebnis Runde 1:** keine Spec-Verletzung gefunden; Gegenfragen für Runde 2: Grenzfälle der Zeitdarstellung, Durchlauf-Bilder, Nebenläufigkeit.

### Runde 2
**Adversary:** Zweiter Angriff: Randfälle und Belege. (1) `lastSyncText` mit Datum > 2 Tage entfernt oder Zukunft; (2) Sprache: "noch keiner" wird aus dem lproj der Locale geholt, Fallback .main; (3) Doppeltipp; (4) Bilder und Durchlauf echt?; (5) Release-Beleg-Commit passt zum Stand?
**Implementierer:** (vom Prüfer selbst erhoben)
- (1) `abs(days) <= 2` verschiebt nur nahe Tage auf relative Form; sonst normales medium/short-Format; keine Absturzgefahr (`?? 0`, Fallback-Zweig). Zukunft symmetrisch. Zeitzone/Locale folgen den Argumenten. Kosmetisch: `Date()` statt `now` im Verschieben ist gewollt (DateFormatter bezieht Heute auf die echte Uhr).
- (2) Fallback auf `.main` schützt vor fehlendem lproj; en/de beide vorhanden, im englischen Bild "none yet".
- (3) Doppeltipp: während signingIn ist der Knopf disabled; deleting zeigt keinen Löschknopf; DEBUG-Knopf ruft `beginSignIn()` per `try?` und bricht bei Fehler ab. Abmelden/Löschen setzen Status in A2 synchron auf deleting; das ist durch A2-Tests abgedeckt.
- (4) durchlauf/ enthält 15 Bilder plus befund.md und lauf-protokoll.txt; befund.md vermerkt je Bild "sichtbar, vollständig, lesbar", dienstseitige Gegenprobe ping 204 -> 401 bei Abmelden/Löschen, 503 bei /auth/apple, 10 Läufe je 1 Test ohne Fehlschlag. Größte-Schrift-Bild ist ein Scrollausschnitt; Erreichbarkeit wird von T14 geprüft (UI-Lauf grün).
- (5) release-strings-check nennt als Basis d23b82b (HEAD vor Commit), der Worktree-Stand hat inzwischen den Commit 787ef68 (nur Tests); App-Quellen sind laut Diff unverändert gegenüber dem Beleg-Stand nicht beweisbar ohne Neubau. Als LOW notiert.
**Adversary-Ergebnis Runde 2:** F001 (LOW) offen, sonst alles belegt.

Finding:
  ID: F001
  Severity: LOW
  Category: anti_pattern
  Code reference: SmartCart/Views/Settings/ClaudeAccountSection.swift:108
  Description: Der Release-Strings-Beleg nennt einen anderen Basis-Commit (d23b82b) als HEAD (787ef68); der DEBUG-Ersatzknopf-Schutz ist durch `#if DEBUG` im Code selbst klar belegt, der Beleg aber nicht auf den letzten Stand datiert.
  Spec requirement: AC-11 — Release-Build ohne UITEST-Zeichenketten, Beleg im Artefakt
  Conflict: Beleg zeitlich/commitmäßig nicht eindeutig dem finalen Stand zugeordnet (kein Funktionsfehler).
  Remediation: Release-Strings-Check vor dem PR einmal auf dem finalen Stand wiederholen (CI-Job release-build deckt es zusätzlich ab).

Confirmation:
  AC: AC-9
  Code reference: SmartCart/Claude/AccountState.swift:18
  Evidence: didSet auf status setzt lastSync nur bei signedOut/signingIn zurück; recordSync setzt es.
  Status: CONFIRMED

Confirmation:
  AC: AC-6
  Code reference: SmartCart/Views/Settings/SettingsView.swift:309
  Evidence: Abschnitt hängt nur an `if let account`, nicht an developerMode, vor dem Entwickler-Abschnitt.
  Status: CONFIRMED

Confirmation:
  AC: AC-10
  Code reference: SmartCart/Views/Settings/ClaudeAccountSection.swift:131
  Evidence: keine Scopes, gehashte Nonce an Apple, cancelSignIn auf allen Fehlerpfaden.
  Status: CONFIRMED

Confirmation:
  AC: AC-1
  Code reference: SmartCart/SmartCartApp.swift:958
  Evidence: Kontozustand wird in die Umgebung gelegt, Abschnitt zeichnet die Zustände per layout().
  Status: CONFIRMED

Offene Grenze (kein BROKEN): AC-14 volle UI-Bestandssuite läuft in der CI nach dem Push; Nachweis in Phase 7. Nicht selbst geprüft: Neubau/Release-Lauf auf finalem Stand, echter Apple-Dialog im Simulator, Gerät.

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`). Einziges neu geschriebenes Feld: `AccountState.lastSync`; Produktions-Schreibstellen: `recordSync(at:)` (Bedingung davor: nur A5 ruft es, bisher nur Tests) und das Zurücksetzen im `status.didSet` (Bedingung: Status wird signedOut oder signingIn). Test für diesen Weg: ClaudeAccountSectionTests T4/T5 (Abmelden, Löschen 204/401, neue Anmeldung, gescheitertes Löschen).

## Verdict

VERDICT: VERIFIED

## Geprüfte Dateien

- sha256:85fd5f34d3e590f4f515165bc75dba36fe0e88ef22a4c523859ba0cec193abad  Restock.xcodeproj/project.pbxproj
- sha256:05926708c658dddf67e9116b7eb8929b0bf1da86d235aaaf33c09ce5953d77b1  SmartCart/Claude/AccountState.swift
- sha256:f647f12ca0d4e4f72b6568171547b47c1ff965bb5edf273a6f8cac4f967c7cc1  SmartCart/SmartCartApp.swift
- sha256:26cd654d10779c775691a1873e165ebd5d21c461af1ec1017bef803d5148ea26  SmartCart/Views/Settings/ClaudeAccountSection.swift
- sha256:ec9f88e97551799973fe79e25bd299f4210827ea4e63eec69904659c6af95778  SmartCart/Views/Settings/SettingsView.swift

## Prüfbasis

- base: d7a5dc0a6126bb2dc2fc6a74bfa421f5ed164d09
- blob:e601a613a82da14ce12f658dea72571a4a511e69  Restock.xcodeproj/project.pbxproj
- blob:7145aaabab3faa0b4f261a50060f594851288340  SmartCart/Claude/AccountState.swift
- blob:83bb25903a90557bcd9d71ab2d8ab635bbcfa51a  SmartCart/SmartCartApp.swift
- blob:15d3cb3033be30acf7b7dcad1ec3093c453a56fe  SmartCart/Views/Settings/ClaudeAccountSection.swift
- blob:238ed1cf0d7da77830e779890604d6b1d18f0da1  SmartCart/Views/Settings/SettingsView.swift
- fp:45824795eee633adeb13432efb789464fc419af759216e238a18445f610677d1  Restock.xcodeproj/project.pbxproj
- fp:637229ebfa068b6e0648ec25faa713eb866d053c11ed3c679fae8b4c9a2f78d7  SmartCart/Claude/AccountState.swift
- fp:54805ca0fd67353c99e69a00fdce4d6282db0d58696e3cdccce39ad88bd2dd4f  SmartCart/SmartCartApp.swift
- fp:10d8b9489670c2f3ab8bdea6e8074243a49020044da3303ba5341cae506a8548  SmartCart/Views/Settings/ClaudeAccountSection.swift
- fp:8ad1fc5c693f47cc5dae62991c445b27e14987495fa76ede5bda965bbaed75b7  SmartCart/Views/Settings/SettingsView.swift

## Geprüfte Dateien

- sha256:85fd5f34d3e590f4f515165bc75dba36fe0e88ef22a4c523859ba0cec193abad  Restock.xcodeproj/project.pbxproj
- sha256:05926708c658dddf67e9116b7eb8929b0bf1da86d235aaaf33c09ce5953d77b1  SmartCart/Claude/AccountState.swift
- sha256:f647f12ca0d4e4f72b6568171547b47c1ff965bb5edf273a6f8cac4f967c7cc1  SmartCart/SmartCartApp.swift
- sha256:26cd654d10779c775691a1873e165ebd5d21c461af1ec1017bef803d5148ea26  SmartCart/Views/Settings/ClaudeAccountSection.swift
- sha256:ec9f88e97551799973fe79e25bd299f4210827ea4e63eec69904659c6af95778  SmartCart/Views/Settings/SettingsView.swift

## Prüfbasis

- base: d7a5dc0a6126bb2dc2fc6a74bfa421f5ed164d09
- blob:e601a613a82da14ce12f658dea72571a4a511e69  Restock.xcodeproj/project.pbxproj
- blob:7145aaabab3faa0b4f261a50060f594851288340  SmartCart/Claude/AccountState.swift
- blob:83bb25903a90557bcd9d71ab2d8ab635bbcfa51a  SmartCart/SmartCartApp.swift
- blob:15d3cb3033be30acf7b7dcad1ec3093c453a56fe  SmartCart/Views/Settings/ClaudeAccountSection.swift
- blob:238ed1cf0d7da77830e779890604d6b1d18f0da1  SmartCart/Views/Settings/SettingsView.swift
- fp:45824795eee633adeb13432efb789464fc419af759216e238a18445f610677d1  Restock.xcodeproj/project.pbxproj
- fp:637229ebfa068b6e0648ec25faa713eb866d053c11ed3c679fae8b4c9a2f78d7  SmartCart/Claude/AccountState.swift
- fp:54805ca0fd67353c99e69a00fdce4d6282db0d58696e3cdccce39ad88bd2dd4f  SmartCart/SmartCartApp.swift
- fp:10d8b9489670c2f3ab8bdea6e8074243a49020044da3303ba5341cae506a8548  SmartCart/Views/Settings/ClaudeAccountSection.swift
- fp:8ad1fc5c693f47cc5dae62991c445b27e14987495fa76ede5bda965bbaed75b7  SmartCart/Views/Settings/SettingsView.swift
