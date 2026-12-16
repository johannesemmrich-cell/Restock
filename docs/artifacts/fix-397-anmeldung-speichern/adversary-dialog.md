# Adversary Dialog — fix-397-anmeldung-speichern
Spec: docs/specs/services/claude-anmeldung-speichern.md
Datum: 2026-12-16 15:12

## Checkliste
- [x] **AC-1:** Given Konto A hat Artikel über Claude angelegt und das Speichern der Anmeldung von Konto B scheitert / When die App neu startet und B sich später erfolgreich anmeldet / Then kann Claude die Artikel von A nicht zurückziehen und die Artikel bleiben stehen.
- [x] **AC-2:** Given ein normaler Kontowechsel von A zu B / When die Anmeldung gelingt / Then verhält sich die App wie bisher: Liste geleert, Merkmal von B gesetzt.
- [x] **AC-3:** Given derselbe Nutzer meldet sich mit derselben Apple-ID an / When das Speichern der Sitzung scheitert / Then verliert er nichts: Claude kann seine Einträge weiter zurückziehen.
- [x] **AC-4:** Given das neue Konto ist nicht erkennbar / When das Speichern scheitert / Then ist die Liste geleert statt übernommen.
- [x] **AC-5:** Given die Änderung ist ausgeliefert / When man den Umfang prüft / Then betrifft sie nur zwei App-Dateien mit etwa 15 Zeilen, ohne neuen Schlüssel und ohne sichtbaren Text.
- [x] **AC-6:** Given die Regeln aus #347 / When die bisherigen Tests laufen / Then bleiben sie unverändert grün.

## Dialog

### Runde 1
**Adversary:** Nur gelesen. Grenzfälle geprüft: Prozessende zwischen den Schritten (kein Fenster mit Merkmal B bei Ablage A), unlesbares `sub`, dieselbe ID, Teil-Erfolg von `save`, laufender Auftrag während der Anmeldung (`@MainActor`, kein `await` zwischen Schritt 1 und 2), weitere Schreiber des Merkmals (nur `setOwner`, `releaseItems`, `clear`), Altbestand (laut Spec hingenommen). Kein Bruch. Verlangt: N1, N2, volle Suite, Strukturtest.
Finding F001: Severity LOW, Category edge_case, Teil-Erfolg von `save` ohne eigenen Test.
  Evidence: Merkmal wird nur nach geglücktem `save` gesetzt, die Spec nennt die Grenze. Remediation: hingenommen.
Finding F002: Severity LOW, Category anti_pattern, Tabelle der #347-Spec nennt „Speichern gescheitert, dasselbe Konto“ nicht als eigene Zeile.
  Evidence: der Absatz „Reihenfolge bei der Anmeldung“ deckt es ab. Remediation: erledigt.
**Implementierer:** N1 und N2 in `nachweis.txt` (Commit af579d4), volle Suite geliefert.

### Runde 2
**Adversary:** N1 belegt den Ablauf am echten Schlüsselbund vorher/nachher. N2: beide Fälle grün. Volle Suite selbst nachgezählt: 1253 Tests, 0 Fehlschläge, 4 übersprungen (alle vier brauchen den lokalen Dienst und überspringen sich ohne ihn). Strukturtest selbst gefahren, grün. Korrektur zu Runde 1: beide App-Dateien sind geändert, nicht nur OrderExecutor.swift.
**Implementierer:** Einordnung der vier übersprungenen Tests: N2 fährt einen davon (`TranscriptResignInLiveTests`), die übrigen drei (`AccountLiveServiceTests`, `TranscriptLimitsLiveTests`) liefen für #397 nicht.

### Bestätigungen
Confirmation: AC-1
  Code reference: SmartCart/Claude/AccountState.swift:83
  Evidence: Merkmal erst nach geglücktem Speichern; N1 auf af579d4: Merkmal=B false, Liste ohne Artikel von A, Zurückziehen rejected (vorher true, true, done).
  Status: CONFIRMED

Confirmation: AC-1
  Code reference: RestockTests/AccountStateTests.swift:1167
  Evidence: F397-T1 und T2 vorher rot, jetzt grün.
  Status: CONFIRMED

Confirmation: AC-2
  Code reference: SmartCart/Claude/AccountState.swift:79
  Evidence: Liste vor dem Speichern leer, danach Merkmal B (T3); N2 FAILED=0 in beiden Fällen.
  Status: CONFIRMED

Confirmation: AC-3
  Code reference: SmartCart/Claude/OrderExecutor.swift:50
  Evidence: Dieselbe Apple-ID kehrt sofort zurück; T4 vergleicht alle vier Schlüssel.
  Status: CONFIRMED

Confirmation: AC-4
  Code reference: SmartCart/Claude/OrderExecutor.swift:58
  Evidence: Unlesbares sub: Liste und Merkmal weg, nichts gesetzt; T5 grün.
  Status: CONFIRMED

Confirmation: AC-5
  Code reference: scripts/test_claude_folder_targets.py:47
  Evidence: Zwei App-Dateien, kein neuer Schlüssel, kein sichtbarer Text; Strukturtest 35 Tests grün.
  Status: CONFIRMED

Confirmation: AC-6
  Code reference: RestockTests/AccountStateTests.swift:1000
  Evidence: F347-Tests unverändert; volle Suite 1253 Tests, 0 Fehlschläge, 4 übersprungen.
  Status: CONFIRMED

## Herkunft der Vorbedingungen

| Feld | Produktions-Schreibstelle | Bedingung davor | Test |
|---|---|---|---|
| Kontomerkmal setzen | `setOwner` aus `completeSignIn` | `store.save` geglückt, `sub` lesbar | F397-T1, T3, T5 |
| Liste und Merkmal entfernen | `releaseItems` aus `completeSignIn` | Konto nicht nachweislich dasselbe | F397-T1, T2, T5, F347-T4 bis T6 |
| alle Schlüssel entfernen | `clear` | bestätigtes Löschen | F347-T1, T2 |

## Verdict

VERDICT: VERIFIED
Alle sechs ACs belegt, zwei LOW-Hinweise ohne Handlungsbedarf.

## Geprüfte Dateien

- sha256:5c22e110b3afaa31db945e2e1755ec95003b6514335d5a60d36ed079a234f7e7  RestockTests/AccountStateTests.swift
- sha256:f4396937ea90e541450107a7697425ac3f7f4a500332562c500bb41ca520deb0  SmartCart/Claude/AccountState.swift
- sha256:5b07867cb76c2aba725d94c73a7c034968a13c6b9b7c11d6e67f7df46cf368f9  SmartCart/Claude/OrderExecutor.swift
- sha256:79845c693cf8acf953af68bfa8751fd59cbcdb3af61131d8e34cda9bdfe84def  scripts/test_claude_folder_targets.py

## Prüfbasis

- base: b250d8b6ec7a48a75b6f3419201a3208ab930d6f
- blob:08433f62b559f25d054ae4de06139dbc90427240  RestockTests/AccountStateTests.swift
- blob:c864ef3673bedf55a7cd83fe6c4c89b1aae03fe5  SmartCart/Claude/AccountState.swift
- blob:59e6b16c90fc96cf02a43785270da12d78951917  SmartCart/Claude/OrderExecutor.swift
- blob:601e63803f94ddad5b96f77598cc149d313645f3  scripts/test_claude_folder_targets.py
- fp:355a11e493fcac31997711df09e56370c4e23419b48e28464120fff5e37144ee  RestockTests/AccountStateTests.swift
- fp:48420e60b38314f3798f78edda6c688462c5e567e3432d8081d312ce6819d1d6  SmartCart/Claude/AccountState.swift
- fp:379851bfabae459cd33e7425f24ca51dfb84c7105a5fc6ac55eade15ef3d621c  SmartCart/Claude/OrderExecutor.swift
- fp:a8b59f7d1ff7106871a0c3b856f8d7b16c2b80bc8c2df92a554fd6fded74a21b  scripts/test_claude_folder_targets.py
