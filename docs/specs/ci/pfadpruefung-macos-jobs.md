---
entity_id: pfadpruefung-macos-jobs
type: feature
created: 2026-12-06
updated: 2026-12-06
status: draft
version: "1.2"
tags: [ci, github-actions, laufzeit]
issue: 114
---

# Pfadprüfung der macOS-Jobs (Issue #114)

## Approval

- [ ] Approved

## Purpose

Reine Doku-, Ablauf-, `server/`- und `contracts/`-Änderungen (Epic #279, V1) lösen die macOS-Suite
(`test`, `release-build`, `ui-test (A–D)`, `share-extension`, rund 40–60 min) nicht mehr aus, ohne Schutz für
App-Code zu verlieren. Jeder Check-Name bekommt weiterhin ein Ergebnis, damit ein Pflicht-Check nie hängen bleibt.

## Source

- **File:** `.github/workflows/ci.yml` (Job `changes`, Kopf und Schritte der vier macOS-Jobs)
- **Identifier:** `scripts/ci_changed_paths.py` (`needs_macos`, `is_skippable`)

## Dependencies

| Entity | Type | Purpose |
|--------|------|---------|
| `scripts/ci_changed_paths.py` | Skript | Regel: braucht eine Pfadliste macOS? |
| GitHub-Ausdrücke `needs`, `env` | Plattform | Läuferwahl und Schritt-Sperre |
| `python3-yaml` (Ubuntu) / PyYAML (pip, macOS) | Paket | Strukturtests parsen YAML |

## Implementation Details

- Job `changes` (ubuntu-latest, `fetch-depth: 0`) ermittelt die geänderten Pfade: PR `base...head`,
  Push `before..sha`, jeweils mit `git -c core.quotePath=false diff --no-renames` (Umbenennung zählt alten
  und neuen Pfad); `workflow_dispatch`, erster Push eines Zweigs (`before` = Nullen), ein scheiternder
  `git diff` oder ein scheiterndes Skript ergeben immer `macos=true`; nur ein klares `false` überspringt.
- Regel `needs_macos`: `false` nur, wenn **jeder** Pfad übersprungbar ist:
  - `docs/**` außer `docs/appstore/**` und `docs/cloudkit/**` (die lesen Swift-Unit-Tests),
  - Markdown im Wurzelverzeichnis (`CLAUDE.md`, `BACKLOG.md`),
  - `server/**`, `contracts/**`,
  - `.github/**` außer `.github/workflows/ci.yml`,
  - `scripts/test_*.py`, `scripts/asc_*.py`.
  Leere Liste, absolute Pfade oder `..` ergeben `true`.
- Die macOS-Jobs starten **immer** (`needs: changes`, `if: ${{ !cancelled() }}`). `runs-on` wählt
  `ubuntu-latest` nur bei `macos == 'false'`, sonst `macos-26` (auch wenn `changes` scheitert und die Ausgabe leer
  ist). Job-Umgebung `RUN_MACOS` = Ausgabe von `changes`.
- Neuer Schritt „Pfadprüfung“ nach dem Checkout in jedem macOS-Job (Hinweis in der Lauf-Zusammenfassung).
  Jeder Schritt außer Hinweis, Checkout, „Pfadprüfung“ und „Strukturtests (Python)“ trägt
  `env.RUN_MACOS != 'false'` (vorhandene Bedingungen wie `always()`/`failure()` werden mit `&&` ergänzt).
- „Strukturtests (Python)“ läuft bei jedem Lauf, auch auf Linux. PyYAML: zuerst Import prüfen; auf Linux
  `sudo apt-get install -y -q python3-yaml` (pip ohne Root installiert ins Nutzerverzeichnis, das `python3 -I`
  nicht liest), auf macOS wie bisher pip; danach Pflicht-Import. Die Liste enthält zusätzlich
  `test_ci_path_filter.py`, `test_ci_release_build.py`, `test_ci_share_extension.py`, `test_ci_ui_retry.py`
  (sonst prüfte die CI Änderungen an ihnen nirgends, weil `scripts/test_*.py` übersprungbar ist).
- `scripts/test_claude_contract.py` (#280) liegt noch nicht auf `main` und wird mit #280 aufgenommen.

## Expected Behavior

- **Input:** Liste der geänderten Pfade eines PRs oder Pushes.
- **Output:** `macos=true|false`; bei `false` enden alle macOS-Check-Namen auf Linux nach Sekunden grün,
  bei `true` läuft die Suite unverändert auf `macos-26`.
- **Side effects:** keine; Matrix A–D, Zeitlimits und Klassenlisten unverändert.

## Acceptance Criteria

- **AC-1:** Given ein PR, der nur `docs/specs/**`, `CLAUDE.md`, `server/**`, `contracts/**` oder Ablauf-Dateien
  außer `ci.yml` ändert, When die CI läuft, Then melden `test`, `release-build`, `ui-test (A–D)` und
  `share-extension` Erfolg auf Linux, ohne Xcode-Schritt, und die Python-Strukturtests laufen.
- **AC-2:** Given ein PR mit mindestens einer Datei außerhalb der übersprungbaren Pfade (z. B. Swift,
  `project.pbxproj`, `ci.yml`, `docs/appstore/**`, `docs/cloudkit/**`, `data/**`), Then läuft die volle macOS-Suite.
- **AC-3:** Given `workflow_dispatch`, erster Push eines Zweigs, scheiternder Diff oder scheiternder Job `changes`,
  Then läuft die volle macOS-Suite.
- **AC-4:** Given ein beliebiger Lauf, Then hat jeder bisherige Check-Name (auch je Matrix-Hälfte) ein Ergebnis,
  keiner bleibt „wartend“.
- **AC-5:** Given Linux-Läufer, Then findet `python3 -I` PyYAML, und alle Strukturtests der Liste laufen.

## Test Plan

`scripts/test_ci_path_filter.py` (Regel AC-1–AC-3, Aufbau AC-4, PyYAML AC-5), angepasst:
`test_ci_release_build.py`, `test_ci_share_extension.py`, `test_ci_ui_retry.py`. Nachweis am echten Lauf:
der PR dieser Änderung (fährt die volle Suite, weil `ci.yml` geändert ist, AC-2) und ein reiner Doku-PR danach (AC-1, AC-5).

## Scope

**Affected Files:**
- MODIFY `.github/workflows/ci.yml` (~+160 Zeilen: Job `changes`, Kopf und Sperren der vier macOS-Jobs, PyYAML)
- CREATE `scripts/ci_changed_paths.py` (~55), CREATE `scripts/test_ci_path_filter.py` (~115)
- MODIFY `scripts/test_ci_release_build.py`, `scripts/test_ci_share_extension.py`, `scripts/test_ci_ui_retry.py` (je < 10)
- CREATE `docs/context/ci-114-pfadpruefung.md`, MODIFY diese Spec

**Estimated Changes:** 7 Dateien, rund 350 Zeilen, keine App-Datei.

## Architektur-Entscheidung (ADR)

**ADR-Nr.:** keine

**Rationale:** reine CI-Konfiguration nach dokumentierter GitHub-Praxis
(übersprungene Pflicht-Jobs bleiben „wartend“, daher Job starten und Schritte sperren statt `paths-ignore`).

## Definition of Done

- [ ] Alle Strukturtests (Python) lokal grün, inklusive der vier `test_ci_*`-Tests
- [ ] PR dieser Änderung: volle macOS-Suite grün (AC-2)
- [ ] Nach dem Zusammenführen: reiner Doku-PR, alle macOS-Check-Namen auf Linux grün, Strukturtests gelaufen (AC-1, AC-4, AC-5)
- [ ] Issue #114 mit Belegen (Lauf-Kennungen) kommentiert und geschlossen

## Known Limitations

- Ein Doku-Pfad, den künftig ein Swift-Test liest, muss in `KEEP_DOC_PREFIXES` ergänzt werden, sonst prüft
  ihn kein PR mit reiner Doku-Änderung (der nächste App-PR und der Push auf `main` mit App-Code schon).
- Ob `ui-test` als Pflicht-Prüfung hinterlegt ist, ist für die Integration nicht lesbar (403); der Aufbau gilt
  unabhängig davon.
- `test_testflight_workflow.py::test_ci_unchanged` meldet auf diesem Zweig rot (Zweig-Regel aus #109, nicht in der CI).

## Changelog

- 2026-12-06: Initial (Cloud-Sitzung); v1.1 nach Übernahme: PyYAML auf Linux, test_ci_* in der CI-Liste,
  Rückfall bei scheiterndem Skript, Acceptance Criteria.
- 2026-12-06: v1.2: Adversary F001/F003 (`--no-renames` und `core.quotePath=false` in beiden `git diff`,
  `apt-get update` vor der Installation von PyYAML auf Linux).
