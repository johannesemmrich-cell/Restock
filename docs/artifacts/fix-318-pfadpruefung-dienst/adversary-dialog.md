# Adversary Dialog — fix-318-pfadpruefung-dienst
Spec: docs/specs/ci/pfadpruefung-macos-jobs.md
Datum: 2026-12-06 21:23

## Checkliste
- [x] **Input:** Liste der geänderten Pfade eines PRs oder Pushes.
- [x] **Output:** `macos=true|false`; bei `false` enden alle macOS-Check-Namen auf Linux nach Sekunden grün,
- [x] **Side effects:** keine; Matrix A–D, Zeitlimits und Klassenlisten unverändert.
- [x] **AC-1:** Given ein PR, der nur `docs/specs/**`, `CLAUDE.md`, `server/**` oder Ablauf-Dateien außer `ci.yml` ändert, When die CI läuft, Then melden `test`, `release-build`, `ui-test (A–D)` und `share-extension` Erfolg auf Linux, ohne Xcode-Schritt, und die Python-Strukturtests laufen.
- [x] **AC-2:** Given ein PR mit mindestens einer Datei außerhalb der übersprungbaren Pfade (z. B. Swift, `project.pbxproj`, `ci.yml`, `docs/appstore/**`, `docs/cloudkit/**`, `data/**`), Then läuft die volle macOS-Suite.
- [x] **AC-3:** Given `workflow_dispatch`, erster Push eines Zweigs, scheiternder Diff oder scheiternder Job `changes`, Then läuft die volle macOS-Suite.
- [x] **AC-4:** Given ein beliebiger Lauf, Then hat jeder bisherige Check-Name (auch je Matrix-Hälfte) ein Ergebnis, keiner bleibt „wartend“.
- [x] **AC-5:** Given Linux-Läufer, Then findet `python3 -I` PyYAML, und alle Strukturtests der Liste laufen.
- [x] **AC-6 (#318):** Given ein PR, der nur `server/**`, `docs/**` (außer appstore/cloudkit), `CLAUDE.md`, `.github/workflows/server.yml`, `.dockerignore` und/oder `.claude/**` ändert (Muster der Dienst-PRs #316/#317), Then `macos=false`.
- [x] **AC-7 (#318):** Given ein PR mit einer Änderung unter `contracts/**`, Then läuft die volle macOS-Suite.
- [ ] **AC-8 (#318):** Given eine Swift-Datei der App oder ihrer Tests verweist auf einen Repo-Pfad, den die Regel übersprungbar nennt (außer Schreibziel `docs/artifacts/`), oder `ci.yml` bzw. ein von einem macOS-Job aufgerufenes Skript nennt `.claude/`/`.dockerignore` als Repo-Pfad, oder `project.pbxproj` bekommt eine Run-Script-Phase bzw. einen synchronisierten Ordner, Then schlägt der Strukturtest fehl. Ähnlich klingende Pfade (`.dockerignore.bak`, `x/.dockerignore`, `.claudex/a`) bleiben „macOS nötig“.

## Dialog

Testlauf (Adversary, 2026-12-06; `qa_gate.py --run` verweigert, weil kein `qa_gate.test_command` konfiguriert ist, daher direkt):
`python3 -I scripts/test_ci_path_filter.py` → Ran 18 tests, OK (0 failed, 0 übersprungen);
dazu test_ci_release_build 5 OK, test_ci_share_extension 7 OK, test_ci_ui_retry 8 OK,
test_claude_folder_targets 5 OK, test_claude_contract 8 OK. Rot-Beleg gegen den alten Stand liegt in
`test-red-output.txt` (Wächter findet `contracts/claude`).

### Runde 1
**Adversary:** Regel gegen Pfadschreibweisen geprüft (`is_skippable` direkt aufgerufen):
`./.claude/x` → False, `.Claude/x` → False, `.claude/../SmartCart/a.swift` → False, `.claude` → False,
`.claudex/a` → False, `x/.dockerignore` → False, `.dockerignore.bak` → False, `DOCS/x.md` → False,
`docs/appstore/../x` → False (alles konservativ). `.claude//x` → True (bleibt unter `.claude/`, unkritisch).
`docs//appstore/de.md` und `docs/./appstore/de.md` → True, aber die Änderungsliste normalisiert Pfade nie so;
Steuerzeichen/Zeilenumbruch im Namen werden auch mit `core.quotePath=false` gequotet → führendes Anführungszeichen → True. Keine
Symlinks im Repo (Index-Abfrage Modus 120000 leer). `ci.yml` ist seit der Basis unverändert; die
Skripte der macOS-Jobs (`build-price-catalog.py`, `ci_failed_ui_tests.py`, `make-test-receipt-image.swift`,
`run-share-extension-uitest.sh`) nennen weder `docs/`, `server/`, `.dockerignore` noch ein Repo-`.claude/`
(nur `$HOME/.claude/uploads/…` als lokaler Standard für `TEST_IMAGE`). pbxproj: keine `shellScript`, kein
synchronisierter Ordner, nur `folder.assetcatalog`. Kein Swift-Test liest `server/**` (Suche leer).

Dann Suche nach Lesern, die der Wächter-Regex nicht sieht: `RestockTests/PrivacyManifestTests.swift:287-292`
(`testStringsFilesContainNoSwiftEscapes`) zählt per `FileManager.default.enumerator(at: repoFile(""))` **alle**
`*.strings` des ganzen Repos auf (ohne `.skipsHiddenFiles`, also auch `.claude/`), außer Versions- und `/build/`-Ordner,
und lässt den Test bei `\u{` rot werden. `is_skippable` nennt `.claude/x.strings`, `docs/artifacts/x/Localizable.strings`
und `server/a.strings` übersprungbar (alle True). Der Wächter findet das nicht: das Literal `""` beginnt mit keinem
Wurzelnamen. → F001.

Weitere Blindstellen des Wächters belegt (Probe mit der `LITERAL`/`swift_repo_paths`-Logik): mehrzeiliger String
mit `docs/specs/x.md` → kein Treffer; `appendingPathComponent("docs").appendingPathComponent("specs/x.md")`
→ nur `docs` (nicht übersprungbar) → kein Alarm; `"ser" + "ver/x"` → kein Treffer; `"\(dir)/server/x"` → kein
Treffer. `appending(path: "server/…")` und `".claude/…"` werden dagegen erkannt. → F002 (teilweise als Known
Limitation dokumentiert).

**Implementierer:** (nicht anwesend; Kontext-Isolation) Spec „Known Limitations“ nennt nur zusammengesetzte Pfade
aus Variablen; ein Scan des ganzen Repos ist dort nicht erwähnt.

### Runde 2
**Adversary:** Tiefer geprüft, ob F001 real oder nur theoretisch ist.
(1) Liest der macOS-Job den Pfad wirklich? Ja: Job `test` fährt die Unit-Suite, `PrivacyManifestTests` ist Teil von
`RestockTests`; `repoFile("")` = Repo-Wurzel via `#filePath` (Zeile 120-122); die Arbeitskopie im Läufer enthält alle
versionierten Dateien inkl. `.claude/`, `docs/`, `server/`.
(2) Reproduktion: PR, der nur `.claude/vorlagen/Localizable.strings` (oder `docs/artifacts/…/Localizable.strings`,
plausibel als Beleg-Kopie wie bei #214) mit dem Text `"k" = "a \u{2192} b";` anlegt → `needs_macos` = false →
alle macOS-Checks grün auf Linux → nächster Lauf mit macOS auf dem Hauptzweig rot in
`testStringsFilesContainNoSwiftEscapes`, ohne dass der verursachende PR rot war. Genau die Klasse Fehler, die
AC-8 verhindern soll.
(3) Neu durch #318? Für `docs/**`/`server/**` bestand die Lücke schon seit #114; für `.claude/**` ist sie
neu mit diesem Stand. Der Wächter (AC-8, neu in #318) verspricht, dass kein Pfad, den Swift-Code liest,
übersprungbar ist (Docstring `scripts/ci_changed_paths.py:26-30`), hält das für diesen Leser aber nicht.
(4) `.dockerignore`: kein `.strings`, kein Leser in Swift, ci.yml oder Skripten → sauber.
(5) `.claude/**` sonst: versioniert sind nur `commands/*.md`, `gate-events.jsonl`, `openspec.yaml`,
`settings.json`; keine `.strings`; heute also kein akuter Fehler, nur ungeschützt.
AC-1 bis AC-5: Workflow-Tests grün, `ci.yml` unverändert seit Basis, Regel für alte Fälle unverändert
(`test_doc_and_workflow_only_skips_macos`, `test_app_relevant_paths_need_macos`). Kein Rückschritt gefunden.

**Implementierer:** (nicht anwesend)

## Findings

Finding:
  ID: F001
  Severity: MEDIUM
  Category: spec_violation
  Code reference: RestockTests/PrivacyManifestTests.swift:287
  Description: `testStringsFilesContainNoSwiftEscapes` zählt per `FileManager.default.enumerator(at: repoFile(""))` jede `*.strings`-Datei im ganzen Repo auf (auch versteckte Ordner wie `.claude/`, auch `docs/**`, `server/**`) und schlägt bei `\u{` fehl.
  Spec requirement: AC-8 / Kernsatz der Regel — kein Pfad, den ein macOS-Job liest, darf übersprungbar sein; der Wächter soll das erzwingen.
  Conflict: `is_skippable` nennt `.claude/x.strings`, `docs/…/x.strings` und `server/x.strings` übersprungbar (ci_changed_paths.py Z. 50); der Wächter (test_ci_path_filter.py Z. 146) erkennt nur Literale, die mit einem Wurzelnamen beginnen, und übersieht `repoFile("")`. Ein PR mit nur `.claude/…/X.strings` (Inhalt `\u{…}`) wird auf Linux grün und macht den Hauptzweig später rot.
  Remediation: In `is_skippable` jede Datei mit Endung `.strings` (und `.xcstrings`) unabhängig vom Ordner als macOS-relevant werten, z. B. `if p.endswith((".strings", ".xcstrings")): return False` vor den Skip-Zweigen, plus Testfälle `.claude/x.strings`, `docs/a/b.strings`, `server/x.strings` → True; zusätzlich im Wächter Wurzel-Scans (`enumerator(at:`, `contentsOfDirectory` auf `repoFile("")`) in Swift-Tests als Treffer melden oder als Known Limitation festhalten.

Finding:
  ID: F002
  Severity: LOW
  Category: edge_case
  Code reference: scripts/test_ci_path_filter.py:143
  Description: `LITERAL` erfasst nur einzeilige Literale; mehrzeilige Strings, stückweise `appendingPathComponent("docs").appendingPathComponent("specs/…")`, Verkettung `"ser" + "ver/x"` und Literale mit führender Interpolation `"\(dir)/server/x"` erzeugen keinen Treffer (Probe belegt).
  Spec requirement: AC-8 — Swift verweist auf übersprungbaren Repo-Pfad ⇒ Strukturtest rot.
  Conflict: Nur teilweise als Known Limitation dokumentiert („zusammengesetzte Pfade aus Variablen“); mehrzeilige Strings und Einzelkomponenten nicht genannt. Heute kein solcher Fall im Code.
  Remediation: Known Limitation präzisieren; optional Literale, die genau einem Wurzelnamen entsprechen (`"docs"`, `"server"`, `".claude"`), als Alarm werten.

## Confirmations

Confirmation:
  AC: AC-6
  Code reference: scripts/ci_changed_paths.py:48
  Evidence: `.dockerignore` exakt (Z. 48), `.claude/<etwas>` (Z. 50) übersprungbar; `test_service_pr_patterns_skip_macos` (test_ci_path_filter.py Z. 47) mit Mustern #316/#317 → `needs_macos` False, grün.
  Status: CONFIRMED

Confirmation:
  AC: AC-7
  Code reference: scripts/ci_changed_paths.py:35
  Evidence: `SKIP_PREFIXES` nur noch `server/`; `contracts/claude/schema/x.json` → True (`test_contract_change_needs_macos`, Z. 56); ClaudeTranscriptTests.swift Z. 38 liest `contracts/claude`.
  Status: CONFIRMED

Confirmation:
  AC: AC-8 (Teil: ähnlich klingende Pfade, ci.yml, pbxproj, Literal-Pfade)
  Code reference: scripts/test_ci_path_filter.py:186
  Evidence: `.dockerignore.bak`, `x/.dockerignore`, `.claudex/a`, `.claude` → True (Z. 34ff.); Wächter Z. 186/191/204 grün, rot gegen alten Stand belegt. Teil „jeder Swift-Leser“ siehe F001/F002.
  Status: CONFIRMED (mit Einschränkung F001)

Confirmation:
  AC: AC-1
  Code reference: scripts/test_ci_path_filter.py:28
  Evidence: docs/specs, CLAUDE.md, server/**, Ablauf-Dateien außer ci.yml → False; Workflow-Struktur (Z. 98, 106) grün; ci.yml seit Basis unverändert.
  Status: CONFIRMED

Confirmation:
  AC: AC-2
  Code reference: scripts/test_ci_path_filter.py:34
  Evidence: Swift, pbxproj, ci.yml, docs/appstore, docs/cloudkit, data/** → True, auch gemischt mit Doku.
  Status: CONFIRMED

Confirmation:
  AC: AC-3
  Code reference: scripts/test_ci_path_filter.py:129
  Evidence: Rückfall `|| MACOS=true`, Nullen-SHA, nur klares false überspringt; leere/absolute/`..`-Listen → True (ci_changed_paths.py Z. 62).
  Status: CONFIRMED

Confirmation:
  AC: AC-4
  Code reference: scripts/test_ci_path_filter.py:98
  Evidence: alle vier macOS-Jobs `needs: changes`, `if: !cancelled()`, Läuferwahl; Matrix A–D unverändert. Nur strukturell, kein echter Lauf in dieser Prüfung.
  Status: CONFIRMED

Confirmation:
  AC: AC-5
  Code reference: scripts/test_ci_path_filter.py:117
  Evidence: apt-get update vor python3-yaml, Pflicht-Import; Liste enthält die vier test_ci_*. Nur strukturell.
  Status: CONFIRMED

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`)

## Verdict

═══════════════════════════════════════
VERDICT: BROKEN
═══════════════════════════════════════
Finding F001: Ein macOS-Job liest übersprungbare Pfade: `PrivacyManifestTests.testStringsFilesContainNoSwiftEscapes` scannt alle `*.strings` im Repo inkl. `.claude/**`, `docs/**`, `server/**`; der Wächter sieht `repoFile("")` nicht.
  Severity: MEDIUM
  Evidence: RestockTests/PrivacyManifestTests.swift:287, scripts/ci_changed_paths.py:50, scripts/test_ci_path_filter.py:146
  Reproduction: PR nur mit `.claude/x/Localizable.strings` = `"k" = "a \u{2192} b";` → macos=false → Hauptzweig danach rot.
Finding F002 (LOW): Wächter-Regex übersieht mehrzeilige/stückweise/verkettete Pfade (scripts/test_ci_path_filter.py:143).

Tests: 18 passed, 0 failed, 0 übersprungen (test_ci_path_filter); weitere CI-Strukturtests grün.
Checklist: AC-1–AC-7 bewiesen; AC-8 nur teilweise (F001).

## Geprüfte Dateien

- sha256:767e26bd20b7236c93876ad6c5547b605c473f396b72ee01122f012c7e756f43  RestockTests/PrivacyManifestTests.swift
- sha256:47f9b471bb486f3470b5b54a72b4d4a22134b33b1ab6b948f883e62546a32c60  scripts/ci_changed_paths.py
- sha256:9c02f4aef94c199eded860d2c396d1b3d5fbafa67457c877d6d3c79f885fc8e4  scripts/test_ci_path_filter.py

## Prüfbasis

- base: d481db10586c2404347230e13a1eac1c32f09fa6
- blob:c51c51f4e76a9b2b9727d4f50ae72acf91a50996  RestockTests/PrivacyManifestTests.swift
- blob:1ff7c6407bbeb4a887d3d32cc22f81be59e49d9d  scripts/ci_changed_paths.py
- blob:c045a116c90c3c0694896799e3a24ab9e897323d  scripts/test_ci_path_filter.py
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  RestockTests/PrivacyManifestTests.swift
- fp:31f59b843623a46d48cdeddfc14243ee31781336f0222ecd907930607be60850  scripts/ci_changed_paths.py
- fp:07a2f927dd939f1bf814ffe307717fc3393c7eebc265a52be0e595d3c6a6b9f9  scripts/test_ci_path_filter.py
