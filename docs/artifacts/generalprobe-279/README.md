# Generalprobe Claude-Verbindung (Epic #279, vor #297)

Zeit: 2026-12-10, 07:45 bis 08:00 Uhr MEZ, MacBook Pro. App- und Dienst-Stand: `main` @ 6f5c88a, unverändert gebaut
(Debug für die Durchläufe, Release zur Prüfung des Pakets).

## Abweichung vom Plan

Die ganze Kette lief gegen den **lokalen** Dienst (`server/scripts/dev-up.sh`), nicht gegen `https://restock.henemm.com`.
Der Simulator mit Hennings Apple-Anmeldung (iPhone 17 Pro, 9892DDA6) wurde am 2026-12-09 um 08:32 MEZ von einer Sitzung eines
anderen Projekts mit `simctl erase` zurückgesetzt; Restock, Sitzung und iCloud-Konto sind weg. Am echten Dienst wurde nur
gelesen und nichts eingetragen (ein Auftrag bliebe 7 Tage liegen und liefe auf dem iPhone los). Mit dem Leitstand abgestimmt.

## Echter Dienst, nur lesend (Konnektor `mcp__claude_ai_Restock__…`, 07:44 bis 07:46)

| Aufruf | Ergebnis |
|---|---|
| `overview` | 8 Läden, 10 offene Artikel, Stand 2026-12-08 07:15 MEZ, `ageHours` 48 |
| `list_items` mit `storeID` des nicht geteilten Edeka | `shared` false, 0 Artikel |
| `list_items` mit `store` „Edeka“ | abgewiesen: „Mehrere Läden mit diesem Namen. Bitte storeID aus overview verwenden.“ |
| `due_soon`, `search_items` | leer, ohne Fehler |
| `get_order_result` mit unbekannter Nummer | „Auftrag nicht gefunden.“ |
| `/health`, `/mcp` und `/app/ping` ohne Token | 200 (`migrated` true), 401, 401 |

Artikelnamen aus Hennings Listen stehen bewusst nicht hier.

## Ganze Kette lokal (`kette/`)

Wegwerf-Simulator (iPhone 17 Pro, iOS 27.2) mit Lidl, dm und **zweimal Edeka, einer davon geteilt** (wie bei Henning). Jede
„frische Claude-Sitzung“ ist ein eigener `claude -p`-Lauf ohne Vorwissen, nur mit den Restock-Werkzeugen. Zwischen App und
Dienst stand ein Vorschaltdienst, der für #343 gezielt eine Rückmeldung verliert. `protokoll.txt` enthält Fragen, Werkzeugaufrufe,
Antworten und Listenstand.

| Schritt | Ergebnis |
|---|---|
| Läden und Liste lesen | richtig, beide Edeka unterschieden |
| „auf die Edeka-Liste“ ohne Zusatz | Claude fragt nach und trägt nichts ein |
| fünf Zutaten in den nicht geteilten Edeka | alle dort, mit Menge und Einheit; `done`; der geteilte blieb leer |
| abhaken, ändern (300 g, dringend, Notiz), verschieben | alle `done`, Wirkung in App und Abschrift |
| Abhaken zurücknehmen | `done` |
| doppelt eintragen | kein zweiter Artikel |
| ohne Laden eintragen | Zahnpasta zu dm, Spaghetti zu Edeka (nicht geteilt) |
| Nutzerartikel zurückziehen | Claude lehnt ab; direkt aufgerufen `rejected/invalid` |
| veralteter Stand | `rejected/stale` |
| eigene Einträge zurückziehen | sechsmal `done`, nur Nutzerartikel bleiben |
| App beenden und neu starten | Liste unverändert |
| #343 A: Rückmeldung kommt nie an | erst `pending`, nach zweiter Ausgabe dieselbe Rückmeldung, `done` |
| #343 B: Dienst hat sie, App sieht 503 | `done`, keine zweite Ausgabe |
| Konto löschen (direkter Aufruf `/auth/delete`) | alle Kontotabellen 0 Zeilen, App und Claude danach 401, Liste in der App unverändert |

## Neue Anmeldung, #342 (`neu-anmelden-342/`)

`scripts/run-claude-resignin-live.sh`, für diesen Lauf in einer Wegwerf-Kopie um den Fall „Abmelden“ ergänzt (nur Test und Skript,
daher die andere Commit-Kennung im Protokoll). Konto löschen, Abmelden und 401: Nach der neuen Anmeldung kommt die unveränderte
Abschrift beim neuen Konto an. Der Apple-Schritt ist dabei ersetzt.

## Einstellungen (`einstellungen/`)

Verbunden mit „Letzter Abgleich · Heute, 07:50“, Abmelden, Konto löschen mit Rückfrage, Fehlertext bei nicht verfügbarer
Anmeldung: alle grün, bedient über die Oberfläche.

## Paket

Release-Bau: `RSClaudeEnabled` true, `RSServiceURL` https://restock.henemm.com, `RSApsEnvironment` production,
Hintergrundarten `fetch` und `remote-notification`, keine Debug-Argumente im Programm.

## Nicht belegt

- Schreiben, Abholen und Rückmelden gegen den echten Dienst.
- Apple-Anmeldung mit dem Stand 6f5c88a (zuletzt belegt am 2026-12-08, #296), auch nach Abmelden oder Löschen.
- Widerruf bei Apple beim Löschen, echter Weckruf über Apple, geteilter Laden mit zweitem Mitglied.
- Datenbankabfrage am echten Dienst (kein Zugriff aus dieser Sitzung).
