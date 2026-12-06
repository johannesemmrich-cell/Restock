# Adversary Dialog — feat-288-claude-client
Spec: docs/specs/services/claude-service-client.md
Datum: 2026-12-06 12:07

## Checkliste
- [x] **AC-1:** GIVEN der Client hängt an `HTTPTransport` WHEN Tests laufen THEN ersetzt ein Fake den Transport; `URLSessionTransport` ist ephemeral und die einzige Stelle mit `URLSession`. Fehlerarten: Transportfehler (kein Netz, Zeitüberschreitung) → `unavailable`; 401 → `unauthorized`; 4xx außer 401/409/429 → `rejected(Int)`; 409 → `refused`; 429 → `tooManyRequests`; 5xx einschließlich 503 → `serverError(Int)` (T1–T4).
- [x] **AC-2:** GIVEN die Sitzung WHEN gespeichert THEN liegt sie nur im Schlüsselbund (Service `com.johannesemmrich.Restock.claude.session`), nie in `UserDefaults`; Speichern, Lesen, Überschreiben (= Update ohne vorheriges Löschen), Löschen und -34018 ≠ „abgemeldet“ sind über `FakeKeychain` belegt (T7–T9).
- [x] **AC-3:** GIVEN der Rundlauf gegen den echten Schlüsselbund mit eigener Test-Service-Kennung WHEN er läuft THEN stimmt Speichern/Lesen/Überschreiben/Löschen und er räumt auf; er überspringt sich nur bei -34018, mit sichtbarer Meldung (T10).
- [x] **AC-4:** GIVEN `RSClaudeEnabled` ist nicht ein echtes Bool `true` (fehlend, `false`, `"true"`, `1`) oder `RSServiceURL` fehlt, ist ungültig, ist `http` zu fremdem Host oder hat leeren Host WHEN `ClaudeService.client(info:transport:)` aufgerufen wird THEN ist das Ergebnis `nil` und ein zählender Transport hat 0 Aufrufe (T11, T12).
- [x] **AC-5:** GIVEN der Info-Wert im Bündel WHEN gelesen THEN ist `RSClaudeEnabled` Bool `false` und `RSServiceURL` nicht gesetzt, in `SmartCart/Generated-Info.plist` und gespiegelt in `project.yml` (T13).
- [x] **AC-6:** GIVEN der Quelltext WHEN geprüft THEN steht `URLSession` nur in `URLSessionTransport`, und es gibt keinen Rückfall auf eine feste Dienstadresse (T14).
- [x] **AC-7:** GIVEN die URL-Regel WHEN sie angewendet wird THEN gilt `https` mit Host; `http` nur zu `localhost`/`127.0.0.1` und nur unter `DEBUG` (T12).
- [x] **AC-8:** GIVEN `signIn`, `logout`, `deleteAccount` WHEN per Fake-Transport geprüft THEN gehen sie als `POST` an `auth/apple` (JSON mit genau `identityToken`, `nonce`, `code`; Antwort `sessionToken`), `auth/logout` und `auth/delete` (beide mit Bearer-Kopf, Erfolg 204) (T5, T6).
- [x] **AC-9:** GIVEN `scripts/test_claude_folder_targets.py` WHEN er `project.pbxproj` liest THEN stehen die Claude-Dateien nur in den Sources von `Restock`, die Tests nur in `RestockTests`, nie in `SmartCartWidgets`, `RestockShareExtension` oder `RestockUITests`; der Test steht in der CI-Liste „Strukturtests (Python)“ (T15).
- [x] **AC-10:** GIVEN jede übernommene Datei WHEN Zeile 1 gelesen wird THEN nennt sie Herkunft (henemm/loose-ends, Stand df675ef) und Anpassung; `ServiceClient.swift` nennt zusätzlich die Abweichung bei 5xx/503 und den fehlenden Rückfall-Dienst.
- [x] **AC-11:** GIVEN der Umfang WHEN gezählt wird THEN umfasst der App-Code höchstens 250 Zeilen (Testcode zählt nicht); wird die Grenze überschritten, wird die Arbeit unterbrochen und die Zahl genannt.
- [x] **AC-12:** GIVEN der Stand nach A1 WHEN die App läuft THEN gibt es keine Aufrufer, keine Oberfläche, kein Modellfeld, keinen CloudKit-Schema-Schritt und keine neue Berechtigung oder Entitlement-Änderung; die Bestandssuite bleibt grün, der Release-Build für den Simulator baut.
- [x] **AC-13:** GIVEN der Vertrag (Zweig `claude/280-vertrag-claude-verbindung`, Abschnitt „Was dieser Vertrag nicht regelt“) WHEN A1 umgesetzt ist THEN ist keine Festlegung des Vertrags berührt; es sind keine Formate für Abschrift, Auftrag oder Ergebnis angelegt.

## Dialog

### Runde 1
**Adversary:** Alle 13 Punkte einzeln geprüft (Quelltext gelesen, Testausgabe docs/artifacts/feat-288-claude-client/test-run-output.txt, Python-Strukturtest selbst gelaufen: 5 Tests OK, eigene Zeilenzählung per awk).

Confirmation: AC-1
Code reference: SmartCart/Claude/ServiceClient.swift:11
Evidence: `URLSession(configuration: .ephemeral)` in URLSessionTransport, einziger URLSession-Treffer außer Typname/Defaultargument (grep). send() bildet URLError.cancelled auf CancellationError, übrige URLError auf unavailable, 401/409/429, 500...599 auf serverError, Rest rejected ab (Zeilen 100-112). T1-T4 grün im Protokoll.
Status: CONFIRMED

Confirmation: AC-2
Code reference: SmartCart/Claude/KeychainSessionStore.swift:80
Evidence: save = add, bei Duplikat nur update, kein delete; load: NotFound -> nil, decode leer/Nicht-UTF-8 -> corruptData; jeder andere Status (-34018) -> keychain(status). Kein UserDefaults in SmartCart/Claude (grep). Service-Kennung Zeile 33. T7-T9 grün.
Status: CONFIRMED

Confirmation: AC-3
Code reference: SmartCart/Claude/KeychainSessionStore.swift:70
Evidence: Service im Initialisierer wählbar; T10 testT10_RoundTripAgainstRealKeychain lief (passed, nicht übersprungen) auf Restock-Validate-272.
Status: CONFIRMED

Confirmation: AC-4
Code reference: SmartCart/Claude/ServiceClient.swift:128
Evidence: isEnabled verlangt NSNumber mit CFBooleanGetTypeID; String "true" und Zahl 1 scheitern; serviceURL liefert nil bei fehlender/ungültiger/hostloser URL; client() erzeugt vorher nichts. T11/T12 grün mit zählendem Transport.
Status: CONFIRMED

Confirmation: AC-5
Code reference: SmartCart/Generated-Info.plist:36
Evidence: `<key>RSClaudeEnabled</key><false/>`, kein RSServiceURL; project.yml spiegelt es beim App-Ziel (Diff). T13 grün. Nur diese zwei Zeilen im Plist-Diff, keine neue Berechtigung.
Status: CONFIRMED

Confirmation: AC-6
Code reference: SmartCart/Claude/ServiceClient.swift:123
Evidence: Kein https://-Literal in SmartCart/Claude (grep), kein Rückfall; T14 grün.
Status: CONFIRMED

Confirmation: AC-7
Code reference: SmartCart/Claude/ServiceClient.swift:139
Evidence: https mit Host; http nur wenn allowsLocalHTTP (DEBUG) und Host localhost/127.0.0.1 (lowercased).
Status: CONFIRMED

Confirmation: AC-8
Code reference: SmartCart/Claude/ServiceClient.swift:48
Evidence: POST auth/apple mit genau drei Schlüsseln, leerer/fehlender sessionToken oder Nicht-JSON -> invalidResponse; logout/delete mit Bearer und Erfolg nur 204 (Zeilen 69-77). T5/T6 grün.
Status: CONFIRMED

Confirmation: AC-9
Code reference: SmartCart/Claude/SessionStore.swift:1
Evidence: pbxproj-Diff trägt die drei Dateien nur in eine Sources-Phase; Python-Test 5/5 OK (selbst gelaufen); ci.yml-Diff +1 Zeile in der Strukturtest-Liste.
Status: CONFIRMED

Confirmation: AC-10
Code reference: SmartCart/Claude/KeychainSessionStore.swift:1
Evidence: Zeile 1 aller drei Dateien nennt henemm/loose-ends df675ef und Anpassung; ServiceClient.swift:1 nennt 5xx/503 und fehlenden Rückfall-Dienst.
Status: CONFIRMED

Confirmation: AC-11
Code reference: SmartCart/Claude/ServiceClient.swift:1
Evidence: Eigene awk-Zählung: Code 75+114+48 = 237, Kommentar 9+20+7 = 36, leer 17+16+10 = 43, roh 316; stimmt mit den Angaben überein. Mit 4 Zeilen Plist/yml 241 <= 250. Zählt man Kommentare mit (273), wäre die Grenze überschritten; dort gilt die vorgegebene cloc-Konvention.
Status: CONFIRMED

Confirmation: AC-12
Code reference: SmartCart/Claude/SessionStore.swift:20
Evidence: Diff zur RED-Basis berührt nur SmartCart/Claude, Plist, project.yml, pbxproj, ci.yml, Artefakt; keine Entitlements, keine Models, kein CloudKit. Kein Aufrufer außerhalb von SmartCart/Claude (grep). Unit-Suite 888 Tests 0 Fehler, Release-Build erfolgreich laut Protokoll.
Status: CONFIRMED

Confirmation: AC-13
Code reference: SmartCart/Claude/ServiceClient.swift:68
Evidence: Nur Auth-Typen und -Wege; keine Abschrift-, Auftrags- oder Ergebnis-Formate. Vertragszweig selbst nicht geöffnet, A1 definiert nichts dazu.
Status: CONFIRMED

Finding:
  ID: F001
  Severity: LOW
  Category: spec_violation
  Code reference: SmartCart/Claude/ServiceClient.swift:125
  Description: Das Defaultargument `transport: any HTTPTransport = URLSessionTransport()` legt bei jedem Aufruf von client(info:) ein URLSession-Objekt an, auch wenn das Ergebnis nil ist.
  Spec requirement: Schalter und Fabrik - "Bei nil wird kein Transport angefasst."
  Conflict: Ein Objekt wird erzeugt, es entsteht aber kein Netzverkehr (ephemeral Session ohne Task); Wirkung nur formal, AC-4 (0 Aufrufe) bleibt erfüllt.
  Remediation: Transport als Optional übergeben oder Autoclosure, erst nach den Prüfungen erzeugen.

### Runde 2
**Adversary:** Randfälle gezielt: (a) Bool-Erkennung: Swift-Bool in [String: Any] wird als __NSCFBoolean erkannt, Int 1 nicht (T11/T12 mit echtem true grün). (b) URL mit Großbuchstaben HTTPS/LOCALHOST: scheme/host lowercased. (c) IPv6/leerer Host/Userinfo: ::1 wird abgelehnt (spec-konform); Userinfo-URLs werden akzeptiert, Spec verbietet das nicht. (d) logout mit 200 liefert rejected(200), spec-konform (nur 204). (e) Nicht-URLError-Fehler gehen unverändert durch (invalidResponse aus dem Transport bleibt erhalten). (f) Fehler tragen nie Token/Body/URL (testErrorsCarryNo..., SessionStoreError nur OSStatus). (g) Schlüsselbund: kein delete vor update, Update ohne Treffer wirft ohne Wiederholung; clear bei NotFound still. (h) Pbxproj: Claude-Gruppe unter SmartCart, nur eine Sources-Phase. Kein weiterer Befund; Frühkonvergenz bewusst durch Gegenprobe der Zahlen und des Strukturtests abgesichert.
**Implementierer:** n/a

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`). Keine Verdachtszeilen: kein Produktionsfeld wird in A1 geschrieben, es gibt keine Aufrufer.

## Verdict

VERDICT: VERIFIED

Tests: 888 passed (Unit), 28 neue, 0 failed, 0 übersprungen (T10 lief); Python 5 OK. Checklist 13/13.

## Geprüfte Dateien

- sha256:b7150dfa6f6ac9024c292b818322e20ada2c2f1dcdd774ccc0065f884196132d  SmartCart/Claude/KeychainSessionStore.swift
- sha256:0591fa9c5a8796a9a1e7f5ef93cc6a4f178547c0b52841cf4201bb3b93bef7c5  SmartCart/Claude/ServiceClient.swift
- sha256:8b67f12517af7f99ec87c6f5062cd8ad7b6fb22dc0665b5bd04c772c3edc3efd  SmartCart/Claude/SessionStore.swift
- sha256:4a56759d1c82556c1410718a28a2ee5b4eaf0f6a3424322cb63441c62a6b5423  SmartCart/Generated-Info.plist

## Prüfbasis

- base: 982b617466c4a6b435df5409629bb97f02028564
- blob:014beed0eb05909367b6705044c1bad61e2946c7  SmartCart/Claude/KeychainSessionStore.swift
- blob:7e933dab8b1d0cda43f9c477688444429c06c9ff  SmartCart/Claude/ServiceClient.swift
- blob:a269d7f790456f1325141564898460ebd2ad531d  SmartCart/Claude/SessionStore.swift
- blob:5cdfc545008dc7e121f06bd6b910472680c587eb  SmartCart/Generated-Info.plist
- fp:250c4c763c87ac98d94828010833c8a1ebd8052b69188a291667cb2a16e22733  SmartCart/Claude/KeychainSessionStore.swift
- fp:dfc683c2024870cd1ede0829337e54f53897773925d3be0a3cd43b3fc1fb8d69  SmartCart/Claude/ServiceClient.swift
- fp:8b439cb1fae727f129635e90d946147e722659910550873919ac9cd0aaea8378  SmartCart/Claude/SessionStore.swift
- fp:166948d9d5f4c7d84939c458ec81ef63dcd50d6ee5b5aeafab1021b5b80157e5  SmartCart/Generated-Info.plist

## Geprüfte Dateien

- sha256:b7150dfa6f6ac9024c292b818322e20ada2c2f1dcdd774ccc0065f884196132d  SmartCart/Claude/KeychainSessionStore.swift
- sha256:0591fa9c5a8796a9a1e7f5ef93cc6a4f178547c0b52841cf4201bb3b93bef7c5  SmartCart/Claude/ServiceClient.swift
- sha256:8b67f12517af7f99ec87c6f5062cd8ad7b6fb22dc0665b5bd04c772c3edc3efd  SmartCart/Claude/SessionStore.swift
- sha256:4a56759d1c82556c1410718a28a2ee5b4eaf0f6a3424322cb63441c62a6b5423  SmartCart/Generated-Info.plist

## Prüfbasis

- base: 982b617466c4a6b435df5409629bb97f02028564
- blob:014beed0eb05909367b6705044c1bad61e2946c7  SmartCart/Claude/KeychainSessionStore.swift
- blob:7e933dab8b1d0cda43f9c477688444429c06c9ff  SmartCart/Claude/ServiceClient.swift
- blob:a269d7f790456f1325141564898460ebd2ad531d  SmartCart/Claude/SessionStore.swift
- blob:5cdfc545008dc7e121f06bd6b910472680c587eb  SmartCart/Generated-Info.plist
- fp:250c4c763c87ac98d94828010833c8a1ebd8052b69188a291667cb2a16e22733  SmartCart/Claude/KeychainSessionStore.swift
- fp:dfc683c2024870cd1ede0829337e54f53897773925d3be0a3cd43b3fc1fb8d69  SmartCart/Claude/ServiceClient.swift
- fp:8b439cb1fae727f129635e90d946147e722659910550873919ac9cd0aaea8378  SmartCart/Claude/SessionStore.swift
- fp:166948d9d5f4c7d84939c458ec81ef63dcd50d6ee5b5aeafab1021b5b80157e5  SmartCart/Generated-Info.plist

## Geprüfte Dateien

- sha256:b7150dfa6f6ac9024c292b818322e20ada2c2f1dcdd774ccc0065f884196132d  SmartCart/Claude/KeychainSessionStore.swift
- sha256:0591fa9c5a8796a9a1e7f5ef93cc6a4f178547c0b52841cf4201bb3b93bef7c5  SmartCart/Claude/ServiceClient.swift
- sha256:8b67f12517af7f99ec87c6f5062cd8ad7b6fb22dc0665b5bd04c772c3edc3efd  SmartCart/Claude/SessionStore.swift
- sha256:4a56759d1c82556c1410718a28a2ee5b4eaf0f6a3424322cb63441c62a6b5423  SmartCart/Generated-Info.plist

## Prüfbasis

- base: 982b617466c4a6b435df5409629bb97f02028564
- blob:014beed0eb05909367b6705044c1bad61e2946c7  SmartCart/Claude/KeychainSessionStore.swift
- blob:7e933dab8b1d0cda43f9c477688444429c06c9ff  SmartCart/Claude/ServiceClient.swift
- blob:a269d7f790456f1325141564898460ebd2ad531d  SmartCart/Claude/SessionStore.swift
- blob:5cdfc545008dc7e121f06bd6b910472680c587eb  SmartCart/Generated-Info.plist
- fp:250c4c763c87ac98d94828010833c8a1ebd8052b69188a291667cb2a16e22733  SmartCart/Claude/KeychainSessionStore.swift
- fp:dfc683c2024870cd1ede0829337e54f53897773925d3be0a3cd43b3fc1fb8d69  SmartCart/Claude/ServiceClient.swift
- fp:8b439cb1fae727f129635e90d946147e722659910550873919ac9cd0aaea8378  SmartCart/Claude/SessionStore.swift
- fp:166948d9d5f4c7d84939c458ec81ef63dcd50d6ee5b5aeafab1021b5b80157e5  SmartCart/Generated-Info.plist
