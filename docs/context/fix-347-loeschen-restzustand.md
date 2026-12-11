# Context: fix-347-loeschen-restzustand

## Request Summary
Issue #347 (Epic #279): Nach „Konto löschen“ und nach einem Wechsel der Apple-ID bleibt die lokale Liste „von Claude angelegt“
liegen. Claude des neuen Kontos darf dadurch Artikel zurückziehen, die es nie angelegt hat.

## Related Files (Stand origin/main 0a12dc5)
| File | Relevanz |
|------|----------|
| `SmartCart/Claude/AccountState.swift` | `completeSignIn`, `signOut`, `deleteAccount`: leeren nur die Sitzungsablage |
| `SmartCart/Claude/OrderExecutor.swift` | `OrderLedger`: Schlüssel `claudeAddedItemIDs`, `claudeOrderLineLedger`, `claudeOrderResultLedger` (App-Gruppe), kein Löschweg |
| `SmartCart/Claude/OrderExecutor+Items.swift:45` | `withdraw_item` erlaubt, wenn die Kennung in der Liste steht |
| `SmartCart/Claude/AccountWiring.swift` | einzige Erzeugung des `AccountState` in der App |
| `SmartCart/Claude/TranscriptSender.swift:32` | liest die Liste für `addedByClaude` |
| `docs/vertrag/claude-verbindung.md` („Absender“) | sagt nichts zu Abmelden, Löschen, Kontowechsel |
| `RestockTests/AccountStateTests.swift`, `AccountWiringTests.swift`, `OrderExecutorItemsTests.swift` | bestehende Testhilfen (`AccountWire`, `InMemorySessionStore`, `OrderFixtures`) |

## Dependencies
- Upstream: Apples Identitätstoken (JWT, Feld `sub` = stabile Nutzerkennung je Entwicklerteam), Dienst `/auth/apple`, `/auth/delete`.
- Downstream: `OrderExecutor` (`withdraw_item`), Abschrift (`addedByClaude`), Wiederholungsschutz der Aufträge (Ledger).

## Existing Specs
- `docs/specs/services/claude-kontozustand.md`, `claude-auftraege-ausfuehren.md`, `claude-auftraege-ergebnis-ledger.md`

## Risks & Considerations
- PR #360 (#299, andere Sitzung) ändert `AccountState.swift` an anderer Stelle (`connectorAddress`): vor der Umsetzung auf den neuen Stand aufsetzen.
- Ledger beim Abmelden oder Kontowechsel zu leeren bräche „höchstens einmal wirksam“ (Vertrag): ein ausgeführter, noch nicht
  gemeldeter Auftrag käme nach erneutem Anmelden ein zweites Mal und würde noch einmal ausgeführt.
- Testläufe dürfen nicht die echte App-Gruppe leeren: Ablage muss einsetzbar sein.

## Analysis

### Ursache (belegt)
`AccountState` kennt `OrderLedger` nicht; `signOut`/`deleteAccount` rufen nur `clearStore()`. `completeSignIn` vergleicht das Konto
nicht mit dem vorigen. `OrderExecutor+Items.swift:45` prüft nur die Kennungsliste, nicht das Konto.

### Fälle
| Fall | Heute | Soll |
|---|---|---|
| Konto löschen (204) | alles bleibt | Liste, beide Ledger und Kontomerkmal weg (der Dienst hat alle Aufträge gelöscht) |
| Abmelden, dieselbe Apple-ID | bleibt | bleibt |
| Abmelden, **andere** Apple-ID | B darf A's Einträge zurückziehen | Liste wird vor `signedIn` geleert; Ledger bleiben (höchstens einmal) |
| Sitzung beim Dienst unbekannt (401) | bleibt | bleibt; der Vergleich bei der nächsten Anmeldung entscheidet |
| Altbestand ohne Kontomerkmal, dann neue Anmeldung | bleibt | unbekannt zählt als anderes Konto: Liste leeren |

Gegen den Vorschlag des Issues („beim Abmelden behalten“) spricht allein der Kontowechsel; der Vergleich bei der Anmeldung schließt ihn.

### Technischer Weg (Empfehlung)
Die App merkt sich in der App-Gruppe den SHA-256 der Apple-Nutzerkennung (`sub` aus dem Identitätstoken) des Kontos, dem die Liste
gehört. `OrderLedger` bekommt „Konto übernehmen“ (anderes oder unbekanntes Konto → Liste leeren, Merkmal setzen) und „alles leeren“.
`AccountState` ruft das erste nach der Zusage des Dienstes und vor dem Speichern der Sitzung, das zweite nach 204 beim Löschen.
`AccountState` nimmt das Ledger als optionale Abhängigkeit, `ClaudeService.account` setzt das echte ein.

### Alternativen
- Auch beim Abmelden leeren: einfacher, kein Merkmal nötig; aber wer sich mit derselben Apple-ID wieder anmeldet, kann Claudes
  eigene Einträge nie mehr zurückziehen lassen. Kippt die Tech-Lead-Entscheidung im Issue.
- Kennungsliste je Konto führen: A bekäme seine Liste nach A→B→A zurück; mehr Zustand, der nach einem Wechsel nie verfällt.
- Kontokennung vom Dienst liefern lassen: Vertrags- und Dienständerung für denselben Zweck.

### Umfang
3 App-Dateien (`AccountState`, `OrderExecutor`, `AccountWiring`), etwa +45 Zeilen, dazu Tests und Vertrag. Keine Oberfläche, keine
Berechtigung, kein Schema. Neuer Schlüssel in der App-Gruppe: `claudeAddedItemsOwner`.

### Offene Grenzen
- Die Liste wird weiterhin nie gekürzt (nur Kennungen, kein Schaden); bewusst nicht Teil dieses Issues.
- A→B→A: A's Liste bleibt leer.

### Hinweise für die Umsetzung
- Zeilengrenze: `scripts/test_claude_folder_targets.py` (T24) erlaubt für `Nonce`, `AccountState`, `AccountWiring` zusammen 265
  Zeilen; Stand 263, #299 bringt 3 weitere in `AccountState`. Vor der Umsetzung neu messen. Logik (Merkmal, `sub` lesen, leeren)
  deshalb in `OrderLedger`, in `AccountState` nur die zwei Aufrufe; die Grenze nur mit Begründung in der Spec anheben. Auch die
  Grenzen für A6/A7 (`OrderExecutor*.swift`, je 250) prüfen.
- Testtoken in den Bestandstests („id“) sind keine JWT: ohne lesbare Kennung zählt das Konto als unbekannt.
- Reihenfolge in `completeSignIn`: Konto übernehmen VOR `store.save`, damit ein Abbruch dazwischen nie eine fremde Liste hinterlässt.
- Arbeitsbereich ist w47 (MacBook Pro); Leitstand w2A:p1, je Issue zwei Sätze per `herdr agent prompt`.

### Stand nach RED (2026-12-10, 21:30 MEZ) für die Umsetzung
- Tests erwarten diese Signaturen: `AccountState.init(client:store:ledger: OrderLedger? = nil, device:)` und
  `ClaudeService.account(info:arguments:transport:ledger: OrderLedger = OrderLedger(), persistentStore:)`. Namen der neuen Funktionen in
  `OrderLedger` sind frei (Vorschlag `adopt(identityToken:)`, `clear()`, `ownerKey`). Beim Übernehmen zuerst die Liste leeren, dann das Merkmal setzen.
- JWT-Nutzlast ist base64url ohne Füllzeichen; nur genau drei Teile gelten als lesbar. Hash geht über CryptoKit (vgl. `Nonce.hashed`).
- Strukturtests in `scripts/test_claude_folder_targets.py`, die mit der Umsetzung anschlagen: `MAX_A2_LINES` (Stand 263 von 265, PR #360 bringt 3
  dazu) und `test_a6_diff_scope`/`test_a7_diff_scope`, die `AccountWiring.swift` im Diff gegen main verbieten (Umfangsregel der alten Issues
  #293/#294; für #347 mit Begründung herausnehmen, sonst nichts lockern).
- RED lief in einer Wegwerf-Kopie (App-Code wie main, neue Parameter ignoriert): 11 Swift-Tests und T12 rot, Belege `red-*.txt` und
  `test-red-output.txt` unter `docs/artifacts/fix-347-loeschen-restzustand/`. Im Worktree übersetzen die Tests erst mit der Umsetzung.
- Durchläufe auf committetem Stand: `scripts/run-claude-resignin-live.sh <Ordner> Restock-Resignin-347` (T14, etwa 2 min) und
  `scripts/run-claude-settings-walkthrough.sh <Ordner> Restock-Validate-272 '^(c|d)-.*-hell'` (T13, etwa 1 min). Beide nehmen die Sperren selbst.
- Verweise ergänzen: `claude-auftraege-ergebnis-ledger.md` Zeile 78, `claude-auftraege-abholen.md` ab Zeile 193, `claude-kontozustand.md`.

### Abweichungen in den Strukturtests (Umsetzung, 2026-12-10)
Steht hier statt in der Spec, weil die freigegebene Fassung unverändert bleibt.
- **Zeilengrenze:** `MAX_A2_LINES` (`Nonce`, `AccountState`, `AccountWiring` zusammen) steigt von 265 auf 274: 263 Zeilen Bestand, 8 für das
  einsetzbare Ledger und seine zwei Aufrufe, 3 für #299 (PR #360). Die Logik selbst liegt in `OrderLedger`.
- `test_a6_diff_scope` und `test_a7_diff_scope` verbieten `AccountWiring.swift` im Diff nicht mehr: Das war die Umfangsregel von #293/#294,
  hier wird dort das Ledger eingesetzt.
