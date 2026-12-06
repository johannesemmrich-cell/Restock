# Kontext: fix-318-pfadpruefung-dienst (Issue #318, Epic #279, Folge aus #114)

## Auslöser
Dienst-PRs #316 (#283) und #317 (#287) ändern keinen App-Code, fahren aber die volle macOS-Suite:
- #316: `.dockerignore` (nicht übersprungbar), `.github/workflows/server.yml` (schon übersprungbar), `server/**`, `docs/**`, `CLAUDE.md`.
- #317: `.claude/gate-events.jsonl` (nicht übersprungbar), sonst wie oben.
Die Issue-Vermutung „`.github/` blockiert“ stimmt nicht: `.github/**` außer `ci.yml` ist seit #114 übersprungbar.

## Betroffene Dateien
- `scripts/ci_changed_paths.py` — Regel `is_skippable`/`needs_macos`.
- `scripts/test_ci_path_filter.py` — Strukturtest (läuft immer, auch auf Linux).
- `docs/specs/ci/pfadpruefung-macos-jobs.md` — Spec aus #114 (v1.2).

## Wer liest die Kandidaten? (Belege, Stand main 2026-12-06)
- `.dockerignore`: nur `.github/workflows/server.yml` (Pfadfilter) und der Docker-Build des Dienstes. Kein Treffer in `ci.yml`, Swift-Tests, Xcode-Projekt, Skripten der macOS-Jobs.
- `.claude/**` (versioniert: `commands/*.md`, `gate-events.jsonl`, `openspec.yaml`, `settings.json`): Werkzeug der Claude-Sitzungen. `ci.yml` nennt `.claude` nicht; `project.pbxproj` hat keine Ordner-Synchronisation (keine `PBXFileSystemSynchronizedRootGroup`), nur einzeln eingetragene Dateien; kein Swift-Test liest `.claude`; `scripts/run-share-extension-uitest.sh` verweist nur auf `$HOME/.claude/uploads` (außerhalb des Repos, in CI per `TEST_IMAGE` überschrieben); `scripts/qa-unit-tests.sh` wird von `.claude/openspec.yaml` aufgerufen, nicht umgekehrt, und läuft nicht in der CI.

## Nebenfund (Lücke seit #114)
`RestockTests/ClaudeTranscriptTests.swift:36-38` liest `contracts/claude/**` (Vertragsbeispiele) im macOS-Job `test`. `contracts/**` gilt aber als übersprungbar → ein PR, der nur den Vertrag ändert, prüft die App-Seite des Vertrags nie. Muss zurück auf „macOS nötig“.

Alle Swift-Tests, die Repo-Dateien lesen (`#filePath`-Wurzel): `docs/cloudkit/…`, `docs/appstore/…`, `contracts/claude`, `SmartCart/…`, `project.yml`, `Restock.xcodeproj/…`, `RestockShareExtension/…`. UI-Tests schreiben nach `docs/artifacts/…` (nur lokale Aufnahme, kein Lesen).

## Ähnliche Lösungen
#114: Regel + Strukturtest; Grundsatz „im Zweifel macOS“.

## Risiken
- Zu großzügige Regel lässt App-Prüfungen aus → Schutz: neuer Strukturtest, der jeden Repo-Pfad aus Swift-Tests gegen die Regel prüft (hätte die contracts-Lücke gefunden).
- Dienst-PRs mit Vertragsänderung laufen künftig wieder mit macOS (richtig, weil die App den Vertrag liest).

## Analysis

### Belege zur Lesefrage (zusätzlich)
- `project.pbxproj` hat keine Run-Script-Phasen (`shellScript` fehlt) → der Xcode-Build führt keine Repo-Skripte aus, die `.claude/` oder `.dockerignore` lesen könnten.
- Die CI baut das eingecheckte Projekt, kein `xcodegen` (`ci.yml:83-84`).

### Varianten
| Variante | Dateien | Wirkung auf #316/#317-artige PRs | Risiko |
|---|---|---|---|
| A: `.dockerignore` und `.claude/**` übersprungbar, sonst nichts | Regel, Test, Spec | beide ohne macOS (sofern kein `contracts/`) | Lücke `contracts/` bleibt |
| **B: A + `contracts/**` zurück auf macOS + Wächtertest über Swift-Test-Pfade** | Regel, Test, Spec | ohne Vertragsänderung ohne macOS; mit Vertragsänderung mit macOS (die App liest den Vertrag) | gering; Wächter fängt künftige Lesezugriffe |
| C: `contracts/` fein aufteilen (nur `contracts/claude/valid|invalid` macOS) | Regel, Test, Spec | etwas weniger macOS | Schema-Dateien könnten künftig gelesen werden; widerspricht „im Zweifel macOS“ |

**Empfehlung: B.** Kleinster sicherer Schritt; der Wächtertest liest alle Zeichenketten in `RestockTests/`, `RestockUITests/`, `SmartCart/`, `RestockShareExtension/`, `SmartCartWidgets/` (`*.swift`), die mit einem Pfadanfang des Repos beginnen, und verlangt, dass `is_skippable` für sie `False` liefert (Ausnahme: reine Schreibziele unter `docs/artifacts/`). Dazu prüft er, dass `ci.yml` weder `.claude` noch `.dockerignore` nennt.

### Scope
`scripts/ci_changed_paths.py` (~6 Zeilen), `scripts/test_ci_path_filter.py` (~40 Zeilen), Spec v1.3, `CLAUDE.md` nicht nötig (Regel steht nur in der Spec).

### Beleg am echten Lauf
PR dieses Issues ändert `scripts/ci_changed_paths.py` → braucht selbst macOS (richtig). Beleg für „ohne macOS“: nach dem Merge einen echten Dienst-PR (#316 oder #317 nach Aktualisierung auf main) bzw. einen Beleg-PR nur mit `.dockerignore`/`.claude/`-Änderung beobachten: `changes` meldet `macos=false`, die macOS-Check-Namen enden auf Linux grün.
