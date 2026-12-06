# Adversary Dialog — fix-318-pfadpruefung-dienst
Spec: docs/specs/ci/pfadpruefung-macos-jobs.md
Datum: 2026-12-06 21:23

## Checkliste
- [ ] **Input:** Liste der geänderten Pfade eines PRs oder Pushes.
- [ ] **Output:** `macos=true|false`; bei `false` enden alle macOS-Check-Namen auf Linux nach Sekunden grün,
- [ ] **Side effects:** keine; Matrix A–D, Zeitlimits und Klassenlisten unverändert.
- [ ] **AC-1:** Given ein PR, der nur `docs/specs/**`, `CLAUDE.md`, `server/**` oder Ablauf-Dateien außer `ci.yml` ändert, When die CI läuft, Then melden `test`, `release-build`, `ui-test (A–D)` und `share-extension` Erfolg auf Linux, ohne Xcode-Schritt, und die Python-Strukturtests laufen.
- [ ] **AC-2:** Given ein PR mit mindestens einer Datei außerhalb der übersprungbaren Pfade (z. B. Swift, `project.pbxproj`, `ci.yml`, `docs/appstore/**`, `docs/cloudkit/**`, `data/**`), Then läuft die volle macOS-Suite.
- [ ] **AC-3:** Given `workflow_dispatch`, erster Push eines Zweigs, scheiternder Diff oder scheiternder Job `changes`, Then läuft die volle macOS-Suite.
- [ ] **AC-4:** Given ein beliebiger Lauf, Then hat jeder bisherige Check-Name (auch je Matrix-Hälfte) ein Ergebnis, keiner bleibt „wartend“.
- [ ] **AC-5:** Given Linux-Läufer, Then findet `python3 -I` PyYAML, und alle Strukturtests der Liste laufen.
- [ ] **AC-6 (#318):** Given ein PR, der nur `server/**`, `docs/**` (außer appstore/cloudkit), `CLAUDE.md`, `.github/workflows/server.yml`, `.dockerignore` und/oder `.claude/**` ändert (Muster der Dienst-PRs #316/#317), Then `macos=false`.
- [ ] **AC-7 (#318):** Given ein PR mit einer Änderung unter `contracts/**`, Then läuft die volle macOS-Suite.
- [ ] **AC-8 (#318):** Given eine Swift-Datei der App oder ihrer Tests verweist auf einen Repo-Pfad, den die Regel übersprungbar nennt (außer Schreibziel `docs/artifacts/`), oder `ci.yml` bzw. ein von einem macOS-Job aufgerufenes Skript nennt `.claude/`/`.dockerignore` als Repo-Pfad, oder `project.pbxproj` bekommt eine Run-Script-Phase bzw. einen synchronisierten Ordner, Then schlägt der Strukturtest fehl. Ähnlich klingende Pfade (`.dockerignore.bak`, `x/.dockerignore`, `.claudex/a`) bleiben „macOS nötig“.

## Dialog

### Runde 1
**Adversary:**
**Implementierer:**

### Runde 2
**Adversary:**
**Implementierer:**

## Herkunft der Vorbedingungen

<!-- vom Prüfer auszufüllen, siehe `precondition_origins.py` -->

## Verdict
