# Kontext: #295 (Epic #279, A8) Gerät registrieren und auf den Weckruf reagieren

## Auftrag
Nach dem Anmelden meldet die App ihr APNs-Gerätetoken beim Dienst an (`POST /app/device`), nach dem Abmelden ist es
dort entfernt. Eine stille Mitteilung des Dienstes (`{"aps":{"content-available":1},"restock":{"v":1}}`) löst Abholen
und Ausführen aus, ohne dass die App geöffnet wird. CloudKit-Mitteilungen geteilter Läden laufen unverändert.
PO-Vorgaben (2026-12-07): nicht hinter dem Entwicklermodus, Entscheidungen aus Loose Ends übernehmen, nichts neu
erfinden; nichts an App-ID oder Fähigkeiten bei Apple ohne Hennings Wort; ≤ 250 Zeilen App-Code.

## Vorlage (henemm/loose-ends @ df675ef)
- `LooseEnds/Claude/DeviceIdentity.swift`: in Restock schon vorhanden (`DeviceIdentity` in `OrderPuller.swift`, #293).
- `LooseEnds/Claude/DeviceRegistration.swift`: `PushEnvironment` (Info-Schlüssel `LEApsEnvironment`, nur „production“
  ist production), `DeviceRegistration.register(token:)` einmal je (Hex, Umgebung) und Prozess, nur über
  `AccountState.withSession`, Fehler nur als Fallname im Protokoll.
- `LooseEnds/Claude/PushWakeUp.swift`: Knoten `PushWakeUp.current`, `isWake` (Schlüssel `looseends`), `handle(isWake:)`
  mit Frist 20 s (erstes Ende gewinnt, `FinishOnce`), `.newData`/`.noData`, nie `.failed`; `observeSignIn()` fordert bei
  jedem Übergang nach `signedIn` ein Gerätetoken an.
- `LooseEnds/Notifications/IOSAppDelegate.swift`: reicht Token und Mitteilung nur durch.
- Loose Ends entfernt das Gerät beim Abmelden **nicht** (Dienst `logout` beendet nur die Sitzung).

## Restock heute
- `SmartCart/AppDelegate.swift`: `registerForRemoteNotifications()` bei jedem Start (für geteilte Läden),
  `didRegister…` druckt nur die Tokenlänge, `didReceiveRemoteNotification(fetchCompletionHandler:)` behandelt nur
  `CKQueryNotification` → `SyncCoordinator.shared.pullStore`, sonst `.noData`.
- `SmartCart/Claude/`: `AccountState` (Status, `withSession`, `signOut` löscht zuerst lokal, dann `client.logout`),
  `ServiceClient` (`logout`, `claimOrder`, `putResult` mit `X-Device`), `OrderPuller` (eigene Sperre, „weil der Weckruf
  (A8) allein abholt“), `TranscriptTrigger` (ohne `wake`, `startForApp` hält die eine Instanz), `AccountWiring`
  (Debug-Weg über `-claudeDebugServiceForUITests`/`-claudeDebugSessionForUITests`, Sitzung im Speicher).
- Entitlements: `aps-environment` = development; `UIBackgroundModes` = `fetch remote-notification` (project.yml).
  Keine Änderung an Fähigkeiten nötig.
- Dienst: `server/src/app-device.ts`, `devices.ts` (Zeile je Konto und Gerät, Token zieht um), `auth.ts logout` nur
  `endSession`; Vertrag Abschnitt „Weckruf (D7, #287)“ kennt keinen Weg zum Entfernen eines Geräts.

## Ähnliche Lösungen / Muster
- Durchläufe gegen `server/scripts/dev-up.sh`: `scripts/run-claude-settings-walkthrough.sh` (#290),
  `AccountLiveServiceTests` (Zustandsdatei, Gate per Umgebungsvariable, in CI übersprungen), A6-T44 in
  `docs/specs/services/claude-auftraege-abholen.md`.

## Risiken
- **Entfernen nach dem Abmelden** braucht eine Ergänzung beim Dienst (Vertrag zuerst), weil es weder in Loose Ends noch
  im Vertrag einen Weg gibt. `unregisterForRemoteNotifications()` scheidet aus: es schaltet auch die CloudKit-Mitteilungen
  geteilter Läden ab.
- Zweiter Zweig im AppDelegate darf den CloudKit-Zweig nicht verändern (Test für beide Zweige).
- Simulator: Gerätetoken nur mit Netz zu Apple; Weckruf per `simctl push` an eine Hintergrund-App muss belegt werden.
- Umgebung sandbox/production: Restock hat keinen Info-Schlüssel; TestFlight-Ablauf sollte unberührt bleiben.
- CI-UI-Teile nah am Zeitlimit: kein neuer langer UI-Test in vollen Teilen.

## Vorgaben des Auftrags (Leitstand #279, 2026-12-08, vollständig)

- Übernommene Dateien nennen in der ersten Zeile Herkunft (henemm/loose-ends @ df675ef) und Anpassung. Vorlage lesen mit `git -C /Users/hem/Developer/loose-ends show df675ef:<pfad>`.
- Fertig heißt: Registrieren nach dem Anmelden UND Entfernen nach dem Abmelden am lokalen Dienst belegt; ein per `simctl push` ausgelöster Weckruf holt im Simulator einen Auftrag ab und führt ihn aus, ohne dass die App geöffnet wird (Bilder hell und dunkel); CloudKit-Mitteilungen geteilter Läden nachweislich unverändert (Test für beide Zweige).
- Pflicht-Durchlauf im Simulator gegen `server/scripts/dev-up.sh` (Testmodus ohne Apple-Anmeldung). Den Simulator mit Hennings Apple-Anmeldung (Abnahme #296) nicht anfassen, eigenen Simulator nutzen.
- Höchstens 250 Zeilen App-Code; bei mehr die Arbeit unterbrechen und die Zahl melden.
- Je Mac ein schwerer Lauf: Sperren `/tmp/heavy-build.lock` und `/tmp/loose-ends-testlauf.lock` per mkdir, belegt = warten.
- Neue lange UI-Testklassen nicht in einen vollen CI-Teil (es gibt Teil E).
- Vor jedem Neustart einer CI-Prüfung das Protokoll jedes roten Teils lesen; übernehmen nur bei vollständig grünem letzten Stand.
- Nichts auf Hennings Geräten. Git, PR, CI, Merge selbst. Keine technischen Rückfragen an den PO. Eine Sitzung bis zum Ende.
- Am Ende Issue #295 schließen und eigenen Arbeitsbereich schließen; Vorgängerin `herdr workspace close w2R`.

## Befund aus Phase 1 (für /20-analyse)

- Entfernen beim Abmelden: Loose Ends und Vertrag kennen es nicht. Vorschlag Tech Lead: additive Vertragsergänzung, `POST /auth/logout` mit optionalem `X-Device` löscht zusätzlich die Gerätezeile (Konto der Sitzung, Gerät); die App sendet `X-Device` beim Abmelden. Alternative: eigener Weg `DELETE`/`POST /app/device/remove`. `unregisterForRemoteNotifications()` scheidet aus.
- Umgebung: Info-Schlüssel nach Loose-Ends-Muster (`RSApsEnvironment`), Wert per Build-Konfiguration (Debug sandbox, Release production), TestFlight-Ablauf bleibt unberührt.
- Weckruf: `TranscriptTrigger` braucht ein abwartbares `wake()` (Senden + Abholen; das Speichern des Ausführers stößt über `again` eine weitere Sendung an).

## Analysis

Typ: Feature (Epic #279, A8). Keine sichtbare Oberflächenänderung, daher keine Entwurfsvorschau.

### Messungen dieser Sitzung (2026-12-08, Simulator Restock-Validate-272, iOS 27.2, Sperre per mkdir)
- `xcrun simctl push` mit nur `content-available` (Weckruf-Form und CloudKit-Form), App vorn und hinten:
  `UNErrorDomain 1401 „Notification has no user visible content“`, Ausgang 121. Deckt sich mit Loose Ends
  (`docs/artifacts/feat-795-s5c2a-weckruf-delegates/simulator-push.md` @ df675ef: auch alert+content-available ruft
  `didReceiveRemoteNotification` im Simulator nie auf) und Forum 663276, 826180, 725200. **AC „simctl push“ ist im
  Simulator nicht erfüllbar.**
- Der Simulator erhält ein echtes APNs-Token (80 Byte = 160 Hex, im Vertragsbereich 64–200): Registrierung ist im
  Simulator gegen `dev-up.sh` belegbar.
- **Vorbestehender Fehler:** `INFOPLIST_KEY_UIBackgroundModes = "fetch remote-notification"` (project.yml Z. 31,
  pbxproj Z. 1671/1762) ist kein von Xcode erzeugter Info-Schlüssel; die gebaute Info.plist hat kein
  `UIBackgroundModes`, Laufzeitwarnung „you still need to add remote-notification to UIBackgroundModes“. Folge: stille
  Mitteilungen (auch CloudKit geteilter Läden) wecken die App auf dem Gerät im Hintergrund nicht.

### Entscheidungen (Tech Lead)
- **Entfernen beim Abmelden: Variante A.** `POST /auth/logout` liest optional `X-Device`; bei gültiger Sitzung löscht der
  Dienst die Zeile (Konto der Sitzung, Gerät) vor `endSession`. Ungültiges/fremdes `X-Device`, unbekannte Sitzung: weiter
  204, nichts gelöscht (Kreuz-Test bleibt). App: `ServiceClient.logout(sessionToken:device:)`, `signOut` liest
  `DeviceIdentity` mit `try?` (Reihenfolge lokal zuerst bleibt). Offline: Zeile bleibt, wird beim nächsten Anmelden
  ersetzt bzw. per Apple-410 entfernt; ein Weckruf an eine abgemeldete App holt nichts. Vertrag additiv zuerst.
  Alternative B (eigener Weg `DELETE /app/device`) verworfen: zweite Anfrage, Reihenfolgeproblem vor `clearStore`, neue
  Tür im Kreuz-Test.
- **Hintergrund-Erlaubnis im selben Issue**, eigener Commit: `UIBackgroundModes` als echte Liste (`remote-notification`;
  `fetch` nur, wenn genutzt) in die Info.plist des App-Ziels, ungültigen `INFOPLIST_KEY_` entfernen. Nebenwirkung:
  CloudKit-Mitteilungen geteilter Läden wecken die App auf dem Gerät nun wirklich im Hintergrund (`pullStore` läuft dort).
- **Umgebung:** Info-Schlüssel `RSApsEnvironment` aus Build-Setting (Debug sandbox, Release production); nur
  „production“ ist production (wie Loose Ends `PushEnvironment`). Kein Eingriff in `testflight.yml` nötig; Alternative
  Loose-Ends-Weg (`plutil -replace` im TestFlight-Workflow) verworfen, weil er den Ablauf ändert.
- **Übernahme:** `DeviceRegistration.swift`, `PushWakeUp.swift` aus Loose Ends (Kopfzeile Herkunft + Anpassung:
  Schlüssel `restock`, `RSApsEnvironment`, `TranscriptTrigger.wake()`), AppDelegate reicht nur durch, CloudKit-Zweig
  unverändert.
- **Nachweis:** Unit-Tests für Durchreiche (Weckruf-Zweig, CloudKit-Zweig, fremde Nutzlast `.noData`, Frist 20 s),
  Registrieren/Entfernen am lokalen Dienst im Simulator. Weckruf-Weg im Simulator nur über einen DEBUG-Auslöser, der
  denselben Handler mit derselben Nutzlast aufruft (Release-frei, `strings`-Nachweis). Wecken durch iOS bleibt Gerätepunkt E1.
  → **PO-Entscheidung nötig**, weil die AC „simctl push“ wörtlich nicht erfüllbar ist.

### Schätzung
App-Code ca. 175–200 Zeilen (DeviceRegistration ~60, PushWakeUp ~80, AppDelegate +12, TranscriptTrigger.wake +15,
ServiceClient/AccountState +10, DEBUG-Auslöser +10); Server ~15 (+ Tests); Konfiguration ~10. Grenze 250 eng, Kommentare
der Vorlage knapp halten.

### Reihenfolge
Vertrag → Server-Tests + Dienst → rote App-Tests → Umsetzung → Info.plist/Umgebung (eigener Commit) → DEBUG-Auslöser →
Simulator-Durchlauf gegen `dev-up.sh` auf Restock-Validate-272 (Bilder hell/dunkel).

### Risiken
Zeilengrenze eng; Verhaltenswechsel CloudKit-Hintergrund (neu, Gerät erst E1); CI-Teile voll (Durchlauf als Skript,
kein CI-UI-Test).

### PO-Entscheidung (2026-12-08)
Nachweis „Testauslöser + Gerät“: Im Simulator startet ein nur in DEBUG übersetzter Auslöser denselben Weckruf-Handler mit
derselben Nutzlast (Abholen und Ausführen am lokalen Dienst, Bilder hell/dunkel); das Wecken durch iOS (echte stille
Mitteilung) wird im Gerätetest E1 belegt und ist offene Grenze dieses Issues. Die AC „simctl push“ wird so geschärft,
nicht gestrichen.
