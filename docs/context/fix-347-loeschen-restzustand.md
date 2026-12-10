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
