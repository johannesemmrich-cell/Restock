---
entity_id: claude-geraet-weckruf
type: feature
created: 2026-12-08
updated: 2026-12-08
status: draft
workflow: feat-295-geraet-weckruf
tags: [feature, claude-verbindung, weckruf, apns, geraet, abmelden, issue-295, epic-279]
---

# Claude-Verbindung A8: Gerät registrieren und auf den Weckruf reagieren (Issue #295)

## Approval

- [ ] Approved

Kein PO-Entwurf nötig: nichts Sichtbares ändert sich (kein Screen, keine Zeile, kein Sheet, kein Banner, kein neuer Text). Quelle aller
Festlegungen: `docs/context/feat-295-geraet-weckruf.md` (Abschnitte „Vorlage“, „Restock heute“, „Analysis“ mit den Entscheidungen des
Tech Leads und „PO-Entscheidung (2026-12-08)“). Sie sind entschieden und werden hier nur ausformuliert. Bindend ist der Vertrag
`docs/vertrag/claude-verbindung.md` samt `contracts/claude/`. Aufgesetzt auf A6 (#293, Spec `docs/specs/services/claude-auftraege-abholen.md`),
A2 (#289, Spec `docs/specs/services/claude-kontozustand.md`) und den Dienst D7 (#287, Spec `docs/specs/services/claude-dienst-weckruf.md`).

PO-Vorgaben: kein Entwicklermodus-Tor (Schranken sind nur `RSClaudeEnabled` samt Adresse und die angemeldete Sitzung); Entscheidungen aus
Loose Ends übernehmen, nichts neu erfinden; nichts an App-ID oder Fähigkeiten bei Apple ohne Hennings Wort.

**PO-Entscheidung (2026-12-08)** (Wortlaut aus der Kontextdatei): Nachweis „Testauslöser + Gerät“: Im Simulator startet ein nur in DEBUG
übersetzter Auslöser denselben Weckruf-Handler mit derselben Nutzlast (Abholen und Ausführen am lokalen Dienst, Bilder hell/dunkel);
das Wecken durch iOS (echte stille Mitteilung) wird im Gerätetest E1 belegt und ist offene Grenze dieses Issues. Die AC „simctl push“
wird so geschärft, nicht gestrichen. **Messbefund (Simulator Restock-Validate-272, iOS 27.2, 2026-12-08):**
`xcrun simctl push` mit nur `content-available` (Weckruf-Form und CloudKit-Form, App vorn und hinten) endet mit `UNErrorDomain 1401
„Notification has no user visible content“`, Ausgang 121; der Handler wird nie aufgerufen. Das deckt sich mit Loose Ends
(`docs/artifacts/feat-795-s5c2a-weckruf-delegates/simulator-push.md` @ df675ef). Der Weg ist im Simulator nicht erfüllbar.

## Purpose

Nach dem Anmelden meldet die App ihr APNs-Gerätetoken beim eigenen Dienst an (`POST /app/device`); nach dem Abmelden ist die Gerätezeile dort
entfernt. Eine stille Mitteilung des Dienstes (`{"aps":{"content-available":1},"restock":{"v":1}}`) löst Abholen und Ausführen von
Aufträgen aus, ohne dass die App geöffnet wird; CloudKit-Mitteilungen geteilter Läden laufen unverändert. Der Weckruf beschleunigt das Abholen
nur, er ersetzt es nie (Vertrag „Weckruf“): Start und Vordergrund holen weiter ab.

## Source

Vorlage ist `henemm/loose-ends`, Stand `df675ef`: `LooseEnds/Claude/DeviceRegistration.swift`, `LooseEnds/Claude/PushWakeUp.swift`,
`LooseEnds/Notifications/IOSAppDelegate.swift` (Durchreichen von Token und Mitteilung). `DeviceIdentity` ist in Restock schon da (`enum
DeviceIdentity` in `SmartCart/Claude/OrderPuller.swift`, #293) und wird nur gelesen.

**Herkunft und Anpassung (Zeile 1 jeder neuen App-Datei nennt sie):**

- `SmartCart/Claude/DeviceRegistration.swift`: aus henemm/loose-ends @ df675ef; angepasst: Info-Schlüssel `RSApsEnvironment` statt
  `LEApsEnvironment`, Protokoll-Subsystem `com.johannesemmrich.Restock`, Kategorie `device-registration`, `ServiceClient.putDevice` aus
  Restock.
- `SmartCart/Claude/PushWakeUp.swift`: aus henemm/loose-ends @ df675ef; angepasst: Schlüssel `restock` statt `looseends`, `wake` ist
  `TranscriptTrigger.wake()`, nur iOS (kein macOS-Zweig), Subsystem `com.johannesemmrich.Restock`, Kategorie `push-wake-up`.

**Bezeichnung der Tests:** `A8-T1` bis `A8-T32`; im Swift-Code Funktionsname `testA8T<n>_…`, im Dienst-Test beginnt der Titel mit `A8-T<n>`.
Bestandstests werden mit Datei und echtem Testnamen genannt.

### Schnitt der App-Dateien (sechs, `SmartCartApp.swift` unverändert)

| Datei | Änderung | Inhalt |
|---|---|---|
| `SmartCart/Claude/DeviceRegistration.swift` | CREATE | `PushEnvironment`, einmal je (Hex, Umgebung) und Prozess melden, nur über `withSession` |
| `SmartCart/Claude/PushWakeUp.swift` | CREATE | Knoten `current`, `isWake`, `handle(isWake:)` mit Frist, `observeSignIn()` |
| `SmartCart/AppDelegate.swift` | MODIFY | reicht Token und Mitteilung nur durch; CloudKit-Zweig unverändert; DEBUG-Auslöser |
| `SmartCart/Claude/TranscriptTrigger.swift` | MODIFY | abwartbares `wake()`; `startForApp` baut und setzt den Knoten |
| `SmartCart/Claude/ServiceClient.swift` | MODIFY | `putDevice(token:environment:sessionToken:device:)`, `logout(sessionToken:device:)` |
| `SmartCart/Claude/AccountState.swift` | MODIFY | `signOut` liest `DeviceIdentity` mit `try?` und gibt es an `logout` |

Der Knoten wird in `TranscriptTrigger.startForApp` gebaut und in `PushWakeUp.current` gesetzt (der einzige Ort, der schon Kontozustand,
Abholer und Abschrift kennt); `SmartCartApp.swift` bleibt deshalb unberührt.

## Dependencies

| Entität | Art | Zweck |
|---|---|---|
| `AccountState`, `AccountState.withSession`, `AccountState.status`, `signOut()` (A2) | Upstream, erweitert | der eine Kontozustand; Token und Client verlassen ihn nur über `withSession`; 401 beendet die Sitzung |
| `ServiceClient`, `ServiceError`, `HTTPTransport` (A1, A5, A6) | nutzt, erweitert | Wege, Fehlerabbildung, Kopf `X-Device` |
| `DeviceIdentity.current()` (A6, `OrderPuller.swift`) | nutzt | die Installations-Kennung für `X-Device`; wird nie angelegt oder ersetzt außer über den vorhandenen Weg |
| `TranscriptTrigger` (`send`, `pull`, `sending`, `again`, `startForApp`), `TranscriptSender`, `OrderPuller` (A5, A6) | erweitert | `wake()` sendet und holt ab, eine Instanz, eigene Sperre des Abholers |
| `AppDelegate` (`registerForRemoteNotifications()`, `didReceiveRemoteNotification`), `SyncCoordinator.shared.pullStore(shareID:)` | erweitert, Zweig unverändert | CloudKit-Mitteilungen geteilter Läden |
| `AccountWiring` (`-claudeDebugServiceForUITests`, `-claudeDebugSessionForUITests`) | nutzt | Debug-Weg gegen `dev-up.sh` im Simulator |
| Dienst D7 (#287): `POST /app/device`, `device_tokens`, Waker | Gegenstelle | Spec `claude-dienst-weckruf.md`; `server/src/app-device.ts`, `server/src/devices.ts` |
| Dienst D2: `POST /auth/logout`, `server/src/auth.ts`, `resolveSession`, `endSession` | Gegenstelle, erweitert | additive Vertragsänderung (siehe unten) |
| `server/test/anmeldung-kreuz.test.ts` | Gegenstelle | Kreuz-Test der zwei Türen bleibt grün |
| `server/scripts/dev-up.sh`, `server/scripts/dev-fixture.ts` | Durchlauf | Testmodus ohne Apple-Anmeldung (`SESSION_TOKEN`, `MCP_TOKEN`) |
| `project.yml`, `Restock.xcodeproj/project.pbxproj` | Konfiguration | `UIBackgroundModes`, `RSApsEnvironment` |
| `.github/workflows/testflight.yml` | unberührt | liefert Release (production) unverändert |
| E1 (Gerätetest, Epic #279) | Downstream | echte stille Mitteilung, Wecken durch iOS |
| A3 (#290) | Upstream | Abmelden-Knopf ruft `signOut()` |

## Vertragsänderung in diesem Schritt (zuerst, additiv)

Im Vertrag, vor jedem Code. Nichts Bestehendes ändert seine Bedeutung.

- **`POST /auth/logout` mit optionalem Kopf `X-Device`** (UUID der Installation, beliebige Schreibung, wie bei `/app/device`): Gilt die Sitzung
  des Bearer-Tokens und ist `X-Device` eine UUID, löscht der Dienst die Zeile (Konto der Sitzung, Gerät) in `device_tokens`, danach `endSession`.
  Ein fehlendes, ungültiges oder fremdes `X-Device` (kein Gerät dieses Kontos), eine unbekannte Sitzung und ein Claude-Token bewirken nichts
  außer dem unveränderten 204; es wird nichts gelöscht, und die Antwort verrät nie, ob etwas gelöscht wurde. Ohne Bearer 401, andere
  Methode 405 (wie bisher).
- **Abschnitt „Weckruf“** bekommt den Absatz „Gerät entfernen“: nur über Abmelden; die App sendet `X-Device` beim Abmelden; meldet sie sich
  offline ab, bleibt die Zeile bis zum nächsten Anmelden desselben Geräts (ersetzt sie) oder bis Apple das Token als ungültig meldet (410,
  der Dienst entfernt sie); ein Weckruf an eine abgemeldete App holt nichts ab (kein Konto, keine Sitzung).
- **Abschnitt „Verhalten der App beim Weckruf“** (neu, Unterabschnitt von „Weckruf“): Anmelden meldet das Token, Schlüssel `restock`
  ist nur Anstoß, Frist 20 s, nie ein Fehlerergebnis an iOS, Umgebungsmarke `RSApsEnvironment`. Verweis auf diese Spec.

## Lösung

### Anmelden: Gerät melden (`DeviceRegistration.swift`, `ServiceClient.putDevice`)

- `ServiceClient.putDevice(token: String, environment: PushEnvironment, sessionToken: String, device: UUID) async throws`: `POST app/device`,
  Bearer, `X-Device: <UUID>` (`uuidString`), `Content-Type: application/json`, Körper `{"environment": …, "token": …}` mit sortierten Schlüsseln;
  Erfolg nur 204. Fehler über die vorhandene Abbildung; nie Token, Kennung oder Körper im Fehler.
- `DeviceRegistration` (Hauptakteur): `register(token: Data) async -> Outcome`. Das Token wird als Kleinbuchstaben-Hex (zwei Stellen je Byte)
  gesendet. Gesendet wird **einmal je Paar (Hex, Umgebung) und Prozess**: Ein gleiches Paar wie das zuletzt erfolgreich gesendete ergibt
  `unchanged`; ein Fehlschlag wird nicht gemerkt (der nächste Anlass versucht es neu); ein zweiter Aufruf während einer Meldung ergibt `busy`.
- **Einzige Tür ist `AccountState.withSession`:** ohne Sitzung wird weder `DeviceIdentity` gelesen noch gesendet (`notSignedIn`); ein
  Lesefehler der Sitzungsablage ist nie „abgemeldet“. Die Kennung wird im Körper von `withSession` gelesen; ist sie nicht lesbar, geht keine
  Anfrage hinaus (`failed(.deviceIdentity)`), ohne Spur des Fehlertexts.
- **Protokoll:** nur der Fallname (`unauthorized`, `tooManyRequests`, `unavailable`, `serviceError`, `cancelled`, `deviceIdentity`) und der
  Fehlertyp; nie Token, Hex, Kennung, Adresse oder Fehlertext. 401 beendet die Sitzung über `withSession` wie bei jedem Weg.
- **Umgebung:** `PushEnvironment` (`sandbox`, `production`); `init(infoValue:)` ergibt nur bei dem Text „production“ `production`, alles andere
  (auch fehlend) `sandbox`. `PushEnvironment.current` liest `Bundle.main.object(forInfoDictionaryKey: "RSApsEnvironment")`.
- **Wann ein Token angefordert wird:** `PushWakeUp.observeSignIn()` beobachtet `account.status` und ruft bei **jedem Übergang nach `signedIn`**
  (Start mit gespeicherter Sitzung oder späteres Anmelden) `registerForRemoteNotifications()` einmal, damit iOS das Token liefert; es
  kommt dann in `didRegisterForRemoteNotificationsWithDeviceToken`. Der AppDelegate ruft die Anforderung außerdem weiter bei jedem Start
  (für geteilte Läden, unverändert).
- `AppDelegate.didRegisterForRemoteNotificationsWithDeviceToken` reicht das Token nur an `PushWakeUp.current?.didReceive(token:)` durch und
  behält die bisherige Ausgabe der Tokenlänge. Ohne Knoten (Verbindung aus, Tests) geschieht nichts. **Das Token wird nie abgemeldet**:
  `unregisterForRemoteNotifications()` scheidet aus, weil es auch die CloudKit-Mitteilungen geteilter Läden abschaltet.

### Abmelden: Gerät entfernen (`AccountState.signOut`, `ServiceClient.logout`, Dienst)

- `ServiceClient.logout(sessionToken:device:)` mit `device: UUID?` (Vorgabe `nil`: bisheriger Aufruf bleibt gültig). Mit Wert trägt die
  Anfrage zusätzlich `X-Device`.
- `AccountState.signOut()`: **Reihenfolge „lokal zuerst“ bleibt:** Token lesen, Ablage leeren, Status `signedOut`, erst dann die Anfrage an
  den Dienst. `DeviceIdentity` wird mit `try?` gelesen (nach dem lokalen Abmelden, vor der Anfrage); ist sie nicht lesbar, geht die
  Anfrage ohne `X-Device` hinaus. Ein Fehler der Anfrage ändert nichts am lokalen Zustand (wie bisher, Protokoll nur Fallname).
- Dienst (`server/src/auth.ts` `logout`, `server/src/devices.ts` neue Funktion `dropDevice(pool, account, device)`): Reihenfolge Methode,
  Bearer (401), dann `resolveSession`; nur bei gültiger Sitzung und gültiger UUID in `X-Device` wird die Zeile (Konto der Sitzung, Gerät)
  gelöscht, danach `endSession`, 204. Die Löschung nutzt immer das Konto der Sitzung, nie einen Wert aus der Anfrage; so kann kein Konto die
  Geräte eines anderen entfernen. Etwa 15 Zeilen.

### Weckruf: Stille Mitteilung (`PushWakeUp.swift`, `AppDelegate`, `TranscriptTrigger.wake`)

- **Nutzlast:** `{"aps":{"content-available":1},"restock":{"v":1}}`. Der Knoten erkennt sie allein am **Schlüssel `restock`**
  (`isWake(_:)`, nicht isoliert, synchron im Callback; `userInfo` verlässt ihn nie). Der Inhalt von `restock` wird nie als Befehl gelesen.
- **Frist 20 s, erstes Ende gewinnt:** `handle(isWake:)` führt `wake()` gegen einen Zeitgeber aus; wer zuerst endet, gibt das Ergebnis
  (`FinishOnce`, Übergabe genau einmal, spätere Enden tun nichts). `wake()` ist nicht abbrechbar; ein spätes `wake()` läuft weiter und beendet
  nichts ein zweites Mal. Ergebnis: `woken` → `.newData`, `deadline` → `.noData`, `notOurs` → `.noData`; **nie `.failed`** (iOS drosselt
  danach spätere Weckrufe). Protokoll nur das Ergebnis als Fallname.
- **`TranscriptTrigger.wake() async`** (abwartbar): sendet die Abschrift und holt danach ab, wie Start und Vordergrund (erst `send()`, dann
  `pull()`), unter derselben Sperre `sending`; läuft schon eine Runde, wird gewartet und genau eine weitere gemerkt (`again`), nie zwei Läufe
  zugleich. `wake()` kehrt zurück, wenn diese Runde einschließlich der davon angestoßenen Folgerunde beendet ist. Das Speichern des Ausführers
  stößt über `didSave` die eine bekannte weitere Sendung (ohne Abholen) an; keine Schleife.
- **AppDelegate `didReceiveRemoteNotification`:** Zuerst die Prüfung auf `restock` über den Knoten: ist es der Weckruf, läuft
  `handle(isWake:)` und der Rückruf bekommt dessen Ergebnis. Sonst läuft der **bisherige Zweig unverändert** (`CKQueryNotification` →
  `SyncCoordinator.shared.pullStore(shareID:)`, `.newData` danach; sonst `.noData`). Eine fremde Nutzlast ohne `restock` und ohne
  CloudKit-Form ergibt `.noData`. Der Rückruf wird auf jedem Weg genau einmal aufgerufen.
- Ohne Knoten (`PushWakeUp.current == nil`: Verbindung aus, keine Adresse) ist der Weckruf-Zweig wirkungslos und führt in den bisherigen Zweig.

### Hintergrund-Erlaubnis und Umgebung (Konfiguration, eigener Commit)

- **`UIBackgroundModes` als echte Liste** in der Info.plist des App-Ziels (`project.yml`, `info.properties`): `remote-notification`; `fetch`
  nur, wenn die Umsetzung eine Nutzung findet (`performFetch`/`BGTaskScheduler`), sonst entfällt es. Der ungültige
  `INFOPLIST_KEY_UIBackgroundModes = "fetch remote-notification"` (project.yml Z. 31, `project.pbxproj` Z. 1671 und 1762) ist kein von Xcode
  erzeugter Schlüssel: Die gebaute Info.plist trägt kein `UIBackgroundModes`, iOS warnt „you still need to add remote-notification to
  UIBackgroundModes“, und stille Mitteilungen wecken die App im Hintergrund nicht. Der Schlüssel wird aus `project.yml` und `project.pbxproj`
  entfernt, der Eintrag kommt als Liste in die erzeugte Info.plist (`SmartCart/Generated-Info.plist`). **Eigener Commit.**
- **Nebenwirkung, offen genannt:** Mit der echten Liste wecken auch die CloudKit-Mitteilungen geteilter Läden die App im Hintergrund auf dem
  Gerät, und `pullStore` läuft dort tatsächlich; bisher geschah das wegen des ungültigen Schlüssels nicht. Das ist erwünscht, aber ein
  Verhaltenswechsel, der erst im Gerätetest E1 belegt wird.
- **`RSApsEnvironment`:** Info-Schlüssel aus einem Build-Setting (`RS_APS_ENVIRONMENT`: Debug `sandbox`, Release `production`). Nur der Text
  „production“ ist production. `.github/workflows/testflight.yml` bleibt unberührt (Alternative `plutil -replace` im Workflow verworfen,
  siehe Alternativen). Ein lokal gebauter und aufs Gerät gebrachter Release ohne Verteilungsprofil meldet damit `production`, obwohl Apple
  ihn über Sandbox bedient (nur Entwickler-Randfall, hingenommen).
- Entitlements (`aps-environment` = development, vom Verteilungsprofil überschrieben) bleiben unverändert; keine Änderung an App-ID oder
  Fähigkeiten bei Apple.

### DEBUG-Auslöser (nur Debug, kein Release)

- Ein nur unter `#if DEBUG` übersetzter Auslöser startet **denselben Handler** (`AppDelegate`-Weg über `PushWakeUp.handle(isWake:)`) mit
  **derselben Nutzlast** `{"aps":{"content-available":1},"restock":{"v":1}}`, damit der Simulator (wo `simctl push` an Fehler 1401 scheitert)
  den Weg Abholen und Ausführen am lokalen Dienst belegen kann. Form: DEBUG-Launch-Argument `-claudeDebugWakeAfterSeconds <n>`: nach
  `n` Sekunden ruft der AppDelegate genau einmal den Handler mit dieser Nutzlast auf (der Aufruf ist derselbe Methodenaufruf wie bei iOS,
  mit einem Rückruf, der das Ergebnis nur ins Protokoll schreibt). Die Wartezeit lässt dem Durchlauf Zeit, die App in den Hintergrund zu
  schicken und den Auftrag **nach** dem Start abzulegen, damit der Weckruf (nicht Start oder Vordergrund) ihn abholt.
- **Release-frei:** Weder der Argumentname noch der Hilfscode stehen im Release-Binary; Nachweis per `strings` am gebauten Release
  (Muster der CLAUDE.md „DEBUG-Testhilfen dürfen nicht im Release-Binary landen“). Das Argument überlagert keinen Schlüssel der App
  (Argument-Domain-Falle: Name ohne Bezug zu einem `UserDefaults`-Schlüssel).

## Scope

### Affected Files

| Datei | Änderung | Umfang App-Code |
|---|---|---|
| `SmartCart/Claude/DeviceRegistration.swift` | CREATE | ~60 |
| `SmartCart/Claude/PushWakeUp.swift` | CREATE | ~80 |
| `SmartCart/AppDelegate.swift` | MODIFY | +22 (Durchreichen +12, DEBUG-Auslöser +10) |
| `SmartCart/Claude/TranscriptTrigger.swift` | MODIFY | +15 (`wake()`, Knoten in `startForApp`) |
| `SmartCart/Claude/ServiceClient.swift` | MODIFY | +16 (`putDevice`, `logout` mit Gerät) |
| `SmartCart/Claude/AccountState.swift` | MODIFY | +4 (`DeviceIdentity` mit `try?`) |
| `project.yml`, `Restock.xcodeproj/project.pbxproj` | MODIFY | Hintergrund-Erlaubnis, `RS_APS_ENVIRONMENT`; neue Dateien an vier Stellen (App-Ziel `Restock`, Tests nur `RestockTests`) |
| `scripts/test_claude_folder_targets.py` | MODIFY | neue Dateien, Zeile-1-Prüfung (Herkunft), Doku-Greps |
| `RestockTests/DeviceRegistrationTests.swift`, `PushWakeUpTests.swift` | CREATE | Tests |
| `RestockTests/ServiceClientTests.swift`, `AccountStateTests.swift`, `TranscriptTriggerTests.swift` | MODIFY | neue Wege, Abmelden mit Gerät, `wake()` |
| `server/src/auth.ts`, `server/src/devices.ts` | MODIFY | `logout` mit `X-Device`, `dropDevice` (~15 Zeilen) |
| `server/test/auth.test.ts` (bestehend), `server/test/devices.test.ts` | MODIFY | Tests für logout mit, ohne und fremdem `X-Device`; `server/test/anmeldung-kreuz.test.ts` bleibt grün |
| `docs/vertrag/claude-verbindung.md` | MODIFY | Vertragsänderung (zuerst) |
| `scripts/run-claude-weckruf-walkthrough.sh` | CREATE | Durchlauf im Simulator gegen `server/scripts/dev-up.sh` |
| `docs/context/projektwissen.md` | MODIFY | ein Absatz mit Verweis auf diese Spec |
| `docs/artifacts/feat-295-geraet-weckruf/` | CREATE | Durchlauf-Beleg: Protokoll, Bilder hell und dunkel |

### Estimated Changes

- Dateien: 6 App-Dateien (2 neu, 4 geändert); die allgemeine Grenze von 4 bis 5 App-Dateien wird um eine überschritten. Der Auftrag des
  Leitstands begrenzt allein die Zeilen (250); die Überschreitung ist hier offen genannt und wird im PR wiederholt. Einsparen lässt sich
  nur, indem `AccountState` und `ServiceClient` nicht angefasst würden, was das Entfernen beim Abmelden verhindert.
- Zeilen App-Code: geschätzt **175 bis 200** (60 + 80 + 22 + 15 + 16 + 4 = 197, in der Umsetzung knapp kommentieren), Grenze 250. Gezählt wird
  mit `git diff --numstat origin/main -- SmartCart/`; Änderungen der Zeile 1 zählen mit. **Wird die Grenze überschritten, hält die Sitzung
  an und meldet die Zahl.** Funktionen höchstens 50 Zeilen.
- Dienst: etwa 15 Zeilen plus Tests. Konfiguration: etwa 10 Zeilen.
- Tests: 32; `RestockTests` zählen nicht zur Grenze, werden aber voll geprüft.

## Side-Effects

- **Geändert:** die sechs App-Dateien oben, `project.yml`, `project.pbxproj`, `scripts/test_claude_folder_targets.py`, Tests, `auth.ts`,
  `devices.ts`, Vertrag, `projektwissen.md`. **Neu:** `DeviceRegistration.swift`, `PushWakeUp.swift`, zwei Testdateien,
  `scripts/run-claude-weckruf-walkthrough.sh`, Beleg unter `docs/artifacts/feat-295-geraet-weckruf/`.
- **Info.plist (App-Ziel):** neu `UIBackgroundModes` (Liste, mindestens `remote-notification`) und `RSApsEnvironment`; der ungültige
  `INFOPLIST_KEY_UIBackgroundModes` entfällt. Folge: CloudKit-Mitteilungen geteilter Läden wecken die App im Hintergrund (Verhaltenswechsel, siehe
  oben, Gerätenachweis E1).
- **Neue Netzaufrufe:** `POST /app/device` nach dem Anmelden und bei jedem Token-Wechsel; `X-Device` beim Abmelden. Die Verbindung bleibt im
  ausgelieferten Stand aus (`RSClaudeEnabled` Standard `false`, keine Adresse), also sendet 1.0 nichts.
- **Unverändert:** Entitlements, `PrivacyInfo.xcprivacy`, Datenschutztexte (gehören zur Öffnung der Verbindung, B1/B2), `SmartCartApp.swift`,
  `SmartCart/Models/`. Keine `@AppStorage`-Änderung, keine App-Gruppen-Schlüssel, keine neuen Texte, keine Audio- oder Textdateien, keine neue
  Abhängigkeit, **keine Änderung an App-ID oder Fähigkeiten bei Apple**, kein CloudKit-Schema-Schritt, kein neues `@Model`.
- **Neues DEBUG-Launch-Argument** `-claudeDebugWakeAfterSeconds` (nur Debug, nicht im Release).
- Kein neuer CI-UI-Test in vollen Teilen A bis E; der Durchlauf ist ein Skript. Neues Python-Strukturtest-Zeilen nur in
  `scripts/test_claude_folder_targets.py` (läuft bereits in der Liste „Strukturtests (Python)“).

## Implementation Details

Reihenfolge der Umsetzung (TDD, A8-T1 ist der erste rote Test):

1. **Vertrag** (Abschnitte oben), eigener Commit.
2. **Dienst-Tests rot** (A8-T1 bis A8-T6), dann `dropDevice` und `logout`; Dienst-Tests grün, Kreuz-Test grün.
3. **App-Tests rot** (A8-T7 bis A8-T26), dann `ServiceClient`, `AccountState`, `DeviceRegistration`, `PushWakeUp`, `TranscriptTrigger.wake()`,
   `AppDelegate`-Durchreiche; Tests grün.
4. **Info.plist und Umgebung** (`UIBackgroundModes`, `RSApsEnvironment`, ungültigen Schlüssel entfernen), **eigener Commit**; Nachweis per
   gebauter Info.plist (A8-T27, A8-T28).
5. **DEBUG-Auslöser**, `strings`-Nachweis am Release (A8-T29).
6. **Durchlauf** im Simulator gegen `dev-up.sh` (A8-T30 bis A8-T32).

Alle Tests laufen ohne Netz zu Apple und ohne echte Schlüsselbund- oder App-Gruppen-Daten (Fake-`HTTPTransport`, `InMemorySessionStore`,
Fake-Nähte für `registerForRemote`). Die Frist wird in Tests auf Millisekunden gesetzt (`deadline`-Parameter). In-Memory-Container immer mit
`cloudKitDatabase: .none`. Der Durchlauf nutzt einen **eigenen Wegwerf-Simulator**, nie den Simulator mit Hennings Apple-Anmeldung (Abnahme #296);
Sperren `/tmp/heavy-build.lock` und `/tmp/loose-ends-testlauf.lock` per `mkdir`.

## Test Plan

### Automated Tests (TDD RED)

Dienst (`server/test/`, echtes Postgres, `server/scripts/test-local.sh`):

- [ ] A8-T1 (logout löscht Gerät, erster roter Test): GIVEN ein Konto mit zwei Geräten und gültiger Sitzung WHEN `POST /auth/logout` mit Bearer und `X-Device` des ersten THEN 204, die Zeile (Konto, Gerät) ist weg, die des zweiten Geräts bleibt, die Sitzung ist beendet.
- [ ] A8-T2 (ohne X-Device): GIVEN dieselbe Lage WHEN `POST /auth/logout` ohne `X-Device` THEN 204, beide Zeilen bleiben, die Sitzung ist beendet.
- [ ] A8-T3 (fremdes oder ungültiges X-Device): GIVEN ein zweites Konto mit einem Gerät WHEN `POST /auth/logout` mit der Sitzung des ersten und `X-Device` des Geräts des zweiten Kontos, mit einer Nicht-UUID und mit einer UUID ohne Zeile THEN jeweils 204, nirgends eine Zeile gelöscht (auch die des zweiten Kontos bleibt), die Sitzung ist beendet.
- [ ] A8-T4 (unbekannte Sitzung): GIVEN ein unbekanntes Token WHEN `POST /auth/logout` mit `X-Device` eines vorhandenen Geräts THEN 204, nichts gelöscht; ohne Bearer 401, mit GET 405 (unverändert).
- [ ] A8-T5 (Claude-Token): GIVEN ein gültiges Claude-Token (OAuth) WHEN `POST /auth/logout` mit `X-Device` THEN 204, die Zeile bleibt, das Token bleibt gültig (Vertrag unverändert).
- [ ] A8-T6 (Kreuz-Test): GIVEN `server/test/anmeldung-kreuz.test.ts` WHEN er läuft THEN ist er grün und unverändert in seinen Aussagen (keine neue Tür, `/auth/logout` steht dort schon).

App (`RestockTests/`, Fake-Transport, `AccountState` mit `InMemorySessionStore`):

- [ ] A8-T7 (putDevice-Weg): GIVEN `ServiceClient` WHEN `putDevice` THEN `POST app/device`, Bearer, `X-Device` in der Schreibung `uuidString`, `Content-Type: application/json`, Körper mit sortierten Schlüsseln `environment` und `token`; Erfolg nur 204; 401 ist `unauthorized`, 429 `tooManyRequests`, 5xx `serverError`, andere Statuscodes `rejected` bzw. `refused`; kein Fehler trägt Token oder Kennung.
- [ ] A8-T8 (Registrieren nach Anmelden): GIVEN `AccountState` angemeldet WHEN `DeviceRegistration.register(token:)` THEN genau ein `POST app/device` mit Kleinbuchstaben-Hex und der Umgebung der Marke, Ergebnis `registered`.
- [ ] A8-T9 (einmal je Paar und Sitzung): GIVEN ein erfolgreich gesendetes Paar in derselben Sitzung WHEN dasselbe Token und dieselbe Umgebung noch einmal THEN `unchanged`, keine zweite Anfrage; GIVEN anderes Token oder andere Umgebung THEN eine neue Anfrage.
- [ ] A8-T10 (Fehlschlag wird nicht gemerkt): GIVEN die erste Meldung scheitert (5xx) WHEN dasselbe Paar noch einmal THEN geht eine zweite Anfrage hinaus; ein zweiter Aufruf während einer laufenden Meldung ergibt `busy` ohne Anfrage.
- [ ] A8-T11 (nur über withSession): GIVEN nicht angemeldet WHEN `register` THEN `notSignedIn`, keine Anfrage, `DeviceIdentity` nicht gelesen; GIVEN Lesefehler der Sitzungsablage THEN `failed`, Status bleibt `signedIn`, nie „abgemeldet“; GIVEN 401 THEN `failed(.unauthorized)` und die Sitzung ist beendet.
- [ ] A8-T12 (Fehler nur als Fallname): GIVEN Fehlschläge (401, 429, Netz, Abbruch, unlesbare Kennung) WHEN `register` THEN je `failed(<Fallname>)`; GIVEN unlesbare Kennung THEN keine Anfrage (`deviceIdentity`); Strukturprüfung des Quelltexts: keine Protokollzeile nennt Token, Hex, Kennung oder Fehlertext.
- [ ] A8-T13 (Umgebung): GIVEN `PushEnvironment(infoValue:)` WHEN „production“, „sandbox“, „Production“, leer, nicht Text, fehlend THEN nur genau „production“ ergibt `production`, alles andere `sandbox`.
- [ ] A8-T14 (Anmelden fordert Token an): GIVEN `observeSignIn()` und ein Status, der von `signedOut` auf `signedIn` wechselt WHEN der Wechsel eintritt THEN wird `registerForRemote` genau einmal gerufen; bei bereits angemeldetem Start einmal; Abmelden und erneutes Anmelden ruft erneut einmal; `observeSignIn()` zweimal aufgerufen beobachtet nur einmal.
- [ ] A8-T15 (Weckruf erkennen): GIVEN `isWake` WHEN `{"aps":{"content-available":1},"restock":{"v":1}}`, nur CloudKit-Nutzlast (`ck`), leeres `userInfo`, Schlüssel `looseends` THEN nur die erste ist ein Weckruf.
- [ ] A8-T16 (Weckruf ruft wake): GIVEN ein Knoten mit `wake`, das nach kurzer Zeit endet WHEN `handle(isWake: true)` THEN `wake` lief genau einmal, Ergebnis `woken` (`.newData`), `completions` ist 1.
- [ ] A8-T17 (Frist 20 s, erstes Ende gewinnt): GIVEN `wake`, das die Frist (in Tests wenige Millisekunden) überschreitet WHEN `handle` THEN Ergebnis `deadline` (`.noData`) zur Frist; endet `wake` später, wird nichts ein zweites Mal beendet (`completions` bleibt 1); GIVEN `wake` endet vor der Frist THEN Ergebnis `woken`, der Zeitgeber wird abgebrochen. Die Standardfrist ist 20 s (geprüft am Vorgabewert).
- [ ] A8-T18 (nie .failed): GIVEN jedes Ergebnis (`woken`, `deadline`, `notOurs`) WHEN `fetchResult` THEN nur `.newData` oder `.noData`.
- [ ] A8-T19 (fremde Nutzlast): GIVEN `handle(isWake: false)` THEN sofort `notOurs` (`.noData`), `wake` wurde nicht gerufen.
- [ ] A8-T20 (TranscriptTrigger.wake sendet und holt ab): GIVEN `TranscriptTrigger` mit Zähl-Aktionen WHEN `wake()` THEN erst `send`, dann `pull`, in dieser Reihenfolge, und `wake()` kehrt erst danach zurück.
- [ ] A8-T21 (wake während einer Runde): GIVEN eine laufende Sendung WHEN `wake()` THEN nie zwei Läufe zugleich; es folgt genau eine weitere Runde mit Abholen, ohne Schleife; `wake()` kehrt nach dieser Runde zurück.
- [ ] A8-T22 (AppDelegate Zweig Weckruf): GIVEN `PushWakeUp.current` mit Zähl-`wake` WHEN `didReceiveRemoteNotification` mit der Weckruf-Nutzlast THEN lief `wake` genau einmal, der Rückruf kam genau einmal mit `.newData`, `SyncCoordinator.pullStore` wurde nicht gerufen.
- [ ] A8-T23 (AppDelegate Zweig CloudKit unverändert): GIVEN eine CloudKit-Nutzlast (`ck` mit Abfrage-Mitteilung und Datensatzkennung) WHEN `didReceiveRemoteNotification` THEN wurde der Knoten nicht gerufen und der bisherige Weg lief (`pullStore(shareID:)` mit der Kennung, danach `.newData`); der Diff des CloudKit-Zweigs im AppDelegate ist leer (Beleg: Diff im PR).
- [ ] A8-T24 (AppDelegate fremde Nutzlast): GIVEN eine Nutzlast ohne `restock` und ohne CloudKit-Form WHEN `didReceiveRemoteNotification` THEN `.noData`, nichts gerufen; ohne Knoten (`current == nil`) führt auch die Weckruf-Nutzlast in den bisherigen Zweig und endet mit `.noData`.
- [ ] A8-T25 (Abmelden mit X-Device): GIVEN `AccountState` angemeldet und eine lesbare `DeviceIdentity` WHEN `signOut()` THEN geht `POST auth/logout` mit Bearer und `X-Device` hinaus; die Ablage ist vorher geleert (Reihenfolge „lokal zuerst“ belegt: Zustand `signedOut` schon, wenn der Fake-Transport die Anfrage sieht).
- [ ] A8-T26 (Abmelden ohne lesbare Kennung): GIVEN `DeviceIdentity` wirft WHEN `signOut()` THEN `try?` fängt es, die Anfrage geht ohne `X-Device` hinaus, lokal ist alles abgemeldet; GIVEN der Dienst antwortet mit Fehler oder offline THEN bleibt der lokale Zustand `signedOut`, Protokoll nur Fallname.

Konfiguration (Strukturtest `scripts/test_claude_folder_targets.py`, gebaute Info.plist):

- [ ] A8-T27 (UIBackgroundModes): GIVEN die gebaute Info.plist des App-Ziels (Debug und Release, `plutil -extract UIBackgroundModes`) WHEN geprüft THEN ist es eine Liste, enthält `remote-notification`, und `project.yml` und `project.pbxproj` enthalten kein `INFOPLIST_KEY_UIBackgroundModes` mehr.
- [ ] A8-T28 (RSApsEnvironment): GIVEN die gebaute Info.plist WHEN geprüft THEN steht Debug auf `sandbox`, Release auf `production`; `.github/workflows/testflight.yml` ist unverändert (Diff gegen `origin/main` leer; dieser einmalige Wächter ist mit #358 entfallen).
- [ ] A8-T29 (Release-frei): GIVEN das gebaute Release-Binary WHEN `strings` THEN kommt weder `claudeDebugWakeAfterSeconds` noch der Name des DEBUG-Hilfscodes vor; im Debug-Build kommt das Argument vor.

Durchlauf (Skript `scripts/run-claude-weckruf-walkthrough.sh`, Wegwerf-Simulator, `server/scripts/dev-up.sh`, nur auf committetem Stand):

- [ ] A8-T30 (Registrieren und Entfernen): GIVEN der lokale Dienst und die App mit `-claudeDebugServiceForUITests` und `-claudeDebugSessionForUITests` im Simulator (er erhält ein echtes APNs-Token, 160 Hex-Stellen, im Vertragsbereich 64 bis 200) WHEN die App startet THEN steht beim Dienst genau eine Zeile `device_tokens` des Testkontos mit `sandbox`; WHEN Abmelden THEN ist die Zeile weg und die Sitzung beendet (lesende Abfrage der Dienst-Datenbank im Testmodus).
- [ ] A8-T31 (Weckruf holt ab und führt aus, hell): GIVEN die App läuft angemeldet und geht in den Hintergrund, der Dienst hat keinen offenen Auftrag WHEN per echtem MCP-Aufruf (`tools/call add_items`, `MCP_TOKEN` der Zustandsdatei) ein Auftrag abgelegt und der DEBUG-Auslöser (`-claudeDebugWakeAfterSeconds`) feuert THEN holt der Handler ihn ab, führt ihn aus, das Ergebnis beim Dienst ist `done`, und der Artikel steht in der Liste; Protokollzeile „wake-up ended: woken“, die App war dabei nicht im Vordergrund; Bild hell.
- [ ] A8-T32 (dasselbe dunkel, CloudKit-Zweig): GIVEN derselbe Ablauf mit dunkler Darstellung WHEN der Auslöser feuert THEN Bild dunkel; GIVEN die CloudKit-Nutzlast an denselben Handler THEN holt er nicht ab und liefert `.noData` bzw. den bisherigen Weg (Protokoll). Belege unter `docs/artifacts/feat-295-geraet-weckruf/`.

## Acceptance Criteria

Die Kriterien des Issues #295 sind AC-1 bis AC-6, übernommen und geschärft, keines gestrichen. AC-7 bis AC-13 sind
Ergänzungen des Tech Leads aus Analyse und Auftragsvorgaben (Leitstand #279, 2026-12-08).

- **AC-1:** (Registrieren nach Anmelden) Given ein angemeldetes Konto und ein Gerätetoken von iOS / When die App ihr Token meldet / Then geht genau ein `POST /app/device` hinaus: Kleinbuchstaben-Hex, Umgebung aus `RSApsEnvironment`, Kopf `X-Device` = `DeviceIdentity`; einmal je Paar (Hex, Umgebung) und Prozess; nur über `AccountState.withSession` (ohne Sitzung weder Kennung gelesen noch gesendet); Fehler nur als Fallname im Protokoll; bei jedem Übergang nach `signedIn` wird das Token neu angefordert (A8-T7 bis A8-T14).
- **AC-2:** (Entfernen nach Abmelden, Variante A) Given ein angemeldetes Gerät / When die App abmeldet / Then ist die Gerätezeile beim Dienst entfernt: `POST /auth/logout` mit optionalem `X-Device` löscht bei gültiger Sitzung die Zeile (Konto der Sitzung, Gerät) vor `endSession`; fehlendes, ungültiges oder fremdes `X-Device` und eine unbekannte Sitzung ergeben weiter 204 ohne Löschung; die App sendet `X-Device` beim Abmelden, `signOut` bleibt „lokal zuerst“, `DeviceIdentity` wird mit `try?` gelesen; der Vertrag wird zuerst additiv geändert; der Kreuz-Test bleibt grün (A8-T1 bis A8-T6, A8-T25, A8-T26, A8-T30).
- **AC-3:** (Weckruf holt ab und führt aus) Given die stille Mitteilung `{"aps":{"content-available":1},"restock":{"v":1}}` / When sie die App erreicht / Then läuft `PushWakeUp.handle(isWake:)` (Erkennung nur am Schlüssel `restock`, Frist 20 s, erstes Ende gewinnt, Ergebnis `.newData` oder `.noData`, nie `.failed`) und holt über das neue abwartbare `TranscriptTrigger.wake()` ab und führt aus; Start und Vordergrund bleiben unverändert (A8-T15 bis A8-T21).
- **AC-4:** (CloudKit unverändert) Given eine CloudKit-Mitteilung geteilter Läden / When sie eintrifft / Then läuft der bisherige Zweig (`CKQueryNotification` → `SyncCoordinator.pullStore`) unverändert und ruft den Weckruf-Knoten nicht; eine fremde Nutzlast ergibt `.noData`; Test für beide Zweige (A8-T22 bis A8-T24).
- **AC-5:** (geschärft: Nachweis im Simulator über DEBUG-Auslöser, PO-Entscheidung 2026-12-08) Given der lokale Dienst (`server/scripts/dev-up.sh`) und ein eigener Simulator / When der nur in DEBUG übersetzte Auslöser denselben Weckruf-Handler mit derselben Nutzlast startet / Then holt die App im Hintergrund einen Auftrag ab und führt ihn aus, Bilder hell und dunkel, Beleg unter `docs/artifacts/feat-295-geraet-weckruf/`; der Auslöser ist Release-frei (`strings`-Nachweis). `xcrun simctl push` ist im Simulator nicht erfüllbar (Messbefund 1401). Das Wecken durch iOS (echte stille Mitteilung) wird im Gerätetest E1 belegt und ist **offene Grenze** dieses Issues (A8-T29, A8-T31, A8-T32).
- **AC-6:** (Registrieren und Entfernen belegt) Given der lokale Dienst und ein eigener Simulator (nicht Hennings Abnahme-Simulator) / When angemeldet und wieder abgemeldet wird / Then ist nach dem Anmelden genau eine Gerätezeile beim Dienst, nach dem Abmelden keine (A8-T30).
- **AC-7:** (Hintergrund-Erlaubnis) Given die gebaute Info.plist des App-Ziels / When mit `plutil` gelesen / Then ist `UIBackgroundModes` eine echte Liste mit `remote-notification` (`fetch` nur bei nachgewiesener Nutzung), der ungültige `INFOPLIST_KEY_UIBackgroundModes` ist aus `project.yml` und `project.pbxproj` entfernt, die Änderung steht in einem eigenen Commit, und die Nebenwirkung (CloudKit-Mitteilungen wecken im Hintergrund) ist genannt (A8-T27).
- **AC-8:** (Umgebung) Given Debug und Release / When die Info.plist gelesen wird / Then trägt `RSApsEnvironment` `sandbox` (Debug) bzw. `production` (Release); nur der Text „production“ ist production; `testflight.yml` ist unberührt (A8-T13, A8-T28; galt für diesen Schritt, der einmalige Wächter dazu ist mit #358 entfallen).
- **AC-9:** (Herkunft) Given Zeile 1 der neuen App-Dateien `DeviceRegistration.swift` und `PushWakeUp.swift` / When gelesen / Then nennt sie `henemm/loose-ends`, `df675ef` und die Anpassung (Schlüssel `restock`, `RSApsEnvironment`, `TranscriptTrigger.wake()`); Zeile 1 der geänderten Dateien nennt #295 (Strukturtest).
- **AC-10:** (Protokoll) Given jede Protokollzeile in `DeviceRegistration.swift` und `PushWakeUp.swift` / When der Quelltext geprüft wird / Then enthält sie nur Fallnamen, Fehlertypen oder Statuscodes als Zahl, nie Token, Hex, Kennung, Adresse, Nutzlast oder Fehlertext (A8-T12).
- **AC-11:** (Umfang) Given der Diff / When mit `git diff --numstat origin/main -- SmartCart/` gezählt wird / Then höchstens 250 Zeilen App-Code (Schätzung 175 bis 200), Funktionen höchstens 50 Zeilen; sonst anhalten und die Zahl nennen.
- **AC-12:** (nichts Sichtbares, nichts Neues bei Apple) Given der Stand nach A8 / When geprüft / Then gibt es keine sichtbare UI-Änderung, keine neuen Texte, keine Änderung an Entitlements, `PrivacyInfo.xcprivacy`, `SmartCartApp.swift`, keine neue Abhängigkeit, keine App-Gruppen- oder `@AppStorage`-Schlüssel, keine Änderung an App-ID oder Fähigkeiten bei Apple, kein neuer Test in vollen CI-Teilen.
- **AC-13:** (Bestand) Given die Bestandssuite und die Dienst-Tests / When sie laufen / Then sind sie grün (`server/scripts/test-local.sh`, `scripts/qa-unit-tests.sh`, Strukturtests); „Executed 0 tests“ gilt nicht als Grün.

## Nicht in diesem Schritt

- Echte Zustellung einer stillen Mitteilung durch Apple und Wecken der App durch iOS (E1, Gerätetest; APNs-Schlüssel beim Dienst).
- Ändern von App-ID, Fähigkeiten oder Entitlements bei Apple.
- Einschalten von `RSClaudeEnabled`, Dienst-Adresse im ausgelieferten Stand, Datenschutz-Folgen der Gerätemeldung (B1/B2).
- Die fünf anderen Auftragsarten (A7, #294).
- Anmeldung und Anzeige in der Oberfläche (A3, #290).
- Sichtbare Mitteilungen (nur `content-available`), Abmelden vom Token (`unregisterForRemoteNotifications()`).

## Alternativen

- **Entfernen über einen eigenen Weg (`DELETE /app/device` oder `POST /app/device/remove`) statt `X-Device` am Abmelden:** verworfen; zweite Anfrage,
  Reihenfolgeproblem vor `clearStore` (Sitzung muss noch gelten), neue Tür im Kreuz-Test. Würde Variante A kippen: ein Gerät, das ohne
  Abmelden entfernt werden soll (etwa „Geräte verwalten“ in der Oberfläche).
- **Gerät beim Abmelden gar nicht entfernen (wie Loose Ends):** verworfen; die Zeile eines abgemeldeten Geräts bliebe bis zu Apples 410
  stehen, und der Dienst weckte weiter. Der Auftrag nennt das Entfernen ausdrücklich.
- **`unregisterForRemoteNotifications()` beim Abmelden:** scheidet aus; schaltet auch die CloudKit-Mitteilungen geteilter Läden ab.
- **Umgebung per `plutil -replace` im TestFlight-Workflow (Loose-Ends-Weg):** verworfen; ändert den Ablauf von `testflight.yml`. Würde kippen,
  wenn Release-Builds außerhalb von TestFlight an die Sandbox gebunden sein müssen.
- **`simctl push` als Nachweis:** nicht erfüllbar (1401); ersetzt durch den DEBUG-Auslöser (PO-Entscheidung 2026-12-08), Gerätenachweis E1.
- **Neuer CI-UI-Test statt Skript:** verworfen; CI-UI-Teile liegen nah am Zeitlimit, und ein UI-Test kann den Weckruf nicht echt auslösen.
- **`PushWakeUp`-Knoten in `SmartCartApp.swift` setzen:** verworfen; `startForApp` kennt Kontozustand, Abholer und Abschrift schon und spart
  eine siebte App-Datei.
- **Modell statt Regeln:** nicht gebraucht; alles ist deterministisch (Schlüssel `restock`, Frist, Hex).

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine (neue); folgt `docs/adr/0001-claude-verbindung.md` und dem Vertrag.
- **Rationale:** A8 übernimmt das Muster aus Loose Ends (`DeviceRegistration`, `PushWakeUp`) und ergänzt das Entfernen beim Abmelden als
  additive Vertragsänderung ohne neue Tür; keine frühere ADR wird gekippt.

## Offene Grenzen

- **Echtes Wecken durch iOS (E1):** Im Simulator ist der Weg nur über den DEBUG-Auslöser belegt; ob iOS eine echte stille Mitteilung zustellt und
  die App im Hintergrund weckt, zeigt erst der Gerätetest E1 (PO-Entscheidung 2026-12-08). iOS darf stille Mitteilungen jederzeit drosseln oder
  auslassen; Start und Vordergrund holen weiter ab.
- **Offline abmelden:** Schlägt die Anfrage an den Dienst fehl, bleibt die Gerätezeile stehen. Sie wird beim nächsten Anmelden desselben
  Geräts ersetzt oder von Apples 410 entfernt; ein Weckruf an eine abgemeldete App holt nichts ab.
- **CloudKit im Hintergrund (Verhaltenswechsel):** Mit der echten `UIBackgroundModes`-Liste wecken CloudKit-Mitteilungen geteilter Läden die App
  erstmals tatsächlich im Hintergrund; erst im Gerätetest E1 belegt.
- **Sechs App-Dateien:** Eine mehr als die allgemeine Grenze von 4 bis 5; die Zeilengrenze (250) ist die des Auftrags, Schätzung 175 bis 200.
- **Release-Build lokal auf dem Gerät** meldet `production`, obwohl Apple ihn ohne Verteilungsprofil über Sandbox bedient; betrifft nur
  Entwickler-Läufe, nicht TestFlight.
- **Widget und Abholen im Hintergrund:** Ein im Hintergrund ausgeführter Auftrag lädt das Widget wie bei der Schnell-Eingabe erst beim
  Wechsel in den Hintergrund neu (aus A6 übernommen).
- Nichts auf Hennings Geräten geprüft; Simulator und Rechner sind frei.

## Definition of Done

- [ ] Build grün (Debug und Release für den Simulator)
- [ ] A8-T1 bis A8-T32 grün (Dienst-Tests, Swift-Tests, Strukturtest, Durchlauf), Bestandssuite grün, `server/scripts/test-local.sh` grün
- [ ] Durchlauf mit Beleg und Bildern hell und dunkel unter `docs/artifacts/feat-295-geraet-weckruf/`, Kommentar an #295 und #279
- [ ] App-Code gezählt (`git diff --numstat origin/main -- SmartCart/`, höchstens 250), Zahl im PR genannt
- [ ] Vertrag und `projektwissen.md` ergänzt; Info.plist per `plutil` belegt; `strings`-Nachweis am Release
- [ ] Offene Grenzen (E1, Offline-Abmelden, CloudKit im Hintergrund) im Issue genannt

## Changelog

- 2026-12-08: Erstfassung (Issue #295, Epic #279 A8) nach `docs/context/feat-295-geraet-weckruf.md`; Nachweis „Testauslöser + Gerät“ nach PO-Entscheidung vom 2026-12-08.
- 2026-12-08: PO-Wort (`override`) nach Adversary-Befund F001/F002: Wo AC-1, „Lösung/Anmelden“ und die Dateitabelle „einmal je Paar (Hex, Umgebung)
  und Prozess“ sagen, gilt **„einmal je Paar (Hex, Umgebung) und Sitzung“**: Das Abmelden löscht die Gerätezeile (AC-2), eine neue Anmeldung im
  selben Prozess meldet deshalb erneut (Test `testA8T14_SameTokenIsSentAgainAfterSignOutAndSignInInTheSameProcess`). Gemerkt wird nur ein Hash der
  Sitzung, nie das Token. Vertrag `docs/vertrag/claude-verbindung.md` gleich nachgezogen. Bekannte Grenze F003: Läuft beim Abmelden und sofortigen
  Wiederanmelden noch eine Gerätemeldung, ergibt die Meldung der neuen Sitzung `busy` und wird erst beim nächsten Anlass (spätestens nächster Start)
  nachgeholt; sehr enges Zeitfenster, bewusst nicht behoben, im Issue genannt.
