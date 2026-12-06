# Kontext: feat-288-claude-client (Issue #288, Epic #279 Schritt A1)

## Request Summary
Die App bekommt einen Zugang zum künftigen Claude-Dienst (HTTP-Client hinter einem Protokoll, unterschiedene
Fehlerarten) und einen Ort für die Sitzung im Schlüsselbund, noch ohne Oberfläche und ohne Aufrufer. Zwei Schalter
in der Info.plist: `RSClaudeEnabled` (aus = kein Netzverkehr zum Dienst) und `RSServiceURL`. Nur App-Ziel, neuer
Ordner `SmartCart/Claude/`, höchstens 250 Zeilen App-Code.

## Vorlage (Loose Ends, henemm/loose-ends, Stand df675ef)
| Datei | Zeilen | Übernahme |
|---|---|---|
| `LooseEnds/Claude/ServiceClient.swift` | 170 | `HTTPTransport`, `URLSessionTransport` (ephemeral), `ServiceError`, `send`-Abbildung der Statuscodes, Auth-Wege (`/auth/apple`, `/auth/logout`, `/auth/delete`). Abschrift-, Auftrags- und Geräte-Wege entfallen hier (brauchen Typen aus A4–A8). |
| `LooseEnds/Claude/SessionStore.swift` | 63 | `SessionStoring`, `SessionStoreError`, `InMemorySessionStore` (Mutex, iOS 18) |
| `LooseEnds/Claude/KeychainSessionStore.swift` | 99 | `KeychainOperations` (Naht), `SystemKeychain`, `KeychainQuery`, `KeychainSessionStore`; Service-Kennung auf Restock umgestellt |
| `LooseEnds/Claude/AccountWiring.swift` | ~100 | nur `isEnabled(info:)` und `serviceURL(info:)` als Muster; UI-Test- und Debug-Wege entfallen (A2/A3) |
| `LooseEndsTests/ServiceClientTests.swift`, `KeychainSessionStoreTests.swift` | – | Testmuster |

## Vertrag
`docs/vertrag/claude-verbindung.md` liegt auf Zweig `claude/280-vertrag-claude-verbindung` (PR #301, offen).
Er regelt Abschrift, Aufträge, Ergebnis; Abschnitt „Was dieser Vertrag nicht regelt“: HTTP-Wege übernimmt D1/D3/D6
aus Loose Ends. A1 legt daher nur Transport, Fehlerarten und die Anmelde-Wege aus der Vorlage an, keine
Formate aus dem Vertrag. Kein Widerspruch zum Vertrag.

## Related Files (Restock)
- `SmartCart/Generated-Info.plist` — App-Info.plist (nur App-Ziel; Widget hat eigene, Teilen-Erweiterung ebenfalls); hier kommen die zwei Schlüssel hinein.
- `Restock.xcodeproj/project.pbxproj` — jede neue Datei von Hand eintragen (PBXBuildFile, PBXFileReference, PBXGroup, Sources-Phase); nur App-Ziel `Restock` und für Tests `RestockTests`.
- `project.yml` — xcodegen-Abbild, Info-Werte beim App-Ziel spiegeln.
- `SmartCart/Services/OpenPricesContributionService.swift:204` — bestehender `KeychainTokenStore` (Open Prices): Muster für Service-Kennung `com.johannesemmrich.Restock.*`; löscht vor dem Schreiben (Vorlage aktualisiert stattdessen).
- `scripts/test_ci_release_build.py`, `scripts/test_promo_removed.py` — vorhandene Strukturtests, die `project.pbxproj` lesen; Muster für den Test „Erweiterungen kompilieren den Ordner nicht“.

## Existing Patterns
- Nähte für Tests als Protokoll mit Standard-Implementierung (`PurchaseStore`, `DigestNotificationCenter`, `CommunityPriceDatabase`).
- Strukturtests in Python laufen in der CI-Liste „Strukturtests (Python)“ (`.github/workflows/ci.yml`).
- Swift 5.9-Sprachmodus, iOS 18 Mindestversion (Mutex aus `Synchronization` verfügbar).

## Dependencies / Dependents
- Keine Aufrufer in der App (A2 baut Anmeldung und Kontozustand darauf auf, A5/A6 die Wege für Abschrift/Aufträge).
- Kein Modellfeld, kein CloudKit-Schema-Schritt, keine neue Berechtigung (Schlüsselbund braucht keine Entitlement-Änderung für eigene generic passwords).

## Analyse und Entscheidungen
- **Fehlerarten:** Vorlage bildet 5xx (außer 503) auf `rejected` ab. Das Issue verlangt 4xx und 5xx getrennt → neue Fälle
  `rejected(Int)` nur für 4xx (außer 401/409/429) und `serverError(Int)` für 5xx; 503 bleibt `unavailable` wie „kein Netz“?
  Entscheidung: 503 = `serverError(503)`, `unavailable` nur für Transportfehler (kein Netz, Zeitüberschreitung). Abweichung von der Vorlage, in Zeile 1 genannt.
- **Schalter aus = kein Netz:** Fabrik `ClaudeService.client(info:transport:)` liefert `nil`, wenn `RSClaudeEnabled` nicht echtes `true` ist oder `RSServiceURL` fehlt/ungültig; dann wird kein Transport aufgerufen. Kein Rückfall-Dienst (Adresse des Dienstes steht erst mit B1 fest).
- **URL-Regel:** https mit Host; http nur zu `localhost`/`127.0.0.1` in Debug (Vorlage).
- **Info.plist-Werte jetzt:** `RSClaudeEnabled` = false, `RSServiceURL` nicht gesetzt.
- **InMemorySessionStore** bleibt im App-Code (für UI-Tests ab A2 nötig, Vorlage).

## Alternativen
- Statt eigenem Keychain-Speicher den vorhandenen `KeychainTokenStore` (Open Prices) verallgemeinern: spart ~60 Zeilen, koppelt aber den in 1.0 ausgeblendeten Open-Prices-Code an die Claude-Verbindung und verliert die Fehlerunterscheidung (-34018 ≠ „abgemeldet“). Verworfen.
- Schalter als Build-Einstellung (`#if CLAUDE`) statt Info-Wert: hielte den Code ganz aus dem Release-Binary, aber der Epic sieht einen Info-Schalter vor und A3 braucht Laufzeitprüfung im Entwicklermodus. Verworfen.

## Risks
- Echter Schlüsselbund im Simulator-Testhost: braucht signierte App (Memory „CODE_SIGNING_ALLOWED=NO bricht die App-Gruppe“); der Rundlauf-Test gegen den echten Schlüsselbund läuft mit eigener Service-Kennung und räumt auf.
- Zeilenbudget: Vorlage ~330 Zeilen; ohne Abschrift-/Auftragswege und Debug-Verdrahtung geschätzt ~220 Zeilen.
- PR erst nach Merge von #301 (Auftrag).

## Analysis

**Type:** Feature (neue Infrastruktur ohne Oberfläche, ohne Aufrufer)

### Affected Files (Change Type)
| Datei | Change | App-Code (geschätzt) |
|---|---|---|
| `SmartCart/Claude/ServiceClient.swift` | CREATE — `HTTPTransport`, `URLSessionTransport` (ephemeral), `ServiceError`, `send`, Wege `/auth/apple`, `/auth/logout`, `/auth/delete`; dazu `ClaudeService`-Fabrik als Extension (Schalter, URL-Regel) | ~120 |
| `SmartCart/Claude/SessionStore.swift` | CREATE — `SessionStoring`, `SessionStoreError`, `InMemorySessionStore` (Mutex) | ~55 |
| `SmartCart/Claude/KeychainSessionStore.swift` | CREATE — `KeychainOperations`, `SystemKeychain`, `KeychainQuery`, `KeychainSessionStore` | ~75 |
| `SmartCart/Generated-Info.plist` | MODIFY — `RSClaudeEnabled` = false; `RSServiceURL` nicht gesetzt | – |
| `project.yml` | MODIFY — Info-Werte spiegeln | – |
| `Restock.xcodeproj/project.pbxproj` | MODIFY — Gruppe `Claude`, 3 App-Dateien nur in Sources von `Restock`, 3 Testdateien in `RestockTests` | – |
| `RestockTests/ServiceClientTests.swift`, `KeychainSessionStoreTests.swift`, `ClaudeServiceTests.swift` | CREATE (Test) | – |
| `scripts/test_claude_folder_targets.py` + `.github/workflows/ci.yml` | CREATE/MODIFY — Strukturtest Zielzuordnung, in CI-Liste „Strukturtests (Python)“ | – |

Summe App-Code ~235–250 Zeilen; über 250 → anhalten und Zahl nennen (Auftrag).

### Befunde (2026-12-06)
- Keine Namenskonflikte im Restock-Code; `Synchronization` bisher ungenutzt, Ziel iOS 18.0, Swift 5.9.
- pbxproj ohne synchronisierte Ordner (objectVersion 77, aber keine `PBXFileSystemSynchronizedRootGroup`) → Handeinträge. Ziele: SmartCartWidgets, Restock, RestockShareExtension, RestockTests, RestockUITests.
- Entitlements ohne `keychain-access-groups`; Standardzugriff reicht.
- CI signiert ad hoc ohne Team → echter Schlüsselbund im Testhost liefert wahrscheinlich -34018 (Vorlage kommentiert dasselbe).
- Vertrag (Zweig `claude/280-vertrag-claude-verbindung`, PR #301 OPEN) regelt Anmeldung/Sitzung nicht → kein Widerspruch.
- `scripts/test_ci_release_build.py`, `test_promo_removed.py` stehen nicht in der CI-Liste. Nicht Teil dieses Tickets (kein Drive-by); als Nebenfund melden.
- Vorlage fällt bei ungültiger URL auf den Live-Dienst zurück (`fallbackURL`) → hier NICHT übernehmen, sonst Netzverkehr trotz fehlender Konfiguration.

### Technical Approach (Festlegungen)
- 503 → `serverError(503)`; `unavailable` nur bei Transportfehlern; `rejected(Int)` nur 4xx außer 401/409/429. Abweichung von der Vorlage in Zeile 1.
- Auth-Wege bleiben in A1 (A2 baut darauf).
- Fabrik `ClaudeService.client(info:transport:)` → `nil` bei Schalter nicht echt-Bool-`true` (`CFBooleanGetTypeID`), fehlender/ungültiger URL; https mit Host, http nur localhost/127.0.0.1 in DEBUG.
- Test „Schalter aus = kein Netz“: Fabrik-Fälle (`nil`, `false`, `"true"`, `1`, fehlende URL, http fremd, leerer Host) mit zählendem Transport (0 Aufrufe); `Bundle.main`-Wert `RSClaudeEnabled == false`; Quelltextprüfung `URLSession` nur in `URLSessionTransport`.
- Schlüsselbund: Logik über `FakeKeychain` (CI-fest: Speichern, Lesen, Überschreiben = Update, Löschen, -34018 ≠ abgemeldet); Rundlauf gegen echten Schlüsselbund mit eigener Test-Kennung, überspringt sich nur bei -34018 mit sichtbarer Meldung, lokal mit Team-Signatur nachzuweisen.
- Strukturtest Python: Claude-Dateien nur in Sources von `Restock` (und Tests in `RestockTests`), nie Widget/Share/UITests.

### Dependencies
Keine Aufrufer (A2 ff.). Kein Modellfeld, kein CloudKit-Schritt, keine Berechtigung. PR erst nach Merge von #301.

### Open Questions
Keine an den PO (rein technisch).

### Alternativen
Siehe Abschnitt „Alternativen“ oben; zusätzlich geprüft: Auth-Wege erst in A2 (spart ~45 Zeilen, verworfen: Client ohne Wege wertlos, Abweichung vom Epic-Zuschnitt); Swift- statt Python-Strukturtest (verworfen: Bundle kennt Zielzugehörigkeit nicht).

## Auftragsregeln (PO-Auftrag, gelten für jede Folgesitzung)
- Vertrag nur vom Zweig `claude/280-vertrag-claude-verbindung` lesen, nicht abweichen; main nachziehen, sobald PR #301 gemergt ist; eigenen PR erst danach.
- Höchstens 250 Zeilen App-Code; darüber: Arbeit unterbrechen und die Zahl nennen.
- Nichts auf Hennings Geräten.
- Übernommene Dateien nennen in Zeile 1 Herkunft (henemm/loose-ends, Stand df675ef) und Anpassung; Vorlage lokal unter `/Users/hem/Developer/loose-ends`.
- Schwere Läufe nur mit Sperren `/tmp/heavy-build.lock` und `/tmp/loose-ends-testlauf.lock` per `mkdir`; belegt heißt warten.
- Mit Opus laufen. Am Ende den Arbeitsbereich mit `herdr workspace close w11` schließen.
- Nebenfund: Wörter wie „stopp/anhalten“ in eingefügten Aufträgen setzen den Stop-Lock des Workflows (2026-12-06 passiert).
