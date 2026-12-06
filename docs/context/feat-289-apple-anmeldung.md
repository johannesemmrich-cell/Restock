# Kontext: feat-289-apple-anmeldung (Issue #289, Epic #279, Schritt A2)

## Auftrag
Die App meldet sich mit dem Apple-Konto beim Claude-Dienst an, kann sich abmelden und das Konto löschen und kennt ihren
Zustand. Keine Oberfläche in diesem Schritt (die Einstellungsseite ist A3, #290). Höchstens 250 Zeilen App-Code.

## Bestand (A1, #288, auf main)
- `SmartCart/Claude/ServiceClient.swift`: `ServiceClient` (`signIn`, `logout`, `deleteAccount`), `ServiceError`
  (401 `unauthorized`, Transport `unavailable`, 5xx `serverError`, 429, 409), Naht `HTTPTransport`, `ClaudeService`
  (Schalter `RSClaudeEnabled`, Adresse `RSServiceURL`, http nur `localhost`/`127.0.0.1` unter DEBUG).
- `SmartCart/Claude/SessionStore.swift`: `SessionStoring`, `InMemorySessionStore`; `KeychainSessionStore.swift`.
- Kein Aufrufer in der App. Tests: `ServiceClientTests`, `ClaudeServiceTests`, `KeychainSessionStoreTests`.
- Strukturtest `scripts/test_claude_folder_targets.py`: `SmartCart/Claude/` nur im App-Ziel.
- Spec A1: `docs/specs/services/claude-service-client.md`.

## Vorlage (henemm/loose-ends, lokal `/Users/hem/Developer/loose-ends`, Stand df675ef)
- `LooseEnds/Claude/AccountState.swift` (171 Zeilen): Zustände `signedOut`, `signingIn`, `signedIn`, `deleting`,
  `notAllowed`, `retryLater`; `beginSignIn` (Nonce), `completeSignIn`, `cancelSignIn`, `signOut`, `deleteAccount`,
  `withSession` (für App-Wege, erst ab A5 nötig).
- `AccountWiring.swift` (132 Zeilen): Schalter und Adresse (in Restock schon `ClaudeService`), Debug-Weg über zwei
  Launch-Argumente (Adresse `http://localhost:<port>` und Sitzungstoken, Sitzung nur im Speicher), UI-Test-Ersatzdienst.
- `Nonce.swift` (34 Zeilen): 32 Zufallsbytes, base64url; Apple bekommt SHA-256 hex, der Dienst den Rohwert.

## Gegenseite (D2, #282, Zweig `feat/282-dienst-konto`, PR #309 offen)
- `POST /auth/apple` (200 mit `sessionToken`; 401 bei ungültigem Token oder Ablehnung durch die Tür; 503 ohne
  Apple-Konfiguration oder wenn Apple nicht erreichbar ist), `POST /auth/logout` (204), `POST /auth/delete` (204).
- Testmodus `server/scripts/dev-up.sh`: Wegwerf-Postgres, Dienst auf `http://127.0.0.1:<port>`, Sitzung ohne Apple über
  `dev-fixture.ts`; schreibt `SERVICE_URL` und `SESSION_TOKEN` in eine Zustandsdatei. `/auth/apple` antwortet dort 503.

## Unterschiede Restock gegenüber der Vorlage
- 503 ist in Restock `serverError`, nicht `unavailable`: „später erneut“ muss beide abdecken.
- Kein Rückfall-Dienst: ohne Schalter oder Adresse entsteht kein Kontozustand.
- Launch-Argumente folgen dem Restock-Muster (`-…ForUITests`, nur unter `#if DEBUG`, Release per `strings` belegt).

## Fähigkeit „Sign in with Apple“
- Eine Entitlements-Datei für alle Konfigurationen (`SmartCart/SmartCart.entitlements`, `project.yml` Zeile 26).
- CI signiert ad hoc; `testflight.yml` archiviert mit `-allowProvisioningUpdates` und hängt an der Umgebung `testflight`
  (Freigabe durch den PO), ein Trockenlauf ändert bei Apple die App-ID.
- 1.0.1 liegt in der App-Prüfung; das Epic verlangt, dass die Funktion diese nicht berührt.

## Risiken
- Zeilengrenze: Vorlage zusammen 337 Zeilen; `withSession` und der UI-Test-Ersatzdienst gehören nicht in diesen Schritt.
- Neue Fähigkeit im Release-Paket würde das geprüfte Paket verändern und die App-ID bei Apple.
- Ohne Oberfläche ist ein Durchlauf „als Nutzer“ nicht möglich; nachweisbar ist die Kette Kontozustand → echter HTTP-Weg →
  lokaler Dienst.

## Auftrag des Leitstands (wörtlich zu beachten, Übergabe 2026-12-06)
- Eine Workflow-Runde im Worktree `feat-289-apple-anmeldung`; am Issue eingetragen (openspec-claim).
- Vorlage liegt lokal unter `/Users/hem/Developer/loose-ends` (nicht `Loose_Ends`); übernommene Dateien nennen in Zeile 1
  Herkunft und Anpassung.
- Funktion nur im Entwicklermodus sichtbar (A2 hat keine Oberfläche). Höchstens 250 Zeilen App-Code; wird es mehr, die
  Arbeit unterbrechen und die Zahl melden.
- Dienst für Durchläufe: Zweig `origin/feat/282-dienst-konto` (PR #309), `server/scripts/dev-up.sh` (Testmodus).
  Den eigenen PR erst einreichen, wenn #309 übernommen ist.
- Je Mac ein schwerer Lauf: `/tmp/heavy-build.lock`, dann `/tmp/loose-ends-testlauf.lock` per `mkdir`, belegt = warten.
- Nichts auf Hennings Geräten. Git, PR, CI, Merge selbst; keine technischen Rückfragen an den PO.
- Am Ende Issue #289 schließen und die herdr-Arbeitsbereiche dieser Aufgabe schließen (auch den der Vorgänger-Sitzung, `w14`).

## Vorentscheidungen des Tech Lead (Stand Kontextphase, in der Analyse zu prüfen)
1. **Kein `withSession` und kein UI-Test-Ersatzdienst** in A2 (erst A5 bzw. A3); spart Zeilen. Schätzung: Nonce ~30,
   AccountState ~140, Verdrahtung in `ClaudeService` samt Debug-Weg ~45, App-Start ~5: rund 220 Zeilen.
2. **Testsitzung nur im Speicher** (Muster Loose Ends): zwei DEBUG-Launch-Argumente (Adresse des lokalen Dienstes,
   Sitzungstoken), `InMemorySessionStore`. Es entsteht kein Zustand in Schlüsselbund oder App-Gruppe; das Kriterium
   „Aufräumer im tearDown()“ wird geschärft zu „hinterlässt nichts, belegt durch Test“. Alternative: Sitzung in den
   Schlüsselbund säen plus Aufräum-Argument (mehr Code, Risiko von Resten im Simulator).
3. **Fähigkeit nur in der Debug-Konfiguration** (eigene Datei `SmartCart/SmartCart-Debug.entitlements` = Release-Datei plus
   `com.apple.developer.applesignin`, Strukturtest gegen Auseinanderlaufen). Grund: Das Release-Paket und die App-ID der
   laufenden Prüfung von 1.0.1 bleiben unverändert; der Trockenlauf braucht die Umgebung `testflight` und ändert die App-ID
   bei Apple, das ist ein Schritt auf Wort des PO. Das Umstellen auf Release samt Signatur-Nachweis wird als Betriebsschritt
   am Issue B2 (#296) benannt. Alternative: Fähigkeit in allen Konfigurationen wie im Issue skizziert (einfacher, aber das
   nächste Archiv hängt daran, dass Xcode die App-ID selbst erweitern darf).
4. **Nachweis der Kette ohne Oberfläche:** ein per Umgebungsvariable geschalteter Test im Test-Host, der `AccountState` mit
   echtem `URLSessionTransport` gegen den lokalen Dienst fährt (Abmelden: danach `/app/ping` 401; Konto löschen: 204;
   Anmelden im Testmodus: 503 → „später erneut“), dazu ein App-Start mit den Debug-Argumenten. In CI überspringt er sich.

## Analysis

### Art und Kern
Feature, ein Durchgang. Neu sind Kontozustand, Zufallswert (Nonce) und die Verdrahtung samt Testsitzung; Client und
Sitzungsablage aus A1 bleiben unverändert (Namen und Signaturen stimmen mit der Vorlage überein).

### Recherche (2026-12-06, Quellen)
- Keine Abkündigung von `ASAuthorizationAppleIDProvider`/`SignInWithAppleButton` gefunden (Nichtfund; TN3194 setzt
  AuthenticationServices weiter voraus): https://developer.apple.com/documentation/technotes/tn3194-handling-account-deletions-and-revoking-tokens-for-sign-in-with-apple
- Nonce: Apple bekommt SHA-256-Hex des Rohwerts, der Dienst den Rohwert. Am Dienst belegt (`server/src/apple.ts`
  Zeilen 75–78 auf `origin/feat/282-dienst-konto`), als Muster bei https://firebase.google.com/docs/auth/ios/apple; eine
  wörtliche Apple-Quelle fehlt.
- `com.apple.developer.applesignin` ist ein eingeschränktes Entitlement, das Profil muss die Fähigkeit tragen; fehlt sie
  an der App-ID, scheitert die Signatur („not found and could not be included in profile“):
  https://developer.apple.com/forums/thread/760861, https://developer.apple.com/forums/thread/823746
- Apple-Anmeldung im Simulator unzuverlässig (Fehler 1000): https://developer.apple.com/forums/thread/837902
- Konto löschen: Widerruf bei Apple braucht Tokens, die der Dienst aus dem `code` der Anmeldung gewinnt (TN3194); der
  Client aus A1 schickt `code` bereits mit.
- Unbelegt: ob `-allowProvisioningUpdates` die Fähigkeit selbst einschaltet und ob das die laufende Prüfung berührt.

### Befunde
- Der Vertrag regelt die Anmeldung nicht (`docs/vertrag/claude-verbindung.md` Zeilen 404–408 verweisen auf eigene Specs);
  die Reaktion der App je Antwort legt die Spec von A2 fest. Gegenseite: `docs/specs/services/claude-dienst-konto.md` auf
  dem Zweig von #309 (401 ohne Körper für ungültiges Token UND Ablehnung durch die Tür, 503 ohne Apple-Konfiguration).
- 5xx ist in Restock `serverError(Int)`, `unavailable` nur Transportfehler: `AccountState` wertet beide als „später erneut“.
- CI signiert ad hoc und überschreibt `CODE_SIGN_ENTITLEMENTS` nicht; die heutige Datei trägt schon eingeschränkte
  Entitlements (iCloud, Push) und baut so. `testflight.yml` archiviert auch im Trockenlauf mit `-allowProvisioningUpdates`.
- Launch-Argumente mit Wert: Muster `PremiumService.defaultStore(arguments:)` (Index in `ProcessInfo.arguments`).
- Strukturtest `scripts/test_claude_folder_targets.py` führt feste Dateilisten; je neuer Swift-Datei vier pbxproj-Einträge.
- Weder Restock noch die Vorlage haben eine ATS-Ausnahme; die Vorlage fährt ihren Debug-Dienst über `http://localhost`.
  Ob der Simulator `http://127.0.0.1` ohne Ausnahme erreicht, ist unbelegt und wird als Erstes im Durchlauf geprüft.
- Stand 1.0.1: #267 ist offen (Ablehnung 2.1(b), Käufe/Vertrag); Rahmen bleibt „Release-Paket und App-ID nicht anfassen“.

### Entscheidungen (Tech Lead, nach Bewertung der Varianten)
| Frage | Gewählt | Verworfen | Grund |
|---|---|---|---|
| 5xx bei der Anmeldung | `serverError` und `unavailable` → `retryLater` in `AccountState` (+1 Zeile) | `ServiceClient` ändern | A1-Spec und A1-Tests bleiben |
| Entitlement | **nicht in A2**; als Betriebsschritt an B2 (#296) und Hinweis an A3 (#290) | nur Debug (Vorentscheidung 3); alle Konfigurationen | In A2 ruft nichts AuthenticationServices auf. Ein Debug-Entitlement ließe Xcode beim nächsten Gerätebau die App-ID bei Apple umstellen (Schritt ohne Wort des PO) oder den Bau scheitern, wenn das Recht fehlt. Kriterium 3 des Issues erlaubt die Benennung als Betriebsschritt. |
| Testsitzung | nur im Speicher, zwei DEBUG-Argumente (Adresse, Sitzungstoken), `InMemorySessionStore` | Schlüsselbund säen plus Aufräumer | kein Zustand, der aufzuräumen wäre; Kriterium wird geschärft zu „hinterlässt nichts, durch Test belegt“ |
| Besitzer | `SmartCartApp` hält `AccountState?` (ohne Schalter und ohne Debug-Argumente `nil`), noch nicht in der Umgebung | nur Fabrik ohne Besitzer; schon in die Umgebung | Debug-Argumente wirken beim App-Start; A3 ergänzt nur `.environment` |
| 401 bei der Anmeldung | Zustand `notAllowed` | — | Tür und ungültiges Token sind nicht unterscheidbar; A3 formuliert neutral |
| Nachweis | Tor = Unit-Tests mit Fake-Dienst; dazu geschalteter Lauf mit echtem Transport gegen `dev-up.sh` als Beleg (in CI übersprungen) und App-Start mit Debug-Argumenten | Lauf als Tor | er überspringt sich in CI und schützt nicht vor Rückfall |

### Zuschnitt (App-Code, Schätzung 205–230 von 250 Zeilen, 4 Dateien)
- `SmartCart/Claude/Nonce.swift` (neu, ~28), `SmartCart/Claude/AccountState.swift` (neu, ~140, ohne `withSession`),
  `SmartCart/Claude/AccountWiring.swift` (neu, ~40: `extension ClaudeService` mit `debugService(arguments:)` und
  `account(info:arguments:)`), `SmartCart/SmartCartApp.swift` (~5).
- Tests: `NonceTests`, `AccountStateTests` (Vorlage 24 Tests), `AccountWiringTests`, geschalteter Lauf gegen den Dienst;
  `scripts/test_claude_folder_targets.py` und `project.pbxproj` nachziehen. Übernommene Dateien nennen in Zeile 1 Herkunft
  und Anpassung.

### Reihenfolge
Nonce → Grundzustand → Anmelden (Erfolg, Abbruch, 401, 5xx, Transportfehler, Ablage scheitert, Doppelaufruf) → Abmelden →
Löschen → Verdrahtung und Debug-Weg → Strukturtest/pbxproj → Lauf gegen `dev-up.sh` (zuerst Erreichbarkeit von 127.0.0.1)
→ Release-Beleg per `strings`.

### Offene Grenzen für die Spec
Echte Apple-Anmeldung, Fähigkeit und Signatur erst mit A3/B2; 401 mehrdeutig; keine automatische Wiederholung; kein
`withSession` (A5); App-Abbruch während `deleting` ungeklärt; nichts auf Hennings Geräten; eigener PR erst nach #309.

### Risiko
Niedrig bis mittel: Zeilenpuffer klein (früh zählen, bei Überschreitung anhalten), Erreichbarkeit des lokalen Dienstes aus
dem Simulator unbelegt, #309 noch nicht auf main.
