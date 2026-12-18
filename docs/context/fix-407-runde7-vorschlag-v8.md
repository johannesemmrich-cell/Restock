## Runde 7: Gegenprüfung von Vorschlag v7 (2026-12-18)

**Frische Gegenprüfung (Teilagent, nur lesen), neue Schwachstellen: ja (keine hohe, zwei mittlere, beide nur zur Verlauf-Liste in K6).**
- **Mittel M1:** Holen eines Verlauf-Namens ohne offenen Artikel erzeugt nur eine Merkung (`Store.swift:651-664`), die keine Ansicht zeigt (keine View liest `categoryAssignments`); ein versehentlich geholtes „Fischstäbchen“ sitzt unsichtbar fest, auch bei Mitnutzern.
- **Mittel M2:** Verlauf ohne Grenze (`completedItems` altert nie, `Store.swift:728-733`), Doppel offen/abgehakt bzw. Schreibvarianten ohne Zusammenfassen über `ShoppingRoute.itemKey`, nach „Erledigte löschen“ leer.
- **Niedrig:** N1 „Zurück zur Automatik“ darf nicht über `rememberCategory` laufen (Gang namensgleich mit fester Kategorie wird neu gemerkt, `Store.swift:653`, `:686-689`; `setAssignment` privat) → eigene Vergessen-Funktion. N2 Merkung gilt je Laden; Siri wählt den Laden selbst (`AddItemIntent.swift:54`). N3 Teilen-Erweiterung legt keine Artikel an. N4 Siri übernimmt „200 Gramm Lachs“ unzerlegt → anderer Schlüssel. N5 wieder aufgenommene Artikel behalten in „Alle Artikel“ ihre alte Kategorie (heute schon so).
- In Ordnung: Merkung hat überall Vorrang; `itemKey` gleicht Schreibung aus; alle Anlegewege (AddItemView, Schnelleingabe, Siri, Claude über `OrderExecutor.swift:183`, Vorschläge) übernehmen die Merkung (`ShoppingItem.swift:175-177`); Umbenennen/Löschen von Gängen, „Gänge entfernen“, `move(to:)`, `adoptCategory`, Abgleich je Schlüssel, Widget, Claude-Abschrift, `save()` mit `lastModified` und Senden. Zuschnitt realistisch bis auf die Verlauf-Liste.

**Verlauf der Schwere:** R1–R3 und R6 je eine hohe; R4, R5, R7 keine hohe. Seit der Vereinfachung (v7) betreffen die Befunde nur noch den Zusatz „zuletzt gekaufte Namen“.

## Vorschlag v8 (Stand nach Runde 7)
- **K6 ohne Verlauf (gegen M1, M2):** „Artikel hierher holen“ zeigt nur **offene** Artikel des Ladens, je `ShoppingRoute.itemKey` eine Zeile (ein Haken trifft alle offenen Artikel des Schlüssels). Holen schreibt immer an echte Artikel (Kategorie, „von Hand“, `lastModified`, Senden) und merkt den Gang; jeder Effekt ist danach in der Liste und in K4 sichtbar und dort rücknehmbar. Liste ist so lang wie die offene Liste des Ladens; Abschnitt „Passt vermutlich“ oben, übrige nach Gang, kein Suchfeld nötig.
- **K4:** wie v7; „Zurück zur Automatik“ über eine neue Modell-Funktion `forgetAssignment(forItemNamed:)` (Merkung löschen mit Datum für den Abgleich) plus automatische Kategorie ohne „von Hand“, nie über `rememberCategory` (N1).
- **Grenzen für den PO (N2, N4, Zanderfilet):** Die Merkung gilt im jeweiligen Laden; Siri trägt in den Laden ein, den es selbst wählt. Siri-Eingaben mit Menge im Namen („200 Gramm Lachs“) gelten als anderer Name. Ein im Laden neuer Name landet nach heutiger Regel, einmal holen oder umstellen genügt.
- **N3:** „Teilen“ aus allen Aussagen gestrichen (legt keine Artikel an). **N5:** unverändert wie heute, dokumentiert.
- **Unverändert aus v7:** K1 (#407), K8 nur als Sortierhilfe, keine neuen Zuordnungsregeln, K2/K3 nur als ausdrückliche Handlung im Stichwortfeld, K5, K7, #406-Zeile zuletzt.
- **Alternative (verworfen):** v6 mit automatischen Wortregeln (Fehlsprünge in allen Läden, keine Konvergenz in R4–R6).
- **Zuschnitt (je < 250 Zeilen App-Code):** (a) K1 = #407 ~30 · (b1) Grund-Funktion, Schreibweg aus dem Dialog ins Modell, `forgetAssignment` ~100 · (b2) K6 + Sortierhilfe ~150 · (b3) K4 ~110 · (c) K2 + K3 ~140 · (d) K5 + K7 ~80.

Nächster Schritt: Runde 8, frische Gegenprüfung von v8.
