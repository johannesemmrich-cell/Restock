# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Rollen und Zusammenarbeit (PO-Vorgabe 2026-11-08, gilt für jede Sitzung, auch Cloud)

- **Henning ist Product Owner, kein Programmierer**; er schaut nie in Git, PRs oder CI. Antworten an ihn: einfache Sprache, Ergebnis statt Mechanik, Fachbegriffe kurz übersetzt.
- **Claude ist Tech Lead** und entscheidet technisch selbst, nach etablierter Praxis, den Specs, ADRs und früher getroffenen Entscheidungen (Issues, Doku) dieses Repos. Keine Abkürzungen, keine ungetesteten Experimente am Live-System; nur bei echten Produkt-Zielkonflikten Optionen mit begründeter Empfehlung vorlegen.
- **Git ist allein Claudes Sache:** Branch, Commit, Push, PR, CI abwarten, Merge, Deploy, Issues, ohne Rückfrage und ohne Bericht darüber. Das hebt die Standardvorsicht („Commit/Push nur auf Nachfrage") und jede Vorlage „Merge bleibt beim PO" für dieses Repo ausdrücklich auf. Andere Sitzungen/Instanzen sind ebenfalls Claude Code; nie Arbeit an den PO abgeben.
- **Den PO fragen nur zu Produktentscheidungen** (Freigabe von Anforderungen, fachliche Zielkonflikte), per `AskUserQuestion`, nie als Freitext. Tooling, Git, Hooks, Server-Mechanik klärt Claude selbst.
- **Aufgaben nur als GitHub-Issues** in diesem Repo; ein Issue erst schließen, wenn es end-to-end erledigt ist.
- **Form der Antworten an den Product Owner (jede Antwort, auch nach langer Arbeit):** Das Ergebnis steht zuerst, in ein bis zwei Sätzen, danach nur, was er entscheiden oder tun muss. Keine Dateinamen, Commit- oder PR-Nummern, Testzahlen, Werkzeug- oder Funktionsnamen, außer er fragt danach. Was nicht geklappt hat, in einem Satz mit dem nächsten Schritt. Kurze Absätze, keine langen Listen und Tabellen; Fachwörter, die sich nicht vermeiden lassen, in einem Halbsatz erklären. Technische Einzelheiten gehören in das Issue oder den Pull Request, nicht in den Chat.

Projektfakten für Cloud-Sitzungen (stehen sonst nur im persönlichen Gedächtnis): Tests auf Hennings Geräten (iPhone, Watch) nur auf sein ausdrückliches „jetzt ist ein Test möglich“, Simulator und Rechner sind frei. Neue Aufgaben beginnen mit `/00-intake #<N>`. UI-Änderungen (Screen, Zeile, Sheet, Banner) zeigt Claude vor der Spec als Entwurfsvorschau (hell/dunkel, mit Alternative). Außenwirksame Schritte bei Apple (Einreichen, Upload, Preise) nur auf ausdrückliches Wort des PO, eingereicht wird nie von selbst; jeder TestFlight-Upload bekommt einen „Was testen?“-Text, den Henning vorher sieht.

## Wie diese Datei gepflegt wird

Diese Datei wird in jede Sitzung geladen und enthält nur, was bei **jeder** Arbeit gelten muss: Regeln, Stolperfallen, Befehle, Wegweiser. Der ausführliche Stand je Funktion und Issue steht in der jeweiligen Spec unter `docs/specs/` und gesammelt in `docs/context/projektwissen.md` (dorthin am 2026-12-07 wortgleich aus dieser Datei ausgelagert).

- Neue Funktion oder neuer Befund: Einzelheiten (Testnamen, Läufe, offene Grenzen) in die Spec, dazu höchstens ein Absatz mit Verweis in `docs/context/projektwissen.md`.
- Hierher nur eine neue **dauerhafte Regel oder Stolperfalle**, als ein Satz mit Verweis. Keine Lauf-Nummern, keine Testzahlen, keine Änderungsgeschichte.

## Build und Tests

```bash
# Simulator-Build
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -scheme Restock -project Restock.xcodeproj \
             -destination 'generic/platform=iOS Simulator' \
             build 2>&1 | grep -E "error:|BUILD SUCCEEDED|BUILD FAILED"
```

- **iOS 18+, Swift 5.9, SwiftUI + SwiftData, keine Fremdabhängigkeiten.** Quellcode in `SmartCart/` (Models, Services, Views, Intents, Claude), Unit-Tests in `RestockTests/`, UI-Tests in `RestockUITests/`.
- Unit-Tests über `scripts/qa-unit-tests.sh` (nimmt die Sperren, Gerät `Restock-Validate-iMac` bzw. `Restock-Validate`). Schwere Läufe (xcodebuild, Simulator) nie parallel, auch nicht projektübergreifend: Sperren `/tmp/heavy-build.lock` und `/tmp/loose-ends-testlauf.lock` per `mkdir`, fremde Sperren nie anfassen.
- Sonderläufe mit eigenem Skript und Wegwerf-Simulator: `scripts/run-share-extension-uitest.sh` (Teilen-Erweiterung), `run-notification-permission-uitest.sh`, `run-appintents-uitest.sh`, `run-ai-eval.sh`, `run-ai-price-eval.sh`, `run-claude-weckruf-walkthrough.sh`, `run-claude-settings-walkthrough.sh` (Einstellungsabschnitt Claude gegen `server/scripts/dev-up.sh`, nur auf committetem Stand), `run-claude-resignin-live.sh` (neue Anmeldung sendet die Abschrift wieder, gegen `server/scripts/dev-up.sh`), `run-claude-limits-live.sh` (doppelte Kennungen und 3000 Artikel gegen `server/scripts/dev-up.sh`), `run-claude-abmelden-nachholen-walkthrough.sh` (Abmelden offline wird nachgeholt).
- Das Scheme setzt für Tests `language="de"`/`region="DE"`; UI-Tests prüfen deutschen Anzeigetext, Textänderungen können sie brechen.
- Python-Strukturtests `scripts/test_*.py` laufen in der CI im Schritt „Strukturtests (Python)“; neue gehören in diese Liste.
- „Executed 0 tests … TEST SUCCEEDED“ ist kein Grün: Nachweise prüfen Testzahl, Fehlschläge und Abbrüche.

## Stolperfallen im Code

- **Neue `.swift`-Datei** in `Restock.xcodeproj/project.pbxproj` an vier Stellen eintragen: `PBXBuildFile`, `PBXFileReference`, `PBXGroup`, `PBXSourcesBuildPhase` (eindeutige 24-stellige Hex-UUIDs). Was `ShoppingItem.swift` braucht, gehört auch ins Widget- und Teilen-Ziel.
- **Neues `@Model`** in den `ModelContainer` aufnehmen. Jeder Prozess (App, Siri, Widget, Teilen-Erweiterung) öffnet den Speicher nur über `SharedModelContainer.make()`; vor Änderungen den Warnkommentar oben in der Datei lesen (früherer Datenverlust, Issue #4).
- **In-Memory-Container in Tests** immer mit `cloudKitDatabase: .none`, sonst stürzt der Test-Host unter iOS 27 ab (erzwungen durch `scripts/test_inmemory_containers_no_cloudkit.py`).
- **CloudKit-Schema:** Neue Felder an gespiegelten `@Model`-Typen (`MirroredSchemaSnapshotTests` schlägt an) oder an den öffentlichen Records `SharedStore`/`CommunityPrice` in `docs/cloudkit/private-schema-aktuell.ckdb` nachtragen, Development per `cloudkit-schema.yml` (`import-development`) einspielen und **vor dem nächsten TestFlight-Upload nach Production deployen**, sonst lehnt CloudKit in TestFlight jedes Speichern ab. Den Schritt aus einer freigegebenen Spec selbst erledigen, nicht erfragen.
- **Texte** nur über `String(localized:)`; Schlüssel in `de.lproj` und `en.lproj` gleich (`LocalizationKeyParityTests`); in `.strings` nie `\u{…}`.
- `SmartCart/Models/PriceCatalogEntries.swift` ist erzeugt (`scripts/build-price-catalog.py` aus `data/price-catalog/catalog.json`), nie von Hand ändern.
- Die Kategorie-Erkennung läuft über `KeywordIndex` (liegt in App-, Widget- und Teilen-Ziel); wer Stichwortlisten oder die Suche ändert, hält `RestockTests/KeywordReference.swift` als unabhängigen Vergleich aktuell und prüft `storeTypeFlags(forLowercased:)` mit (Spec `assignment-service-keyword-index.md`).
- Siri-Phrasen enthalten keine `\(\.$parameter)`-Platzhalter für `String`-Parameter.
- Code, der nur unter `#if DEBUG` übersetzt, fällt erst im CI-Job `release-build` auf. DEBUG-Testhilfen dürfen nicht im Release-Binary landen (Nachweis per `strings`).
- In 1.0 abgeschaltet, nicht versehentlich einschalten: Open Prices beitragen (`OpenPricesContribution.isAvailable = false`, App Review 2.1), KI-Preisschätzung (bis zum Nachweis).
- Claude-Verbindung eingeschaltet (PO 2026-12-09, #344): `RSClaudeEnabled` `true` und `RSServiceURL` in der Quelle, jeder TestFlight-Lauf prüft das am Archiv.

## Stolperfallen in UI-Tests

- Testdaten säen DEBUG-Launch-Argumente in `SmartCartApp.swift` über den echten Datenweg. Der App-Group-Container überlebt den Test: **jede säende Klasse räumt im `tearDown()` mit ihrem eigenen Aufräum-Argument auf.**
- **Argument-Domain-Falle:** Ein Launch-Argument wie `-developerMode`, `-notificationsEnabled` oder `-hasCompletedOnboarding` überlagert jedes Schreiben der App unter diesem Schlüssel. Tests, die genau diesen Schlüssel von der App schreiben oder löschen lassen, übergeben ihn nie.
- Gesäte Tests starten über `UITestLaunch.start` (zweiter Start mit Gegenprobe; der erste Start kommt unter Last gelegentlich ohne Argumente an). Warten mit den Hilfen aus `UITestWait.swift` (`waitUntilHittable()`, `waitForLabel(contains:)`, 20 s), nie mit 5-s-`expectation`. Den Bearbeiten-Dialog über `UITestItemEditor.open` öffnen, nie per Tipp auf den Namen (der Tipp hakt ab).
- Tests, die einen Bon speichern, übergeben `-communityPricesNoticeShown YES` **und** `-discardCommunityPricesForUITests` (keine Fremddaten in CloudKit; Strukturtest prüft das).
- `-forceContainerFailureForUITests` löscht Store-Dateien: nur im Test-Simulator.
- Alle Launch-Argumente mit Zweck: `docs/context/projektwissen.md` und die Specs unter `docs/specs/ui-tests/`.

## CI

- `.github/workflows/ci.yml`: Unit-Job, `release-build`, `share-extension` und die UI-Suite in fünf Teilen A–E mit je 90 min Limit. Die Klassenlisten `HEAVY_CLASSES` (A), `SOLO_CLASSES` (C), `EXTRA_CLASSES` (D) und `OWN_CLASSES` (E) stehen nur dort; neue Klassen landen automatisch in B, lange Klassen gleich in eine eigene Liste. Ein roter UI-Test wird genau einmal einzeln wiederholt; nie `-retry-tests-on-failure -test-iterations 2`.
- Pfadprüfung: Ohne app-relevante Änderung laufen die macOS-Jobs als Linux-Hülle. Neue Schritte in macOS-Jobs brauchen `if: env.RUN_MACOS != 'false'`; liest ein Swift-Test einen weiteren Doku-Pfad, gehört er in `KEEP_DOC_PREFIXES` (`scripts/ci_changed_paths.py`).
- Der Dienst hat einen eigenen Ablauf `.github/workflows/server.yml`; `Server` nie als Pflicht-Check führen.
- CI und TestFlight laufen auf dem Runner `xcode-27`, fest mit Xcode 27.2 und iPhone 17 / iOS 27.2; die Version steht in `scripts/ci-select-xcode.sh` und `scripts/ci-pick-simulator.sh`, zum Nachziehen beide Skripte, die Strukturtests und diese Zeile gemeinsam ändern (`docs/testflight-setup.md`).
- Die Xcode-Version der CI kann älter sein als die lokale: alle Testjobs rot, Release grün heißt meist Swift-Syntax, im Log nach `error:` suchen.

## Auslieferung und App Store

- TestFlight über `.github/workflows/testflight.yml` (`dry_run` als Standard, Upload nur von `main`); Einrichtung und Ablauf in `docs/testflight-setup.md`. `CURRENT_PROJECT_VERSION` in `project.pbxproj` und `project.yml` steht auf dem zuletzt hochgeladenen Build, jeder Upload setzt die nächste Nummer ausdrücklich.
- Upload, Einreichen, Preise und jeder Schreibschritt in App Store Connect nur auf Hennings ausdrückliches Wort. Die Skripte `scripts/asc_*.py` schreiben nie ohne `--apply` und haben einen festen Pfad-Zaun; `asc_lib.ALLOWED` nicht ohne Grund erweitern.
- Datenschutz: Manifest `SmartCart/PrivacyInfo.xcprivacy`, `PrivacyManifestTests`, `LegalView` und der App-Privacy-Fragebogen ändern sich gemeinsam; `LegalView.privacyPolicy` und `docs/appstore/datenschutz.md` bleiben wortgleich. Store-Texte stehen in `docs/appstore/{de,en}.md`.

## Design-Konventionen

- Haptik nur über `Haptics.impact(…)`/`Haptics.success()`. Farben nur über die Tokens aus `DesignSystem.swift` (`Color.brand`, `.success`, `.warning`, `.destructive`, `LinearGradient.brand`); `Color.amber` muss in beiden Modi WCAG AA erreichen (Test vorhanden).
- Karten mit `.cardStyle()`. Jede Vollbild-Ansicht trägt `.devFeedback(context: "…")`, `StoreDetailView` mit Ladennamen.
- Sichtbare Änderungen brauchen vorher eine Entwurfsvorschau hell/dunkel mit Alternative (`docs/artifacts/<workflow>/`).

## Claude-Verbindung (App und Dienst)

- Verbindlich für alle Wege, Beispiele und Werkzeuge ist der Vertrag `docs/vertrag/claude-verbindung.md` (Beispiele und Schema unter `contracts/claude/`), Grundsatzentscheidung in `docs/adr/0001-claude-verbindung.md`. Entscheidungen von Loose Ends übernehmen, nichts neu erfinden.
- App-Seite in `SmartCart/Claude/` (nur App-Ziel), der Einstellungsabschnitt in `SmartCart/Views/Settings/ClaudeAccountSection.swift`. Dienst in `server/`: Node 26 und TypeScript ohne Build-Schritt, Postgres 18, Laufzeit-Abhängigkeiten exakt gepinnt (`pg`, seit #284 `oidc-provider` und `@modelcontextprotocol/server`). Tests gegen echtes Postgres mit `server/scripts/test-local.sh` (Mac) bzw. `server/scripts/test-docker.sh` (Server); Testmodus für den Simulator `server/scripts/dev-up.sh`.
- Das Sitzungs-Token gibt nur `AccountState.withSession` heraus; Sender und Trigger lesen die Ablage nie selbst, und ein Lesefehler der Ablage heißt nie „abgemeldet“ (`docs/specs/services/claude-abschrift-senden.md`).
- Aufträge führt nur `OrderExecutor` aus, erst speichern, dann Ledger (Zeilen-Ledger bei `add_items`, zusätzlich Ergebnis-Ledger je `orderID` für alle Arten, `docs/specs/services/claude-auftraege-ergebnis-ledger.md`); abgeholt wird nur auf Start und Vordergrund, nie auf Speichern (`docs/specs/services/claude-auftraege-abholen.md`). Das gilt für alle sechs Arten (Spec `docs/specs/services/claude-auftraege-ausfuehren.md`); jedes Verschieben eines Artikels in einen anderen Laden, auch aus Ansichten, geht über `ShoppingItem.move(to:)`, und jede Änderung an einem Artikel setzt `lastModified`, sonst greift der erwartete Stand nicht.
- Zwei getrennte Türen (#284): Das Sitzungstoken der App gilt nur an `/app/*` und `/auth/*`, ein Claude-Token (OAuth) nur an `/mcp`; neue App-Wege kommen in den Kreuz-Test `server/test/anmeldung-kreuz.test.ts`. Die Wege des Ausstellers (`/oauth/*`, Discovery) zweigen vor `bridge()` ab und stehen nicht in `ROUTES`. Jede Antwort des Dienstes trägt `cache-control: no-store`, auch eine neue Antwort außerhalb der `ROUTES` (#314).
- Kontosperre (#310, Spec `docs/specs/services/claude-dienst-kontosperre.md`): Die Tür (`ALLOWED_APPLE_SUBS`) regelt nur das Anmelden, `accounts.blocked_at` den Zugang eines einzelnen Kontos. Jeder neue Weg unter `/app/*` prüft direkt nach der Sitzung `isBlocked` (403, nie 401, sonst verliert die App „Konto löschen“); `/auth/logout` und `/auth/delete` bleiben auch gesperrt nutzbar.
- Aufträge (#286, Spec `docs/specs/services/claude-dienst-auftraege.md`): Die Form prüfen allein die Vertragsschemata (`orders.ts`), Zeitpunkte setzt der Dienst aus seiner Uhr als Argument, nie mit `now()` der Datenbank; sonst sind Rückholung (10 min) und Verfall (7 Tage) nicht prüfbar.
- Neue Tabelle mit `account_id`: in `deleteAccount` (`accounts.ts`) und `server/test/fixtures.ts` eintragen. Neues Schema-Wort im Vertrag: `schema.ts` erweitern. Migrationen `server/migrations/NNN_name.sql` lückenlos.

## Wegweiser

| Thema | Wo |
|---|---|
| Ausführlicher Stand je Funktion | `docs/context/projektwissen.md` |
| Datenmodell, Preise, Kategorien, Gänge | `docs/specs/models/` |
| Services (Nachkauf, Bon, Sync, Community, iCloud) | `docs/specs/services/` |
| Ansichten (Paywall, Gänge einrichten, Rechtstexte) | `docs/specs/views/` |
| UI-Test-Durchgänge und Launch-Argumente | `docs/specs/ui-tests/`, `docs/specs/testing/` |
| CI (Teile A–E, Pfadprüfung, TestFlight, CloudKit-Ablauf) | `docs/specs/ci/` |
| App Store Connect, Screenshots, Kopfbild | `docs/specs/appstore/`, `docs/appstore/` |
| Claude-Verbindung | `docs/vertrag/`, `docs/adr/`, `contracts/claude/` |
| Warenkunde Drogerie/Baumarkt | `docs/context/warenkunde-drogerie-baumarkt.md` |

## BACKLOG.md und GitHub Issues

GitHub Issues sind die Aufgaben, `BACKLOG.md` ist das Sitzungs-Journal. Vor jedem neuen BACKLOG-Eintrag `gh issue list` nach demselben Thema durchsuchen und das Issue verlinken (`(Issue #N, Datum)`), sonst entsteht doppelte Führung.
