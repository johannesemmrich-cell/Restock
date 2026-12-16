# Kontext: #397 Gescheitertes Speichern der Anmeldung trennt Liste und Konto

Workflow `fix-397-anmeldung-speichern`, Epic #279, Nebenbefund aus #388, Regel aus #347.

## Problem

Die Liste „von Claude angelegt“ gehört laut #347 genau einem Konto. Scheitert bei der Anmeldung mit Konto B das Speichern der
Sitzung, während in der Ablage noch das gültige Token von A liegt, steht das Merkmal schon auf B. Nach dem Neustart arbeitet die App
als A, dessen Einträge landen unter B, und B darf sie später zurückziehen.

## Betroffene Stellen

- `SmartCart/Claude/AccountState.swift`, `completeSignIn`: `adopt` (leert die Liste und setzt das neue Merkmal), dann `store.save`.
- `SmartCart/Claude/OrderExecutor.swift`, `OrderLedger.adopt`: Liste leeren und Merkmal setzen in einem Schritt.
- Leser der Liste: `withdraw_item` (`OrderExecutor+Items.swift`) und `addedByClaude` der Abschrift. Beide unverändert.

## Abhängigkeiten und Muster

- Spec `docs/specs/services/claude-kontowechsel-restzustand.md` (#347): „bisher kein Merkmal“ zählt als anderes Konto und leert die
  Liste bei der nächsten Anmeldung. Dieser sichere Zustand existiert also schon.
- Tests F347-T1 bis T10 in `RestockTests/AccountStateTests.swift` (Suite je Test, `WatchingStore`, `failNext(save:)`).
- Zeilengrenze und Strukturregeln: `scripts/test_claude_folder_targets.py`.

## Nachstellung

Belegt mit eingespielten Fehlern (`docs/artifacts/fix-397-anmeldung-speichern/nachstellung.txt`): Ablage beim Start unlesbar UND
Speichern scheitert. `notAllowed`/`retryLater` allein reichen nicht, weil die App dann angemeldet ist und keine Anmeldung beginnt.

## Risiken

- F347-T8 muss grün bleiben: die Liste ist beim Speichern schon leer, auch nach gescheitertem Speichern.
- Dieselbe Apple-ID darf ihre Liste durch ein gescheitertes Speichern nicht verlieren.

## Vorgaben des Leitstands (gelten bis zum Schluss)

- Jede Phase in einem Satz an `w2A:p3` (`herdr agent prompt w2A:p3 "#397 …"`), Abschluss mit dem Wort ABSCHLUSS.
- Keine Rückfragen an Henning, nichts auf seinen Geräten, nichts in App Store Connect, sichtbare Texte nur über den Leitstand.
- Auslieferung mit der nächsten App-Version. Erst mergen, wenn alle CI-Jobs sichtbar grün sind; abgebrochene Jobs selbst neu starten.
- Am Ende Worktree wegräumen und den eigenen Arbeitsbereich mit `herdr workspace close` schließen; geht das nicht, melden.

## Vorarbeit für die Analyse (Vorschlag, noch zu prüfen)

Zwei Schritte statt einem: Vor `store.save` bei anderem Konto Liste **und Merkmal** entfernen, das neue Merkmal erst **nach**
geglücktem Speichern setzen. Scheitert das Speichern, bleibt „Konto unbekannt“, und die nächste Anmeldung leert die Liste (Regel aus #347).

- Gegenüber „adopt meldet den Wechsel, bei Fehler Merkmal entfernen“: kein eigener Fehlerweg, und ein Prozessende zwischen Merkmal
  und Speichern ist ebenfalls abgedeckt.
- Dasselbe Konto: Merkmal und Liste bleiben unberührt. Unlesbares `sub`: Merkmal bleibt weg wie bisher.
- F347-T8 bleibt voraussichtlich grün (Liste beim Speichern leer), noch nicht ausgeführt.
- Haken: Nach gescheitertem Speichern und Rückkehr zu A verliert auch A bei der nächsten Anmeldung das Zurückziehen (sichere Seite).
- Zeilengrenze `MAX_A2_LINES` = 451 in `scripts/test_claude_folder_targets.py` vor dem Umbau gegenrechnen.
- Die Vertragsregel „voriges Konto nicht bekannt, gilt als ein anderes“ deckt den Fall; die Spec zu #347 braucht eine Zeile für
  „Anmeldung zugesagt, Speichern gescheitert“.

## Analysis

**Art:** Bugfix, Schwere niedrig (drei seltene Bedingungen zugleich), nichts Sichtbares ändert sich.

**Ursache (belegt, `nachstellung.txt`):** `AccountState.completeSignIn` ruft `OrderLedger.adopt` vor `store.save`. `adopt` leert nicht nur
die Liste, es schreibt auch schon das Merkmal des neuen Kontos. Scheitert `save`, gehört das Merkmal B, die Ablage aber noch A.

**Empfehlung:** Zwei Schritte. Vor `save`: bei anderem, unbekanntem oder unlesbarem Konto Liste und Merkmal entfernen. Nach geglücktem
`save`, vor `signedIn`: Merkmal des neuen Kontos setzen. Beides ohne `await` dazwischen auf dem Hauptakteur.

| Weg | Scheitert `save` | Prozessende zwischen den Schritten | Urteil |
|---|---|---|---|
| Zwei Schritte | Konto unbekannt, nächste Anmeldung leert | ebenso, sicher | gewählt |
| Im Fehlerzweig das Merkmal entfernen | sicher | Merkmal B bei Ablage A, Fehler bleibt | verworfen |
| `adopt` ganz nach `save` | Liste von A bleibt bei A | Sitzung B mit Liste und Merkmal A; widerspricht F347-T8 | verworfen |
| Bei Fehler die alte Sitzung leeren | Leeren kann ebenso scheitern, A wird ohne Abmeldung beim Dienst getrennt | Fehler bleibt | verworfen |

Frühere Entscheidung: Die Reihenfolge aus #347 (Liste vor dem Speichern leer) bleibt; nur das Setzen des Merkmals wandert dahinter.

**Umfang:** 2 App-Dateien (`OrderExecutor.swift`, `AccountState.swift`), etwa 15 Zeilen; dazu `AccountStateTests.swift`,
`scripts/test_claude_folder_targets.py` (`MAX_A2_LINES` steht genau auf 451, Anhebung mit Begründung), Spec zu #347 (Tabellenzeile
„Anmeldung zugesagt, Speichern gescheitert: Liste leer, Merkmal weg“). Kein neuer Schlüssel, kein Text, kein Dienst-Code.

**Tests (zuerst rot, wo der Fehler sie trifft):**
- A-Token in der Ablage, beim Start unlesbar, B anmelden, `save` scheitert: Liste leer und Merkmal weg.
- Danach Neustart als A, Auftrag legt an, Abmelden, B meldet sich an: Liste leer, `withdraw_item` abgelehnt, Artikel bleibt.
- Beim Aufruf von `save` steht noch kein Merkmal, nach geglückter Anmeldung das von B.
- Dieselbe Apple-ID, `save` scheitert: Liste und Merkmal bleiben. Unlesbares `sub`, `save` scheitert: beides weg.
- Rückkehr zu A nach dem Fehlschlag: Liste leer (hingenommene Grenze). F347-T1 bis T12 bleiben grün.

**Gegenprüfung (analysis-challenger, nur gelesen, kein Testlauf):** kein Ablauf gefunden, in dem Liste und Konto trotz des Fixes
auseinanderlaufen. Nicht geprüft: Verhalten des Schlüsselbunds bei teilweisem Erfolg von `save`.

**Risiko:** niedrig. Offene Produktfragen: keine.
