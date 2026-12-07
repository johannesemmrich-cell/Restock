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
- [x] **AC-8 (#318):** Given eine Swift-Datei der App oder ihrer Tests verweist auf einen Repo-Pfad, den die Regel übersprungbar nennt (außer Schreibziel `docs/artifacts/`), oder `ci.yml` bzw. ein von einem macOS-Job aufgerufenes Skript nennt `.claude/`/`.dockerignore` als Repo-Pfad, oder `project.pbxproj` bekommt eine Run-Script-Phase bzw. einen synchronisierten Ordner, Then schlägt der Strukturtest fehl. Ähnlich klingende Pfade (`.dockerignore.bak`, `x/.dockerignore`, `.claudex/a`) bleiben „macOS nötig“.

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

### Runde 3
**Adversary (zweiter Durchgang nach Commit 67ceedf):** Tests: `python3 -I scripts/test_ci_path_filter.py` → Ran 20, OK;
test_ci_release_build 5 OK, test_ci_share_extension 7 OK, test_ci_ui_retry 8 OK, test_claude_folder_targets 5 OK,
test_claude_contract 8 OK (0 failed, 0 übersprungen).
(1) F001 Schreibweisen, `is_skippable` direkt aufgerufen: `docs/my file.strings` → False, `docs/a.STRINGS` → False
(Swift filtert `pathExtension == "strings"` case-sensitiv, die Regel ist strenger, gut), `docs/a.stringsdict` → True
(Swift-Filter trifft `stringsdict` nicht, korrekt), gequotete Namen (`"docs/a\tb.md"`) → False.
**Lücke:** Ordner mit Endung `.strings`: `docs/x.strings/readme.md`, `.claude/a.strings/b.json`,
`server/l.strings/x.txt` → alle True (übersprungbar). `PrivacyManifestTests.swift:288-294` zählt per
`enumerator(at:)` auch Ordner auf; ein Ordner `x.strings` hat `pathExtension == "strings"`, passiert beide Filter, und
`String(contentsOf:)` auf einem Ordner wirft → Test rot. Ein solcher PR liefe auf Linux grün. Heute existiert kein
solcher Ordner (Index-Suche leer). → F004 (LOW).
(2) Weitere Leser: pbxproj nur `folder.assetcatalog`, keine Ordnerreferenz (`lastKnownFileType = folder`), keine
`shellScript`, alle `path =`-Einträge unter SmartCart/Widgets/Extension/Tests; CI führt kein xcodegen aus.
`Bundle.main.paths(forResourcesOfType:)`/`urls(forResourcesWithExtension:)` kommen in Tests nicht vor; die übrigen
`Bundle.main`-Zugriffe lesen das gebaute Bündel (nur pbxproj-Ressourcen). Alle `#filePath`-Wurzeln in RestockTests
(PrivacyManifest, SharedStoreSchema, CommunityPrice, CloudMirrorMonitor, StoreDuplicateFinder, SharedStoreMerge,
PaywallLegalLinks, ClaudeTranscript, ClaudeService) zielen auf SmartCart/, docs/cloudkit/, docs/appstore/,
contracts/claude/ — nicht übersprungbar. Skripte der macOS-Schritte (`build-price-catalog.py`, `ci_failed_ui_tests.py`,
`make-test-receipt-image.swift`, `run-share-extension-uitest.sh`): kein Glob/find über Repo-Ordner (find nur im
Simulator-Container unter `$HOME/Library`).
(3) Wächter `test_directory_scans_are_known` mit Mutationsprobe (Kopie von RestockTests/RestockUITests im
Scratch-Ordner, Modul-`R` umgebogen): neue Datei mit `FileManager.default.enumerator(atPath: root)` und
`subpaths(atPath:)` → `directory_scans()` meldet **nichts**; ebenso `subpathsOfDirectory(atPath:)`. Ursache: Regex
`enumerator\(at:` verlangt den Doppelpunkt direkt nach `at`. → F003 (MEDIUM, AC-8 verlangt Alarm bei *jeder* neuen
Ordner-Durchsuchung).

### Runde 4
**Adversary:** Gegenprobe, ob F003/F004 echt oder nur theoretisch sind.
F003: `enumerator(atPath:)` ist die String-Variante derselben API und im Swift-Code dieses Repos üblich
(`contentsOfDirectory(atPath:)` in ClaudeServiceTests); ein künftiger Test mit `FileManager.default.enumerator(atPath:
repoRoot)` über `.claude/` oder `docs/` liefe am Wächter vorbei — genau der F001-Weg, den der Wächter nach der
Behebung abfangen soll. AC-8 sagt „eine neue Ordner-Durchsuchung in Swift-Tests ohne Eintrag in der bekannten Liste
→ Strukturtest schlägt fehl“; die Implementierungsdetails nennen die zwei Aufrufe nur als heutige Beispiele.
Nachweis reproduzierbar, Abhilfe eine Zeile (`enumerator\(at|contentsOfDirectory\(|subpaths(OfDirectory)?\(`).
F004: Nur über einen versionierten Ordner mit Endung `.strings` erreichbar; unwahrscheinlich, aber die Regel
verspricht „im Zweifel true“; Abhilfe: jede Pfadkomponente auf `.strings`/`.xcstrings` prüfen.
AC-1–AC-7 unverändert grün (AC-6: Dienst-Muster `server/a.py, docs/specs/a.md, CLAUDE.md,
server.yml unter Ablauf-Ordner, .dockerignore, .claude/x` → `needs_macos` False; AC-7: `contracts/claude/a.json` → True).
Kein Rückschritt durch 67ceedf: die `.strings`-Prüfung steht vor allen Skip-Zweigen und kann nur `False` liefern.

**Implementierer:** (nicht anwesend)

### Runde 5
**Adversary:** Nachprüfung F003/F004 gegen den ungecommitteten Stand (`git diff` auf scripts/ci_changed_paths.py,
scripts/test_ci_path_filter.py).
F003 — Mutationsprobe wiederholt (Kopie RestockTests/RestockUITests im Scratch-Ordner, Modul-`R` umgebogen, je eine
neue Datei): `enumerator(atPath: root)`, `enumerator(atPath:root)`, `subpaths(atPath:)`, `subpathsOfDirectory(atPath:)`,
`enumerator(at:…)`, `contentsOfDirectory(at:…)` → jeweils ALARM. Selbsttest `test_scan_call_matches_all_spellings`
(Z. 228) grün. Damit ist F003 in der gemeldeten Form geschlossen.
Nachbohren: Der Wächter prüft zeilenweise und verlangt `at` direkt nach `enumerator(`. Ein umbrochener Aufruf
`FileManager.default.enumerator(\n    at: root,\n    includingPropertiesForKeys: nil)` bzw. `enumerator(\n atPath: root)`
→ MISSED; ebenso `enumerator (atPath:)`/`subpaths (atPath:)` mit Leerzeichen vor der Klammer (Swift kompiliert das).
Der Umbruch ist die übliche Xcode-Formatierung langer Aufrufe (der bestehende Aufruf in PrivacyManifestTests.swift:288
hat drei Argumente auf einer Zeile, der nächste könnte umbrochen sein). → F005 (LOW), Rest von F003.
F004 — `docs/x.strings/readme.md`, `.claude/a.strings/b.json`, `server/l.XCSTRINGS/x.txt`, `docs/x/.strings`,
`docs/a.STRINGS ` → nicht übersprungbar. Gegenproben: `docs/a.stringsdict`, `docs/x.strings.md`, `docs/x.xcstrings.bak`
→ übersprungbar; korrekt, weil PrivacyManifestTests nur `pathExtension == "strings"` aufnimmt (Z. 290) und keine
`.xcstrings` liest. F004 geschlossen.
Regressionen: Die neue Prüfung kann nur `False` liefern (strenger), steht vor allen Skip-Zweigen. AC-6-Mischung
(`server/a.py, docs/specs/a.md, CLAUDE.md, .dockerignore, .claude/x, .github/workflows/server.yml`) → `needs_macos`
False; AC-7 `contracts/claude/a.json` → nicht übersprungbar; `SmartCart/a.swift` → nicht übersprungbar. Kein
Repo-Pfad mit einer `.strings`-Komponente in Ordnerform betroffen. Suiten: test_ci_path_filter 21, test_ci_release_build 5,
test_ci_share_extension 7, test_ci_ui_retry 8, test_claude_folder_targets 5, test_claude_contract 8 → 54 grün, 0 rot,
0 übersprungen (`qa_gate.py --run` verweigert: kein `qa_gate.test_command` konfiguriert, daher direkt ausgeführt).

**Implementierer:** (nicht anwesend)

### Runde 6
**Adversary:** Nachprüfung F005 gegen Commit 45121bd. `SCAN_CALL` (scripts/test_ci_path_filter.py:188) ist jetzt
`\b(enumerator|contentsOfDirectory|subpaths|subpathsOfDirectory)\s*\(` und wird auf den ganzen Dateitext angewendet
(Z. 197). Mutationsprobe auf frischer Kopie von RestockTests/RestockUITests (Modul-`R` umgebogen), Ausgangsmenge genau
{ClaudeServiceTests.swift, PrivacyManifestTests.swift} = KNOWN_DIRECTORY_SCANS (kein neuer Fehlalarm im Repo):
einzeilig `enumerator(atPath:)`, `subpaths(atPath:)`, `subpathsOfDirectory(atPath:)`, `enumerator(at:…)`,
`contentsOfDirectory(at:…)` → ALARM; umbrochen `enumerator(\n at: …)`, `enumerator(\n atPath:)`,
`contentsOfDirectory(\n atPath:)`, Kettenumbruch `FileManager.default\n .enumerator(atPath:)` → ALARM; Leerzeichen vor
der Klammer `enumerator (atPath:)`, `subpaths (atPath:)` → ALARM. Gegenproben `let enumerator = 1`,
`fm.myenumerator(x)` → kein Alarm (Wortgrenze). F005 geschlossen.
Regressionen: scripts/ci_changed_paths.py unverändert gegenüber Runde 5 (Z. 48); Fundmenge des Wächters unverändert.
Suiten: test_ci_path_filter 21, test_ci_release_build 5, test_ci_share_extension 7, test_ci_ui_retry 8,
test_claude_folder_targets 5, test_claude_contract 8 → 54 grün, 0 rot, 0 übersprungen.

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

Finding:
  ID: F003
  Severity: MEDIUM
  Category: spec_violation
  Code reference: scripts/test_ci_path_filter.py:184
  Description: `SCAN_CALL = re.compile(r"enumerator\(at:|contentsOfDirectory\(")` erkennt `FileManager.default.enumerator(atPath:)`, `subpaths(atPath:)` und `subpathsOfDirectory(atPath:)` nicht; Mutationsprobe: neue Testdatei mit diesen Aufrufen → `directory_scans()` ohne Treffer, `test_directory_scans_are_known` (Z. 219) bleibt grün.
  Spec requirement: AC-8 — eine neue Ordner-Durchsuchung in Swift-Tests ohne Eintrag in der bekannten Liste lässt den Strukturtest fehlschlagen.
  Conflict: Die String-Variante derselben Durchsuchung umgeht den Wächter; ein Test, der per `enumerator(atPath:)` über die Repo-Wurzel läuft, öffnet den F001-Weg erneut unbemerkt.
  Remediation: Regex auf `enumerator\(at|contentsOfDirectory\(|subpaths(OfDirectory)?\(` erweitern und einen Selbsttest mit den drei Schreibweisen ergänzen.
  Status Runde 5: GESCHLOSSEN (scripts/test_ci_path_filter.py:188, Mutationsprobe ALARM für alle einzeiligen Schreibweisen); Rest siehe F005.

Finding:
  ID: F004
  Severity: LOW
  Category: edge_case
  Code reference: scripts/ci_changed_paths.py:48
  Description: Nur die Endung des ganzen Pfads wird geprüft; `docs/x.strings/readme.md`, `.claude/a.strings/b.json`, `server/l.strings/x.txt` → `is_skippable` True. `RestockTests/PrivacyManifestTests.swift:290` filtert `pathExtension == "strings"` auch für Ordner, die der Enumerator liefert; `String(contentsOf:)` auf dem Ordner wirft → Test rot.
  Spec requirement: AC-8 — `.strings`/`.xcstrings` unter `.claude/`, `docs/` oder `server/` ergeben „macOS nötig“ (Grundsatz: kein Pfad, den ein macOS-Job liest, ist übersprungbar).
  Conflict: Ein PR, der nur einen Ordner `*.strings` unter übersprungbaren Pfaden anlegt, liefe auf Linux grün und machte den Hauptzweig rot. Heute existiert kein solcher Ordner.
  Remediation: `any(part.lower().endswith((".strings", ".xcstrings")) for part in p.split("/"))` statt nur der Endung des ganzen Pfads, plus Testfall `docs/x.strings/readme.md` → True; alternativ als Known Limitation festhalten.
  Status Runde 5: GESCHLOSSEN (scripts/ci_changed_paths.py:48 prüft jede Pfadkomponente).

Finding:
  ID: F005
  Severity: LOW
  Category: edge_case
  Code reference: scripts/test_ci_path_filter.py:188
  Description: `SCAN_CALL` wird je Zeile angewendet (`directory_scans`, Z. 195) und verlangt `at` unmittelbar nach `enumerator(`; ein umbrochener Aufruf `enumerator(` + Zeilenumbruch + `at:`/`atPath:` sowie `enumerator (`/`subpaths (` mit Leerzeichen werden nicht erkannt. Mutationsprobe: beide umbrochenen Formen → MISSED.
  Spec requirement: AC-8 — eine neue Ordner-Durchsuchung in Swift-Tests ohne Eintrag in der bekannten Liste lässt den Strukturtest fehlschlagen.
  Conflict: Die übliche Xcode-Formatierung langer Aufrufe umgeht den Wächter weiterhin; ein so geschriebener Repo-Wurzel-Scan über `.claude/` oder `docs/` bliebe unbemerkt.
  Remediation: Regex ohne `at`-Bindung und mit optionalem Leerraum: `(enumerator|contentsOfDirectory|subpaths|subpathsOfDirectory)\s*\(`; Selbsttest um `"enumerator("` am Zeilenende und `"subpaths (atPath: p)"` ergänzen. Fehlalarme sind unschädlich (Eintrag in KNOWN_DIRECTORY_SCANS).
  Status Runde 6: GESCHLOSSEN (45121bd; scripts/test_ci_path_filter.py:188/197, Mutationsprobe ALARM für umbrochene Aufrufe und Leerzeichen vor der Klammer).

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

Confirmation:
  AC: AC-8 (Teil F001-Behebung, Dateien)
  Code reference: scripts/ci_changed_paths.py:48
  Evidence: Runde 3: `.strings`/`.xcstrings`-Dateien unter `.claude/`, `docs/`, `server/` in jeder Groß-/Kleinschreibung und mit Leerzeichen → False; Testfälle test_ci_path_filter.py Z. 44-46 und Z. 224 grün. Offen: Ordnername (F004), Wächter-Regex (F003).
  Status: CONFIRMED (mit Einschränkung F003/F004)

Confirmation:
  AC: AC-8 (Teil Ordner-Durchsuchungen heute)
  Code reference: RestockTests/PrivacyManifestTests.swift:288
  Evidence: Einziger Repo-Wurzel-Scan; durch die `.strings`-Regel abgedeckt (außer F004).
  Status: CONFIRMED

Confirmation:
  AC: AC-8 (Teil weitere Leser)
  Code reference: RestockTests/ClaudeServiceTests.swift:108
  Evidence: Durchsucht nur SmartCart/Claude (nicht übersprungbar). Keine Ordnerreferenzen/Run-Scripts in pbxproj, kein `Bundle.paths(forResourcesOfType:)` in Tests, alle `#filePath`-Leser zielen auf nicht übersprungbare Pfade, macOS-Skripte ohne Repo-Glob.
  Status: CONFIRMED

Confirmation:
  AC: AC-8 (Teil .strings-Ordner, F004)
  Code reference: scripts/ci_changed_paths.py:48
  Evidence: Runde 5: jede Pfadkomponente mit Endung .strings/.xcstrings (beliebige Schreibung) → nicht übersprungbar; `.stringsdict`, `x.strings.md` bleiben übersprungbar (PrivacyManifestTests.swift:290 nimmt nur pathExtension "strings"). AC-6/AC-7 unverändert.
  Status: CONFIRMED

Confirmation:
  AC: AC-8 (Teil Wächter, F003)
  Code reference: scripts/test_ci_path_filter.py:228
  Evidence: Selbsttest deckt enumerator(at/atPath, contentsOfDirectory, subpaths, subpathsOfDirectory ab; Mutationsprobe für alle einzeiligen Schreibweisen ALARM. Offen nur F005 (umbrochene Aufrufe).
  Status: CONFIRMED (F005 in Runde 6 geschlossen)

Confirmation:
  AC: AC-8 (heutiger Repo-Scan)
  Code reference: RestockTests/PrivacyManifestTests.swift:288
  Evidence: Einziger Repo-Wurzel-Scan, einzeilig, vom Wächter erkannt und in KNOWN_DIRECTORY_SCANS.
  Status: CONFIRMED

Confirmation:
  AC: AC-8 (Teil weitere Leser, unverändert)
  Code reference: RestockTests/ClaudeServiceTests.swift:108
  Evidence: Unverändert seit Runde 3; nur SmartCart/Claude.
  Status: CONFIRMED

Confirmation:
  AC: AC-8 (Wächter vollständig, F005)
  Code reference: scripts/test_ci_path_filter.py:197
  Evidence: Ganzer Dateitext mit `\b(enumerator|contentsOfDirectory|subpaths|subpathsOfDirectory)\s*\(`; Mutationsprobe Runde 6: alle ein- und mehrzeiligen Schreibweisen ALARM, Wortgrenze verhindert Fehlalarme, Fundmenge im Repo = KNOWN_DIRECTORY_SCANS.
  Status: CONFIRMED

Confirmation:
  AC: AC-8 (.strings-Regel, Stand Runde 6)
  Code reference: scripts/ci_changed_paths.py:48
  Evidence: Unverändert seit Runde 5; jede Pfadkomponente mit .strings/.xcstrings nicht übersprungbar.
  Status: CONFIRMED

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`)

## Verdict

═══════════════════════════════════════
VERDICT: VERIFIED
═══════════════════════════════════════
The implementation withstood adversary testing.
Tests: 54 passed, 0 failed, 0 übersprungen (test_ci_path_filter 21, test_ci_release_build 5, test_ci_share_extension 7, test_ci_ui_retry 8, test_claude_folder_targets 5, test_claude_contract 8)
Edge cases: F001, F003, F004, F005 geschlossen und per Mutationsprobe belegt; F002 als Known Limitation dokumentiert
Regressions: None found (Regel nur strenger; Wächter-Fundmenge = KNOWN_DIRECTORY_SCANS)
Checklist: 11/11 points proven (Input, Output, Side effects, AC-1–AC-8)

## Geprüfte Dateien

- sha256:120a8dc9e4ddff1ce05e575c71c91ea204cfe888388c56a52a6c4417000a087a  RestockTests/ClaudeServiceTests.swift
- sha256:767e26bd20b7236c93876ad6c5547b605c473f396b72ee01122f012c7e756f43  RestockTests/PrivacyManifestTests.swift
- sha256:7c9de4502f6604a1fec57c5fdaaf1a4ffe5ea80f1420918708200d68c118ccb0  scripts/ci_changed_paths.py
- sha256:efc378671170b5edbc6a51bab074df4735c2bbdae6c663d612183dcbb38c509a  scripts/test_ci_path_filter.py

## Prüfbasis

- base: d481db10586c2404347230e13a1eac1c32f09fa6
- blob:aba000f28b947fb2e907a4e472ca3f1c0fe12cb2  RestockTests/ClaudeServiceTests.swift
- blob:c51c51f4e76a9b2b9727d4f50ae72acf91a50996  RestockTests/PrivacyManifestTests.swift
- blob:ad7dd44dce541baa839b62864b962b2938d0602d  scripts/ci_changed_paths.py
- blob:0c7bda037a0da9bd94c975fffa418fafc4437fd8  scripts/test_ci_path_filter.py
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  RestockTests/ClaudeServiceTests.swift
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  RestockTests/PrivacyManifestTests.swift
- fp:351b0c2219e6249547e46088dc215f8ec56f97a175748fc999fa1b72ee502168  scripts/ci_changed_paths.py
- fp:bc650fb1f59f078335a3f79fc78d6cf90bc02d98ea1e9c9d9f407c8910bd03e2  scripts/test_ci_path_filter.py

## Geprüfte Dateien

- sha256:120a8dc9e4ddff1ce05e575c71c91ea204cfe888388c56a52a6c4417000a087a  RestockTests/ClaudeServiceTests.swift
- sha256:767e26bd20b7236c93876ad6c5547b605c473f396b72ee01122f012c7e756f43  RestockTests/PrivacyManifestTests.swift
- sha256:9b3254d3ddcd7df97c527d97249ac7b54d425ca7b0bc508522fcda21af46661a  scripts/ci_changed_paths.py
- sha256:f55c42aecd3d04530da5630786652ff2ba826f806bae511d24d4cf068de1e1f6  scripts/test_ci_path_filter.py

## Prüfbasis

- base: d481db10586c2404347230e13a1eac1c32f09fa6
- blob:aba000f28b947fb2e907a4e472ca3f1c0fe12cb2  RestockTests/ClaudeServiceTests.swift
- blob:c51c51f4e76a9b2b9727d4f50ae72acf91a50996  RestockTests/PrivacyManifestTests.swift
- blob:db77892c1bdab758bf02e29c0c2a7783e8d1a1db  scripts/ci_changed_paths.py
- blob:4e5ebe3fd5408c6092f506625063766bd3ade9bc  scripts/test_ci_path_filter.py
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  RestockTests/ClaudeServiceTests.swift
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  RestockTests/PrivacyManifestTests.swift
- fp:1561985926d6906862393755b838ed11c066263013a0c8da74f54ab891ae6b55  scripts/ci_changed_paths.py
- fp:7722e14c7d36a3a9e91e71b2186f0864577cadeb6610a6c33c22da1565a62bc1  scripts/test_ci_path_filter.py

## Geprüfte Dateien

- sha256:120a8dc9e4ddff1ce05e575c71c91ea204cfe888388c56a52a6c4417000a087a  RestockTests/ClaudeServiceTests.swift
- sha256:767e26bd20b7236c93876ad6c5547b605c473f396b72ee01122f012c7e756f43  RestockTests/PrivacyManifestTests.swift
- sha256:9b3254d3ddcd7df97c527d97249ac7b54d425ca7b0bc508522fcda21af46661a  scripts/ci_changed_paths.py
- sha256:28778f3f1ba7d6baa07af9c298538122fc2fec01acdfe7fd6870cb41275dea21  scripts/test_ci_path_filter.py

## Prüfbasis

- base: d481db10586c2404347230e13a1eac1c32f09fa6
- blob:aba000f28b947fb2e907a4e472ca3f1c0fe12cb2  RestockTests/ClaudeServiceTests.swift
- blob:c51c51f4e76a9b2b9727d4f50ae72acf91a50996  RestockTests/PrivacyManifestTests.swift
- blob:db77892c1bdab758bf02e29c0c2a7783e8d1a1db  scripts/ci_changed_paths.py
- blob:7a40407544178d7a2451088a2f264e523224abbd  scripts/test_ci_path_filter.py
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  RestockTests/ClaudeServiceTests.swift
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  RestockTests/PrivacyManifestTests.swift
- fp:1561985926d6906862393755b838ed11c066263013a0c8da74f54ab891ae6b55  scripts/ci_changed_paths.py
- fp:05b6b31957f3da52aa065e5ffea157e80f88786160c2e8cdcdbdaa96dd3e035e  scripts/test_ci_path_filter.py

## Geprüfte Dateien

- sha256:120a8dc9e4ddff1ce05e575c71c91ea204cfe888388c56a52a6c4417000a087a  RestockTests/ClaudeServiceTests.swift
- sha256:767e26bd20b7236c93876ad6c5547b605c473f396b72ee01122f012c7e756f43  RestockTests/PrivacyManifestTests.swift
- sha256:9b3254d3ddcd7df97c527d97249ac7b54d425ca7b0bc508522fcda21af46661a  scripts/ci_changed_paths.py
- sha256:28778f3f1ba7d6baa07af9c298538122fc2fec01acdfe7fd6870cb41275dea21  scripts/test_ci_path_filter.py

## Prüfbasis

- base: d481db10586c2404347230e13a1eac1c32f09fa6
- blob:aba000f28b947fb2e907a4e472ca3f1c0fe12cb2  RestockTests/ClaudeServiceTests.swift
- blob:c51c51f4e76a9b2b9727d4f50ae72acf91a50996  RestockTests/PrivacyManifestTests.swift
- blob:db77892c1bdab758bf02e29c0c2a7783e8d1a1db  scripts/ci_changed_paths.py
- blob:7a40407544178d7a2451088a2f264e523224abbd  scripts/test_ci_path_filter.py
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  RestockTests/ClaudeServiceTests.swift
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  RestockTests/PrivacyManifestTests.swift
- fp:1561985926d6906862393755b838ed11c066263013a0c8da74f54ab891ae6b55  scripts/ci_changed_paths.py
- fp:05b6b31957f3da52aa065e5ffea157e80f88786160c2e8cdcdbdaa96dd3e035e  scripts/test_ci_path_filter.py
