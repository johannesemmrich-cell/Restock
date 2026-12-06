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
