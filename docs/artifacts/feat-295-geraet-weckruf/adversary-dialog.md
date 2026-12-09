# Adversary Dialog — feat-295-geraet-weckruf
Spec: docs/specs/services/claude-geraet-weckruf.md
Datum: 2026-12-08 08:30

## Checkliste
- [x] **AC-1:** (Registrieren nach Anmelden) Given ein angemeldetes Konto und ein Gerätetoken von iOS / When die App ihr Token meldet / Then geht genau ein `POST /app/device` hinaus: Kleinbuchstaben-Hex, Umgebung aus `RSApsEnvironment`, Kopf `X-Device` = `DeviceIdentity`; einmal je Paar (Hex, Umgebung) und Prozess; nur über `AccountState.withSession` (ohne Sitzung weder Kennung gelesen noch gesendet); Fehler nur als Fallname im Protokoll; bei jedem Übergang nach `signedIn` wird das Token neu angefordert (A8-T7 bis A8-T14).
- [x] **AC-2:** (Entfernen nach Abmelden, Variante A) Given ein angemeldetes Gerät / When die App abmeldet / Then ist die Gerätezeile beim Dienst entfernt: `POST /auth/logout` mit optionalem `X-Device` löscht bei gültiger Sitzung die Zeile (Konto der Sitzung, Gerät) vor `endSession`; fehlendes, ungültiges oder fremdes `X-Device` und eine unbekannte Sitzung ergeben weiter 204 ohne Löschung; die App sendet `X-Device` beim Abmelden, `signOut` bleibt „lokal zuerst“, `DeviceIdentity` wird mit `try?` gelesen; der Vertrag wird zuerst additiv geändert; der Kreuz-Test bleibt grün (A8-T1 bis A8-T6, A8-T25, A8-T26, A8-T30).
- [x] **AC-3:** (Weckruf holt ab und führt aus) Given die stille Mitteilung `{"aps":{"content-available":1},"restock":{"v":1}}` / When sie die App erreicht / Then läuft `PushWakeUp.handle(isWake:)` (Erkennung nur am Schlüssel `restock`, Frist 20 s, erstes Ende gewinnt, Ergebnis `.newData` oder `.noData`, nie `.failed`) und holt über das neue abwartbare `TranscriptTrigger.wake()` ab und führt aus; Start und Vordergrund bleiben unverändert (A8-T15 bis A8-T21).
- [x] **AC-4:** (CloudKit unverändert) Given eine CloudKit-Mitteilung geteilter Läden / When sie eintrifft / Then läuft der bisherige Zweig (`CKQueryNotification` → `SyncCoordinator.pullStore`) unverändert und ruft den Weckruf-Knoten nicht; eine fremde Nutzlast ergibt `.noData`; Test für beide Zweige (A8-T22 bis A8-T24).
- [x] **AC-5:** (geschärft: Nachweis im Simulator über DEBUG-Auslöser, PO-Entscheidung 2026-12-08) Given der lokale Dienst (`server/scripts/dev-up.sh`) und ein eigener Simulator / When der nur in DEBUG übersetzte Auslöser denselben Weckruf-Handler mit derselben Nutzlast startet / Then holt die App im Hintergrund einen Auftrag ab und führt ihn aus, Bilder hell und dunkel, Beleg unter `docs/artifacts/feat-295-geraet-weckruf/`; der Auslöser ist Release-frei (`strings`-Nachweis). `xcrun simctl push` ist im Simulator nicht erfüllbar (Messbefund 1401). Das Wecken durch iOS (echte stille Mitteilung) wird im Gerätetest E1 belegt und ist **offene Grenze** dieses Issues (A8-T29, A8-T31, A8-T32).
- [x] **AC-6:** (Registrieren und Entfernen belegt) Given der lokale Dienst und ein eigener Simulator (nicht Hennings Abnahme-Simulator) / When angemeldet und wieder abgemeldet wird / Then ist nach dem Anmelden genau eine Gerätezeile beim Dienst, nach dem Abmelden keine (A8-T30).
- [x] **AC-7:** (Hintergrund-Erlaubnis) Given die gebaute Info.plist des App-Ziels / When mit `plutil` gelesen / Then ist `UIBackgroundModes` eine echte Liste mit `remote-notification` (`fetch` nur bei nachgewiesener Nutzung), der ungültige `INFOPLIST_KEY_UIBackgroundModes` ist aus `project.yml` und `project.pbxproj` entfernt, die Änderung steht in einem eigenen Commit, und die Nebenwirkung (CloudKit-Mitteilungen wecken im Hintergrund) ist genannt (A8-T27).
- [x] **AC-8:** (Umgebung) Given Debug und Release / When die Info.plist gelesen wird / Then trägt `RSApsEnvironment` `sandbox` (Debug) bzw. `production` (Release); nur der Text „production“ ist production; `testflight.yml` ist unberührt (A8-T13, A8-T28).
- [x] **AC-9:** (Herkunft) Given Zeile 1 der neuen App-Dateien `DeviceRegistration.swift` und `PushWakeUp.swift` / When gelesen / Then nennt sie `henemm/loose-ends`, `df675ef` und die Anpassung (Schlüssel `restock`, `RSApsEnvironment`, `TranscriptTrigger.wake()`); Zeile 1 der geänderten Dateien nennt #295 (Strukturtest).
- [x] **AC-10:** (Protokoll) Given jede Protokollzeile in `DeviceRegistration.swift` und `PushWakeUp.swift` / When der Quelltext geprüft wird / Then enthält sie nur Fallnamen, Fehlertypen oder Statuscodes als Zahl, nie Token, Hex, Kennung, Adresse, Nutzlast oder Fehlertext (A8-T12).
- [x] **AC-11:** (Umfang) Given der Diff / When mit `git diff --numstat origin/main -- SmartCart/` gezählt wird / Then höchstens 250 Zeilen App-Code (Schätzung 175 bis 200), Funktionen höchstens 50 Zeilen; sonst anhalten und die Zahl nennen.
- [x] **AC-12:** (nichts Sichtbares, nichts Neues bei Apple) Given der Stand nach A8 / When geprüft / Then gibt es keine sichtbare UI-Änderung, keine neuen Texte, keine Änderung an Entitlements, `PrivacyInfo.xcprivacy`, `SmartCartApp.swift`, keine neue Abhängigkeit, keine App-Gruppen- oder `@AppStorage`-Schlüssel, keine Änderung an App-ID oder Fähigkeiten bei Apple, kein neuer Test in vollen CI-Teilen.
- [x] **AC-13:** (Bestand) Given die Bestandssuite und die Dienst-Tests / When sie laufen / Then sind sie grün (`server/scripts/test-local.sh`, `scripts/qa-unit-tests.sh`, Strukturtests); „Executed 0 tests“ gilt nicht als Grün.

## Dialog

### Runde 1
**Adversary:** Beweise je AC. Unit-Lauf 1097 Tests, TEST SUCCEEDED (test-run-output.txt), Strukturtests 24 OK (selbst gefahren), Dienst 443/443 (test-green-server.txt).

Confirmation:
  AC: AC-1
  Code reference: SmartCart/Claude/DeviceRegistration.swift:42
  Evidence: Hex klein (hex, "%02x"), Umgebung RSApsEnvironment, einmal je Paar (guard sent != pair), nur ueber withSession, Fehler nur rawValue im Log (Zeile 60).
  Status: CONFIRMED (Einschraenkung F001)

Confirmation:
  AC: AC-2
  Code reference: server/src/auth.ts:104
  Evidence: logout loest Sitzung auf, dropDevice mit Konto der Sitzung vor endSession; ungueltiges X-Device ueberspringt isDeviceId; unbekannte Sitzung account null; immer 204.
  Status: CONFIRMED

Confirmation:
  AC: AC-2
  Code reference: server/src/devices.ts:78
  Evidence: DELETE ... WHERE account_id = $1 AND device = $2, Konto nie aus der Anfrage.
  Status: CONFIRMED

Confirmation:
  AC: AC-2
  Code reference: SmartCart/Claude/AccountState.swift:90
  Evidence: logout(sessionToken:device: try? device()) nach status = .signedOut (lokal zuerst).
  Status: CONFIRMED

Confirmation:
  AC: AC-2
  Code reference: SmartCart/Claude/ServiceClient.swift:69
  Evidence: logout und putDevice senden X-Device ueber bearer(...device:), Erfolg nur 204.
  Status: CONFIRMED

Confirmation:
  AC: AC-3
  Code reference: SmartCart/Claude/PushWakeUp.swift:57
  Evidence: handle(isWake:) mit race (Frist 20 s, FinishOnce, erstes Ende gewinnt), fetchResult nur newData/noData; isWake nur am Schluessel restock.
  Status: CONFIRMED

Confirmation:
  AC: AC-3
  Code reference: SmartCart/Claude/TranscriptTrigger.swift:101
  Evidence: wake() setzt pullAfterSend, haengt Waiter an, sendNow; Waiter werden nach der letzten Runde (while again) geweckt; Weckruf waehrend laufender Runde setzt again=true, also Folge-Runde mit Abholen.
  Status: CONFIRMED

Confirmation:
  AC: AC-4
  Code reference: SmartCart/AppDelegate.swift:48
  Evidence: Weckzweig nur bei current != nil und Schluessel restock, sonst unveraenderter CKQueryNotification-Zweig (Diff nur additiv).
  Status: CONFIRMED

Confirmation:
  AC: AC-5
  Code reference: SmartCart/AppDelegate.swift:95
  Evidence: DEBUG-Ausloeser -claudeDebugWakeAfterSeconds ruft denselben Handler mit gleicher Nutzlast; strings: Release 0, Debug 1 (release-debug-plist-strings.txt). Durchlauf mit Bildern offen fuer Phase 7, kein BROKEN.
  Status: CONFIRMED (Teil offen)

Confirmation:
  AC: AC-7
  Code reference: SmartCart/Generated-Info.plist:42
  Evidence: UIBackgroundModes echte Liste; INFOPLIST_KEY_UIBackgroundModes aus project.yml entfernt, in pbxproj nicht mehr vorhanden (grep leer). fetch: BGAppRefreshTaskRequest in ReplenishmentDigest.swift:166 belegt die Nutzung. Eigener Commit 5795229.
  Status: CONFIRMED

Confirmation:
  AC: AC-8
  Code reference: SmartCart/Claude/TranscriptTrigger.swift:53
  Evidence: PushEnvironment(infoValue:) nur "production" = production; pbxproj RS_APS_ENVIRONMENT sandbox (Debug) / production (Release); Plist-Nachweis in release-debug-plist-strings.txt; keine Aenderung an .github.
  Status: CONFIRMED

AC-6 (Zeile in der DB nach Anmelden, keine nach Abmelden): Weg verdrahtet, Durchlauf offen fuer Phase 7; Serverseite durch auth.test.ts belegt.

**Implementierer:** (nicht beteiligt, kontextisoliert)

### Runde 2
**Adversary:** Gezielter Angriff auf Zustandsuebergaenge. Szenario: angemeldet, Token gemeldet (sent = Paar), Abmelden loescht die Zeile beim Dienst (AC-2), erneutes Anmelden im selben Prozess. PushWakeUp.track fordert erneut ein Token an (A8-T14), iOS liefert dasselbe Token, DeviceRegistration.register findet sent == pair und gibt .unchanged zurueck. Die Gerätezeile bleibt geloescht, der Weckruf ist bis zum Prozessneustart tot. Weder DeviceRegistration noch PushWakeUp setzen sent beim Abmelden zurueck, und kein Test deckt Abmelden-dann-Anmelden gegen register ab (grep leer in DeviceRegistrationTests/PushWakeUpTests). Gleiches bei Kontowechsel.

Finding:
  ID: F001
  Severity: HIGH
  Category: edge_case
  Code reference: SmartCart/Claude/DeviceRegistration.swift:42
  Description: `guard sent != pair else { return .unchanged }`; sent wird nie zurueckgesetzt, auch nicht wenn der Status signedIn verlaesst (PushWakeUp.track merkt nur wasSignedIn).
  Spec requirement: AC-1/AC-2 — Gerät nach Anmelden beim Dienst registriert; Abmelden entfernt die Zeile.
  Conflict: Nach Abmelden (Zeile geloescht) und Wiederanmelden im selben Prozess bleibt .unchanged, keine Meldung; Weckruf dauerhaft ohne Zeile. Auch bei anderem Konto.
  Remediation: sent beim Verlassen von signedIn verwerfen (z. B. PushWakeUp.track ruft registration.forget() bei !signedIn) und Test Abmelden, Anmelden, genau zwei POST /app/device.

Weitere Punkte: PushWakeUp.current bleibt nach stop() gesetzt (PushWakeUp.swift:17): handle ruft weiter den Trigger, dessen wake nach stop() ggf. nur sendNow ausfuehrt; harmlos, LOW, kein Befund. Angepasste Bestandstests: ClaudeServiceTests T14 erweitert nur die erlaubte Dateimenge, OrderPullerTests A6-T37 filtert nur /app/device, Reihenfolge der uebrigen Pfade bleibt exakt geprueft; schwaecht nicht (Gerätemeldung hat eigene Tests). AC-9 (Zeile 1 aller Dateien nennt #295, Herkunft), AC-10 (nur rawValue in beiden Logger-Zeilen; AppDelegate-Debugzeile gibt nur Zahl), AC-11 (238+8 = 246 Zeilen App-Code, Grenze 250), AC-12 (kein Diff an SmartCartApp, Entitlements, Privacy, .github), AC-13 (Suites gruen, 1097 Tests) bestaetigt.

Confirmation:
  AC: AC-9
  Code reference: SmartCart/Claude/PushWakeUp.swift:1
  Evidence: Zeile 1 nennt loose-ends, df675ef, Schluessel restock, RSApsEnvironment, wake().
  Status: CONFIRMED

Confirmation:
  AC: AC-10
  Code reference: SmartCart/Claude/PushWakeUp.swift:47
  Evidence: einzige Protokollzeile mit rawValue; DeviceRegistration.swift:60 analog.
  Status: CONFIRMED

Confirmation:
  AC: AC-11
  Code reference: SmartCart/AppDelegate.swift:1
  Evidence: numstat a9d270a..HEAD SmartCart/: 238 hinzu, 8 entfernt = 246.
  Status: CONFIRMED

Confirmation:
  AC: AC-12
  Code reference: SmartCart/Claude/TranscriptTrigger.swift:1
  Evidence: keine Aenderung an Entitlements, xcprivacy, SmartCartApp.swift, .github.
  Status: CONFIRMED

Confirmation:
  AC: AC-13
  Code reference: SmartCart/Claude/TranscriptTrigger.swift:137
  Evidence: Unit 1097 Tests gruen, Dienst 443/443, Strukturtests 24 OK; F001 ist ein ungetesteter Pfad, kein roter Test.
  Status: CONFIRMED

**Implementierer:** (nicht beteiligt)

### Runde 3
**Adversary:** Nachbesserung F001 (uncommittet). Angriffe:
1. Wiederanmelden im selben Prozess: Schluessel enthaelt session.hashValue, neue Sitzung gibt anderen Schluessel, also erneuter POST. Test testA8T14_SameTokenIsSentAgainAfterSignOutAndSignInInTheSameProcess: rot belegt (test-red-f001.txt: unchanged statt registered, 1 statt 2 POSTs, falscher Bearer), gruen im test-run-output.txt (passed, 1098 Tests, 1 uebersprungen, 0 Fehler; der eine Skip ist ein Bestandstest, Lauf nicht null gruen).
2. Kontowechsel: anderes Konto heisst andere Sitzung, anderer Hash, Meldung erneut. Geschlossen.
3. Wettlauf, alte Meldung endet nach Abmelden: sent wird mit dem Schluessel der alten Sitzung gesetzt, die neue Sitzung hat anderen Hash, also wird neu gemeldet; die alte Meldung kann die neue nicht maskieren. Offen nur: laeuft die alte Meldung noch (running), liefert register der neuen Sitzung .busy (siehe F003).
4. AC-1 "nur ueber withSession": Vergleich und device() liegen jetzt innerhalb von withSession; ohne Sitzung wird weder Kennung gelesen noch gesendet (Test oben, Zeile 150 ff). Lesefehler der Ablage wirft AccountError.sessionUnreadable, wird zu failed(.serviceError), nie zu abgemeldet oder unchanged; CLAUDE.md-Regel eingehalten (Fallname ungenau, aber nur Protokoll).
5. A8-T9: DeviceRegistrationTests unveraendert und gruen; gleiches Paar in derselben Sitzung sendet weiter keine zweite Anfrage (nur ein Lesen der Ablage). Nicht geschwaecht. Unnoetige POSTs: nur bei neuer Sitzung oder neuem Paar; sonst keine Netzanfrage.
6. Datenschutz: hashValue ist ein pro Prozess zufaellig gesalzener Swift-Hash, nie geloggt oder gesendet.
7. Umfang: App-Code 247 von 250.

Confirmation:
  AC: AC-1
  Code reference: SmartCart/Claude/DeviceRegistration.swift:50
  Evidence: Vergleich, device() und putDevice innerhalb withSession; Schluessel Hex + Umgebung + Sitzungs-Hash (Zeile 51); sent erst nach Erfolg (Zeile 55). F001 geschlossen.
  Status: CONFIRMED

Confirmation:
  AC: AC-2
  Code reference: RestockTests/PushWakeUpTests.swift:162
  Evidence: Test Abmelden, Anmelden, genau zwei POST /app/device, zweiter mit Bearer fresh; rot vor, gruen nach der Aenderung.
  Status: CONFIRMED

Finding:
  ID: F002
  Severity: MEDIUM
  Category: spec_violation
  Code reference: SmartCart/Claude/DeviceRegistration.swift:18
  Description: Code meldet einmal je Paar und Sitzung; Spec (Zeilen 62, 114, 277, 313) und Vertrag docs/vertrag/claude-verbindung.md:708 sagen weiter "und Prozess".
  Spec requirement: AC-1 — einmal je Paar (Hex, Umgebung) und Prozess.
  Conflict: Wortlaut weicht ab; die Abweichung ist technisch noetig (AC-2 loescht die Zeile), aber Spec und Vertrag sind nicht nachgezogen, A8-T9/T14 widersprechen sich im Text.
  Remediation: Spec (AC-1, A8-T9, A8-T14, Abschnitt Zeile 114) und Vertrag auf "je Paar und Sitzung" aendern, mit PO-Freigabe der Spec-Aenderung.

Finding:
  ID: F003
  Severity: LOW
  Category: edge_case
  Code reference: SmartCart/Claude/DeviceRegistration.swift:46
  Description: guard !running liefert .busy; endet Abmelden und Anmelden waehrend einer noch laufenden Meldung, wird die der neuen Sitzung verworfen und erst beim naechsten Token-Anlass (naechster Start) nachgeholt.
  Spec requirement: AC-1 — bei jedem Uebergang nach signedIn wird gemeldet.
  Conflict: sehr enges Zeitfenster (Netzanfrage laeuft waehrend Abmelden und Anmelden), Wirkung nur bis zum naechsten Prozessstart.
  Remediation: optional, busy merken und nach Ende wiederholen; nicht blockierend.

**Implementierer:** (nicht beteiligt)

### Runde 4
**Adversary:** Phase 7, Hintergrund-Frist des DEBUG-Ausloesers (beginBackgroundTask), Rebase auf origin/main (#294 A7). Angriffe:
1. Hintergrund-Aufgabe: Das Ende (endBackgroundTask) steht nur im Abschluss des Weckruf-Handlers. PushWakeUp hat eine 20-s-Frist und ruft immer zurueck, daher endet die Aufgabe auch bei haengendem Abholen. Es gibt keinen Ablauf-Handler: Die Aufgabe beginnt schon beim Start (Vordergrund) und haelt bis Ausloeser plus Handler. Geht die App frueher als etwa 30 s vor dem Ausloeser in den Hintergrund, laeuft die Frist ab und iOS beendet den Prozess (F004, nur Debug).
2. Release-frei: Die Erweiterung steht ganz in #if DEBUG (AppDelegate.swift:92 bis 110), der Aufruf in #if DEBUG (Zeile 17 bis 19). Der Produktionsweg (didReceiveRemoteNotification, PushWakeUp) ist unveraendert. Der strings-Beleg stammt aber vom Stand bfe085b vor der Hintergrund-Frist (F006).
3. Durchlauf: Lauf 12:55 MEZ, dunkler Gang alle Pruefungen OK (Hintergrund nach 42 s, Auslöser nach 50 s, Auftrag abgelegt, done nach 55 s, Protokollzeile "wake-up ended: woken" vor dem Zurueckholen). Heller Gang: Hintergrund erst nach 51 s, also nach dem Ausloeser; die Reihenfolgepruefung schlug an, FAILED=1. Die Vorwaerm-Aenderung im Skript ist uncommittet, ein sauberer Lauf nach ihr liegt nicht vor (F005).
4. A8-T30/AC-6: in beiden Gaengen genau eine Geraetezeile (sandbox, Token 160 Hex), nach Abmelden 0 Zeilen und /app/ping 401. Belegt.
5. Umfang: numstat SmartCart/ gegen origin/main: 241 hinzu, 8 entfernt, Summe 249; die Spec-Grenze 250 ist knapp eingehalten, ohne Luft.
6. Rebase: keine Konfliktmarken; ClaudeServiceTests traegt DeviceRegistration.swift und PushWakeUp.swift zusaetzlich in der erwarteten Dateimenge; pbxproj hat je vier Eintraege fuer die neuen App-Dateien und je drei fuer DeviceRegistrationTests und PushWakeUpTests; der alte INFOPLIST_KEY_UIBackgroundModes ist weg; scripts/test_claude_folder_targets.py laeuft gruen (31 Tests). Kein Schaden gefunden.

Confirmation:
  AC: AC-5
  Code reference: SmartCart/AppDelegate.swift:99
  Evidence: beginBackgroundTask vor dem Task, endBackgroundTask im Abschluss des Handlers (Zeile 105); komplett unter #if DEBUG. Dunkler Gang belegt Reihenfolge Hintergrund, Auftrag, Ausloeser, done ohne Vordergrund-Abholen. Heller Gang nicht belegt (F005).
  Status: CONFIRMED

Confirmation:
  AC: AC-6
  Code reference: scripts/run-claude-weckruf-walkthrough.sh:122
  Evidence: Protokoll: OK A8-T30 genau eine Geraetezeile nach Anmelden (beide Gaenge), OK keine Geraetezeile nach Abmelden, Sitzung 401.
  Status: CONFIRMED

Confirmation:
  AC: AC-11
  Code reference: SmartCart/Claude/DeviceRegistration.swift:50
  Evidence: git diff --numstat origin/main -- SmartCart/: 241 plus 8 = 249 von 250.
  Status: CONFIRMED

Confirmation:
  AC: AC-3
  Code reference: SmartCart/Claude/PushWakeUp.swift:1
  Evidence: Produktionsweg unveraendert; Rebase hat Dateimenge in RestockTests/ClaudeServiceTests.swift:1 und pbxproj vollstaendig erhalten (Strukturtest gruen).
  Status: CONFIRMED

Finding:
  ID: F004
  Severity: LOW
  Category: edge_case
  Code reference: SmartCart/AppDelegate.swift:99
  Description: beginBackgroundTask ohne Ablauf-Handler, gestartet beim Start in den Vordergrund. Laeuft die Frist ab (App mehr als etwa 30 s vor dem Ausloeser im Hintergrund), beendet iOS den Prozess, der Ausloeser feuert nie.
  Spec requirement: AC-5 — Auslöser holt im Hintergrund einen Auftrag ab.
  Conflict: Nur Debug und nur bei falschem Skriptablauf; das Skript haelt 8 bis 20 s ein und prueft das. Kein Produktionsrisiko.
  Remediation: Optional Ablauf-Handler, der die Aufgabe beendet; nicht blockierend (App-Code-Grenze 249 von 250).

Finding:
  ID: F005
  Severity: MEDIUM
  Category: spec_violation
  Code reference: scripts/run-claude-weckruf-walkthrough.sh:122
  Description: Das vorliegende Protokoll (Lauf 12:55) endet mit FAILED=1: heller Gang meldete Hintergrund nach 51 s bei Ausloeser nach 50 s. Die Vorwaerm-Aenderung (Skript Zeilen 146 bis 149) ist uncommittet; das Protokoll nennt aber HEAD d2d54ee mit "sauber committet". Bild weckruf-light.png stammt aus dem Lauf, dessen Reihenfolge nicht belegt ist.
  Spec requirement: AC-5 — Beleg hell und dunkel, App holt im Hintergrund ab.
  Conflict: Fuer hell ist AC-5 auf dem Stand nicht bewiesen; ein gruener Lauf nach der Vorwaermung fehlt.
  Remediation: Vorwaermung committen, Durchlauf neu fahren (beide Gaenge OK, FAILED=0), Protokoll und Bilder committen.

Finding:
  ID: F006
  Severity: LOW
  Category: regression
  Code reference: docs/artifacts/feat-295-geraet-weckruf/release-debug-plist-strings.txt:6
  Description: Release-strings-Beleg (0 Treffer) stammt vom Stand bfe085b, vor der Aenderung an scheduleDebugWake.
  Spec requirement: AC-5 — Ausloeser ist Release-frei (strings-Nachweis).
  Conflict: Beleg nicht am aktuellen Stand erhoben; der Code liegt zwar weiter vollstaendig in #if DEBUG, aber der Nachweis ist veraltet.
  Remediation: strings-Nachweis am Endstand (Release-Build, release-build-Job der CI genuegt) erneuern.

**Implementierer:** (nicht beteiligt)

### Runde 5
**Adversary:** Phase 7, Gegenprüfung von F005 und F006 nach Vorwärmung und Neulauf. Angriffe:
1. Protokoll-Stand: lauf-protokoll.txt nennt HEAD 03e4361; `git log -1 -- scripts/run-claude-weckruf-walkthrough.sh` liefert genau 03e4361, `git diff 03e4361 HEAD --stat` zeigt seither nur Belege (Protokoll, Bilder), keinen App-, Test- oder Skriptcode. Der Stand passt.
2. Heller Gang: Hintergrund nach 41 s, Auslöser nach 50 s (Abstand 9 s, Prüfung "8 bis 20 s" OK), Auftrag nach 41 s abgelegt, done nach 56 s, Protokollzeile "wake-up ended: woken" 17:21:20 aus dem Hintergrund, vor dem Zurückholen. Dunkler Gang gleich (41 s, 50 s, done nach 55 s, Zeile 17:22:22). Ende FAILED=0, Abmelden-Fall 0 Gerätezeilen und 401. F005 erledigt.
3. Release-Beleg: release-debug-plist-strings.txt nennt Stand 6bdd3c4; strings 0 für claudeDebugWakeAfterSeconds, scheduleDebugWake, debug wake-up, beginBackgroundTask. App-Code seit Runde 4 unverändert, die Datei ist ein Arbeitsbaum-Beleg (noch nicht committet, Commit folgt auf das Verdict). F006 erledigt.
4. F004 erneut: Ablauf-Handler fehlt weiter in scheduleDebugWake (nur DEBUG, Skript erzwingt 8 bis 20 s und prüft es, zweimal grün gemessen). Kein Produktionsrisiko, bleibt LOW und blockiert nicht.
5. Umfang: numstat SmartCart/ gegen origin/main 241 hinzu, 8 entfernt, Summe 249 von 250. Strukturtests: 31 gruen.

Confirmation:
  AC: AC-5
  Code reference: scripts/run-claude-weckruf-walkthrough.sh:122
  Evidence: Protokoll HEAD 03e4361, beide Gänge Hintergrund vor Auslöser, done, Protokollzeile "wake-up ended: woken" vor dem Zurückholen, FAILED=0; Release strings 0.
  Status: CONFIRMED

Confirmation:
  AC: AC-11
  Code reference: SmartCart/Claude/DeviceRegistration.swift:50
  Evidence: git diff --numstat origin/main -- SmartCart/: 241 plus 8 = 249 von 250.
  Status: CONFIRMED

**Implementierer:** (nicht beteiligt)

## Herkunft der Vorbedingungen

Kein Sprachprofil konfiguriert (`precondition_origins.default_lang`). Eigene Pruefung des Schreibverdachts: `sent` (DeviceRegistration.swift:42) wird nur nach Erfolg gesetzt, Bedingung davor: erfolgreiches withSession-POST; Test fuer diesen Weg: Abmelden-dann-Anmelden: keiner (siehe F001).

## Verdict

VERDICT: VERIFIED
Runde 5: F005 erledigt (Neulauf am committeten Stand 03e4361, beide Gänge OK, FAILED=0, Reihenfolge Hintergrund vor Auslöser, done, Protokollzeile woken vor dem Zurückholen). F006 erledigt (strings 0 im Release am Stand 6bdd3c4, App-Code unverändert). F004 bleibt LOW, nur DEBUG, vom Skript abgesichert. App-Code 249 von 250, Strukturtests 31 grün. Unit-Tests und Simulator liefen in dieser Runde nicht (gesperrt).

## Geprüfte Dateien

- sha256:9cc40f7e7021736452c6796b5eeacd510df418915e60fef6fe6e09456401055c  RestockTests/PushWakeUpTests.swift
- sha256:4b5319f381f1af22beb4b0bb519e779328e76b370f5e0a76e941223809aeea42  SmartCart/AppDelegate.swift
- sha256:87ad822bca3ed0de1b7c9151a6cca49d3c17e7bafc9e58a212312c73c2ce4032  SmartCart/Claude/AccountState.swift
- sha256:be53532447a65be43ad90212b7fff7a084045ab99205a956f2efd00bc3875a3d  SmartCart/Claude/DeviceRegistration.swift
- sha256:6d02b9f1f068a3f0667906d94fa7998c1469bc60bf1d0630ae2fd6d4a1a29e18  SmartCart/Claude/PushWakeUp.swift
- sha256:cd686f5bf07d796d533e5b5953a29c99588ce64cb63efdf207dc7c51048fff73  SmartCart/Claude/ServiceClient.swift
- sha256:daa3fcb591e8171f3e289c4a1a2913f5987bf4672bc1a68b94701b34eb2eaf19  SmartCart/Claude/TranscriptTrigger.swift
- sha256:f4b06663c7c65ec9b859a7a001948b0a8a4652d8bda522a18608f395264df355  SmartCart/Generated-Info.plist
- sha256:ee8a8a957b47679381534df46470a7bea526f5883b867ff89f532a434b3b630a  server/src/auth.ts
- sha256:586e3da273dd9907e8044c34627edb27e241e55bc45a46ca91edd558a2c1dc94  server/src/devices.ts

## Prüfbasis

- base: a9d270a8d3d0eda895fe7f10500d5a614df6f364
- blob:5eb20b42c69caa0e7ee33fe31b549ac7c330d438  RestockTests/PushWakeUpTests.swift
- blob:fa81ed0080ea17b1aea204860ad52b4513038122  SmartCart/AppDelegate.swift
- blob:589bd8e4691534a59801544941a5c3463f05588a  SmartCart/Claude/AccountState.swift
- blob:07c1447033061c9519436f3a17e1ab615d26bf01  SmartCart/Claude/DeviceRegistration.swift
- blob:19c483c8802f786a5c3d678c801085d09f31ce23  SmartCart/Claude/PushWakeUp.swift
- blob:df14549ac7aaeceaee92a5a0f84e6f9b424b1e34  SmartCart/Claude/ServiceClient.swift
- blob:75f8799a712b6a37cfb9c90621c82289b040a688  SmartCart/Claude/TranscriptTrigger.swift
- blob:b7cd55caf57d9a81d492a79078581c5f37524245  SmartCart/Generated-Info.plist
- blob:bbeba35198200ceb9b1f4f6d83f09b89826806f3  server/src/auth.ts
- blob:4835fb434ce7ef26f100a634d182c47d433898a3  server/src/devices.ts
- fp:764084dc1d6bccde36fc9a5b76734f775d7a3acc96ac7dd780a73adb0ffa90f7  RestockTests/PushWakeUpTests.swift
- fp:04eb84c9c32c94196dda18d826177196e8dc17e7e66399ac44f6db34725e7892  SmartCart/AppDelegate.swift
- fp:3c4e769953863777020258ef590c52f5d42e243b3272acbe7a39e484eb186eff  SmartCart/Claude/AccountState.swift
- fp:3a1c2cbf53752d5692f9120c76902d1927326c298021732428703f76f6359338  SmartCart/Claude/DeviceRegistration.swift
- fp:fdd877698bd5ff73593dfe4433880a39a501dfc93a5321829ddd5e51b495c19c  SmartCart/Claude/PushWakeUp.swift
- fp:9587b38eb98b733f2f25f6c2c031a62007f8aa10481922a63f9dd1573b991ec4  SmartCart/Claude/ServiceClient.swift
- fp:91d55926f044377e82dd9d433eef7ff740bfb547c1e4f572a61235faab9b2e77  SmartCart/Claude/TranscriptTrigger.swift
- fp:4c6e1c1f3310d7dd9f800104bd2e35cee4cce6311ec39c26918f01c066c394fb  SmartCart/Generated-Info.plist
- fp:1d5f113d422bcbfa2c23cb2b39726d3d6c0713fd0b59f22f8e56d13a97d313dd  server/src/auth.ts
- fp:50ba29d7bd9b4a7ae189d4b29db8209a56fca2bb683e2c4011d41de198f36b65  server/src/devices.ts

## Geprüfte Dateien

- sha256:9cc40f7e7021736452c6796b5eeacd510df418915e60fef6fe6e09456401055c  RestockTests/PushWakeUpTests.swift
- sha256:4b5319f381f1af22beb4b0bb519e779328e76b370f5e0a76e941223809aeea42  SmartCart/AppDelegate.swift
- sha256:87ad822bca3ed0de1b7c9151a6cca49d3c17e7bafc9e58a212312c73c2ce4032  SmartCart/Claude/AccountState.swift
- sha256:be53532447a65be43ad90212b7fff7a084045ab99205a956f2efd00bc3875a3d  SmartCart/Claude/DeviceRegistration.swift
- sha256:6d02b9f1f068a3f0667906d94fa7998c1469bc60bf1d0630ae2fd6d4a1a29e18  SmartCart/Claude/PushWakeUp.swift
- sha256:cd686f5bf07d796d533e5b5953a29c99588ce64cb63efdf207dc7c51048fff73  SmartCart/Claude/ServiceClient.swift
- sha256:daa3fcb591e8171f3e289c4a1a2913f5987bf4672bc1a68b94701b34eb2eaf19  SmartCart/Claude/TranscriptTrigger.swift
- sha256:f4b06663c7c65ec9b859a7a001948b0a8a4652d8bda522a18608f395264df355  SmartCart/Generated-Info.plist
- sha256:ee8a8a957b47679381534df46470a7bea526f5883b867ff89f532a434b3b630a  server/src/auth.ts
- sha256:586e3da273dd9907e8044c34627edb27e241e55bc45a46ca91edd558a2c1dc94  server/src/devices.ts

## Prüfbasis

- base: a9d270a8d3d0eda895fe7f10500d5a614df6f364
- blob:5eb20b42c69caa0e7ee33fe31b549ac7c330d438  RestockTests/PushWakeUpTests.swift
- blob:fa81ed0080ea17b1aea204860ad52b4513038122  SmartCart/AppDelegate.swift
- blob:589bd8e4691534a59801544941a5c3463f05588a  SmartCart/Claude/AccountState.swift
- blob:07c1447033061c9519436f3a17e1ab615d26bf01  SmartCart/Claude/DeviceRegistration.swift
- blob:19c483c8802f786a5c3d678c801085d09f31ce23  SmartCart/Claude/PushWakeUp.swift
- blob:df14549ac7aaeceaee92a5a0f84e6f9b424b1e34  SmartCart/Claude/ServiceClient.swift
- blob:75f8799a712b6a37cfb9c90621c82289b040a688  SmartCart/Claude/TranscriptTrigger.swift
- blob:b7cd55caf57d9a81d492a79078581c5f37524245  SmartCart/Generated-Info.plist
- blob:bbeba35198200ceb9b1f4f6d83f09b89826806f3  server/src/auth.ts
- blob:4835fb434ce7ef26f100a634d182c47d433898a3  server/src/devices.ts
- fp:764084dc1d6bccde36fc9a5b76734f775d7a3acc96ac7dd780a73adb0ffa90f7  RestockTests/PushWakeUpTests.swift
- fp:04eb84c9c32c94196dda18d826177196e8dc17e7e66399ac44f6db34725e7892  SmartCart/AppDelegate.swift
- fp:3c4e769953863777020258ef590c52f5d42e243b3272acbe7a39e484eb186eff  SmartCart/Claude/AccountState.swift
- fp:3a1c2cbf53752d5692f9120c76902d1927326c298021732428703f76f6359338  SmartCart/Claude/DeviceRegistration.swift
- fp:fdd877698bd5ff73593dfe4433880a39a501dfc93a5321829ddd5e51b495c19c  SmartCart/Claude/PushWakeUp.swift
- fp:9587b38eb98b733f2f25f6c2c031a62007f8aa10481922a63f9dd1573b991ec4  SmartCart/Claude/ServiceClient.swift
- fp:91d55926f044377e82dd9d433eef7ff740bfb547c1e4f572a61235faab9b2e77  SmartCart/Claude/TranscriptTrigger.swift
- fp:4c6e1c1f3310d7dd9f800104bd2e35cee4cce6311ec39c26918f01c066c394fb  SmartCart/Generated-Info.plist
- fp:1d5f113d422bcbfa2c23cb2b39726d3d6c0713fd0b59f22f8e56d13a97d313dd  server/src/auth.ts
- fp:50ba29d7bd9b4a7ae189d4b29db8209a56fca2bb683e2c4011d41de198f36b65  server/src/devices.ts

## Freigabe trotz AMBIGUOUS

PO-Wort override 2026-12-08: F001 behoben und belegt; F002 Wortlaut je Sitzung im Changelog und Vertrag nachgezogen; F003 bekannte Grenze

(workflow.py override-ambiguous, 2026-12-08T09:29:24)

## Geprüfte Dateien

- sha256:9cc40f7e7021736452c6796b5eeacd510df418915e60fef6fe6e09456401055c  RestockTests/PushWakeUpTests.swift
- sha256:840855a577de17052bac0348dbcd0c6e16c7f4f6fdda7157e8749c97e24c56a3  SmartCart/AppDelegate.swift
- sha256:87ad822bca3ed0de1b7c9151a6cca49d3c17e7bafc9e58a212312c73c2ce4032  SmartCart/Claude/AccountState.swift
- sha256:be53532447a65be43ad90212b7fff7a084045ab99205a956f2efd00bc3875a3d  SmartCart/Claude/DeviceRegistration.swift
- sha256:6d02b9f1f068a3f0667906d94fa7998c1469bc60bf1d0630ae2fd6d4a1a29e18  SmartCart/Claude/PushWakeUp.swift
- sha256:cd686f5bf07d796d533e5b5953a29c99588ce64cb63efdf207dc7c51048fff73  SmartCart/Claude/ServiceClient.swift
- sha256:daa3fcb591e8171f3e289c4a1a2913f5987bf4672bc1a68b94701b34eb2eaf19  SmartCart/Claude/TranscriptTrigger.swift
- sha256:f4b06663c7c65ec9b859a7a001948b0a8a4652d8bda522a18608f395264df355  SmartCart/Generated-Info.plist
- sha256:393dfd57e61e18087ab01bf33cbb2db8d7ea0fa52d0d9212548339b7e475d83f  docs/artifacts/feat-295-geraet-weckruf/release-debug-plist-strings.txt
- sha256:668500d4b50a9f13d92ba6dea591866e766b53c54a37b45f408a00f613f7186e  scripts/run-claude-weckruf-walkthrough.sh
- sha256:ee8a8a957b47679381534df46470a7bea526f5883b867ff89f532a434b3b630a  server/src/auth.ts
- sha256:586e3da273dd9907e8044c34627edb27e241e55bc45a46ca91edd558a2c1dc94  server/src/devices.ts

## Prüfbasis

- base: 5fedfa1011a43790609e3f6a5dcf7c196d0a0076
- blob:5eb20b42c69caa0e7ee33fe31b549ac7c330d438  RestockTests/PushWakeUpTests.swift
- blob:14140d8e06903a29d2cc03ca8cebea394ee7e3ea  SmartCart/AppDelegate.swift
- blob:589bd8e4691534a59801544941a5c3463f05588a  SmartCart/Claude/AccountState.swift
- blob:07c1447033061c9519436f3a17e1ab615d26bf01  SmartCart/Claude/DeviceRegistration.swift
- blob:19c483c8802f786a5c3d678c801085d09f31ce23  SmartCart/Claude/PushWakeUp.swift
- blob:df14549ac7aaeceaee92a5a0f84e6f9b424b1e34  SmartCart/Claude/ServiceClient.swift
- blob:75f8799a712b6a37cfb9c90621c82289b040a688  SmartCart/Claude/TranscriptTrigger.swift
- blob:b7cd55caf57d9a81d492a79078581c5f37524245  SmartCart/Generated-Info.plist
- blob:2acd4d1d178463e2eb55443add736b21652bc5ef  docs/artifacts/feat-295-geraet-weckruf/release-debug-plist-strings.txt
- blob:50feae4d4c7670774abbc3ea3e211415d69c7633  scripts/run-claude-weckruf-walkthrough.sh
- blob:bbeba35198200ceb9b1f4f6d83f09b89826806f3  server/src/auth.ts
- blob:4835fb434ce7ef26f100a634d182c47d433898a3  server/src/devices.ts
- fp:764084dc1d6bccde36fc9a5b76734f775d7a3acc96ac7dd780a73adb0ffa90f7  RestockTests/PushWakeUpTests.swift
- fp:2c877c485dc7554abf7253156d5d7174442a5d009ebc77c57746e9e2613c157f  SmartCart/AppDelegate.swift
- fp:3c4e769953863777020258ef590c52f5d42e243b3272acbe7a39e484eb186eff  SmartCart/Claude/AccountState.swift
- fp:3a1c2cbf53752d5692f9120c76902d1927326c298021732428703f76f6359338  SmartCart/Claude/DeviceRegistration.swift
- fp:fdd877698bd5ff73593dfe4433880a39a501dfc93a5321829ddd5e51b495c19c  SmartCart/Claude/PushWakeUp.swift
- fp:9587b38eb98b733f2f25f6c2c031a62007f8aa10481922a63f9dd1573b991ec4  SmartCart/Claude/ServiceClient.swift
- fp:91d55926f044377e82dd9d433eef7ff740bfb547c1e4f572a61235faab9b2e77  SmartCart/Claude/TranscriptTrigger.swift
- fp:4c6e1c1f3310d7dd9f800104bd2e35cee4cce6311ec39c26918f01c066c394fb  SmartCart/Generated-Info.plist
- fp:ec8a3c2fb0d7257cfc0deb25d2423bc0d558104f085b16d86dd94424fe19d758  docs/artifacts/feat-295-geraet-weckruf/release-debug-plist-strings.txt
- fp:c6eaf9684f3b746ec3c63c4cdd3406498c803d08ef0e3de889b8057c5987601f  scripts/run-claude-weckruf-walkthrough.sh
- fp:1d5f113d422bcbfa2c23cb2b39726d3d6c0713fd0b59f22f8e56d13a97d313dd  server/src/auth.ts
- fp:50ba29d7bd9b4a7ae189d4b29db8209a56fca2bb683e2c4011d41de198f36b65  server/src/devices.ts

## Freigabe trotz AMBIGUOUS

PO override 2026-12-08: F005 nur Neulauf nach Vorwärmung, F004/F006 bekannte Grenzen

(workflow.py override-ambiguous, 2026-12-08T17:18:42)

## Geprüfte Dateien

- sha256:9cc40f7e7021736452c6796b5eeacd510df418915e60fef6fe6e09456401055c  RestockTests/PushWakeUpTests.swift
- sha256:840855a577de17052bac0348dbcd0c6e16c7f4f6fdda7157e8749c97e24c56a3  SmartCart/AppDelegate.swift
- sha256:87ad822bca3ed0de1b7c9151a6cca49d3c17e7bafc9e58a212312c73c2ce4032  SmartCart/Claude/AccountState.swift
- sha256:be53532447a65be43ad90212b7fff7a084045ab99205a956f2efd00bc3875a3d  SmartCart/Claude/DeviceRegistration.swift
- sha256:6d02b9f1f068a3f0667906d94fa7998c1469bc60bf1d0630ae2fd6d4a1a29e18  SmartCart/Claude/PushWakeUp.swift
- sha256:cd686f5bf07d796d533e5b5953a29c99588ce64cb63efdf207dc7c51048fff73  SmartCart/Claude/ServiceClient.swift
- sha256:daa3fcb591e8171f3e289c4a1a2913f5987bf4672bc1a68b94701b34eb2eaf19  SmartCart/Claude/TranscriptTrigger.swift
- sha256:f4b06663c7c65ec9b859a7a001948b0a8a4652d8bda522a18608f395264df355  SmartCart/Generated-Info.plist
- sha256:7bc671156742dd6116b811480b57e4096482d2fe1670f98ffaf2c7e85574423e  docs/artifacts/feat-295-geraet-weckruf/release-debug-plist-strings.txt
- sha256:668500d4b50a9f13d92ba6dea591866e766b53c54a37b45f408a00f613f7186e  scripts/run-claude-weckruf-walkthrough.sh
- sha256:ee8a8a957b47679381534df46470a7bea526f5883b867ff89f532a434b3b630a  server/src/auth.ts
- sha256:586e3da273dd9907e8044c34627edb27e241e55bc45a46ca91edd558a2c1dc94  server/src/devices.ts

## Prüfbasis

- base: 5fedfa1011a43790609e3f6a5dcf7c196d0a0076
- blob:5eb20b42c69caa0e7ee33fe31b549ac7c330d438  RestockTests/PushWakeUpTests.swift
- blob:14140d8e06903a29d2cc03ca8cebea394ee7e3ea  SmartCart/AppDelegate.swift
- blob:589bd8e4691534a59801544941a5c3463f05588a  SmartCart/Claude/AccountState.swift
- blob:07c1447033061c9519436f3a17e1ab615d26bf01  SmartCart/Claude/DeviceRegistration.swift
- blob:19c483c8802f786a5c3d678c801085d09f31ce23  SmartCart/Claude/PushWakeUp.swift
- blob:df14549ac7aaeceaee92a5a0f84e6f9b424b1e34  SmartCart/Claude/ServiceClient.swift
- blob:75f8799a712b6a37cfb9c90621c82289b040a688  SmartCart/Claude/TranscriptTrigger.swift
- blob:b7cd55caf57d9a81d492a79078581c5f37524245  SmartCart/Generated-Info.plist
- blob:fc2d6ab62d9b8b491be23481a3a24a709b54c485  docs/artifacts/feat-295-geraet-weckruf/release-debug-plist-strings.txt
- blob:50feae4d4c7670774abbc3ea3e211415d69c7633  scripts/run-claude-weckruf-walkthrough.sh
- blob:bbeba35198200ceb9b1f4f6d83f09b89826806f3  server/src/auth.ts
- blob:4835fb434ce7ef26f100a634d182c47d433898a3  server/src/devices.ts
- fp:764084dc1d6bccde36fc9a5b76734f775d7a3acc96ac7dd780a73adb0ffa90f7  RestockTests/PushWakeUpTests.swift
- fp:2c877c485dc7554abf7253156d5d7174442a5d009ebc77c57746e9e2613c157f  SmartCart/AppDelegate.swift
- fp:3c4e769953863777020258ef590c52f5d42e243b3272acbe7a39e484eb186eff  SmartCart/Claude/AccountState.swift
- fp:3a1c2cbf53752d5692f9120c76902d1927326c298021732428703f76f6359338  SmartCart/Claude/DeviceRegistration.swift
- fp:fdd877698bd5ff73593dfe4433880a39a501dfc93a5321829ddd5e51b495c19c  SmartCart/Claude/PushWakeUp.swift
- fp:9587b38eb98b733f2f25f6c2c031a62007f8aa10481922a63f9dd1573b991ec4  SmartCart/Claude/ServiceClient.swift
- fp:91d55926f044377e82dd9d433eef7ff740bfb547c1e4f572a61235faab9b2e77  SmartCart/Claude/TranscriptTrigger.swift
- fp:4c6e1c1f3310d7dd9f800104bd2e35cee4cce6311ec39c26918f01c066c394fb  SmartCart/Generated-Info.plist
- fp:16e57ac5ee3342d108ca25b91023a9e81278bd9eb6dd30c12cc55248aa8fcee1  docs/artifacts/feat-295-geraet-weckruf/release-debug-plist-strings.txt
- fp:c6eaf9684f3b746ec3c63c4cdd3406498c803d08ef0e3de889b8057c5987601f  scripts/run-claude-weckruf-walkthrough.sh
- fp:1d5f113d422bcbfa2c23cb2b39726d3d6c0713fd0b59f22f8e56d13a97d313dd  server/src/auth.ts
- fp:50ba29d7bd9b4a7ae189d4b29db8209a56fca2bb683e2c4011d41de198f36b65  server/src/devices.ts
