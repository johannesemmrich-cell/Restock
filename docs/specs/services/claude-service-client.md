---
entity_id: claude-service-client
type: feature
created: 2026-12-06
updated: 2026-12-06
status: draft
workflow: feat-288-claude-client
tags: [feature, claude-verbindung, service-client, keychain, schalter, issue-288, epic-279]
---

# Claude-Verbindung A1: Dienst-Client und Sitzung im Schlüsselbund (Issue #288)

## Approval

- [ ] Approved

Kein PO-Entwurf nötig: nichts Sichtbares. Quelle aller Festlegungen: `docs/context/feat-288-claude-client.md`
(Abschnitte „Analysis“, „Technical Approach (Festlegungen)“, „Alternativen“, „Auftragsregeln“), Epic #279 Schritt A1.

## Purpose

Die App bekommt einen Zugang zum künftigen Claude-Dienst: einen HTTP-Client hinter einem Protokoll mit unterschiedenen
Fehlerarten, einen Ort für die Sitzung im Schlüsselbund und zwei Schalter in der Info.plist (`RSClaudeEnabled`,
`RSServiceURL`). Ist der Schalter nicht eingeschaltet, entsteht kein Client und fließt kein Netzverkehr zum Dienst. Es
gibt in A1 keine Aufrufer, keine Oberfläche, kein Modellfeld, keinen CloudKit-Schritt und keine neue Berechtigung;
A2 baut Anmeldung und Kontozustand darauf auf, A5/A6 die Wege für Abschrift und Aufträge.

## Source

Vorlage ist `henemm/loose-ends`, Stand `df675ef`. Jede übernommene Datei
trägt in Zeile 1 die Herkunft (Repo, Stand) und ihre Anpassung.

| Vorlage | Übernahme nach | Was übernommen wird |
|---|---|---|
| `LooseEnds/Claude/ServiceClient.swift` (170 Z.) | `SmartCart/Claude/ServiceClient.swift` | `HTTPTransport`, `URLSessionTransport` (ephemeral), `ServiceError`, `send`-Abbildung der Statuscodes, Wege `signIn` (`/auth/apple`), `logout` (`/auth/logout`), `deleteAccount` (`/auth/delete`). Entfallen: `putTranscript`, `claimOrder`, `putResult`, `putDevice`, `Claim` (brauchen Typen aus A4–A8). |
| `LooseEnds/Claude/SessionStore.swift` (63 Z.) | `SmartCart/Claude/SessionStore.swift` | `SessionStoring`, `SessionStoreError` (`injected`, `keychain(OSStatus)`, `corruptData`), `InMemorySessionStore` (Mutex aus `Synchronization`, iOS 18) |
| `LooseEnds/Claude/KeychainSessionStore.swift` (99 Z.) | `SmartCart/Claude/KeychainSessionStore.swift` | `KeychainOperations` (Naht), `SystemKeychain`, `KeychainQuery`, `KeychainSessionStore`; Service-Kennung auf Restock umgestellt (`com.johannesemmrich.Restock.claude.session`) |
| `LooseEnds/Claude/AccountWiring.swift` (~130 Z.) | Fabrik `ClaudeService` in `ServiceClient.swift` | nur das Muster von `isEnabled(info:)` und `serviceURL(info:)`; `UITestTransport`, Debug-Weg (`-LEDebugService`), `forApp` entfallen (A2/A3) |
| `LooseEndsTests/ServiceClientTests.swift`, `KeychainSessionStoreTests.swift` | `RestockTests/…` | Testmuster |

Abweichungen von der Vorlage (jeweils in Zeile 1 der Datei genannt):

1. **Statuscodes:** 5xx einschließlich 503 → `serverError(Int)` (Vorlage: 503 → `unavailable`, übrige 5xx → `rejected`).
   `unavailable` steht nur noch für Transportfehler (kein Netz, Zeitüberschreitung, jeder andere `URLError`).
   `rejected(Int)` nur noch für 4xx außer 401/409/429.
2. **Kein Rückfall-Dienst:** Die Vorlage fällt bei fehlender oder ungültiger URL auf `fallbackURL` (Live-Dienst) zurück.
   Das wird nicht übernommen, sonst gäbe es Netzverkehr trotz fehlender Konfiguration; die Adresse des Dienstes steht
   erst mit B1 fest.
3. **Schlüsselbund-Kennung** Restock statt Loose Ends.

## Vertrag

Der Vertrag liegt auf dem Zweig `claude/280-vertrag-claude-verbindung` (`docs/vertrag/claude-verbindung.md`, PR #301
offen) und wird nur von dort gelesen. Er regelt Abschrift, Aufträge und Ergebnis; sein Abschnitt „Was dieser Vertrag
nicht regelt“ überlässt die HTTP-Wege D1/D3/D6 der Übernahme aus Loose Ends. A1 berührt nichts davon: nur Transport,
Fehlerarten und die Anmelde-Wege aus der Vorlage, keine Formate aus dem Vertrag. Kein Widerspruch zum Vertrag. Der
eigene PR folgt erst nach dem Merge von #301.

## Dependencies

| Entität | Art | Zweck |
|---|---|---|
| `Foundation` (`URLSession`, `URLRequest`) | System | Transport, nur in `URLSessionTransport` |
| `Security` (`SecItem*`) | System | Schlüsselbund, nur in `SystemKeychain` |
| `Synchronization` (`Mutex`) | System, iOS 18 | `InMemorySessionStore` |
| `OpenPricesContributionService.KeychainTokenStore` | bestehend | nur Muster der Service-Kennung; unverändert, nicht verallgemeinert |

## Scope

### Betroffene Dateien

| Datei | Änderung | Beschreibung |
|---|---|---|
| `SmartCart/Claude/ServiceClient.swift` | CREATE | Transport, `ServiceError`, `ServiceClient` mit Auth-Wegen, Fabrik `ClaudeService` (~120 Z.) |
| `SmartCart/Claude/SessionStore.swift` | CREATE | `SessionStoring`, `SessionStoreError`, `InMemorySessionStore` (~55 Z.) |
| `SmartCart/Claude/KeychainSessionStore.swift` | CREATE | Naht, `SystemKeychain`, `KeychainQuery`, `KeychainSessionStore` (~75 Z.) |
| `SmartCart/Generated-Info.plist` | MODIFY | `RSClaudeEnabled` = false; `RSServiceURL` nicht gesetzt |
| `project.yml` | MODIFY | Info-Werte beim App-Ziel spiegeln |
| `Restock.xcodeproj/project.pbxproj` | MODIFY | Gruppe `Claude`; 3 App-Dateien nur in Sources von `Restock`, 3 Testdateien nur in `RestockTests` (von Hand: PBXBuildFile, PBXFileReference, PBXGroup, Sources-Phase) |
| `RestockTests/ServiceClientTests.swift` | CREATE (Test) | Fehlerabbildung, Auth-Wege |
| `RestockTests/KeychainSessionStoreTests.swift` | CREATE (Test) | `FakeKeychain`-Logik, Rundlauf gegen echten Schlüsselbund |
| `RestockTests/ClaudeServiceTests.swift` | CREATE (Test) | Fabrik, Schalter, Quelltextprüfung |
| `scripts/test_claude_folder_targets.py` | CREATE (Test) | Zielzuordnung aus `project.pbxproj` |
| `.github/workflows/ci.yml` | MODIFY | Strukturtest in die Liste „Strukturtests (Python)“ |

### Geschätzter Umfang

- Dateien: 11 (3 App-Dateien, 3 Konfigurationsdateien, 5 Testdateien einschließlich CI-Eintrag); die Testdateien und
  Konfiguration sind Testcode bzw. Verdrahtung, über dem 4–5-Dateien-Limit liegt der Auftrag mit den neuen Dateien eines
  Ordners, was Epic #279 so zuschneidet.
- App-Code: +235 bis 250 Zeilen (Testcode zählt nicht mit). **Über 250: Arbeit unterbrechen und die Zahl nennen.**

## Implementation Details

### Transport und Fehlerarten (`ServiceClient.swift`)

- `HTTPTransport` (`Sendable`, `send(_:) async throws -> (Data, HTTPURLResponse)`); `URLSessionTransport` mit
  `URLSession(configuration: .ephemeral)` (keine Cookies, kein Cache, keine Zugangsdaten) ist die **einzige** Stelle
  mit `URLSession`.
- `ServiceError`: `unauthorized` (401), `unavailable` (Transportfehler), `rejected(Int)` (4xx außer 401/409/429),
  `serverError(Int)` (5xx, auch 503), `invalidResponse`, `tooManyRequests` (429), `refused` (409). Ein abgebrochener
  `URLError` (`.cancelled`) wird zu `CancellationError`. Der Fehler trägt nie Token, Body oder URL.
- `ServiceClient(baseURL:transport:)`: `signIn(identityToken:nonce:code:)` → `POST /auth/apple`, Antwort 200 mit
  `sessionToken`; `logout(sessionToken:)` → `POST /auth/logout` (204); `deleteAccount(sessionToken:)` →
  `POST /auth/delete` (204). Bearer-Kopf `Authorization: Bearer <token>`, Zeitgrenze 15 s,
  `.reloadIgnoringLocalCacheData`. Erzeugen sendet nichts.

### Schalter und Fabrik (`ClaudeService`)

`ClaudeService.client(info:transport:) -> ServiceClient?`:

- `nil`, wenn `RSClaudeEnabled` nicht ein echtes Bool `true` ist (Prüfung `NSNumber` mit `CFBooleanGetTypeID`; fehlend,
  `false`, String `"true"`, Zahl `1` zählen als aus).
- `nil`, wenn `RSServiceURL` fehlt, kein String, keine gültige URL, ohne Schema oder ohne Host/mit leerem Host ist.
- URL-Regel: `https` mit Host; `http` nur zu `localhost`/`127.0.0.1` und nur unter `DEBUG`; sonst `nil`.
- Kein Rückfall auf eine feste Dienstadresse. Bei `nil` wird kein Transport angefasst.

### Schlüsselbund (`SessionStore.swift`, `KeychainSessionStore.swift`)

- Die Sitzung liegt als generisches Passwort im Schlüsselbund (nie in `UserDefaults`): Service
  `com.johannesemmrich.Restock.claude.session`, Konto `session`, `kSecUseDataProtectionKeychain`, Zugriff
  `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, nie synchronisiert.
- `save`: `add`; bei `errSecDuplicateItem` ein `update` nur des Werts (nie vorher löschen); ein Update ohne Treffer ist
  ein Fehler, keine Wiederholung. `load`: `errSecItemNotFound` → `nil`; leere oder keine UTF-8-Daten →
  `corruptData`. `clear`: nicht gefunden ist kein Fehler.
- Jeder andere Status, auch -34018 (fehlende Berechtigung), wird zu `SessionStoreError.keychain(status)` und ist nie
  „abgemeldet“.
- `InMemorySessionStore` bleibt im App-Code (Mutex, Fehler einspielbar mit `failNext`), weil UI-Tests ab A2 ihn brauchen.

### Info.plist

`RSClaudeEnabled` = `false` (Bool) und kein `RSServiceURL` in `SmartCart/Generated-Info.plist` und gespiegelt in
`project.yml` beim App-Ziel `Restock`. Widget und Teilen-Erweiterung bekommen die Schlüssel nicht.

### Zielzuordnung

Der Ordner `SmartCart/Claude/` steht nur in den Sources von `Restock`; die Teilen-Erweiterung und das Widget
kompilieren ihn nicht (die Dienstadresse und der Netzzugang gehören nicht in Erweiterungen). Der Python-Strukturtest
liest `project.pbxproj`, weil das Bündel die Zielzugehörigkeit nicht kennt.

## Test Plan

### Automatisierte Tests (TDD RED)

`RestockTests/ServiceClientTests.swift` (Fake-Transport):

- [ ] T1: GIVEN Fake wirft `URLError(.notConnectedToInternet)` bzw. `.timedOut` WHEN `signIn` THEN `unavailable`; bei `.cancelled` THEN `CancellationError`.
- [ ] T2: GIVEN Antwort 401 WHEN Aufruf THEN `unauthorized`; 409 → `refused`; 429 → `tooManyRequests`.
- [ ] T3: GIVEN 400, 403, 404, 422 WHEN Aufruf THEN `rejected(<Code>)`.
- [ ] T4: GIVEN 500, 502, 503 WHEN Aufruf THEN `serverError(<Code>)`, nie `unavailable`.
- [ ] T5: GIVEN `signIn` WHEN Request geprüft THEN `POST`, Pfad `auth/apple`, JSON mit genau `identityToken`, `nonce`, `code`; Antwort ohne/leeren `sessionToken` oder kein JSON → `invalidResponse`.
- [ ] T6: GIVEN `logout` bzw. `deleteAccount` WHEN Request geprüft THEN `POST`, Pfade `auth/logout` bzw. `auth/delete`, `Authorization: Bearer <token>`, Erfolg nur bei 204.

`RestockTests/KeychainSessionStoreTests.swift`:

- [ ] T7: GIVEN `FakeKeychain` WHEN Speichern, Lesen THEN gleicher Token; Überschreiben löst `add` → Duplikat → `update` aus, kein `delete`, ein Eintrag; Löschen → `load` = `nil`; `clear` ohne Eintrag wirft nicht.
- [ ] T8: GIVEN Fake liefert -34018 bei `load`/`save`/`clear` WHEN Aufruf THEN `SessionStoreError.keychain(-34018)` und nicht `nil`.
- [ ] T9: GIVEN leere oder Nicht-UTF-8-Daten WHEN `load` THEN `corruptData`.
- [ ] T10: GIVEN echter Schlüsselbund mit eigener Test-Service-Kennung WHEN Speichern, Lesen, Überschreiben, Löschen THEN Rundlauf stimmt und der Eintrag ist danach weg (Aufräumen auch im Fehlerfall); bei -34018 überspringt sich der Test mit sichtbarer Meldung (`XCTSkip`), bei jedem anderen Fehler scheitert er.

`RestockTests/ClaudeServiceTests.swift` (zählender Transport):

- [ ] T11: GIVEN Info mit `RSClaudeEnabled` fehlend, `false`, `"true"`, `1` WHEN `client(info:transport:)` THEN `nil`, Transport 0 Aufrufe.
- [ ] T12: GIVEN Schalter echt `true` aber `RSServiceURL` fehlend, ungültig, `http://fremd.example`, leerer Host WHEN Fabrik THEN `nil`, 0 Aufrufe; `https://host` → Client, Erzeugen ruft nichts auf; `http://localhost`/`127.0.0.1` nur unter DEBUG.
- [ ] T13: GIVEN `Bundle.main.infoDictionary` WHEN gelesen THEN `RSClaudeEnabled` ist Bool `false`, `RSServiceURL` fehlt.
- [ ] T14: GIVEN Quelltext von `SmartCart/` WHEN durchsucht THEN `URLSession` kommt nur in `URLSessionTransport` (`ServiceClient.swift`) in `SmartCart/Claude/` vor, und keine feste Dienstadresse (kein `https://`-Literal einer Dienst-URL) steht in `SmartCart/Claude/`.

`scripts/test_claude_folder_targets.py`:

- [ ] T15: GIVEN `project.pbxproj` WHEN geparst THEN die drei Claude-Dateien stehen in den Sources von `Restock` und in keinem von `SmartCartWidgets`, `RestockShareExtension`, `RestockTests`, `RestockUITests`; die drei Testdateien nur in `RestockTests`; der Test ist in der CI-Liste „Strukturtests (Python)“ in `.github/workflows/ci.yml` aufgeführt.

## Acceptance Criteria

- **AC-1:** GIVEN der Client hängt an `HTTPTransport` WHEN Tests laufen THEN ersetzt ein Fake den Transport; `URLSessionTransport` ist ephemeral und die einzige Stelle mit `URLSession`. Fehlerarten: Transportfehler (kein Netz, Zeitüberschreitung) → `unavailable`; 401 → `unauthorized`; 4xx außer 401/409/429 → `rejected(Int)`; 409 → `refused`; 429 → `tooManyRequests`; 5xx einschließlich 503 → `serverError(Int)` (T1–T4).
- **AC-2:** GIVEN die Sitzung WHEN gespeichert THEN liegt sie nur im Schlüsselbund (Service `com.johannesemmrich.Restock.claude.session`), nie in `UserDefaults`; Speichern, Lesen, Überschreiben (= Update ohne vorheriges Löschen), Löschen und -34018 ≠ „abgemeldet“ sind über `FakeKeychain` belegt (T7–T9).
- **AC-3:** GIVEN der Rundlauf gegen den echten Schlüsselbund mit eigener Test-Service-Kennung WHEN er läuft THEN stimmt Speichern/Lesen/Überschreiben/Löschen und er räumt auf; er überspringt sich nur bei -34018, mit sichtbarer Meldung (T10).
- **AC-4:** GIVEN `RSClaudeEnabled` ist nicht ein echtes Bool `true` (fehlend, `false`, `"true"`, `1`) oder `RSServiceURL` fehlt, ist ungültig, ist `http` zu fremdem Host oder hat leeren Host WHEN `ClaudeService.client(info:transport:)` aufgerufen wird THEN ist das Ergebnis `nil` und ein zählender Transport hat 0 Aufrufe (T11, T12).
- **AC-5:** GIVEN der Info-Wert im Bündel WHEN gelesen THEN ist `RSClaudeEnabled` Bool `false` und `RSServiceURL` nicht gesetzt, in `SmartCart/Generated-Info.plist` und gespiegelt in `project.yml` (T13).
- **AC-6:** GIVEN der Quelltext WHEN geprüft THEN steht `URLSession` nur in `URLSessionTransport`, und es gibt keinen Rückfall auf eine feste Dienstadresse (T14).
- **AC-7:** GIVEN die URL-Regel WHEN sie angewendet wird THEN gilt `https` mit Host; `http` nur zu `localhost`/`127.0.0.1` und nur unter `DEBUG` (T12).
- **AC-8:** GIVEN `signIn`, `logout`, `deleteAccount` WHEN per Fake-Transport geprüft THEN gehen sie als `POST` an `auth/apple` (JSON mit genau `identityToken`, `nonce`, `code`; Antwort `sessionToken`), `auth/logout` und `auth/delete` (beide mit Bearer-Kopf, Erfolg 204) (T5, T6).
- **AC-9:** GIVEN `scripts/test_claude_folder_targets.py` WHEN er `project.pbxproj` liest THEN stehen die Claude-Dateien nur in den Sources von `Restock`, die Tests nur in `RestockTests`, nie in `SmartCartWidgets`, `RestockShareExtension` oder `RestockUITests`; der Test steht in der CI-Liste „Strukturtests (Python)“ (T15).
- **AC-10:** GIVEN jede übernommene Datei WHEN Zeile 1 gelesen wird THEN nennt sie Herkunft (henemm/loose-ends, Stand df675ef) und Anpassung; `ServiceClient.swift` nennt zusätzlich die Abweichung bei 5xx/503 und den fehlenden Rückfall-Dienst.
- **AC-11:** GIVEN der Umfang WHEN gezählt wird THEN umfasst der App-Code höchstens 250 Zeilen (Testcode zählt nicht); wird die Grenze überschritten, wird die Arbeit unterbrochen und die Zahl genannt.
- **AC-12:** GIVEN der Stand nach A1 WHEN die App läuft THEN gibt es keine Aufrufer, keine Oberfläche, kein Modellfeld, keinen CloudKit-Schema-Schritt und keine neue Berechtigung oder Entitlement-Änderung; die Bestandssuite bleibt grün, der Release-Build für den Simulator baut.
- **AC-13:** GIVEN der Vertrag (Zweig `claude/280-vertrag-claude-verbindung`, Abschnitt „Was dieser Vertrag nicht regelt“) WHEN A1 umgesetzt ist THEN ist keine Festlegung des Vertrags berührt; es sind keine Formate für Abschrift, Auftrag oder Ergebnis angelegt.

## Alternativen

- **Vorhandenen `KeychainTokenStore` (Open Prices) verallgemeinern:** spart etwa 60 Zeilen, koppelt aber den in 1.0 ausgeblendeten Open-Prices-Code an die Claude-Verbindung und verliert die Fehlerunterscheidung (-34018 ≠ „abgemeldet“). Verworfen.
- **Schalter als Build-Einstellung (`#if CLAUDE`) statt Info-Wert:** hielte den Code ganz aus dem Release-Binary, aber der Epic sieht einen Info-Schalter vor und A3 braucht die Laufzeitprüfung im Entwicklermodus. Verworfen.
- **Auth-Wege erst in A2:** spart etwa 45 Zeilen, aber ein Client ohne Wege ist wertlos und weicht vom Zuschnitt des Epics ab. Verworfen.
- **Swift- statt Python-Strukturtest für die Zielzuordnung:** das Bündel kennt die Zielzugehörigkeit nicht, nur `project.pbxproj` tut es. Verworfen.
- **Rückfall auf feste Dienstadresse wie in der Vorlage:** würde Netzverkehr trotz fehlender Konfiguration erzeugen. Verworfen.

Keine frühere ADR wird gekippt.

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine
- **Rationale:** Neuer Dienstzugang folgt den vorhandenen Nähten (`PurchaseStore`, `CommunityPriceDatabase`) und der Entscheidung aus Epic #279 und dem Vertrag; die Abweichungen von der Vorlage (503 als `serverError`, kein Rückfall-Dienst) sind hier festgehalten und kippen keine ADR.

## Offene Grenzen

- CI signiert ad hoc ohne Team: der Rundlauf gegen den echten Schlüsselbund liefert dort vermutlich -34018 und überspringt sich (T10); lokal mit Team-Signatur nachzuweisen (Memory „CODE_SIGNING_ALLOWED=NO bricht die App-Gruppe“).
- Kein echter Dienst: die Adresse steht erst mit B1; der Dienst wird nie angesprochen, alles gegen Fake-Transport.
- Abschrift-, Auftrags- und Geräte-Wege fehlen bewusst (A4–A8).
- Der eigene PR erst nach dem Merge von #301.
- Nichts auf Hennings Geräten geprüft; Simulator und Rechner sind frei.
- Nebenfund, nicht Teil dieses Tickets: `scripts/test_ci_release_build.py` und `scripts/test_promo_removed.py` stehen nicht in der CI-Liste „Strukturtests (Python)“.
- Schwere Läufe nur mit den Sperren `/tmp/heavy-build.lock` und `/tmp/loose-ends-testlauf.lock` per `mkdir`.

## Definition of Done

- [ ] App-Build für den Simulator grün (Debug und Release, `xcodebuild … build`)
- [ ] Tests T1–T14 grün; T10 (echter Schlüsselbund) lokal mit Team-Signatur grün, in der CI höchstens mit sichtbarer -34018-Meldung übersprungen
- [ ] Strukturtest `scripts/test_claude_folder_targets.py` (T15, Zielzuordnung) grün und in der CI-Liste „Strukturtests (Python)“
- [ ] Volle Unit-Suite ohne neue Fehlschläge; CI grün
- [ ] App-Code in `SmartCart/Claude/` ≤ 250 Zeilen (gezählt und im PR genannt)
- [ ] Zeile 1 jeder übernommenen Datei nennt Herkunft und Anpassung
- [ ] Vertrag (#301) gemergt, bevor der eigene PR eröffnet wird
- [ ] CLAUDE.md um einen Absatz zur Claude-Verbindung A1 ergänzt; Issue #288 kommentiert

## Changelog

- 2026-12-06: Initiale Spec erstellt (Issue #288, Epic #279 A1).
- 2026-12-06: Definition of Done ergänzt, lokaler Vorlagenpfad entfernt; Vertrag (Zweig `claude/280-vertrag-claude-verbindung`, Abschnitt „Was dieser Vertrag nicht regelt“) gelesen: regelt Anmeldung nicht (eigene Specs D2/D4), kein Widerspruch.
