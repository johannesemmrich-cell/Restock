---
entity_id: claude-abmelden-nachholen
type: bugfix
created: 2026-12-14
updated: 2026-12-14
status: draft
version: "1.0"
workflow: fix-353-abmelden-offline
tags: [bugfix, claude-verbindung, abmelden, schluesselbund, issue-353, epic-279]
---

# Claude-Verbindung: Abmelden beim Dienst auch offline nachholen (Issue #353)

## Approval

- [ ] Approved

Nichts Sichtbares ändert sich (kein Screen, keine Zeile, kein Text), deshalb keine Entwurfsvorschau und keine neue UI-Testklasse.
Analyse mit Entscheidung des Tech Leads für Variante A: `docs/context/fix-353-abmelden-offline.md`. Die Vorlage `docs/specs/_template.md`
liegt in diesem Stand nicht vor; Aufbau nach den Pflichtfeldern des Spec-Writers und nach der Schwesterspec
`docs/specs/services/claude-kontowechsel-restzustand.md`.

## GitHub Issue

- **Issue:** #353 (Epic #279), Art: Bugfix, Befund F001 aus der Gegenprüfung von #298.

## Purpose

Der Datenschutztext verspricht, dass „Abmelden“ das Gerätetoken dieses Geräts löscht. Scheitert der einzige Logout-Request (offline, 5xx,
429, Abbruch), ist das Sitzungstoken danach vergessen, und die Gerätezeile (APNs-Token) bleibt unbegrenzt beim Dienst. Diese Spec hält das
Abmelden lokal fest und holt den Request nach, bis der Dienst ihn beantwortet hat; der Rechtstext wird damit erst wahr.

## Source

- **File:** `SmartCart/Claude/AccountState.swift` · **Identifier:** `signOut()`, `completeSignIn(identityToken:code:)`, `init`
- **File:** `SmartCart/Claude/PendingLogout.swift` (neu) · **Identifier:** `struct PendingLogouts`

Ursache (verifiziert am Code):

1. `AccountState.signOut()` leert die Ablage vor dem Request, sendet genau einmal `POST /auth/logout` und protokolliert jeden Fehler nur;
   das Token wird nirgends für ein Nachholen gehalten.
2. `try? device()` liefert bei unlesbarer Installationskennung `nil`; `ServiceClient.bearer` setzt dann kein `X-Device`, und der Dienst
   (`server/src/auth.ts`, `logout`) überspringt `dropDevice`. Die Sitzung endet, die Gerätezeile bleibt.

Die Gerätezeile bleibt nicht „bis 90 Tage“, sondern unbegrenzt: `SESSION_IDLE_DAYS = 90` betrifft nur die Sitzung, `device_tokens` hat
keinen Zeit-Aufräumjob.

## Dependencies

| Entität | Art | Zweck |
|---|---|---|
| `SessionStoring` (`SessionStore.swift`) | nutzt unverändert | Speicherschnittstelle (`load`, `save`, `clear`) für die Liste |
| `KeychainSessionStore` | nutzt unverändert | echter Speicher mit wählbarem `service`, `ThisDeviceOnly` |
| `InMemorySessionStore` | nutzt unverändert | Speicher im Arbeitsspeicher (Debug-Weg und Tests) |
| `ServiceClient.logout(sessionToken:device:)` | nutzt unverändert | der eine Request, Erfolg nur 204 |
| `ServiceError` | nutzt | Einteilung der Fehler in endgültig und behalten |
| `DeviceIdentity.current()` | nutzt | Kennung für `X-Device`, beim Nachholen neu gelesen |
| `ClaudeService.account` (`AccountWiring.swift`) | geändert | reicht den Speicher für offene Abmeldungen durch |
| `SmartCartApp` (`.task`, `.onChange(of: scenePhase)`) | geändert | Auslöser beim Start und bei Rückkehr in den Vordergrund |
| `server/src/auth.ts` `logout`, `server/src/devices.ts` `putDevice` | nutzen unverändert | Dienst antwortet immer 204; Nachholen ist idempotent |
| Vertrag `docs/vertrag/claude-verbindung.md`, ADR `docs/adr/0001-claude-verbindung.md` | beachtet | lokales Abmelden hängt nie von der Antwort des Dienstes ab |

## Lösung

Neuer Typ `PendingLogouts` in `SmartCart/Claude/PendingLogout.swift` (nur App-Ziel) über `SessionStoring`. Echter Speicher:
`KeychainSessionStore(service: "com.johannesemmrich.Restock.claude.pendingLogout")`. Inhalt: eine JSON-Liste von Einträgen
`{token, withDevice, at}`. Die Installationskennung wird nie gespeichert, sondern beim Nachholen neu gelesen.

### Ablauf `signOut()`

1. Eintrag `{token, withDevice: true, at: jetzt}` anhängen, **bevor** die Ablage geleert wird (überlebt einen Prozessabbruch).
2. Ablage leeren, `status = .signedOut` (unverändert, hängt nie von der Antwort ab).
3. Genau ein Versuch `client.logout(sessionToken:device:)` mit `try? device()`.
4. Bei Erfolg oder endgültigem Fehler den Eintrag entfernen, sonst behalten.

Weiter genau ein Request je `signOut()`.

### Endgültig oder behalten

| Ausgang des Requests | Eintrag |
|---|---|
| 204 | entfernt |
| 401 (`unauthorized`), sonstige 4xx (`rejected`), `invalidResponse`, `refused` | entfernt (der Dienst antwortet für jede Sitzung 204; alles andere ist ein Programmfehler, kein Wiederholen) |
| `unavailable` (offline), `serverError` (5xx, auch 503), `tooManyRequests` (429) | bleibt |
| `CancellationError` | bleibt |

Kein Backoff: ein Versuch je Auslöser.

### `flushPendingLogouts()`

- Neue Methode auf `AccountState`; sendet offene Einträge nacheinander (je Eintrag ein Request), liest die Kennung je Eintrag neu
  (`try? device()`, nur wenn `withDevice`), wendet dieselbe Tabelle an.
- Eigene Sperre gegen Doppellauf (alles läuft auf dem Hauptakteur; ein Merker „Lauf aktiv“ verhindert, dass ein zweiter Auslöser
  denselben Eintrag während des Awaits ein zweites Mal sendet). Der Eintrag wird erst nach der Antwort entfernt.
- Auslöser: App-Start (`.task` in `SmartCartApp`, neben `TranscriptTrigger.startForApp`) und Rückkehr in den Vordergrund
  (`scenePhase == .active`), unabhängig vom Anmeldestatus. Ohne Kontozustand (`account == nil`) geschieht nichts.

### Neuanmeldung (`completeSignIn`)

Vor `store.save(token)` werden alle offenen Einträge lokal auf `withDevice = false` gesetzt. So beendet ein spätes Nachholen nur noch die
alte Sitzung und trifft nie die Gerätezeile, die das Gerät nach der neuen Anmeldung für dasselbe Konto registriert (`PushWakeUp` registriert
bei jedem Übergang nach `.signedIn`). Das ist sicher, weil `putDevice` ein APNs-Token jedem anderen Besitzer wegnimmt und
`(Konto, Gerät)` überschreibt: jede erfolgreiche Neuanmeldung mit Registrierung räumt die alte Zeile ohnehin ab.

### Grenzen

- Höchstens 10 Einträge; ein 11. verdrängt den ältesten.
- Ein Eintrag mit `at` älter als 90 Tage (`SESSION_IDLE_DAYS`) wird beim Lesen verworfen, weil die Sitzung beim Dienst dann ohnehin
  abgelaufen ist.
- Ein nicht lesbarer Speicher für offene Abmeldungen blockiert das lokale Abmelden nie (Fehler protokolliert, Abmelden geht weiter).

### Einbindung

- `AccountState.init` erhält `pending: (any SessionStoring)? = nil`; ohne Wert bleibt jeder bestehende Test unverändert.
- `ClaudeService.account` übergibt im echten Weg `KeychainSessionStore(service: …pendingLogout)`, im Debug-Weg einen
  `InMemorySessionStore`. Der Schlüsselbund wird wie beim Sitzungsspeicher nur im echten Weg angefordert (`@autoclosure`).

### Geheimnis

Das offene Sitzungstoken ist ein Geheimnis: nur im Schlüsselbund (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, nie synchronisiert),
nie in `UserDefaults`, nie in einer Protokollzeile, nie in einem Fehlertext. Protokolliert wird nur der Fehlername und die Zahl offener
Einträge.

### Alternativen (verworfen)

- B: nur ein Eintrag: scheitert bei zweimal Abmelden offline nacheinander.
- C: Text auf „versucht zu löschen“ ändern: Rechtstext und PO-Freigabe nötig, behebt nichts; bleibt Rückfall, falls A die Grenzen sprengt.
- D: Abmelden blockiert, bis der Dienst bestätigt: bricht ADR 0001 und die Tests T10, A8T25/26; offline kein Abmelden.

### Ausgegliedert (nicht Teil dieses Issues)

- #388: Abmelden bei unlesbarer Sitzungsablage wird still zurückgenommen.
- #389: Der Dienst räumt Gerätezeilen ohne gültige Sitzung nicht auf (Randfall länger als 90 Tage offline).
- `henemm/loose-ends#1076`: dieselbe Lücke in der Vorlage.
- Abmelden während `.signingIn` oder `.deleting`: kein Leck (kein Token bzw. Kontolöschung räumt ab), kein Handlungsbedarf.

## Scope

### Affected Files

| Datei | Änderung | Beschreibung |
|---|---|---|
| `SmartCart/Claude/PendingLogout.swift` | CREATE | `PendingLogouts`: Liste in einem `SessionStoring`, Grenzen 10 und 90 Tage |
| `SmartCart/Claude/AccountState.swift` | MODIFY | Parameter `pending`, Eintrag in `signOut`, `flushPendingLogouts()`, Umstellen in `completeSignIn` |
| `SmartCart/Claude/AccountWiring.swift` | MODIFY | Speicher durchreichen (Schlüsselbund bzw. Arbeitsspeicher) |
| `SmartCart/SmartCartApp.swift` | MODIFY | Auslöser in `.task` und bei `scenePhase == .active` |
| `Restock.xcodeproj/project.pbxproj` | MODIFY | `PendingLogout.swift` nur im App-Ziel eintragen |
| `RestockTests/PendingLogoutTests.swift` | CREATE | Tests unten (Test-Ziel) |
| `RestockTests/AccountStateTests.swift` | MODIFY | Tests zu `signOut`, Nachholen, Neuanmeldung |
| `scripts/run-claude-abmelden-nachholen-walkthrough.sh` | CREATE | Abnahme-Durchlauf nach dem Muster von `scripts/run-claude-weckruf-walkthrough.sh` |

Nicht geändert: Dienst (`server/`), `ServiceClient.swift`, `KeychainSessionStore.swift`, Rechtstext (`LegalView`), Vertrag, Texte,
Berechtigungen, `Info.plist`, `@Model`, CloudKit-Schema, Gate-Konfiguration.

### Estimated Changes

4 App-Dateien plus Projektdatei (Grenze 5), etwa +130 bis +150 Zeilen App-Code (Grenze 250).

## Side-Effects

- Ein dritter Schlüsselbund-Eintrag (`…claude.pendingLogout`, Konto `session`), nur solange etwas offen ist; er wird beim Leerwerden gelöscht.
- Beim Start und bei jeder Rückkehr in den Vordergrund kann ein Request entstehen, aber nur, wenn ein Eintrag offen ist.
- Datenschutz: keine neue Datenart (dasselbe Sitzungstoken, dasselbe Gerät, derselbe Dienst, derselbe Zweck). Der Rechtstext bleibt
  unverändert und wird erst wahr.
- Keine sichtbare UI-Änderung.

## Test Plan

### Automated Tests (TDD RED)

Unit-Tests mit `InMemorySessionStore` für Sitzung und offene Abmeldungen und mit dem Test-Transport; kein echter Schlüsselbund, keine
App-Gruppe. Die Kennung kommt aus der `device`-Closure des Initialisierers.

- [ ] F353-T1: GIVEN angemeldet WHEN `signOut()` und der Request endet mit 503 oder offline THEN ist der Eintrag mit `withDevice = true` noch da, und `flushPendingLogouts()` sendet ihn mit `X-Device` und räumt danach auf.
- [ ] F353-T2: GIVEN 429, 5xx oder Abbruch beim Versuch WHEN `signOut()` endet THEN bleibt der Eintrag stehen.
- [ ] F353-T3: GIVEN offener Eintrag WHEN das Nachholen mit 401, einem anderen 4xx oder ungültiger Antwort endet THEN ist der Eintrag weg und kein weiterer Request folgt.
- [ ] F353-T4: GIVEN die Kennung ist beim Abmelden nicht lesbar WHEN sie beim Nachholen lesbar ist THEN trägt der Nachhol-Request `X-Device`; ist sie wieder unlesbar, bleibt der Eintrag und ein späterer Auslöser versucht es erneut.
- [ ] F353-T5: GIVEN offener Eintrag WHEN eine Neuanmeldung gelingt und danach nachgeholt wird THEN trägt der Request kein `X-Device`; GIVEN die Anmeldung scheitert THEN bleibt `withDevice` unverändert.
- [ ] F353-T6: GIVEN 10 offene Einträge WHEN ein 11. angehängt wird THEN fällt der älteste weg und 10 bleiben.
- [ ] F353-T7: GIVEN ein Eintrag mit `at` älter als 90 Tage WHEN gelesen oder nachgeholt wird THEN wird er verworfen und nicht gesendet.
- [ ] F353-T8: GIVEN ein Nachholen wartet auf die Antwort WHEN ein zweiter `flushPendingLogouts()` startet THEN entsteht kein zweiter Request für denselben Eintrag.
- [ ] F353-T9: GIVEN `signOut()` WHEN der Transport den Request annimmt THEN steht der Eintrag in diesem Moment bereits im Speicher und die Sitzungsablage ist erst danach leer.
- [ ] F353-T10: GIVEN die bestehenden Tests (`AccountStateTests` T10, A8T25/26, `ClaudeAccountSectionTests`, `AccountWiringTests`, `TranscriptSenderTests` F333S4/F342, `PushWakeUpTests`) WHEN sie unverändert laufen THEN sind sie grün, und `signOut()` sendet weiter genau einen Request.
- [ ] F353-T11: GIVEN beliebige Abläufe WHEN Protokoll und `UserDefaults` geprüft werden THEN enthält keines das Token; der Eintrag liegt nur im Speicher hinter `SessionStoring`.
- [ ] F353-T12: GIVEN `ClaudeService.account` auf dem echten und dem Debug-Weg WHEN Abmelden und Nachholen laufen THEN wird der Schlüsselbund nur im echten Weg angefordert und der Debug-Weg bleibt im Arbeitsspeicher.
- [ ] F353-T13: GIVEN der Speicher für offene Abmeldungen ist nicht lesbar oder nicht schreibbar WHEN `signOut()` läuft THEN wird trotzdem lokal abgemeldet und der Fehler nur mit Namen protokolliert.

### Durchlauf im Simulator (Pflicht, gegen `server/scripts/dev-up.sh`)

- [ ] F353-T14: GIVEN Dienst gestoppt WHEN die App abmeldet, der Dienst wieder gestartet und die App in den Vordergrund gebracht wird THEN ist die Gerätezeile des Geräts beim Dienst gelöscht und der Eintrag weg. Muster: `scripts/run-claude-weckruf-walkthrough.sh`; Protokoll unter `docs/artifacts/fix-353-abmelden-offline/`.

## Acceptance Criteria

- **AC-1:** Given der Nutzer meldet sich ab, während der Dienst nicht erreichbar ist oder mit 503 antwortet / When die App wieder gestartet wird oder in den Vordergrund kommt und der Dienst erreichbar ist / Then wird der Logout nachgeholt und das Gerätetoken beim Dienst gelöscht.
  - Test: F353-T1, F353-T2, F353-T14
- **AC-2:** Given der Dienst antwortet auf den Logout mit 401 oder einem anderen 4xx / When der Versuch endet / Then wird der offene Eintrag entfernt und nie erneut gesendet.
  - Test: F353-T3
- **AC-3:** Given die Installationskennung war beim Abmelden nicht lesbar / When sie beim Nachholen lesbar ist / Then sendet die App den Logout mit `X-Device` und der Dienst löscht die Gerätezeile.
  - Test: F353-T4
- **AC-4:** Given ein offenes Abmelden und danach eine neue Anmeldung desselben Kontos / When das offene Abmelden nachgeholt wird / Then trägt der Request kein `X-Device` und die frisch registrierte Gerätezeile bleibt erhalten.
  - Test: F353-T5
- **AC-5:** Given bereits 10 offene Abmeldungen / When eine weitere dazukommt / Then bleiben höchstens 10 Einträge und der älteste fällt weg.
  - Test: F353-T6
- **AC-6:** Given ein offener Eintrag, der älter als 90 Tage ist / When die App ihn lesen oder nachholen will / Then wird er verworfen und es geht kein Request an den Dienst.
  - Test: F353-T7
- **AC-7:** Given Start und Rückkehr in den Vordergrund lösen das Nachholen fast gleichzeitig aus / When ein Lauf noch auf die Antwort wartet / Then sendet die App je Eintrag genau einen Request und keinen doppelten.
  - Test: F353-T8
- **AC-8:** Given der Nutzer meldet sich ab / When der Request startet / Then steht der Eintrag schon im Schlüsselbund und die Sitzungsablage ist erst danach geleert, sodass ein Prozessabbruch nichts verliert.
  - Test: F353-T9, F353-T13
- **AC-9:** Given ein einzelnes Abmelden in einem bestehenden Test / When `signOut()` läuft / Then entsteht weiterhin genau ein Logout-Request und die bestehenden Tests (T10, A8T25/26, Wiring, TranscriptSender, PushWakeUp) bleiben unverändert grün.
  - Test: F353-T10, F353-T12
- **AC-10:** Given ein offenes Sitzungstoken / When man UserDefaults, App-Gruppe und Protokoll ansieht / Then steht das Token dort nie, sondern nur im Schlüsselbund dieses Geräts.
  - Test: F353-T11
- **AC-11:** Given der Dienst ist gestoppt / When der Abnahme-Durchlauf gegen `server/scripts/dev-up.sh` abmeldet, den Dienst startet und die App in den Vordergrund bringt / Then ist die Gerätezeile weg.
  - Test: F353-T14
- **AC-12:** Given die Änderung ist umgesetzt / When man App, Datenschutztext und Dienst vergleicht / Then ändert sich nichts Sichtbares, kein Rechtstext und kein Dienst-Code, und der Text „löscht das Gerätetoken“ stimmt.
  - Test: F353-T10, F353-T14

## Definition of Done

- Alle Tests F353-T1 bis F353-T13 grün, vorher rot belegt; gesamte Unit-Suite und CI grün.
- Durchlauf F353-T14 auf committetem Stand, Protokoll unter `docs/artifacts/fix-353-abmelden-offline/`.
- App-Code höchstens 5 Dateien und 250 Zeilen; Issue #353 geschlossen, #388 und #389 und `henemm/loose-ends#1076` angelegt und verlinkt.

## Offene Grenzen

- Offline über 90 Tage: Der Eintrag wird verworfen, die Gerätezeile kann bleiben (#389).
- Mehr als 10 Abmeldungen ohne Netz: nur die letzten 10 werden nachgeholt.
- Wird die App nach dem Abmelden gelöscht, geht der Schlüsselbund-Eintrag je nach Systemverhalten verloren; die Gerätezeile bleibt dann (#389).

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine
- **Rationale:** Setzt ADR 0001 um (die Antwort des Dienstes ändert das lokale Abmelden nie) und erfindet kein neues Muster: derselbe
  Speicher (`SessionStoring`, Schlüsselbund mit eigenem `service`) wie für Sitzung und Installationskennung; Dienst und Vertrag
  unverändert.

## Changelog

- 2026-12-14: Erstfassung
