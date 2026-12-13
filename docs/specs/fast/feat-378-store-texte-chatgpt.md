# Mini-Spec: Store-Texte und Prüfnotizen nennen Claude und ChatGPT (Issue #378)

Teil von Epic #359 (S5), Leitstand Epic #279. Nach #376 (ChatGPT echt verbunden) und #377 (App-Texte „Claude und ChatGPT“,
PR #383) sollen auch die Store-Texte, „Was ist neu“ und die Notizen für Apples Prüfer beide KIs nennen.

PO-Vorgaben (2026-12-13, Kommentar an #377 und Auftrag des Leitstands):
- allgemein halten: keine Menünamen von Claude oder ChatGPT („Connectors“, „Plugins“, „+“, „MCP-Server“), keine Abo-Einschränkungen;
- Datenschutztexte bleiben unverändert (#379 not planned): `docs/appstore/datenschutz.md` und `LegalView` werden nicht angefasst;
- Kimi nirgends;
- nur im Repo vorbereiten: nichts hochladen, nichts in App Store Connect eintragen, nichts einreichen.

Dieser Abschnitt „Store-Texte“ ersetzt den gleichnamigen Abschnitt in `docs/specs/services/claude-oeffnung.md` (#299) als
freigegebenen Wortlaut; `scripts/test_asc_texts.py` liest ab jetzt diese Datei. Name, Untertitel, Schlüsselwörter, Adressen und
der übrige Beschreibungstext bleiben wie in `docs/specs/appstore/app-store-auftritt.md`. Der Block steht weiter unmittelbar vor
„RESTOCK PRO“. Begriff für den Weg in der KI ist wie in der App „eigene Verbindung“ / „custom connection“ (statt „Connector“).

## Store-Texte

#### de description

```
MIT CLAUDE ODER CHATGPT, WENN DU WILLST
Melde dich in den Einstellungen mit Apple an und füge Restock in Claude oder ChatGPT als eigene Verbindung hinzu (Adresse: https://restock.henemm.com/mcp). Dann können Claude oder ChatGPT die Zutaten eines Rezepts auf deine Listen setzen, abhaken, Mengen ändern und dir sagen, was noch fehlt. Jede Änderung führt die App auf deinem iPhone aus. Dafür brauchst du kein Restock Pro. Nur wenn du dich dafür anmeldest, liegt eine Abschrift deiner Listen auf unserem Server in Deutschland; „Konto löschen“ in der App entfernt sie.
```

#### en description

```
WITH CLAUDE OR CHATGPT, IF YOU LIKE
Sign in with Apple in Settings and add Restock to Claude or ChatGPT as a custom connection (address: https://restock.henemm.com/mcp). Claude or ChatGPT can then put a recipe's ingredients on your lists, tick items off, change quantities and tell you what is still missing. The app makes every change on your iPhone. You don't need Restock Pro for this. Only if you sign in for it is a copy of your lists kept on our server in Germany; "Delete account" in the app removes it.
```

#### de promotional_text

```
Schreib auf, was fehlt. Restock sortiert es in den passenden Laden und lernt deinen Weg durch den Markt. Neu: Fülle deine Listen mit Claude oder ChatGPT.
```

#### en promotional_text

```
Jot down what's missing. Restock files it under the right store and learns your path through the supermarket. New: fill your lists with Claude or ChatGPT.
```

#### de whats_new

```
Restock arbeitet jetzt mit Claude und ChatGPT zusammen. Melde dich in den Einstellungen unter „Claude und ChatGPT“ mit Apple an und füge Restock in Claude oder ChatGPT als eigene Verbindung hinzu; die Adresse steht in der App zum Kopieren. Dann können Claude oder ChatGPT deine Einkaufslisten lesen, Artikel eintragen, abhaken, ändern und verschieben. Jede Änderung führt die App auf deinem iPhone aus. Die Verbindung ist freiwillig, und du brauchst dafür kein Restock Pro.
```

#### en whats_new

```
Restock now works with Claude and ChatGPT. Sign in with Apple under Settings › Claude and ChatGPT and add Restock to Claude or ChatGPT as a custom connection; the address is there to copy. Claude or ChatGPT can then read your shopping lists and add, tick off, change and move items. The app makes every change on your iPhone. The connection is optional and doesn't need Restock Pro.
```

## Prüfnotizen (Abschnitt `## notes` in `docs/appstore/review-notes.md`)

Geändert werden nur die Punkte 1, 4 und 5; 2, 3, 6 und 7 bleiben wortgleich. Die Bildschirmaufnahme zeigt weiter nur Claude
(PO 2026-12-11); Punkt 1 sagt deshalb, dass ChatGPT genauso geht.

```
1. SCREEN RECORDING
Attached: recorded on a physical iPhone with the TestFlight build. It shows the optional connection with Claude: Sign in with Apple under Settings > Claude and ChatGPT, copying the address, adding Restock in Claude, Claude adding an item, the item appearing in the app, and "Delete account". ChatGPT is connected the same way with the same address.
```

```
4. CONNECTING TO CLAUDE OR CHATGPT (optional, free, no Restock Pro needed)
- In Settings > Claude and ChatGPT tap "Sign in with Apple". Please use your own Apple Account; there are no demo credentials.
- The same section then shows the address https://restock.henemm.com/mcp with a "Copy" button.
- In Claude or ChatGPT (needs an account there), add Restock as a custom connection with this address, sign in with Apple once more and choose "Zulassen" (Allow).
- Ask Claude or ChatGPT, for example, "Put milk on my shopping list". The app makes the change on the iPhone; opening Restock picks it up.
- Account deletion (Guideline 5.1.1(v)): Settings > Claude and ChatGPT > "Delete account ..." removes the account and everything our service keeps for it (backups expire within 30 days). The lists in the app stay.
```

Punkt 5, zwei Zeilen:

```
- Our own service on a server in Germany, used only after Sign in with Apple. It keeps the account (Apple's account identifier, hashed sessions, Apple's token encrypted), a copy of the lists (stores, items with note, quantity and category, items completed in the last 7 days, items due again), the changes requested through Claude or ChatGPT and a push token. Never prices, receipts, photos or purchase history.
- Claude by Anthropic and ChatGPT by OpenAI: read that copy and request changes, only if the user adds the connection.
```

## Acceptance Criteria

- **AC-1:** Given die Store-Texte de/en / When `scripts/test_asc_texts.py` läuft / Then sind Block vor „RESTOCK PRO“ und Werbetext wortgleich mit dieser Spec, alle übrigen Felder unverändert gegenüber `app-store-auftritt.md`, und der Test ist grün.
- **AC-2:** Given „Was ist neu“ (`docs/appstore/neu-in-1.1.md`) / When der Test läuft / Then sind de und en wortgleich mit dieser Spec und je höchstens 4000 Zeichen.
- **AC-3:** Given Beschreibung, Werbetext, „Was ist neu“ und Prüfnotizen / When der Test sie liest / Then nennt jeder Text sowohl „Claude“ als auch „ChatGPT“.
- **AC-4:** Given alle Dateien `de.md`, `en.md`, `neu-in-1.1.md`, `review-notes.md` / When der Test sie durchsucht / Then kommen „Kimi“, „Connectors“, „Plugins“, „MCP server“/„MCP-Server“ und die Abo-Wörter „Business“, „Enterprise“, „Edu“ nicht vor.
- **AC-5:** Given die Schlüsselwörter de/en / When der Test sie prüft / Then enthalten sie weder „claude“ noch „chatgpt“ (Richtlinie 2.3.7).
- **AC-6:** Given die Prüfnotizen / When der Test sie prüft / Then sind sie höchstens 4000 Byte lang, enthalten die Punkte 1, 4 und 5 dieser Spec wörtlich, und die Connector-Adresse folgt weiter `RSServiceURL`.
- **AC-7:** Given den Diff / When er geprüft wird / Then sind `docs/appstore/datenschutz.md`, `LegalView.swift`, `bildschirmaufnahme.md` und jeder Code in `SmartCart/` und `server/` unberührt, und nichts wurde in App Store Connect geschrieben.

## Scope

| Datei | Änderung |
|---|---|
| `docs/appstore/de.md`, `docs/appstore/en.md` | MODIFY: Block und Werbetext |
| `docs/appstore/neu-in-1.1.md` | MODIFY: „Was ist neu“ de/en, Verweis auf diese Spec |
| `docs/appstore/review-notes.md` | MODIFY: Punkte 1, 4, 5 und Kopfzeile |
| `scripts/test_asc_texts.py` | MODIFY: Spec-Quelle, neue Prüfungen (AC-3 bis AC-6) |
| `docs/specs/services/claude-oeffnung.md` | MODIFY: ein Satz im Abschnitt „Store-Texte“, dass diese Spec ihn ablöst |

Nicht dazu: Datenschutztexte, Bildschirmaufnahme, App- und Dienst-Code, Eintragen in App Store Connect, Einreichen, Webseite.

## Test Plan

- `python3 -I scripts/test_asc_texts.py` (auch Teil des CI-Schritts „Strukturtests (Python)“): zuerst rot mit neuen Prüfungen gegen die alten Texte, dann grün.
- Gegenprobe: ein eingefügtes „Kimi“ oder „Connectors“ in einer Store-Datei lässt den Test rot werden.

## Definition of Done

- Alle AC erfüllt, `test_asc_texts.py` grün lokal und in der CI.
- Wortlaute über den Leitstand (w2A:p3) zur Freigabe vorgelegt; Ergebnis als Kommentar an #378.
- Nichts hochgeladen, eingetragen oder eingereicht.

## Was darf sich nicht ändern
- Datenschutztexte (`datenschutz.md`, `LegalView`), Bildschirmaufnahme-Drehbuch, App- und Dienst-Code.
- Name, Untertitel, Schlüsselwörter, Support- und Datenschutz-URL, übriger Beschreibungstext.

## Manuelle Test-Schritte
1. `python3 scripts/test_asc_texts.py` läuft grün.
2. Wortlaute zur Freigabe über den Leitstand (w2A:p3) vorlegen; Eintragen in App Store Connect erst auf Hennings Wort.

## Inline-Test (wird während Implementierung geschrieben)
- [ ] `test_asc_texts.py`: Spec-Quelle auf diese Datei, KI-Namen in allen Texten, verbotene Menü-/Abo-Wörter und Kimi, „chatgpt“ in den gesperrten Schlüsselwörtern, Prüfnotizen-Punkte wörtlich.
