# Adversary Dialog — ci-114-pfadpruefung
Spec: docs/specs/ci/pfadpruefung-macos-jobs.md (v1.2)
Datum: 2026-12-06

## Checkliste
- [x] **Input:** Liste der geänderten Pfade eines PRs oder Pushes. PROVEN
- [x] **Output:** `macos=true|false`; bei `false` enden alle macOS-Check-Namen auf Linux nach Sekunden grün. PROVEN
- [x] **Side effects:** keine; Matrix A–D, Zeitlimits und Klassenlisten unverändert. PROVEN
- [x] **AC-1:** Doku/Ablauf-only → Linux, kein Xcode, Strukturtests laufen. PROVEN
- [x] **AC-2:** Datei außerhalb der übersprungbaren Pfade → volle macOS-Suite. PROVEN
- [x] **AC-3:** dispatch / erster Push / scheiternder Diff / scheiternder Job `changes` → volle Suite. PROVEN
- [x] **AC-4:** Jeder Check-Name hat ein Ergebnis. PROVEN
- [x] **AC-5:** PyYAML unter `python3 -I` auf Linux, alle Strukturtests laufen. PROVEN

## Dialog

### Runde 1
**Adversary:** Behebung F001 praktisch widerlegen. Wegwerf-Repo (Beleg `docs/artifacts/ci-114-pfadpruefung/f001-rename-beleg.py`, Ausgabe `f001-rename-beleg.txt`): Datei docs/appstore/de.md, Umbenennung nach docs/x/de.md.
- OHNE `--no-renames`: Ausgabe `docs/x/de.md` → Filter `false` (macOS würde übersprungen: der F001-Fehler, reproduziert).
- MIT `--no-renames` (wie ci.yml): Ausgabe `docs/appstore/de.md` + `docs/x/de.md` → `true`. Behoben.
- F002: `docs/appstore/é/f.md` mit `core.quotePath=false` → ungequotet, `true`; mit Standard-Quoting `"docs/appstore/\303\251/f.md"` → beginnt mit `"`, nicht `docs/`, daher ebenfalls `true` (konservativ). Behoben, und selbst ohne Flag nicht unsicher.
- F003: `sudo apt-get update -q` steht vor `install` (ci.yml:96-97), Test erzwingt Reihenfolge (test_ci_path_filter.py:107-109).
- Fehlpfade: unbekannter `before`-SHA (Force-Push) lässt den Diff-Aufruf mit 128 scheitern → `|| CHANGED=""` → leer → `MACOS=true` (ci.yml:41-48). Fehlender Skript-Output → `[ "$MACOS" = "false" ] || MACOS=true`. Job `changes` rot → `!cancelled()` läuft, `outputs.macos` leer ≠ 'false' → macos-26, `RUN_MACOS` leer ≠ 'false' → Schritte laufen (ci.yml:56-57, 122).
- Gegenprüfung Swift-Tests: lesen sie Repo-Dateien außerhalb der Nicht-Skip-Pfade? Gefunden nur docs/appstore, docs/cloudkit, SmartCart/, project.yml, pbxproj (alle nicht übersprungbar). Keine Swift-Referenz auf scripts/asc_*, server/, contracts/, Wurzel-.md, .github.
**Implementierer:** (Entwicklerangabe: F001–F003 behoben; durch Belege bestätigt.)

### Runde 2
**Adversary:** Suche nach Lücken.
- Gates: test_every_macos_step_is_gated (test_ci_path_filter.py:89-98) prüft jeden Schritt aller vier Jobs; ich habe ci.yml:121-520 gelesen, alle Xcode/simctl/swift/upload-Schritte tragen `env.RUN_MACOS != 'false'`. Matrix A–D, Limits 30/30/60/45 unverändert (ci.yml:60, 201, 258, 447).
- AC-4: Jobnamen test, release-build, `ui-test (${{ matrix.half }})`, share-extension unverändert (test_ci_path_filter.py:118-120); Linux-Zweig beendet mit grünem Schritt „Pfadprüfung“.
- Kumulativer PR-Diff (`base...head`) verhindert, dass ein späterer Doku-Push eine frühere Swift-Änderung überspringt.
- Strukturtests: Alle 15 Skripte der Liste laufen, 0 Fehler (test-run-output.txt). test_ci_ui_retry/release_build/share_extension passen zum Runner-Ausdruck.
- Sonderfälle der Regel: `..`, führendes `/`, leere Zeilen → true.
- Restrisiko: `RestockTests/PrivacyManifestTests.testStringsFilesContainNoSwiftEscapes` durchsucht das ganze Repo nach `*.strings`; eine `.strings`-Datei unter `docs/` oder `server/` mit `\u{` würde bei übersprungenem macOS unbemerkt bleiben. Praktisch irrelevant.
- Restrisiko: `apt-get update` kann bei Spiegelausfall scheitern → Job rot (laut, nicht still falsch).
- Nicht prüfbar hier: echter Lauf auf dem Server der CI (Runnerwahl, `needs`-Ausdruck, Check-Namen im Branch-Schutz). Nur durch YAML-Struktur und Tests belegt.

Finding:
  ID: F004
  Severity: LOW
  Category: edge_case
  Code reference: scripts/ci_changed_paths.py:32
  Description: Jeder Pfad unter docs/ (außer appstore/cloudkit) gilt als übersprungbar; ein Swift-Test durchsucht aber repoweit *.strings.
  Spec requirement: AC-1 — nur nachweislich unbeteiligte Pfade überspringen
  Conflict: Theoretisch könnte eine *.strings-Datei unter docs/ vom Swift-Test erfasst werden.
  Remediation: Optional `.strings` nie überspringen; kein Blocker.

Finding:
  ID: F005
  Severity: LOW
  Category: edge_case
  Code reference: .github/workflows/ci.yml:96
  Description: `sudo apt-get update` ohne Wiederholung; Spiegelausfall lässt den Linux-Job rot enden.
  Spec requirement: AC-5 — Strukturtests laufen auf Linux
  Conflict: Fehlschlag laut statt still, daher akzeptabel.
  Remediation: Optional Wiederholung einbauen.

## Bestätigungen
Confirmation:
  AC: AC-1
  Code reference: scripts/ci_changed_paths.py:28
  Evidence: is_skippable lässt docs/** (außer appstore/cloudkit), Wurzel-md, server/, contracts/, .github (außer ci.yml), scripts/test_*/asc_* zu; Tests test_ci_path_filter.py:27-31.
  Status: CONFIRMED

Confirmation:
  AC: AC-2
  Code reference: scripts/test_ci_path_filter.py:33
  Evidence: Swift, pbxproj, ci.yml, docs/appstore, docs/cloudkit, data, auch gemischt, ergeben true; Rename-Beleg (Wegwerf-Repo) true.
  Status: CONFIRMED

Confirmation:
  AC: AC-3
  Code reference: .github/workflows/ci.yml:38
  Evidence: MACOS=true als Vorgabe; dispatch, erster Push (Null-SHA), fehlschlagender Diff und Skriptfehler bleiben true; Jobfehler → leere Ausgabe → macos-26 (ci.yml:57).
  Status: CONFIRMED

Confirmation:
  AC: AC-4
  Code reference: scripts/test_ci_path_filter.py:81
  Evidence: Alle vier Jobs `needs: changes`, `if: !cancelled()`, Runner-Ausdruck; Matrix und Name unverändert (ci.yml:243-262). Release-Job: scripts/test_ci_release_build.py:31.
  Status: CONFIRMED

Confirmation:
  AC: AC-5
  Code reference: .github/workflows/ci.yml:94
  Evidence: PyYAML-Prüfung mit python3 -I, auf Linux apt-get update + install python3-yaml, danach harte Prüfung; 15 Tests grün. Weitere Tests: scripts/test_ci_ui_retry.py:20, scripts/test_ci_share_extension.py:27.
  Status: CONFIRMED

Confirmation:
  AC: Input/Output/Side effects
  Code reference: .github/workflows/ci.yml:41
  Evidence: Diff mit `--no-renames --name-only` und quotePath=false für PR und Push; Ausgabe macos=true|false in die Ausgabedatei; keine Änderung an Matrix/Limits.
  Status: CONFIRMED

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`). Der Schreibpfad `macos` im Output von Job `changes` hat genau eine Schreibstelle (ci.yml:52); Bedingung davor: immer, mit Vorgabe true; Test für diesen Weg: test_ci_path_filter.py:112-116 (Fallbacks) und :65-79.

## Verdict

VERDICT: VERIFIED
Tests: alle 15 Strukturtests grün (0 Fehler, 0 übersprungen); Edge Cases geprüft, nur zwei LOW-Restrisiken (F004, F005); Regressionen keine; Checkliste 8/8 bewiesen. Beleg F001 praktisch im Wegwerf-Repo geführt.

## Geprüfte Dateien

- sha256:2030d8ac6949018afee476218c3340ddb0e20ffc688842824561f03a9d38ea27  .github/workflows/ci.yml
- sha256:6691953b6742d8dd79a8a127d0b44c4231f0edfcd70ba70ee6aba4cb799f171f  scripts/ci_changed_paths.py
- sha256:677c27c7b637e38fbbb4ae31191443062670183d9123123747f7b19911537c02  scripts/test_ci_path_filter.py

## Prüfbasis

- base: debb7ce1071b4ec983789c309b246e58d30344b1
- blob:38c5e48b852d801c38fe6c2abc174489e8c5ce7e  .github/workflows/ci.yml
- blob:607e423d53fa16ab534e6c3064703c055bb123fe  scripts/ci_changed_paths.py
- blob:2a38680c082a271463242c42d5ca066b89831262  scripts/test_ci_path_filter.py
- fp:5cd65ffb9a7a9c23ada0eed4456a36ad48d5d97ef860f7a8a62020e99307bec0  .github/workflows/ci.yml
- fp:7f36db005d0aeca49515ce2cffdebfcd4d3d9efdbd34af6c5d3ce4fc07d1c8ef  scripts/ci_changed_paths.py
- fp:27175e4e722ff7e8b6c838c21921064593e718a4c1da432fbed4bf7de3fb2339  scripts/test_ci_path_filter.py
