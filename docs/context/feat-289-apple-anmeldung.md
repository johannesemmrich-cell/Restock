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
