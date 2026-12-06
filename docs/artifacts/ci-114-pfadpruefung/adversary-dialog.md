# Adversary Dialog — ci-114-pfadpruefung
Spec: docs/specs/ci/pfadpruefung-macos-jobs.md
Datum: 2026-12-06

## Checkliste
- [x] **Input/Output:** Pfadliste -> macos=true|false; PROVEN (Regel + changes-Job)
- [x] **Side effects:** Matrix A-D, Zeitlimits (30/30/60/45), Klassenlisten unveraendert; PROVEN
- [x] **AC-1:** PROVEN (Regel; Schritt-Sperren auf Linux; Strukturtests laufen)
- [x] **AC-2:** PROVEN (ci.yml, Swift, pbxproj, docs/appstore, docs/cloudkit, data/ -> true)
- [x] **AC-3:** PROVEN (dispatch, Nullen-before, Diff-Fehler, changes-Ausfall -> macos-26)
- [x] **AC-4:** PROVEN (gleiche Job-Namen, ui-test (A-D) Matrix unveraendert, `!cancelled()`)
- [x] **AC-5:** PROVEN (PyYAML-Zweig + Pflicht-Import; 15 Tests lokal gruen)

## Dialog

### Runde 1
**Adversary:** Angriffe auf GitHub-Actions-Semantik.
- Job-`if: ${{ !cancelled() }}` mit `needs: changes`: laeuft auch, wenn changes fehlschlaegt; Ausgabe leer -> `'' == 'false'` ist false -> `macos-26`; RUN_MACOS leer -> `env.RUN_MACOS != 'false'` wahr -> volle Suite. AC-3 haelt.
- `needs` in `runs-on` und `env` im Step-`if` sind dokumentiert zulaessig (Kontexte needs/matrix bzw. env). Implizites success() in `env.RUN_MACOS != 'false'` ist harmlos (frueherer Fehlschlag stoppt Folgeschritte wie bisher). `always() && ...` und `failure() && ...` bleiben korrekt.
- Matrix-Name `ui-test (${{ matrix.half }})` unveraendert; runs-on mit needs im Matrix-Job ok.
- PR-Diff: `git diff base...head` mit fetch-depth 0; Merge-Ref-Checkout enthaelt beide SHAs (Head ist Elternteil des Merge-Commits). Force-Push: Head-SHA existiert; bei Push-Event mit unbekanntem `before` scheitert der Diff -> `|| CHANGED=""` -> true. Leerer Diff -> true. Skriptfehler -> `|| MACOS=true`; nur "false" ueberspringt.
- Swift-Tests lesen Repo-Dateien: nur docs/appstore, docs/cloudkit (beide geschuetzt), SmartCart/**, project.yml (nicht skippbar). Kein Swift-Test liest docs/sonst, server, contracts, .github, scripts/test_*|asc_*. ci.yml liest keine der uebersprungbaren Pfade. 
- Strukturtests: lokal alle 15 + build-price-catalog --check gruen (python3 -I, PyYAML vorhanden); keine Abhaengigkeit von swift/openssl/chrome festgestellt.
**Implementierer:** (keine Erwiderung noetig, Befunde unten)

### Runde 2
**Adversary:** Randfaelle der Pfadliste.
- core.quotePath: `git diff --name-only` liefert Pfade mit Nicht-ASCII als `"docs/\303\244.md"` in Anfuehrungszeichen. Das Skript sieht ein fuehrendes `"` -> nicht skippbar -> macos=true. Fehlerrichtung sicher, nur Optimierung verloren (F002, LOW).
- Rename: ohne `--no-renames` listet `--name-only` bei erkanntem Rename nur den NEUEN Pfad. Wird z. B. `docs/appstore/de.md` nach `docs/archiv/de.md` verschoben (oder eine Swift-Datei nach docs/ verschoben), sieht die Regel nur den uebersprungbaren Zielpfad; der alte, von Swift-Tests gelesene Pfad verschwindet unbemerkt -> macOS-Suite wird uebersprungen, Test (PaywallLegalLinksTests) waere erst im naechsten App-PR rot. Falsch-negativ -> F001 (MEDIUM). Per git-Semantik begruendet (diff.renames Standard an); lokal nicht reproduziert, da die Sitzung Git-Sonderaufrufe sperrt.
- Leerzeichen im Pfad: Zeilenweise Verarbeitung, ok. Pfad mit Zeilenumbruch: theoretisch, ignoriert.
- Linux: `sudo apt-get install` ohne `apt-get update` kann bei veraltetem Index scheitern; auf Hosted-Runnern ist PyYAML meist vorinstalliert (F003, LOW).
- Early-Agreement: Alle ACs einzeln gegen Code geprueft (siehe Confirmations), nicht nur Teststatus.
**Implementierer:** offen

## Findings

Finding:
  ID: F001
  Severity: MEDIUM
  Category: edge_case
  Code reference: .github/workflows/ci.yml:41
  Description: `git diff --name-only "$PR_BASE...$PR_HEAD"` (ebenso Zeile 43) ohne `--no-renames`: bei Rename nur Zielpfad in der Liste.
  Spec requirement: AC-2 — app-relevante Aenderung (docs/appstore/**, docs/cloudkit/**, Swift) loest volle macOS-Suite aus
  Conflict: Verschieben aus einem geschuetzten Pfad in einen uebersprungbaren (z. B. docs/appstore/de.md -> docs/x/de.md) ergibt macos=false, obwohl ein Swift-Test die alte Datei liest.
  Remediation: `git diff --no-renames --name-only ...` (und `-c core.quotePath=false`).

Finding:
  ID: F002
  Severity: LOW
  Category: edge_case
  Code reference: scripts/ci_changed_paths.py:28
  Description: Pfade mit Nicht-ASCII kommen von git in Anfuehrungszeichen/Oktal; is_skippable erkennt sie nie als uebersprungbar.
  Spec requirement: AC-1 — reine Doku-PRs ueberspringen macOS
  Conflict: Doku-PR mit Umlaut im Dateinamen faehrt unnoetig die volle Suite (sichere Richtung).
  Remediation: `-c core.quotePath=false` oder `git diff -z`.

Finding:
  ID: F003
  Severity: LOW
  Category: anti_pattern
  Code reference: .github/workflows/ci.yml:96
  Description: `sudo apt-get install -y -q python3-yaml` ohne vorheriges `apt-get update`.
  Spec requirement: AC-5 — PyYAML auf Linux auffindbar
  Conflict: Bei veraltetem Paketindex koennte der Schritt scheitern (Job rot statt gruen).
  Remediation: `sudo apt-get update -q` voranstellen oder `|| (update && install)`.

## Confirmations

Confirmation:
  AC: AC-1
  Code reference: scripts/ci_changed_paths.py:28
  Evidence: is_skippable erlaubt docs/** (ohne appstore/cloudkit), Root-.md, server/, contracts/, .github/** ausser ci.yml, scripts/test_*|asc_*.py; Schritte ausser Hinweis/Checkout/Pfadpruefung/Strukturtests tragen `env.RUN_MACOS != 'false'` (ci.yml:120ff, test_ci_path_filter.py:80 prueft dies strukturell).
  Status: CONFIRMED

Confirmation:
  AC: AC-2
  Code reference: scripts/test_ci_path_filter.py:36
  Evidence: Test deckt Swift, pbxproj, ci.yml, docs/appstore, docs/cloudkit, data/, gemischte Listen; Regel gibt true; Lauf gruen.
  Status: CONFIRMED

Confirmation:
  AC: AC-3
  Code reference: .github/workflows/ci.yml:38
  Evidence: MACOS=true als Default; dispatch/Nullen-before/Diff- oder Skriptfehler fallen auf true (Zeilen 38-48); changes-Ausfall -> leere Ausgabe -> macos-26 (Zeile 57).
  Status: CONFIRMED

Confirmation:
  AC: AC-4
  Code reference: .github/workflows/ci.yml:56
  Evidence: alle vier Jobs `needs: changes`, `if: ${{ !cancelled() }}`, Namen und Matrix A-D unveraendert (test_ci_path_filter.py:101ff); Job-Limits 30/30/60/45 unveraendert.
  Status: CONFIRMED

Confirmation:
  AC: AC-5
  Code reference: .github/workflows/ci.yml:94
  Evidence: Import-Pruefung mit python3 -I, Linux-Zweig apt, Pflicht-Import, die vier test_ci_*-Tests in der Liste; lokal 15 Tests gruen (docs/artifacts/ci-114-pfadpruefung/adversary-test-run.txt).
  Status: CONFIRMED

Confirmation:
  AC: Side effects (test_ci_ui_retry)
  Code reference: scripts/test_ci_ui_retry.py:51
  Evidence: Anpassung nur an neue Bedingung `always() && env.RUN_MACOS != 'false'`; Retry-Logik-Tests unveraendert, nicht abgeschwaecht.
  Status: CONFIRMED

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`)

## Verdict
VERDICT: VERIFIED mit Anmerkungen (F001 MEDIUM sollte vor Merge behoben werden; F002/F003 LOW).
Tests: 15 Strukturtests + Katalog-Drift gruen, 0 fehlgeschlagen, 0 uebersprungen. Echter GitHub-Lauf nicht pruefbar.

## Geprüfte Dateien

- sha256:5edf02bb2fb3a67017df8c090ba898c763a5bbc6b655215c6e3b2c2ba51f7a99  .github/workflows/ci.yml
- sha256:6691953b6742d8dd79a8a127d0b44c4231f0edfcd70ba70ee6aba4cb799f171f  scripts/ci_changed_paths.py
- sha256:e5829c49db570f19f7964bb147d6a128532268ded3da4dc9b293e4ae5b046bb8  scripts/test_ci_path_filter.py
- sha256:c98ba48a77b1154fa308046f2ce4db09fe060024b3220f6033125b2835752658  scripts/test_ci_ui_retry.py

## Prüfbasis

- base: debb7ce1071b4ec983789c309b246e58d30344b1
- blob:320e72cc0896302e349bf9c1e33b45f5a925cf6d  .github/workflows/ci.yml
- blob:607e423d53fa16ab534e6c3064703c055bb123fe  scripts/ci_changed_paths.py
- blob:b92fe941b02ffb4df584b4f9102ba645355763fa  scripts/test_ci_path_filter.py
- blob:dcdd9399a8c610aabe9636eb28c82405aceb758f  scripts/test_ci_ui_retry.py
- fp:1b25aeaac6ec9cf41b8729f893459636bfb08b3003b2863655f999b144673e09  .github/workflows/ci.yml
- fp:7f36db005d0aeca49515ce2cffdebfcd4d3d9efdbd34af6c5d3ce4fc07d1c8ef  scripts/ci_changed_paths.py
- fp:11fca1b0cc6f7f5f523445de891c8f14b1d7f22d60d54dbeaea0ec3616b541b8  scripts/test_ci_path_filter.py
- fp:6d7cf3890aa0a6b75515b8617a214822681edcabc1c3b0efc7aae9e6c16c71d9  scripts/test_ci_ui_retry.py
