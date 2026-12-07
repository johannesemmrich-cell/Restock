# Adversary Dialog — feat-289-apple-anmeldung
Spec: docs/specs/services/claude-kontozustand.md
Datum: 2026-12-07 01:25

## Checkliste
- [x] **AC-1:** GIVEN Anmelden, Abmelden und Konto löschen WHEN sie ausgeführt werden THEN laufen sie über `AccountState` und `ServiceClient`; Unit-Tests mit Fake-Dienst und Schein-Apple-Antwort decken Erfolg, Abbruch und Ablehnung durch die Tür (401 → `notAllowed`) ab (T5–T12).
- [x] **AC-2:** GIVEN die Übergangstabelle WHEN jede Zeile gegen `AccountState` geprüft wird THEN gilt für jeden Aufruf und jede Antwort (200, 401, 5xx, Transportfehler, 429, 409, 4xx, `invalidResponse`, Abbruch, Ablage scheitert, Doppelaufruf) der Folgezustand der Tabelle; 5xx einschließlich 503 und Transportfehler ergeben bei der Anmeldung `retryLater` (T3–T14). Ausgenommen ist die Zeile „Zufallsquelle fällt aus“ (ungetestet, siehe offene Grenzen).
- [x] **AC-3:** GIVEN die Nonce WHEN erzeugt THEN sind es 32 Zufallsbytes als base64url ohne Auffüllung (43 Zeichen); Apple bekommt SHA-256 als Kleinbuchstaben-Hex (64 Zeichen), der Dienst im Request den Rohwert, und der Hash des gesendeten Werts gleicht dem Wert aus `beginSignIn`; eine Nonce dient genau einem Request (T1, T2, T5, T8).
- [x] **AC-4:** GIVEN Zustand und Fehler WHEN als Text ausgegeben oder protokolliert THEN kommen Token, Nonce und Hashwert nie darin vor (T15).
- [x] **AC-5:** GIVEN der Start ohne Schalter und ohne Debug-Argumente (auch mit Schalter ohne gültige Adresse) WHEN `ClaudeService.account` aufgerufen wird THEN ist das Ergebnis `nil`, es gibt keinen Kontozustand und keinen Netzverkehr; `SmartCartApp` hält den Wert, ohne ihn in die Umgebung zu legen (T17, T19, T25).
- [x] **AC-6:** GIVEN gültige Debug-Argumente `-claudeDebugServiceForUITests` und `-claudeDebugSessionForUITests` WHEN `debugService` und `account` laufen THEN entsteht ein `AccountState` mit Testsitzung im Speicher; nicht gültig ist jede Adresse außer `http` zu `localhost`/`127.0.0.1` mit Port, ohne Benutzer, Query und Fragment und mit leerem Pfad oder nur `/`, sowie jedes leere Token (T16, T18).
- [x] **AC-7:** GIVEN der Release-Build WHEN er gebaut und per `strings` durchsucht wird THEN stehen die beiden Argumentnamen nicht im Binary; im Quelltext stehen sie nur in `#if DEBUG` (T19, Beleg `docs/artifacts/feat-289-apple-anmeldung/release-strings-check.txt`).
- [x] **AC-8:** GIVEN der Debug-Weg WHEN er läuft THEN wird nie eine Ablage außerhalb des Speichers angelegt (`persistentStore` nie angefordert, Schlüsselbund unverändert); deshalb gibt es kein Aufräum-Argument; das Issue-Kriterium „Aufräumer im `tearDown()`“ ist bewusst zu „hinterlässt nichts, durch Test belegt“ geschärft (T18).
- [x] **AC-9:** GIVEN ein per Umgebungsvariable geschalteter Lauf mit echtem `URLSessionTransport` gegen `server/scripts/dev-up.sh` WHEN er läuft THEN belegt er die Kette Kontozustand → HTTP → lokaler Dienst: Testsitzung `GET /app/ping` 204; Anmelden im Testmodus 503 → `retryLater`; Abmelden (danach `ping` mit demselben Token 401) und Konto löschen (204, `signedOut`, danach `ping` 401) je in einem eigenen Start; er überspringt sich ohne Umgebungswert und ist kein Tor; Protokoll unter `docs/artifacts/feat-289-apple-anmeldung/` (T20).
- [x] **AC-10:** GIVEN `scripts/test_claude_folder_targets.py` WHEN er `project.pbxproj` liest THEN stehen die sechs Claude-App-Dateien nur in den Sources von `Restock`, die Testdateien nur in `RestockTests`, nie in `SmartCartWidgets`, `RestockShareExtension` oder `RestockUITests` (T21).
- [x] **AC-11:** GIVEN jede übernommene Datei WHEN Zeile 1 gelesen wird THEN nennt sie Herkunft (henemm/loose-ends, Stand df675ef) und Anpassung; `AccountState.swift` nennt zusätzlich die Abweichung bei 5xx und den fehlenden `withSession` (T22).
- [x] **AC-12:** GIVEN die Fähigkeit „Mit Apple anmelden“ WHEN A2 abgeschlossen wird THEN kommt `applesignin` in keiner Entitlements-Datei, nicht in `project.yml` und nicht in `project.pbxproj` vor (T23), die Signatur ist unverändert und `release-build` in der CI bleibt grün; der Betriebsschritt (Fähigkeit an der App-ID, Entitlement in alle Konfigurationen, Signatur-Nachweis, nur auf Wort des PO) steht als Kommentar an #296 und als Hinweis an #290 (Prozessschritt, in der Definition of Done abgehakt).
- [x] **AC-13:** GIVEN der Umfang WHEN gezählt wird THEN umfassen die drei neuen Dateien in `SmartCart/Claude/` zusammen höchstens 240 physische Zeilen (Leerzeilen und Kommentare zählen mit) und `SmartCartApp.swift` höchstens 10 Zeilen Änderung (hinzugefügte plus gelöschte), insgesamt höchstens 250 (Testcode zählt nicht mit); wird die Grenze überschritten, wird die Arbeit unterbrochen und die Zahl genannt (T24, Beleg `git diff --numstat origin/main -- SmartCart`).
- [x] **AC-14:** GIVEN der Stand nach A2 WHEN die App läuft THEN gibt es keine Oberfläche, keinen Aufruf von AuthenticationServices, kein `withSession`, `AccountState` ist nicht per `.environment(` gereicht (T25) und keine Entitlement-Änderung (T23); die Bestandssuite bleibt grün. Ohne eigenen Test, beim Abschluss am Diff geprüft: kein UI-Test-Ersatzdienst, kein Modellfeld (sonst schlägt `MirroredSchemaSnapshotTests` an), kein CloudKit-Schema-Schritt.
- [x] **AC-15 (Prozesstor, ohne Test):** GIVEN der Ablauf WHEN der eigene PR eröffnet werden soll THEN ist PR #309 (Dienst, #282) bereits auf `main` (`gh pr view 309 --json state` zeigt `MERGED`); vorher wird nur im Arbeitsordner gearbeitet. Das ist eine technische Entscheidung des Tech Lead, keine PO-Frage.

## Dialog

### Runde 1
**Adversary:** Übergangstabelle gegen AccountState gelesen, Diff gegen Vorlage df675ef gezogen (Nonce, AccountState, AccountWiring). Befunde:

Finding F001: Debug-Adresse nimmt unmögliche Ports an (`http://localhost:0`, `http://localhost:99999`; per Swift-Skript mit derselben URLComponents-Logik nachgestellt: beide true). Spec AC-6 verlangt nur „mit Port“, daher kein Verstoß, nur Debug.
  Severity: LOW
  Category: edge_case
  Code reference: SmartCart/Claude/AccountWiring.swift:22
  Spec requirement: AC-6 (Port vorhanden)
  Remediation: optional `(1...65535).contains(port)`.

Finding F002: Kopfzeile von Nonce.swift sagt „Logik unverändert“, aber die statische Funktion `Nonce.hash(_:)` der Vorlage ist entfernt (hashed inline). Kein Aufrufer in Restock (grep), Verhalten gleich.
  Severity: LOW
  Category: spec_violation
  Code reference: SmartCart/Claude/Nonce.swift:1
  Spec requirement: AC-11 (Zeile 1 nennt Anpassung)
  Remediation: Kopfzeile um „ohne static hash“ ergänzen.

Finding F003: AccountState-Kopfzeile nennt die Abweichung bei 5xx und withSession (AC-11 erfüllt), nicht aber die Umstellung von `dropSession(_:during:)` auf `dropSession(_:)` und das neue `clearStore()` (rein intern, verhaltensgleich bis auf Logtext).
  Severity: LOW
  Category: anti_pattern
  Code reference: SmartCart/Claude/AccountState.swift:1
  Spec requirement: AC-11
  Remediation: Kopfzeile ergänzen (optional).

Geprüft ohne Befund: 5xx/503/Transport → retryLater (AccountState.swift:141), 401 → notAllowed, 429/409/4xx/invalidResponse/sonstige → signedOut (Z. 143-146), Abbruch → signedOut ohne lastProblem; Ablage scheitert → signedOut (Z. 57-60); Doppelaufruf: beginSignIn nur aus drei Zuständen (Z. 35), completeSignIn setzt nonce vor dem await auf nil (Z. 46, Einmaligkeit, Hauptakteur); signOut sperrt in signingIn/deleting (Z. 72), leert vor dem Request (Z. 77); deleteAccount nur aus signedIn, 401 → dropSession nur bei gleichem Token (Z. 112-118), Abbruch → signedIn ohne Problem. Nonce: 32 Byte, base64url ohne Padding, SHA-256 Hex klein, Zufallsfehler wirft (Nonce.swift:16-24, 30). Keine Log-/Fehlerzeile enthält Token oder Nonce (nur Typ-/Fallname, Z. 58, 83, 105, 124, 133, 144; `caseName` gibt bei serverError nur den Statuscode). Keine Persistenz im Debug-Weg: `persistentStore` ist autoclosure und wird nur nach dem Debug-Zweig ausgewertet (AccountWiring.swift:36-41). Debug-Argumente stehen nur innerhalb `#if DEBUG` (AccountWiring.swift:11-25, grep: nur Z. 17/18). Debug-Randfälle per Skript: Userinfo, Query (auch leeres `?`), Fragment, Pfad `//`, `localhost.`, https, `[::1]`, fremder Host mit `@`, `127.1` alle abgelehnt; fehlender Port ohne Test im Skript, `parts.port != nil` prüft es (Z. 22); leeres/Leerzeichen-Token abgelehnt (Z. 19). Verdrahtung: SmartCartApp.swift:14-27 hält `@State`, kein `.environment(`, kein AuthenticationServices, kein applesignin (grep leer). Zeilenbudget: 154+43+31 = 228 ≤ 240, SmartCartApp +4/-0, gesamt 232 ≤ 250. pbxproj: nur Sources von Restock (6 Zeilen), `test_claude_folder_targets.py` OK. PR #309 MERGED (AC-15).
**Implementierer:** (nicht anwesend, Kontext isoliert)

### Runde 2
**Adversary:** Gezielt zerbrechen versucht: (a) completeSignIn mit Token aber Ablage lädt, Token wird nie geloggt; (b) signOut aus retryLater/notAllowed mit Token: erlaubt, ok; (c) deleteAccount während signingIn: `guard status == .signedIn` blockt; (d) beginSignIn zweimal: zweiter wirft notPossibleNow, offene Nonce bleibt; (e) cancelSignIn nach Start von completeSignIn: nonce schon nil, wirkungslos, richtig; (f) debugService unter Release: `return nil`, Parameter `allowsLocalHTTP` ungenutzt aber ohne Wirkung; (g) SmartCartApp: `State(initialValue:)` im init, `ClaudeService.account` ist @MainActor, App-init läuft auf dem Hauptakteur (Build und 941 Tests grün). Kein weiterer Befund. Bei eingeschaltetem Schalter liest `AccountState.init` den Schlüsselbund beim Start (Spec: „liest die Ablage einmal“, gewollt).
Unit-Lauf: test-run-output.txt: 941 Tests, 0 Fehler, 1 übersprungen (AccountLiveServiceTests T20, gated, spec-konform, kein Tor).
**Offen (Beweise fehlen im Artefaktordner):** AC-7 (`release-strings-check.txt`) und AC-9 (`live-lauf.txt`) liegen nicht vor; AC-12 „release-build in CI grün“ ist lokal nicht belegbar.
**Implementierer:** (nicht anwesend)

### Runde 3
**Adversary:** Nachgereichte Belege und Korrekturen geprüft.
- AC-7: release-strings-check.txt: Release-Build (Signatur wie ci.yml) BUILD SUCCEEDED, `strings` beider Argumentnamen im Release-Binary 0, im Release-Bundle 0 Dateien; Gegenprobe Debug: je 1 Treffer in Restock.debug.dylib. PROVEN.
- AC-9: live-lauf.txt: beide Fälle (logout, delete) gegen dev-up.sh ausgeführt, je `passed`, nicht übersprungen, Exit 0, Wegwerf-Ordner entfernt. PROVEN.
- Beide Belege entstanden laut Angabe vor einer reinen Kommentaränderung (Zeile 1). Prüfung: SmartCart/Claude/Nonce.swift und AccountState.swift unverändert bis auf Zeile 1 (Gesamtzeilen weiter 228, Kopfzeilen nennen jetzt `hash(_:)` bzw. `during:`/`clearStore()`); 31 Tests der drei Klassen danach grün (t2.log). Ein Kommentar kann das Binary nicht ändern, Beleg bleibt gültig.

Finding:
  ID: F001
  Severity: LOW
  Category: edge_case
  Code reference: SmartCart/Claude/AccountWiring.swift:22
  Description: Debug-Adresse akzeptiert Port 0 und 99999.
  Spec requirement: AC-6 verlangt nur "mit Port".
  Conflict: kein Verstoß; nur DEBUG, dev-up.sh nutzt echte Ports. AKZEPTIERT.
  Remediation: optional Portbereich prüfen.

Finding:
  ID: F002
  Severity: LOW
  Category: spec_violation
  Code reference: SmartCart/Claude/Nonce.swift:1
  Description: Kopfzeile behauptete "Logik unverändert" trotz entfernter hash(_:).
  Spec requirement: AC-11
  Conflict: behoben, Zeile 1 nennt die Abweichung jetzt. GESCHLOSSEN.
  Remediation: erledigt.

Finding:
  ID: F003
  Severity: LOW
  Category: anti_pattern
  Code reference: SmartCart/Claude/AccountState.swift:1
  Description: Kopfzeile nannte dropSession-/clearStore-Änderung nicht.
  Spec requirement: AC-11
  Conflict: behoben. GESCHLOSSEN.
  Remediation: erledigt.

Code reference: SmartCart/SmartCartApp.swift:26 (unverändert, +4 Zeilen, nur @State und account()-Aufruf)
**Implementierer:** (nicht anwesend)

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`)

## Verdict

AC-1 bis AC-11, AC-13 bis AC-15 PROVEN. AC-12: kein applesignin/Entitlement-Änderung belegt; Grün von release-build in der CI erst im PR sichtbar (lokaler Release-Build mit CI-Signatur grün).

Confirmation:
  AC: AC-2
  Code reference: SmartCart/Claude/AccountState.swift:138
  Evidence: signInStatus bildet 401/unavailable/serverError/Abbruch/Rest wie Tabelle ab.
  Status: CONFIRMED

Confirmation:
  AC: AC-3
  Code reference: SmartCart/Claude/Nonce.swift:16
  Evidence: 32 SecRandom-Bytes, base64url ohne Padding, SHA-256 Hex.
  Status: CONFIRMED

Confirmation:
  AC: AC-5
  Code reference: SmartCart/SmartCartApp.swift:26
  Evidence: account() liefert nil ohne Schalter/Argumente; Wert nur in @State, kein .environment(.
  Status: CONFIRMED

Confirmation:
  AC: AC-8
  Code reference: SmartCart/Claude/AccountWiring.swift:36
  Evidence: Debug-Zweig nutzt InMemorySessionStore, persistentStore als autoclosure nie ausgewertet.
  Status: CONFIRMED

═══════════════════════════════════════
VERDICT: VERIFIED
═══════════════════════════════════════
Nur LOW-Befunde (F001 akzeptiert, F002/F003 behoben). AC-7 und AC-9 belegt. 941 Tests, 0 Fehler, 1 übersprungen (T20, im Live-Lauf je Fall ausgeführt).

## Geprüfte Dateien

- sha256:6e16e081efe08925c80b9feca0e1be36ba13cb5fd43463217cefa4c042ff0629  SmartCart/Claude/AccountState.swift
- sha256:336b3f69cd8d631f6bb3172c7b6ca590527f050252e7137542ecfa61d29be5c5  SmartCart/Claude/AccountWiring.swift
- sha256:bff64f857fd0dc12fef41da3a7297b0994ada386ee295a67e81cb886cf029294  SmartCart/Claude/Nonce.swift
- sha256:bec2c59dce69102ac55ac612514b8e20907a3dda7e0aaed6fed2da16a44239ce  SmartCart/SmartCartApp.swift

## Prüfbasis

- base: 3792a6670032440c34f40be3c9ef7dd2d59fb242
- blob:9e99f0e95c2d168f1d680ddec3f590684e08d9b9  SmartCart/Claude/AccountState.swift
- blob:d237cfd3a675cb8b9681c57068f6deae5651b165  SmartCart/Claude/AccountWiring.swift
- blob:4064ab2d21e8eb173bcabcb1ef02525752f0aad7  SmartCart/Claude/Nonce.swift
- blob:fd6e3be36382e6470a36ad4ad205bacf9079b0bd  SmartCart/SmartCartApp.swift
- fp:058011bf9b6330f3d0240bdb01327f5f73a1aa03f709c19c57209545a2fb6054  SmartCart/Claude/AccountState.swift
- fp:3e294344464ff67be995a96e87d8970a4e996f15bb343a3528a06b9c6d00ec83  SmartCart/Claude/AccountWiring.swift
- fp:4045bc398301508e11b1563d48823de10b53ea032424757d61ad681dbb36e596  SmartCart/Claude/Nonce.swift
- fp:3178bf205c16c410d0c2068a41217a73c48736fb6f245c4f15276df9840ce961  SmartCart/SmartCartApp.swift
