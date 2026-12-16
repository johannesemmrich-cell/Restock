---
entity_id: claude-kontozustand
type: feature
created: 2026-12-06
updated: 2026-12-06
status: draft
workflow: feat-289-apple-anmeldung
tags: [feature, claude-verbindung, kontozustand, apple-anmeldung, nonce, issue-289, epic-279]
---

# Claude-Verbindung A2: Kontozustand und Apple-Anmeldung der App, ohne Oberfläche (Issue #289)

## Approval

- [ ] Approved

Kein PO-Entwurf nötig: nichts Sichtbares (Oberfläche folgt mit A3, #290). Quelle aller Festlegungen:
`docs/context/feat-289-apple-anmeldung.md` (Abschnitte „Analysis“, „Entscheidungen“, „Zuschnitt“, „Offene Grenzen für die
Spec“), Epic #279 Schritt A2, Vorgänger-Spec `docs/specs/services/claude-service-client.md` (A1).

## Purpose

Die App bekommt einen Kontozustand für die Verbindung zum Claude-Dienst: `AccountState` kennt die Zustände angemeldet,
abgemeldet, in Anmeldung, in Löschung, nicht zugelassen und „später erneut“, führt Anmelden, Abmelden und Konto löschen
über den Client und die Sitzungsablage aus A1 und erzeugt den Zufallswert (Nonce) der Apple-Anmeldung. Eine Verdrahtung
baut den Kontozustand nur bei eingeschaltetem Schalter oder unter DEBUG mit zwei Launch-Argumenten, die eine Testsitzung
nur im Speicher herstellen. Es gibt keine Oberfläche, keinen Aufruf von AuthenticationServices und keine neue Fähigkeit
(Entitlement); die Anmelde-Taste und der Fähigkeitsschritt folgen mit A3 (#290) und B2 (#296).

## Source

Vorlage ist `henemm/loose-ends`, Stand `df675ef` (lokal `/Users/hem/Developer/loose-ends`). Jede übernommene Datei trägt in
Zeile 1 die Herkunft (Repo, Stand) und ihre Anpassung.

| Vorlage | Übernahme nach | Was übernommen wird |
|---|---|---|
| `LooseEnds/Claude/Nonce.swift` (34 Z.) | `SmartCart/Claude/Nonce.swift` | `Nonce` (32 Zufallsbytes, base64url ohne Auffüllung, `hashed` = SHA-256 hex), `NonceError`; Logik unverändert |
| `LooseEnds/Claude/AccountState.swift` (171 Z.) | `SmartCart/Claude/AccountState.swift` | Zustände, `beginSignIn`, `completeSignIn`, `cancelSignIn`, `signOut`, `deleteAccount`, `AccountError`; Entfallen: `withSession` (erst A5), `dropSession` bleibt (Löschen braucht es) |
| `LooseEnds/Claude/AccountWiring.swift` (132 Z.) | `SmartCart/Claude/AccountWiring.swift` (`extension ClaudeService`) | Muster des Debug-Wegs (zwei Launch-Argumente, Sitzung nur im Speicher); Entfallen: `fallbackURL`, `isEnabled`/`serviceURL` (in Restock schon in `ClaudeService`), `--ui-testing`, `UITestTransport` |
| `LooseEndsTests/AccountStateTests.swift` (24 Tests) | `RestockTests/AccountStateTests.swift` | Testmuster mit `Wire`-Fake; Swift Testing wird zu XCTest (Restock-Konvention), `withSession`-Tests entfallen |

Abweichungen von der Vorlage (jeweils in Zeile 1 der Datei genannt):

1. **5xx bei der Anmeldung:** In Restock ist 5xx einschließlich 503 `ServiceError.serverError(Int)`, `unavailable` nur
   Transportfehler (A1). `AccountState` bildet beide auf `retryLater` ab. Die Vorlage kennt 503 als `unavailable` und
   übrige 5xx als `rejected` (Abbildung in `LooseEnds/Claude/ServiceClient.swift`, Zeilen 166–167; `AccountState` der
   Vorlage führt `rejected` zu `signedOut`). Folge: HTTP 500 bei der Anmeldung ist hier `retryLater`, in der Vorlage
   `signedOut`.
2. **Kein Rückfall-Dienst:** Ohne Schalter und ohne Debug-Argumente gibt es keinen Kontozustand (`nil`), keine feste
   Dienstadresse.
3. **Launch-Argumente** nach Restock-Muster `-…ForUITests`, nur unter `#if DEBUG`, statt `-LEDebugService`.
4. **Debug-Adresse:** erlaubt ist, was `ClaudeService` heute zulässt (`localhost` und `127.0.0.1`), weil `server/scripts/dev-up.sh`
   auf `127.0.0.1` lauscht; die Vorlage lässt nur `localhost` zu.
5. Protokollkategorie `com.johannesemmrich.Restock` / `account` statt `com.henning.looseends`.

## Vertrag und Gegenseite

Der Vertrag `docs/vertrag/claude-verbindung.md` regelt die Anmeldung nicht (kein Treffer für „auth“); die Reaktion der App
je Antwort legt diese Spec fest. Gegenseite ist D2 (#282, Spec `docs/specs/services/claude-dienst-konto.md` auf dem Zweig
`feat/282-dienst-konto`, PR #309 offen): `POST /auth/apple` 200 mit `sessionToken`, 401 ohne Körper für ungültiges Token
**und** für die Ablehnung durch die Tür, 503 ohne Apple-Konfiguration oder wenn Apple nicht erreichbar ist;
`POST /auth/logout` 204, auch für unbekannte Token, 401 ohne Bearer-Kopf; `POST /auth/delete` 204, ein zweiter Aufruf mit
demselben Token 401; ein 409 kommt dort nicht vor. Die Nonce prüft der Dienst als SHA-256-Hex-Wert des Rohwerts gegen den
Anspruch im Identitäts-Token (`server/src/apple.ts` auf demselben Zweig). Eine wörtliche Apple-Quelle dafür fehlt (Muster:
Firebase-Dokumentation); das ist eine offene Grenze, kein Widerspruch.

Testmodus `server/scripts/dev-up.sh` (Zweig `feat/282-dienst-konto`, Zeilen 66–80): schreibt eine Zustandsdatei (Modus 600)
mit den Zeilen `DATABASE_URL=…`, `PORT=…`, `SERVICE_URL=…`, `SESSION_TOKEN=…` und gibt ihren Pfad als `STATE=<pfad>` aus.

## Dependencies

| Entität | Art | Zweck |
|---|---|---|
| `ServiceClient`, `ServiceError`, `HTTPTransport`, `URLSessionTransport`, `ClaudeService` | A1, `SmartCart/Claude/ServiceClient.swift`, unverändert | Wege `signIn`, `logout`, `deleteAccount`; Schalter `RSClaudeEnabled`, Adresse `RSServiceURL`, URL-Regel |
| `SessionStoring`, `SessionStoreError`, `InMemorySessionStore` | A1, `SessionStore.swift`, unverändert | Ablage des Sitzungs-Tokens; Speicher für die Testsitzung |
| `KeychainSessionStore` | A1, `KeychainSessionStore.swift`, unverändert | Ablage im echten Betrieb |
| `CryptoKit` (`SHA256`), `Security` (`SecRandomCopyBytes`) | System | Nonce |
| `Observation` (`@Observable`), `OSLog` | System | Zustand für A3, Protokoll ohne Geheimnisse |
| Dienst D2 (#282, PR #309) | Gegenseite | nur für den Lauf gegen `server/scripts/dev-up.sh`; die Unit-Tests brauchen ihn nicht |

## Scope

### Betroffene Dateien

| Datei | Änderung | Beschreibung |
|---|---|---|
| `SmartCart/Claude/Nonce.swift` | CREATE | Nonce, ~28 Z. |
| `SmartCart/Claude/AccountState.swift` | CREATE | Kontozustand ohne `withSession`, ~140 Z. |
| `SmartCart/Claude/AccountWiring.swift` | CREATE | `extension ClaudeService`: `debugService(arguments:allowsLocalHTTP:)`, `account(info:arguments:transport:persistentStore:)`, ~42 Z. |
| `SmartCart/SmartCartApp.swift` | MODIFY | hält `AccountState?`, höchstens 10 Z. |
| `Restock.xcodeproj/project.pbxproj` | MODIFY | drei App-Dateien nur in Sources von `Restock`, vier neue Testdateien (`NonceTests`, `AccountStateTests`, `AccountWiringTests`, `AccountLiveServiceTests`) nur in `RestockTests`; die drei Testdateien aus A1 sind bereits eingetragen (von Hand: PBXBuildFile, PBXFileReference, PBXGroup, Sources-Phase) |
| `RestockTests/NonceTests.swift`, `AccountStateTests.swift`, `AccountWiringTests.swift`, `AccountLiveServiceTests.swift` | CREATE (Test) | siehe Test Plan |
| `scripts/test_claude_folder_targets.py` | MODIFY (Test) | Dateilisten ergänzen (T21), dazu die Prüfungen T22–T25 |

### Geschätzter Umfang

- App-Dateien: 4 (Nonce, AccountState, AccountWiring, SmartCartApp). Insgesamt 10 geänderte Dateien: dazu
  `project.pbxproj`, der Strukturtest und vier neue Testdateien. Die Regel „höchstens 4–5 Dateien“ gilt wie die
  Zeilengrenze für App-Code; Projektdatei und Tests sind die unvermeidbare Folge neuer Swift-Dateien.
- App-Code: Schätzung 205–230 Zeilen. Harte Grenze: die drei neuen Dateien zusammen höchstens 240 physische Zeilen
  (Leerzeilen und Kommentare zählen mit), `SmartCartApp.swift` höchstens 10 Zeilen Änderung, zusammen höchstens 250
  (Testcode zählt nicht mit). **Über der Grenze: Arbeit unterbrechen und die Zahl nennen.** Zählen vor dem Anfang der
  Verdrahtung, nicht erst am Ende.

## Implementation Details

### Nonce (`Nonce.swift`)

`Nonce.init() throws`: 32 Bytes aus `SecRandomCopyBytes`, base64url ohne Auffüllung (43 Zeichen); eine fehlschlagende
Zufallsquelle wirft `NonceError.randomUnavailable(OSStatus)`, nie ein schwächerer Wert. `hashed` = SHA-256 des
UTF-8-Rohwerts als Kleinbuchstaben-Hex (64 Zeichen). Apple bekommt `hashed`, der Dienst den Rohwert (`raw`).
`Nonce(raw:)` für Tests.

### Kontozustand (`AccountState.swift`)

`@MainActor @Observable final class AccountState`; `status: Status` (`signedOut`, `signingIn`, `signedIn`, `deleting`,
`notAllowed`, `retryLater`), `lastProblem: Problem?` (`retryLater`, nur nach einem gescheiterten `deleteAccount`).
`init(client: ServiceClient, store: any SessionStoring)` liest die Ablage einmal und sendet nichts: Token vorhanden →
`signedIn`; keines oder Lesefehler → `signedOut`. `signingIn` und `deleting` sind zugleich die Sperre gegen einen zweiten
Aufruf (alles läuft auf dem Hauptakteur). Weder Zustand noch Fehler noch Protokollzeile nennen je ein Token oder eine
Nonce; das Protokoll trägt nur Fehlerart und Statuscode. Die Nonce lebt nur zwischen `beginSignIn` und dem Request von
`completeSignIn`, der sie verbraucht.

### Übergänge

Aufrufe (Zeilen) je Ausgangszustand; „unverändert“ heißt: nichts gesendet, nichts gespeichert. `lastProblem` ist in jedem
Zweig angegeben, der es berührt; wo nichts steht, bleibt es unberührt.

| Aufruf | Bedingung / Antwort | Folgezustand |
|---|---|---|
| `beginSignIn` | aus `signedOut`, `notAllowed`, `retryLater`; liefert SHA-256-Hex, setzt `lastProblem = nil` | `signingIn` |
| `beginSignIn` | aus `signedIn`, `signingIn`, `deleting` (Doppelaufruf) | wirft `AccountError.notPossibleNow`, unverändert |
| `beginSignIn` | Zufallsquelle fällt aus | wirft `NonceError`, unverändert (nicht testbar, siehe offene Grenzen) |
| `completeSignIn` | nicht in `signingIn` oder keine offene Nonce (auch zweiter Aufruf nach dem ersten) | unverändert, nichts gesendet |
| `completeSignIn` | 200 mit `sessionToken`, Ablage speichert | `signedIn` |
| `completeSignIn` | 200, Ablage scheitert (`save` wirft) | `signedOut`, Token verworfen, Protokoll nur Fehlertyp |
| `completeSignIn` | 401 (ungültiges Token oder Ablehnung durch die Tür, nicht unterscheidbar) | `notAllowed` |
| `completeSignIn` | 5xx (`serverError`, auch 503) | `retryLater` (Abweichung von der Vorlage) |
| `completeSignIn` | Transportfehler (`unavailable`) | `retryLater` |
| `completeSignIn` | Abbruch (`CancellationError`) | `signedOut`, `lastProblem` bleibt `nil` |
| `completeSignIn` | 429, 409, 4xx (`rejected`), `invalidResponse`, leeres `sessionToken` | `signedOut`, nichts gespeichert, Protokoll nur Fehlerart |
| `cancelSignIn` | in `signingIn` mit offener Nonce (Request noch nicht gestartet) | `signedOut` |
| `cancelSignIn` | sonst (auch während der Request läuft, die Nonce ist dann verbraucht) | unverändert |
| `signOut` | in `signingIn` oder `deleting` | unverändert |
| `signOut` | kein lesbares Token (aus `signedIn`, `signedOut`, `notAllowed`, `retryLater`) | `signedOut`, nichts gesendet |
| `signOut` | aus `signedIn` mit Token: Ablage zuerst leeren (Fehler nur protokolliert), dann `logout` senden; Antwort 204, 401, 5xx, 429, Transportfehler oder Abbruch ändert nichts | `signedOut` sofort, `lastProblem = nil` |
| `signOut` | aus `signedOut`, `notAllowed`, `retryLater` mit Token in der Ablage (möglich nach gescheitertem Leeren): wie die Zeile davor | `signedOut` sofort, `lastProblem = nil`, ein `logout`-Request |
| `deleteAccount` | nicht `signedIn` | unverändert, nichts gesendet |
| `deleteAccount` | `signedIn`, kein lesbares Token | `signedOut`, nichts gesendet |
| `deleteAccount` | `signedIn` mit Token: sofort, `lastProblem = nil`; während des Requests | `deleting` (Doppelaufrufe wirkungslos) |
| `deleteAccount` | 204 | Ablage leeren (Fehler nur protokolliert), `signedOut`, `lastProblem == nil` |
| `deleteAccount` | 401 | Ablage nur leeren, wenn sie noch dasselbe Token hält (Fehler des Leerens nur protokolliert), dann `signedOut`; hält sie ein neueres, bleibt es `signedIn` und die Ablage unangetastet; in beiden Zweigen `lastProblem == nil` (wie die Vorlage: sie setzt hier nichts) |
| `deleteAccount` | 5xx, Transportfehler, 429, 409, sonstige 4xx, `invalidResponse` | `signedIn`, Token bleibt, `lastProblem = .retryLater` |
| `deleteAccount` | Abbruch (`CancellationError`) | `signedIn`, `lastProblem == nil` |

Seit #347 gehört die Liste „von Claude angelegt“ zu einem Konto: `completeSignIn` übernimmt das Konto nach der Zusage des Dienstes und vor
dem Speichern der Sitzung, `deleteAccount` leert nach 204 Liste und Ledger; Abmelden, 401, Abbruch und Fehler ändern daran nichts. Dafür
nehmen `AccountState` und `account(…)` zusätzlich ein `ledger`. Regeln: `claude-kontowechsel-restzustand.md`.

### Verdrahtung (`AccountWiring.swift`)

`extension ClaudeService` (A1-Typ, kein neuer Typ):

- `static func debugService(arguments: [String], allowsLocalHTTP: Bool = ClaudeService.allowsLocalHTTP) -> (url: URL, token: String)?`:
  liest die Launch-Argumente **`-claudeDebugServiceForUITests <Adresse>`** und **`-claudeDebugSessionForUITests <Token>`**
  (Muster wie `PremiumService.defaultStore(arguments:)`: Wert steht hinter dem Namen). `nil` außerhalb von DEBUG
  (`allowsLocalHTTP == false`). Die Adresse muss genau `http`, Host `localhost` oder `127.0.0.1`, mit Port, ohne Benutzer
  und Passwort, Pfad leer oder `/`, ohne Query und Fragment sein, das Token nicht leer oder nur Leerraum; alles andere
  `nil`.
- `@MainActor static func account(info: [String: Any], arguments: [String], transport: any HTTPTransport = URLSessionTransport(), persistentStore: @autoclosure () -> any SessionStoring = KeychainSessionStore()) -> AccountState?`
  (diese Signatur gilt überall in der Spec):
  1. gültiger Debug-Weg → `AccountState(client: ServiceClient(baseURL: debug.url, transport: transport), store: InMemorySessionStore(token: debug.token))`;
     der Debug-Weg gilt auch ohne `RSClaudeEnabled` und fasst Schlüsselbund und `persistentStore` nie an;
  2. sonst `ClaudeService.client(info:transport:)` (A1); `nil` → `nil`;
  3. sonst `AccountState(client:, store: persistentStore())`.
  Erzeugen sendet nichts. `persistentStore` ist die Naht, mit der ein Test belegt, dass der Debug-Weg nie die echte
  Ablage anlegt.
- Die Launch-Argumente sind nur unter `#if DEBUG` wirksam; im Release-Binary steht keine ihrer Zeichenketten
  (`strings`-Beleg). Als Launch-Argumente landen sie im Argument-Bereich der Benutzereinstellungen; niemand liest diese
  Schlüssel dort, es entsteht kein Zustand. Das Token steht im Prozessaufruf: nur gegen eine Wegwerf-Datenbank
  (`dev-up.sh`) verwenden, nie ein Token des echten Dienstes übergeben.

### Besitzer (`SmartCartApp.swift`)

`@State private var account: AccountState?`, im `init()` mit
`ClaudeService.account(info: Bundle.main.infoDictionary ?? [:], arguments: ProcessInfo.processInfo.arguments)` besetzt
(Akteur-Isolation des `App`-Initialisierers beim Umsetzen prüfen; fehlt `@MainActor`, ist der Aufruf in eine
`MainActor.assumeIsolated`-Stelle zu legen, nicht ein zweiter Besitzer). Ohne Schalter und ohne Debug-Argumente ist der Wert
`nil`; mit Schalter ohne Adresse ebenfalls. Noch **nicht** in der SwiftUI-Umgebung (`.environment`), das ergänzt A3.

### Testsitzung statt Aufräum-Argument

Das Issue verlangt ein DEBUG-Launch-Argument mit Aufräumer im `tearDown()`. Hier geschärft: Die Testsitzung liegt nur im
Speicher (`InMemorySessionStore`), zwei Argumente (Adresse, Token), kein Aufräum-Argument, weil kein Zustand in
Schlüsselbund, App-Gruppe oder `UserDefaults` entsteht, der aufzuräumen wäre; „hinterlässt nichts“ wird durch Test belegt
(AC-8). Verworfen: die Sitzung in den Schlüsselbund säen plus Aufräumer (mehr Code, Reste im Simulator möglich).

### Fähigkeit „Mit Apple anmelden“ (Entitlement) gehört nicht in A2

`com.apple.developer.applesignin` ist ein eingeschränktes Recht, das Profil und die App-ID tragen müssen
(Apple-Foren 760861, 823746). `SmartCart/SmartCart.entitlements` gilt für alle Konfigurationen, CI signiert ad hoc,
`testflight.yml` archiviert (auch im Trockenlauf) mit `-allowProvisioningUpdates` und ändert damit die App-ID bei Apple.
In A2 ruft nichts AuthenticationServices auf, das Recht wäre nutzlos; ein Eintrag nur in Debug ließe Xcode beim nächsten
Gerätebau die App-ID umstellen (Schritt ohne Wort des PO) oder den Bau scheitern, und das Release-Paket der laufenden
Prüfung von 1.0.1 muss unverändert bleiben. Deshalb: Betriebsschritt an B2 (#296) (Fähigkeit an der App-ID einschalten,
Entitlement in alle Konfigurationen, Signatur-Nachweis, nur auf Wort des PO) und Hinweis an A3 (#290) (die Anmelde-Taste
setzt die Fähigkeit voraus). Das Issue erlaubt diese Benennung ausdrücklich. Die Spec führt das als AC-12.

## Test Plan

### Automatisierte Tests (TDD RED)

Alle Swift-Tests XCTest, `@MainActor`; Fake `Wire: HTTPTransport` (Antworten Status, Token, offline, ungültig, Abbruch;
zeichnet Requests auf; Haken vor der ersten Antwort für Doppelaufruf-Tests) und `InMemorySessionStore`, wie in der Vorlage.

`RestockTests/NonceTests.swift`:

- [ ] T1: GIVEN `Nonce()` WHEN erzeugt THEN `raw` hat 43 Zeichen, nur `A–Z a–z 0–9 - _`, kein `=`, `+`, `/`; zwei Nonces sind verschieden.
- [ ] T2: GIVEN `Nonce(raw: "abc")` WHEN `hashed` THEN `ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad` (64 Zeichen Kleinbuchstaben-Hex).

`RestockTests/AccountStateTests.swift`:

- [ ] T3: GIVEN Ablage mit Token bzw. ohne bzw. mit Lesefehler WHEN `init` THEN `signedIn` bzw. `signedOut` bzw. `signedOut`, Wire 0 Requests.
- [ ] T4: GIVEN `signedOut`, `notAllowed`, `retryLater` WHEN `beginSignIn` THEN 64-stelliges Hex und `signingIn`; GIVEN `signedIn`, `signingIn`, `deleting` THEN wirft `notPossibleNow`, Zustand gleich.
- [ ] T5: GIVEN `beginSignIn` WHEN `completeSignIn(identityToken: "id-token", code: "auth-code")` THEN genau ein Request `POST /auth/apple`, JSON mit genau `identityToken`, `nonce`, `code`, die gesendete Nonce hat 43 Zeichen und ihr SHA-256-Hex gleicht dem von `beginSignIn` gelieferten Wert; eine zweite `AccountState` liefert einen anderen Hashwert.
- [ ] T6: GIVEN Antwort 200 mit `T1` WHEN Anmeldung THEN Ablage hält `T1`, `signedIn`, `lastProblem == nil`; GIVEN `save` wirft WHEN Anmeldung THEN `signedOut`, Ablage leer.
- [ ] T7: GIVEN Antworten 401, 503, 500, Transportfehler, 400, 429, 409, `invalidResponse`, leeres Token, Abbruch WHEN Anmeldung THEN `notAllowed`, `retryLater`, `retryLater`, `retryLater`, `signedOut`, `signedOut`, `signedOut`, `signedOut`, `signedOut`, `signedOut`; Ablage immer leer; bei Abbruch `lastProblem == nil`.
- [ ] T8: GIVEN `completeSignIn` ohne `beginSignIn`, nach bereits verbrauchter Nonce, und aus `signedIn` WHEN aufgerufen THEN 0 weitere Requests, Zustand unverändert.
- [ ] T9: GIVEN `beginSignIn` WHEN `cancelSignIn` THEN `signedOut`, späteres `completeSignIn` sendet nichts; aus `signedIn` unverändert; GIVEN der Request läuft (Haken) WHEN `cancelSignIn` THEN bleibt `signingIn`.
- [ ] T10: GIVEN Token `T1` in `signedIn`, Antworten 204, 401, 503, 429, Transportfehler, Abbruch WHEN `signOut` THEN schon vor der Antwort Ablage leer und `signedOut` (Haken), ein Request `POST /auth/logout` mit `Authorization: Bearer T1`, danach `signedOut`; GIVEN `signedOut`, `notAllowed`, `retryLater` mit Token in der Ablage WHEN `signOut` THEN dasselbe Ergebnis (ein Request, Ablage leer); GIVEN kein oder unlesbares Token WHEN `signOut` THEN `signedOut`, 0 Requests; GIVEN `clear` wirft WHEN `signOut` THEN `signedOut` und genau 1 Request (`logout`). **Teilweise abgelöst durch #388** (`docs/specs/services/claude-abmelden-unlesbar.md`): unlesbares Token und scheiterndes `clear` beim Abmelden; „kein Token“ gilt weiter.
- [ ] T11: GIVEN `signedIn` mit `T1`, Antwort 204 WHEN `deleteAccount` THEN ein Request `POST /auth/delete` mit Bearer `T1`, Ablage leer, `signedOut`, `lastProblem == nil`; GIVEN `signedOut`, `signingIn`, `notAllowed`, `retryLater` WHEN `deleteAccount` THEN unverändert, nichts gesendet; GIVEN `signedIn` ohne lesbares Token THEN `signedOut`, 0 Requests; GIVEN die Ablage wirft beim Leeren, Antwort 204 bzw. 401 WHEN `deleteAccount` THEN `signedOut`, `lastProblem == nil`, genau 1 Request. **Teilweise abgelöst durch #388** (`docs/specs/services/claude-abmelden-unlesbar.md`): `signedIn` mit nicht lesbarem Token bleibt `signedIn` mit `.deleteFailed`; „kein Token“ und scheiterndes Leeren nach 204/401 gelten weiter.
- [ ] T12: GIVEN Antworten 401, 503, 500, 429, 409, 400, Transportfehler, `invalidResponse`, Abbruch WHEN `deleteAccount` THEN `signedOut` mit leerer Ablage und `lastProblem == nil` (401), `signedIn` mit Token und `lastProblem == .retryLater` (503, 500, 429, 409, 400, Transportfehler, ungültig), `signedIn` mit `lastProblem == nil` (Abbruch); ein zweiter Aufruf mit 204 nach einem `signedIn`-Ergebnis führt zu `signedOut` und `lastProblem == nil`.
- [ ] T13: GIVEN 401 beim Löschen, während des Requests schreibt die Ablage `T2` (Haken) WHEN `deleteAccount` THEN Ablage bleibt `T2`, `signedIn`, `lastProblem == nil`.
- [ ] T14: GIVEN ein laufender `completeSignIn`-Request (Haken, Zustand `signingIn`) WHEN `completeSignIn`, `signOut`, `deleteAccount`, `beginSignIn` aufgerufen werden THEN nur der eigene Request läuft (1 Request), `beginSignIn` wirft, der Zustand bleibt `signingIn` bis zum Ende und endet `signedIn`; GIVEN ein laufender `deleteAccount`-Request (Haken, Zustand `deleting`) WHEN `deleteAccount`, `signOut`, `beginSignIn`, `completeSignIn` aufgerufen werden THEN 1 Request, `beginSignIn` wirft, der Zustand bleibt `deleting` bis zum Ende und endet `signedOut`.
- [ ] T15: GIVEN ein Lauf mit Marker im Token, Identitäts-Token und Code WHEN Zustände und Fehler als Text ausgegeben werden THEN kommen weder Marker noch Nonce noch Hashwert darin vor.

`RestockTests/AccountWiringTests.swift`:

- [ ] T16: GIVEN beide Argumente mit `http://127.0.0.1:8080` bzw. `http://localhost:8080` oder `http://127.0.0.1:8080/` (Pfad nur `/`) und Token WHEN `debugService` THEN Adresse und Token; GIVEN `http://fremd.example:8080`, `https://127.0.0.1:8080`, ohne Port, mit Benutzer, mit Pfad `/x`, mit Query oder Fragment, leeres oder nur aus Leerraum bestehendes Token, nur ein Argument, Wert fehlt am Ende THEN `nil`; GIVEN `allowsLocalHTTP: false` (Release-Verhalten) THEN `nil` bei gültigen Argumenten.
- [ ] T17: GIVEN `account(info: [:], arguments: [], transport:, persistentStore:)`, `info` mit `RSClaudeEnabled` aus und `RSServiceURL` fehlend oder ungültig WHEN aufgerufen THEN `nil` und der zählende Transport hat 0 Aufrufe; GIVEN `RSClaudeEnabled` echt `true` und `RSServiceURL` fehlend oder ungültig WHEN aufgerufen THEN `nil`, `persistentStore` nie angefordert, 0 Requests; GIVEN `RSClaudeEnabled` echt `true` und `RSServiceURL = https://…` WHEN aufgerufen THEN nicht `nil`, `persistentStore` wurde einmal angefordert, 0 Requests.
- [ ] T18: GIVEN gültige Debug-Argumente (auch bei `RSClaudeEnabled` aus) WHEN `account` THEN nicht `nil` mit Status `signedIn`; `persistentStore` wird nie angefordert (Spion schlägt sonst fehl); der zählende Transport sieht das Testtoken nur als Bearer im `logout`-Request nach `signOut`; vor `signOut` hält die Ablage der Testsitzung das Testtoken, nach `signOut` ist sie leer; der Schlüsselbund-Eintrag `KeychainQuery.service` ist vor und nach dem Lauf unverändert (bei -34018 überspringt sich dieser Teil mit `XCTSkip`).
- [ ] T19: GIVEN der Quelltext von `SmartCart/Claude/AccountWiring.swift` WHEN durchsucht THEN stehen beide Argumentnamen nur innerhalb eines `#if DEBUG`-Blocks, und `SmartCartApp.swift` ruft `ClaudeService.account` genau einmal.

`RestockTests/AccountLiveServiceTests.swift` (Beleg, kein Tor: überspringt sich in CI und überall ohne Umgebungswert):

- [ ] T20: GIVEN die Umgebungsvariablen `RESTOCK_CLAUDE_LIVE_STATE` (Pfad der Zustandsdatei von `dev-up.sh`) und `RESTOCK_CLAUDE_LIVE_CASE` (`logout` oder `delete`), übergeben als `TEST_RUNNER_RESTOCK_CLAUDE_LIVE_STATE` und `TEST_RUNNER_RESTOCK_CLAUDE_LIVE_CASE` (xcodebuild streicht das Präfix), und echter `URLSessionTransport` WHEN `AccountState` mit der Testsitzung (`SERVICE_URL`, `SESSION_TOKEN` aus den Zeilen `KEY=Wert` der Datei) fährt THEN: (0) zuerst Erreichbarkeit von `127.0.0.1` aus dem Simulator, sonst Befund; (a) `GET /app/ping` mit Token 204 (den Request baut der Test selbst über `URLSessionTransport` mit `Authorization: Bearer …`, weil `ServiceClient` diesen Weg nicht kennt); (b) `beginSignIn` und `completeSignIn` mit Schein-Token gegen den Testmodus (dort 503) → `retryLater`; (c) bei `logout`: Ablage leer, `signedOut`, danach `GET /app/ping` mit demselben Token 401; bei `delete`: 204, `signedOut`, danach `ping` 401. Je ein Start von `dev-up.sh` je Fall (eine Sitzung je Start). Fehlt eine der Variablen: `XCTSkip`.

`scripts/test_claude_folder_targets.py` (Python, in CI-Liste „Strukturtests (Python)“):

- [ ] T21: GIVEN `project.pbxproj` WHEN geparst THEN stehen die sechs Claude-Dateien (drei aus A1, `Nonce`, `AccountState`, `AccountWiring`) nur in den Sources von `Restock` und in keinem von `SmartCartWidgets`, `RestockShareExtension`, `RestockTests`, `RestockUITests`; die Testdateien (drei aus A1 plus die vier neuen) nur in `RestockTests`.
- [ ] T22: GIVEN `SmartCart/Claude/Nonce.swift`, `AccountState.swift`, `AccountWiring.swift` WHEN Zeile 1 gelesen wird THEN nennt sie „henemm/loose-ends“, „df675ef“ und das Wort „angepasst“ samt Anpassung; `AccountState.swift` nennt zusätzlich „5xx“ und „withSession“.
- [ ] T23: GIVEN alle `*.entitlements`-Dateien, `project.yml` und `project.pbxproj` WHEN durchsucht THEN kommt `applesignin` nirgends vor.
  - Vermerk (2026-12-07): Das Verbot von `applesignin` (T23, AC-12) ist durch #296 (B2) aufgehoben; das Recht steht seitdem nur im App-Ziel (`SmartCart/SmartCart.entitlements`), Spec `docs/specs/services/claude-dienst-inbetriebnahme.md`.
- [ ] T24: GIVEN die drei neuen Dateien in `SmartCart/Claude/` WHEN physische Zeilen gezählt werden (Leerzeilen und Kommentare zählen mit) THEN zusammen höchstens 240 (dieser Teil ist automatisiert); die Änderung an `SmartCartApp.swift` (höchstens 10 Zeilen, hinzugefügte plus gelöschte) wird als Beleg beim Abschluss per `git diff --numstat origin/main -- SmartCart` belegt (Definition of Done).
- [ ] T25: GIVEN `SmartCart/Claude/` und `SmartCart/SmartCartApp.swift` WHEN durchsucht THEN kommen weder `AuthenticationServices` noch `withSession` vor, und `AccountState` wird nicht per `.environment(` weitergereicht.

Zusätzliche Belege (kein Tor): App-Start im Simulator mit beiden Debug-Argumenten gegen `dev-up.sh` (Absturzfreiheit, Protokollzeile ohne Token), Release-Beleg per `strings` auf dem Release-Binary.

## Acceptance Criteria

- **AC-1:** GIVEN Anmelden, Abmelden und Konto löschen WHEN sie ausgeführt werden THEN laufen sie über `AccountState` und `ServiceClient`; Unit-Tests mit Fake-Dienst und Schein-Apple-Antwort decken Erfolg, Abbruch und Ablehnung durch die Tür (401 → `notAllowed`) ab (T5–T12).
- **AC-2:** GIVEN die Übergangstabelle WHEN jede Zeile gegen `AccountState` geprüft wird THEN gilt für jeden Aufruf und jede Antwort (200, 401, 5xx, Transportfehler, 429, 409, 4xx, `invalidResponse`, Abbruch, Ablage scheitert, Doppelaufruf) der Folgezustand der Tabelle; 5xx einschließlich 503 und Transportfehler ergeben bei der Anmeldung `retryLater` (T3–T14). Ausgenommen ist die Zeile „Zufallsquelle fällt aus“ (ungetestet, siehe offene Grenzen).
- **AC-3:** GIVEN die Nonce WHEN erzeugt THEN sind es 32 Zufallsbytes als base64url ohne Auffüllung (43 Zeichen); Apple bekommt SHA-256 als Kleinbuchstaben-Hex (64 Zeichen), der Dienst im Request den Rohwert, und der Hash des gesendeten Werts gleicht dem Wert aus `beginSignIn`; eine Nonce dient genau einem Request (T1, T2, T5, T8).
- **AC-4:** GIVEN Zustand und Fehler WHEN als Text ausgegeben oder protokolliert THEN kommen Token, Nonce und Hashwert nie darin vor (T15).
- **AC-5:** GIVEN der Start ohne Schalter und ohne Debug-Argumente (auch mit Schalter ohne gültige Adresse) WHEN `ClaudeService.account` aufgerufen wird THEN ist das Ergebnis `nil`, es gibt keinen Kontozustand und keinen Netzverkehr; `SmartCartApp` hält den Wert, ohne ihn in die Umgebung zu legen (T17, T19, T25).
- **AC-6:** GIVEN gültige Debug-Argumente `-claudeDebugServiceForUITests` und `-claudeDebugSessionForUITests` WHEN `debugService` und `account` laufen THEN entsteht ein `AccountState` mit Testsitzung im Speicher; nicht gültig ist jede Adresse außer `http` zu `localhost`/`127.0.0.1` mit Port, ohne Benutzer, Query und Fragment und mit leerem Pfad oder nur `/`, sowie jedes leere Token (T16, T18).
- **AC-7:** GIVEN der Release-Build WHEN er gebaut und per `strings` durchsucht wird THEN stehen die beiden Argumentnamen nicht im Binary; im Quelltext stehen sie nur in `#if DEBUG` (T19, Beleg `docs/artifacts/feat-289-apple-anmeldung/release-strings-check.txt`).
- **AC-8:** GIVEN der Debug-Weg WHEN er läuft THEN wird nie eine Ablage außerhalb des Speichers angelegt (`persistentStore` nie angefordert, Schlüsselbund unverändert); deshalb gibt es kein Aufräum-Argument; das Issue-Kriterium „Aufräumer im `tearDown()`“ ist bewusst zu „hinterlässt nichts, durch Test belegt“ geschärft (T18).
- **AC-9:** GIVEN ein per Umgebungsvariable geschalteter Lauf mit echtem `URLSessionTransport` gegen `server/scripts/dev-up.sh` WHEN er läuft THEN belegt er die Kette Kontozustand → HTTP → lokaler Dienst: Testsitzung `GET /app/ping` 204; Anmelden im Testmodus 503 → `retryLater`; Abmelden (danach `ping` mit demselben Token 401) und Konto löschen (204, `signedOut`, danach `ping` 401) je in einem eigenen Start; er überspringt sich ohne Umgebungswert und ist kein Tor; Protokoll unter `docs/artifacts/feat-289-apple-anmeldung/` (T20).
- **AC-10:** GIVEN `scripts/test_claude_folder_targets.py` WHEN er `project.pbxproj` liest THEN stehen die sechs Claude-App-Dateien nur in den Sources von `Restock`, die Testdateien nur in `RestockTests`, nie in `SmartCartWidgets`, `RestockShareExtension` oder `RestockUITests` (T21).
- **AC-11:** GIVEN jede übernommene Datei WHEN Zeile 1 gelesen wird THEN nennt sie Herkunft (henemm/loose-ends, Stand df675ef) und Anpassung; `AccountState.swift` nennt zusätzlich die Abweichung bei 5xx und den fehlenden `withSession` (T22).
- **AC-12:** GIVEN die Fähigkeit „Mit Apple anmelden“ WHEN A2 abgeschlossen wird THEN kommt `applesignin` in keiner Entitlements-Datei, nicht in `project.yml` und nicht in `project.pbxproj` vor (T23), die Signatur ist unverändert und `release-build` in der CI bleibt grün; der Betriebsschritt (Fähigkeit an der App-ID, Entitlement in alle Konfigurationen, Signatur-Nachweis, nur auf Wort des PO) steht als Kommentar an #296 und als Hinweis an #290 (Prozessschritt, in der Definition of Done abgehakt).
- **AC-13:** GIVEN der Umfang WHEN gezählt wird THEN umfassen die drei neuen Dateien in `SmartCart/Claude/` zusammen höchstens 240 physische Zeilen (Leerzeilen und Kommentare zählen mit) und `SmartCartApp.swift` höchstens 10 Zeilen Änderung (hinzugefügte plus gelöschte), insgesamt höchstens 250 (Testcode zählt nicht mit); wird die Grenze überschritten, wird die Arbeit unterbrochen und die Zahl genannt (T24, Beleg `git diff --numstat origin/main -- SmartCart`).
- **AC-14:** GIVEN der Stand nach A2 WHEN die App läuft THEN gibt es keine Oberfläche, keinen Aufruf von AuthenticationServices, kein `withSession`, `AccountState` ist nicht per `.environment(` gereicht (T25) und keine Entitlement-Änderung (T23); die Bestandssuite bleibt grün. Ohne eigenen Test, beim Abschluss am Diff geprüft: kein UI-Test-Ersatzdienst, kein Modellfeld (sonst schlägt `MirroredSchemaSnapshotTests` an), kein CloudKit-Schema-Schritt.
- **AC-15 (Prozesstor, ohne Test):** GIVEN der Ablauf WHEN der eigene PR eröffnet werden soll THEN ist PR #309 (Dienst, #282) bereits auf `main` (`gh pr view 309 --json state` zeigt `MERGED`); vorher wird nur im Arbeitsordner gearbeitet. Das ist eine technische Entscheidung des Tech Lead, keine PO-Frage.

## Alternativen

- **Entitlement schon in A2 (alle Konfigurationen oder nur Debug):** einfacher im Zuschnitt, aber ohne Aufrufer nutzlos, es verändert das Paket der laufenden Prüfung von 1.0.1 und die App-ID bei Apple. Verworfen; Betriebsschritt an B2.
- **Sitzung in den Schlüsselbund säen plus Aufräum-Argument** (wörtlich Issue-Kriterium 2): mehr Code, Reste im Simulator möglich. Verworfen zugunsten der Testsitzung im Speicher.
- **`ServiceClient` ändern, damit 503 `unavailable` bleibt wie in der Vorlage:** würde A1-Spec und A1-Tests brechen. Verworfen; `AccountState` fasst `serverError` und `unavailable` zusammen (+1 Zeile).
- **Lauf gegen den Dienst als Tor:** überspringt sich in CI und schützt nicht vor Rückfall. Verworfen; Tor sind die Unit-Tests mit Fake-Dienst.
- **`AccountState` schon in die SwiftUI-Umgebung legen:** Debug-Argumente wirken beim App-Start, A3 ergänzt nur `.environment`; vorher keine Leser. Verworfen.

Keine frühere ADR wird gekippt.

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine
- **Rationale:** Der Kontozustand folgt den Nähten aus A1 (`HTTPTransport`, `SessionStoring`) und der Entscheidung aus Epic #279; die Abweichungen von der Vorlage (5xx = `retryLater`, kein Rückfall-Dienst, Debug-Adresse `127.0.0.1`, Entitlement nicht in A2) sind hier festgehalten und kippen keine ADR.

## Offene Grenzen

- Die echte Apple-Anmeldung (AuthenticationServices), die Fähigkeit und die Signatur gibt es erst mit A3 und B2; in A2 ist kein Identitäts-Token von Apple je erzeugt worden. Im Simulator ist die Apple-Anmeldung zudem unzuverlässig (Fehler 1000, Apple-Forum 837902).
- 401 bei der Anmeldung ist mehrdeutig: Das ungültige Token und die Ablehnung durch die Tür sind nicht unterscheidbar; `notAllowed` heißt „abgewiesen“, A3 muss neutral formulieren.
- Keine automatische Wiederholung: `retryLater` ist ein Zustand, kein Timer; der Nutzer löst den nächsten Versuch aus.
- Kein `withSession` (A5) und kein UI-Test-Ersatzdienst (A3): Wege der App brauchen eigenes Auslesen des Tokens, erst ab A5.
- **Ungetestet:** Der Ausfall von `SecRandomCopyBytes` (`NonceError`, Zeile „Zufallsquelle fällt aus“ der Tabelle) ist ohne neue Naht nicht herstellbar; eine Naht kostet Zeilenbudget und wird nicht gebaut.
- Ein 409 beim Löschen ist am Dienst nicht vorgesehen (D2-Spec); die App behandelt es wie jede sonstige 4xx (`signedIn` mit `retryLater`). Scheitert nach 204 das Leeren der Ablage, ist der Zustand `signedOut`, das Token liegt aber noch im Schlüsselbund und der nächste Start meldet `signedIn` (der Dienst antwortet dann 401). Ebenso bleibt nach gescheitertem Speichern einer erfolgreichen Anmeldung die Sitzung beim Dienst bestehen (90 Tage ohne Nutzung).
- Beendet das System die App während `deleting`, ist unbelegt, ob das Konto beim Dienst schon gelöscht ist; der nächste Start meldet `signedIn` und die Wiederholung klärt es (Dienst 401).
- Die Nonce-Prüfung am Dienst ist nur an dessen Quelltext und einem Beispiel von Firebase belegt, eine wörtliche Apple-Quelle fehlt.
- Ob der Simulator `http://127.0.0.1` ohne ATS-Ausnahme erreicht, ist unbelegt (weder Restock noch die Vorlage haben eine Ausnahme; die Vorlage nutzt `localhost`). Das ist der erste Schritt des Live-Laufs (T20, Schritt 0); scheitert es, ist das ein Befund für den PO-Bericht (Änderung an der Info.plist ist nicht Teil von A2), nicht ein Grund, die Debug-Adresse zu ändern.
- `SmartCartApp.init()`: Akteur-Isolation des `App`-Initialisierers (`@MainActor`) ist unbelegt (siehe Besitzer).
- Der Lauf T20 ist ein Beleg, kein Tor, und läuft in CI nicht.
- Nichts auf Hennings Geräten geprüft; Simulator und Rechner sind frei. Schwere Läufe nur mit den Sperren `/tmp/heavy-build.lock` und `/tmp/loose-ends-testlauf.lock` per `mkdir`.
- Der eigene PR erst, wenn PR #309 auf `main` ist (AC-15).

## Definition of Done

- [ ] App-Build für den Simulator grün (Debug und Release, `xcodebuild … build`)
- [ ] Tests T1–T19 und T21–T25 grün; T20 als Beleg gefahren und protokolliert (`docs/artifacts/feat-289-apple-anmeldung/`), in CI übersprungen
- [ ] Release-Beleg per `strings` abgelegt (AC-7)
- [ ] Volle Unit-Suite ohne neue Fehlschläge; CI grün
- [ ] App-Code gezählt: drei neue Dateien ≤ 240 Zeilen (T24), `git diff --numstat origin/main -- SmartCart` zeigt für `SmartCartApp.swift` höchstens 10 Zeilen (hinzugefügte plus gelöschte); beide Zahlen im PR genannt
- [ ] Zeile 1 jeder übernommenen Datei nennt Herkunft und Anpassung (T22)
- [ ] Kommentare an #296 (Betriebsschritt Fähigkeit/Signatur) und #290 (Hinweis) geschrieben
- [ ] Prozesstor AC-15: `gh pr view 309 --json state` zeigt `MERGED`, bevor der eigene PR eröffnet wird
- [ ] CLAUDE.md um einen Absatz zur Claude-Verbindung A2 ergänzt; Issue #289 kommentiert

## Changelog

- 2026-12-06: Initiale Spec erstellt (Issue #289, Epic #279 A2).
- 2026-12-06: Nach Prüfung (INVALID) überarbeitet: Tests T22–T25 für AC-11 bis AC-14, AC-15 als Prozesstor mit Prüfbefehl, Signatur von `account(...)` vereinheitlicht, `NonceError` als ungetestet geführt, Übergänge für `signOut` und `deleteAccount` (401) präzisiert, Testfälle T7, T10, T12, T14, T18 ergänzt, Umgebungsvariablen von T20 benannt, Zustandsdatei von `dev-up.sh` und Verhalten des Dienstes belegt eingetragen.
- 2026-12-06: Zweite Prüfrunde eingearbeitet: T17 um „Schalter an, Adresse ungültig“, T11 um scheiterndes Leeren der Ablage, T10 um 429 und Transportfehler ergänzt; Gesamtzahl der Dateien genannt; Zählregel für `SmartCartApp.swift` festgelegt; AC-14 auf Geprüftes begrenzt. Abweichung vom Issue-Kriterium 2 (kein Aufräum-Argument, weil die Testsitzung nur im Speicher lebt, AC-8) ausdrücklich als Schärfung festgehalten.
- 2026-12-06: Dritte Prüfrunde: Regel für die Debug-Adresse vereinheitlicht (Pfad leer oder nur `/`, AC-6 und T16 angeglichen). Urteil der Prüfung: VALID.
- 2026-12-16: T10 und T11 teilweise abgelöst durch Issue #388 (`docs/specs/services/claude-abmelden-unlesbar.md`).
