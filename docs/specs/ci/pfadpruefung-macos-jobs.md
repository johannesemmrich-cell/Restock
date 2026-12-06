# Pfadprüfung der macOS-Jobs (Issue #114)

Ziel: Reine Doku-, Ablauf-, `server/`- und `contracts/`-Änderungen (Epic #279, V1) lösen die macOS-Suite
(`test`, `release-build`, `ui-test (A–D)`, `share-extension`) nicht mehr aus, ohne Schutz für App-Code zu verlieren.

## Aufbau

- Job `changes` (ubuntu-latest) ermittelt die geänderten Pfade: PR `base...head`, Push `before..sha`;
  `workflow_dispatch`, erster Push eines Zweigs oder ein scheiternder `git diff` ergeben immer `macos=true`.
- Regel `scripts/ci_changed_paths.py` (`needs_macos`): `false` nur, wenn **jeder** Pfad übersprungbar ist:
  - `docs/**` außer `docs/appstore/**` und `docs/cloudkit/**` (die lesen Swift-Unit-Tests),
  - Markdown im Wurzelverzeichnis (`CLAUDE.md`, `BACKLOG.md`),
  - `server/**`, `contracts/**`,
  - `.github/**` außer `.github/workflows/ci.yml`,
  - `scripts/test_*.py`, `scripts/asc_*.py`.
  Leere Liste, absolute Pfade oder `..` ergeben `true`.
- Die macOS-Jobs starten **immer** (`needs: changes`, `if: !cancelled()`), damit jeder Check-Name, auch je
  Matrix-Hälfte, ein Ergebnis bekommt und ein Pflicht-Check nie auf „wartend“ hängen bleibt (Branch-Schutz ist
  für die Integration nicht lesbar, 403). `runs-on` wählt `ubuntu-latest` nur bei `macos == 'false'`, sonst
  `macos-26` (auch wenn `changes` scheitert). Jeder Schritt außer Hinweis, Checkout, „Pfadprüfung“ und
  „Strukturtests (Python)“ trägt `env.RUN_MACOS != 'false'`.
- Die Python-Strukturtests laufen bei jedem Lauf (auch auf Linux), damit Änderungen an Workflows, Store-Texten
  und Skripten weiter geprüft werden.

## Tests

`scripts/test_ci_path_filter.py` (Regel und Aufbau, in der CI-Liste „Strukturtests (Python)“); angepasst:
`test_ci_release_build.py`, `test_ci_share_extension.py`, `test_ci_ui_retry.py`.

## Offene Grenzen

- Ein Doku-Pfad, den künftig ein Swift-Test liest, muss in `KEEP_DOC_PREFIXES` ergänzt werden, sonst prüft
  ihn kein PR mit reiner Doku-Änderung (der nächste App-PR und der Push auf `main` mit App-Code schon).
- `test_testflight_workflow.py::test_ci_unchanged` meldet auf diesem Zweig rot (Zweig-Regel aus #109, nicht in der CI).
