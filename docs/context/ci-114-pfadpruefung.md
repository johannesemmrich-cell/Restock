# Kontext: ci-114-pfadpruefung (Issue #114, Epic #279 V1)

## Request Summary
Reine Doku-, Ablauf-, `server/`- und `contracts/`-Änderungen sollen die macOS-Suite (Unit, Release-Bau,
UI-Tests A–D, Teilen-Erweiterung, ~40–60 min) nicht mehr auslösen, ohne den Schutz für App-Code zu verlieren.
Übernahme von einer Cloud-Sitzung, die `.github/workflows/ci.yml` nicht hochladen durfte.

## Related Files
- `.github/workflows/ci.yml` — Jobs `test`, `release-build`, `ui-test` (Matrix A–D), `share-extension`
- `scripts/ci_changed_paths.py` (Zweig, neu) — Regel `needs_macos`
- `scripts/test_ci_path_filter.py` (Zweig, neu), `scripts/test_ci_release_build.py`, `scripts/test_ci_share_extension.py`,
  `scripts/test_ci_ui_retry.py` — Strukturtests gegen `ci.yml`
- `docs/specs/ci/pfadpruefung-macos-jobs.md` (Zweig, neu)

## Existing Patterns
- Strukturtests in Python parsen `ci.yml` mit PyYAML (z. B. #99, #136, #173).
- Schritt „Strukturtests (Python)“ im Job `test` mit fester Liste.

## Dependencies / Dependents
- Swift-Tests lesen Repo-Dateien nur unter `docs/appstore/` und `docs/cloudkit/` (geprüft per grep in
  `RestockTests`/`RestockUITests`); `ItemRowTapUITests` schreibt nach `docs/artifacts/`, liest nicht.
- Branch-Schutz für die Integration nicht lesbar (403): Pflicht-Checks unbekannt → Jobs müssen immer ein Ergebnis liefern.
- `scripts/test_claude_contract.py` (#280) liegt noch nicht auf `main` → nicht aufgenommen.

## Risks
- Übersprungener Pflicht-Job hinge auf „wartend“ → Jobs starten immer und enden früh.
- Auf Linux liest `python3 -I` keine Nutzerinstallation von pip → PyYAML aus `python3-yaml`.
- Falsch klassifizierter Pfad → App-Änderung ohne Prüfung; Grundsatz „im Zweifel macOS“.
- Alle Strukturtests liefen lokal auf Linux grün (Server), auf dem GitHub-Linux-Runner erst im Nachweis-PR belegt.

## Analysis
- **Type:** Feature (CI-Laufzeit/Kosten), Kontext und Analyse in einem Durchgang (Summe 3).
- **Affected Files:** MODIFY `.github/workflows/ci.yml` (neuer Job `changes`, Läufer-Wahl, Schritt-Sperren,
  PyYAML auf Linux, test_ci_* in der Strukturtest-Liste); MODIFY `scripts/test_ci_ui_retry.py`,
  `scripts/test_ci_path_filter.py`; vom Zweig übernommen und geprüft: `scripts/ci_changed_paths.py`,
  `test_ci_release_build.py`, `test_ci_share_extension.py`, Spec.
- **Scope/Risk:** ~6 Dateien, ~250 Zeilen; Risiko mittel (CI-Pfad, Fehlklassifikation könnte App-Prüfung auslassen).
- **Technical Approach:** Jobs immer starten (`needs: changes`, `if: !cancelled()`), `runs-on` per Ausdruck,
  jeder macOS-Schritt `env.RUN_MACOS != 'false'`; scheitert `changes`, ist die Ausgabe leer → macOS.
- **Kritische Prüfung des Vorhandenen:** Regel konservativ und korrekt (Swift-Tests lesen nur docs/appstore,
  docs/cloudkit). Lücke: PyYAML per pip landet auf Linux im Nutzerverzeichnis, das `python3 -I` nicht liest →
  Systempaket `python3-yaml`. Lücke: test_ci_*-Tests standen nicht in der CI, obwohl `scripts/test_*.py` als
  übersprungbar gilt → aufgenommen. Lücke: Zählung der Zusammenfassungs-Schritte in test_ci_ui_retry → Pfadprüfung
  ausgenommen.
- **Open Questions:** keine (Branch-Schutz unbekannt, Ansatz unabhängig davon).
