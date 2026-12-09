# Context: Claude-Verbindung für TestFlight einschalten (#344)

Workflow `feat-344-claude-testflight`, Epic #279, Schritt vor der iPhone-Abnahme #297 (PO-Entscheidung 2026-12-09, 11:50 MEZ).

## Request Summary

Ein TestFlight-Build soll die Claude-Verbindung eingeschaltet haben können (Schalter `RSClaudeEnabled` und Dienstadresse
`RSServiceURL`), die App-Store-Fassung bleibt nachweislich aus. Weg aus Loose Ends übernehmen; Sichtbarkeit für Tester und
die Sicherung „aus im App Store“ sind Produktfragen für die Analyse.

## Stand in Restock (main @ 5fedfa1)

- `project.yml:45` (Ziel `SmartCart`, `info.properties`): `RSClaudeEnabled: false`, kein `RSServiceURL`. Abbild in
  `SmartCart/Generated-Info.plist:36-37` (`<false/>`). `GENERATE_INFOPLIST_FILE = YES` plus `INFOPLIST_FILE` (App, Debug und
  Release). Die CI ruft **kein** `xcodegen generate` auf; die eingecheckte Plist geht so ins Archiv.
- `SmartCart/Claude/ServiceClient.swift:139-170` `ClaudeService.client(info:transport:)`: nur echtes Bool `true` und
  `RSServiceURL` mit `https` und Host (bzw. `http` nur localhost unter DEBUG) ergeben einen Client, sonst `nil`. Kein
  Rückfall-Dienst (anders als Loose Ends `AccountWiring.serviceURL`) → die Dienstadresse muss im Claude-Bau mitgesetzt werden.
- `RestockTests/ClaudeServiceTests.swift:80-94` T13: zwei Tests: (a) `Bundle.main` hat `RSClaudeEnabled == false` und kein
  `RSServiceURL`, (b) Quelltext von `Generated-Info.plist` und `project.yml` spiegelt „aus“, ohne Adresse. Der Testhost ist ein
  Debug-Build aus der Quelle; (a) bleibt im Quellstand richtig, kann aber nie ein Archiv prüfen.
- `.github/workflows/testflight.yml`: Eingaben `dry_run` (Standard an) und `build_number`; ein Job: Archive (Release),
  „Check signing (dry run)“ nur bei `dry_run`, Upload-Artefakt bei `dry_run`, Export/Upload nur von `main` ohne `dry_run`.
  Keine Prüfung von Info-Werten am Archiv.
- Kein Werkzeug ordnet Builds einer App-Store-Version zu: Henning wählt den Build selbst in App Store Connect
  (`docs/specs/appstore/b3-betrieb-restschritte.md` Changelog 2026-10-30). Der „Was testen?“-Text wird nach seinem Wort im
  Browser gesetzt, nicht per Skript (`scripts/asc_*` schreiben `whatsNew` bewusst nicht, `test_asc_scripts.py` BAD_WORDS).
  `scripts/asc_check.py` ist der lesende Prüfer vor dem Einreichen (`--all`), Pfad-Zaun `asc_lib.ALLOWED`.
- Version: `MARKETING_VERSION` 1.0.1, Build 41 (zuletzt Probelauf #296, kein Upload).
- Dienst `https://restock.henemm.com` läuft (B2 #296); Tür `ALLOWED_APPLE_SUBS` lässt nur zugelassene Apple-Konten herein,
  andere sehen in der App den Zustand `notAllowed` (Hinweis „noch nicht freigeschaltet“).
- Einstellungsabschnitt „Claude“ (#290): sichtbar genau dann, wenn ein `AccountState` existiert (Schalter + Adresse), ohne
  Entwicklermodus (PO 2026-12-07).

## Vorbild Loose Ends (Schnitt 4c-2a, #615, Commit d7072d55; zurückgebaut in S5c b1abb179, als der Schalter an die Quelle ging)

- Quelle bleibt aus (`LEAccountEnabled: false`). TestFlight-Eingabe `konto` (bool, Standard aus); `ACCOUNT_BUILD` nur bei
  `inputs.konto == true`. Schritt „Set the account switch“ nach dem Erzeugen, vor dem Archiv:
  `plutil -replace LEAccountEnabled -bool YES LooseEnds/Info.plist`.
- Archivprüfung **in jedem Lauf**: `LEAccountEnabled` Typ `bool` und Wert gleich der Eingabe (auch „aus“ wird belegt); Abweichung
  → rot, kein Upload (Export hinter der Prüfung). Ergebnis als Tabellenzeile in der Lauf-Zusammenfassung.
- Kennzeichnung „KONTO-BAU – nie für den App Store“ im „Was testen“-Text (automatisch geschrieben) und eine Sperre in
  `asc_store_version.py`, die gekennzeichnete oder unlesbare Bauten nie einer Store-Version zuordnet (fail-closed).
  Verworfene Alternative dort: eigene Versionsschiene (Konto-Bau mit anderer `MARKETING_VERSION`; Apple selbst verbietet die
  Zuordnung), „würde gewählt, wenn die Prüfung der Kennzeichnung je einen Konto-Bau durchließe“.
- Dienstadresse: in Loose Ends nicht gesetzt (Rückfall im Code). In Restock gibt es keinen Rückfall → `RSServiceURL` muss der
  Schritt mitsetzen.

## Unterschiede, die die Übernahme formen

1. Restock hat keine automatische Zuordnung zur Store-Version und schreibt „Was testen?“ nicht per Skript; die Sperre aus
   Loose Ends hat hier keinen Ort, an dem sie greift. Entsprechung: der lesende Prüfer `asc_check.py`, der vor dem Einreichen
   läuft, oder die Versionsschiene.
2. Kein `xcodegen` in der CI: der Schalt-Schritt ändert direkt `SmartCart/Generated-Info.plist` im Runner vor dem Archiv.
3. Zwei Werte statt einem (Schalter und Adresse).

## Related Files

| File | Relevance |
|------|-----------|
| `.github/workflows/testflight.yml` | Eingabe, Schalt-Schritt, Archivprüfung |
| `SmartCart/Generated-Info.plist`, `project.yml` | Quelle bleibt aus |
| `RestockTests/ClaudeServiceTests.swift` | T13 umstellen |
| `scripts/test_*.py` (neu oder vorhanden) | Textprüfung des Workflows und der Prüflogik |
| `scripts/asc_check.py`, `scripts/asc_lib.py` | möglicher Ort der Store-Prüfung |
| `docs/testflight-setup.md` | Ablauf beschreiben |
| `docs/vertrag/claude-verbindung.md` | nur ergänzen (Abschnitt Build-Wege), falls nötig |

## Existing Patterns

- Python-Strukturtests in `scripts/test_*.py`, in der CI-Liste „Strukturtests (Python)“.
- Archiv-Belege als `$GITHUB_STEP_SUMMARY`-Tabelle (Loose Ends `row`).

## Risks & Considerations

- Ein Claude-Bau mit Version 1.0.1 ließe sich in App Store Connect von Hand der Store-Version zuordnen.
- Externe TestFlight-Tester brauchen Apples Beta-Prüfung; interne nicht.
- T13 darf nicht schwächer werden: die Quelle muss weiter „aus“ belegen, das Archiv kommt dazu.
- Keine Swift-Änderung nötig (App-Code-Grenze unkritisch).

## Analysis

Art: Feature (Build-Weg). Kein App-Code; betroffen sind nur Ablauf, Prüfskript, Tests und Doku.

### Befunde (2026-12-09)

- T13 bleibt grün, solange die Quelle aus bleibt: er prüft Quelle und Testhost-Bündel, nie ein Archiv. „Passend umgestellt“
  heißt: T13 bleibt Wächter der Quelle (Kommentar und Name auf „Quelle aus, Claude-Bau nur im TestFlight-Lauf“), der Beleg
  am Paket kommt als Archivprüfung im Ablauf dazu (Strukturtest prüft deren Vorhandensein und Reihenfolge).
- `debugService` (Debug-Weg ohne Schalter) ist nur unter `#if DEBUG` aktiv; Widget- und Teilen-Ziel tragen die Schlüssel
  nicht. `INFOPLIST_FILE` des App-Ziels ist `SmartCart/Generated-Info.plist` (Debug und Release).
- `plutil -replace RSClaudeEnabled -bool YES` und `plutil -insert RSServiceURL -string https://restock.henemm.com` vor dem
  Archiv; `-insert` bricht ab, wenn der Schlüssel schon steht (gewollt).
- `asc_check.py sec_build` liest heute nur Nummer, Verarbeitungsstand und Verschlüsselung. Die ASC-API kennt keine
  Info.plist-Werte; das einzige lesbare Merkmal am Bau ist „Was testen?“ (`GET /v1/builds/{id}/betaBuildLocalizations`,
  `whatsNew`), genau das liest Loose Ends. Der Pfad kommt in den eigenen Lesezaun von `asc_check` (`FENCE`), nicht in
  `asc_lib.ALLOWED` (Schreibweg).
- Restock schreibt „Was testen?“ nicht per Skript; Claude entwirft den Text (Pflicht: Henning sieht ihn vorher), Henning
  setzt ihn im Browser. Die Marke steht damit in jedem Claude-Bau-Text, den Claude vorlegt.

### Varianten (Sicherung „nie im App Store“)

| Variante | Dateien | Zeilen ca. | Erzwungen durch | Lücke |
|---|---|---|---|---|
| A Marke „CLAUDE-BAU – nie für den App Store“ + Sperre in `asc_check` (fail-closed) — Loose-Ends-Weg | testflight.yml, asc_check.py, 2 Testdateien, Doku | 80 | Prüfer vor dem Einreichen | überschriebener Text; Prüfer übersprungen |
| B eigene Versionsschiene (`MARKETING_VERSION` 1.1.0 nur im Claude-Bau) — in Loose Ends verworfen | testflight.yml, Test, Doku | 20 | Apple | fällt mit echter 1.1.0; zwei Nummern in TestFlight |
| C Build-Nummer mit Suffix (42.1) | testflight.yml, Test | 15 | Prüfer | eigene Erfindung, Apple-Reihenfolge ungeklärt → verworfen |
| D nur Text | Doku | 5 | niemand | rein menschlich → verworfen |

Empfehlung A (PO-Vorgabe: Loose-Ends-Weg übernehmen). Archivprüfung in jedem Lauf (Typ bool, Wert = Eingabe, Adresse genau
bei „an“), rot vor dem Export, Zeile in der Lauf-Zusammenfassung. Alternative B würde gewählt, wenn die Marke je einen
Claude-Bau durchließe; kippt keine ADR, nur diese Festlegung.

### Sichtbarkeit für Tester

Der Abschnitt „Claude“ erscheint für jeden, der einen Claude-Bau installiert; die Tür des Dienstes lässt nur zugelassene
Apple-Konten herein, andere sehen „noch nicht freigeschaltet“. Empfehlung: Claude-Bauten nur an die interne Gruppe (keine
Beta-Prüfung durch Apple nötig), externe Gruppen bekommen nur normale Bauten.

### Umfang und Reihenfolge

1. Eingabe `claude` (bool, Standard aus), Schalt-Schritt vor dem Archiv. 2. Archivprüfung jedes Laufs vor Export.
3. `asc_check sec_build`: Was-testen des zugeordneten Builds lesen, Marke oder Unlesbares → Abweichung. 4. Strukturtests
(`test_testflight_workflow.py`, `test_asc_check.py`). 5. T13 präzisieren. 6. `docs/testflight-setup.md`. 7. Text von #297
an PO-Entscheidung 2026-12-07 anpassen (ohne Entwicklermodus, Claude-Bau über TestFlight). Beleg: `dry_run` mit und ohne
`claude`, `plutil` am heruntergeladenen Archiv. Kein Upload, nichts bei Apple.

Vorschau: `docs/artifacts/feat-344-claude-testflight/vorschau.html` (hell/dunkel als PNG).

### PO-Entscheidung (2026-12-09, ca. 14:50 MEZ, wörtlich)

„Hier kommt doch nichts einfach soo in den AppStore. Das ist doch ein bewusster Schritt den ich veranlasse. Also fokussiere
dich darauf, die Version fertig zu stellen und nicht Nebenkriegsschauplätze zu eröffnen.“

Folge für den Umfang: **keine Store-Sperre** (weder Marke + `asc_check` noch Versionsschiene), keine Frage zur Testergruppe.
Es bleibt: Eingabe `claude` im TestFlight-Ablauf (Standard aus), Schalt-Schritt vor dem Archiv (Schalter + Dienstadresse),
Archivprüfung in jedem Lauf (belegt, dass das Paket den gewählten Zustand trägt, sonst rot vor dem Export), Strukturtests,
T13 präzisiert (Quelle bleibt aus), `docs/testflight-setup.md`, Text von #297 an die Entscheidung vom 2026-12-07 angepasst.
Beleg: `dry_run` mit und ohne `claude`, Werte am Archiv. Verworfen: Varianten A–D oben (Vorschau im Issue-Kommentar).
