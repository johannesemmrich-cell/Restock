## Runde 8: Gegenprüfung von Vorschlag v8 (2026-12-18)

**Frische Gegenprüfung (Teilagent analysis-challenger, opus, nur lesen), neue Schwachstellen Hoch/Mittel: nein.** Sechs neue niedrige Befunde:
- **N1 Rücknahme je Schlüssel:** K6 holt je `itemKey`, K4 nahm je Zeile zurück; ein zweiter offener „Lachs“ bliebe über `categoryManuallySet` (`StoreCategories.swift:237-241`). → K4 nimmt für alle offenen Artikel des Schlüssels zurück.
- **N2 Rücknahme hält nicht überall:** abgehakte Artikel behalten „von Hand“ (`ShoppingItem.markPending()`, `ShoppingItem.swift:437-455`); gleichzeitige Mengenänderung eines Mitnutzers bringt den ganzen älteren Stand zurück (`SyncCoordinator.swift:316-331`). Beides sichtbar in K4 und erneut rücknehmbar, nichts sitzt unsichtbar fest. → als Grenze dokumentiert.
- **N3 Senden fehlt im Einrichten-Sheet:** `StationSetupView` speichert nur (`:240-243`), gesendet wird erst beim Verlassen der Liste (`StoreDetailView.swift:160-174`). → K6 und K4 rufen `SyncCoordinator.shared.push` selbst, wie `EditItemView.syncPush` (`:579-582`); in b1/b2 mitgezählt.
- **N4 Platz in der Gang-Detailansicht offen:** Reihenfolge Name, Stichwörter, 35 Kategorie-Zeilen (`StationSetupView.swift:501-506`). → Neuer Abschnitt „Artikel in diesem Gang“ samt Knopf „Artikel hierher holen“ **zwischen Stichwörtern und Kategorien**: Stichwortfeld bleibt an seinem Platz (UI-Tests), der Abschnitt liegt nicht unter 35 Zeilen.
- **N5 Dringende Artikel:** Gang-Abschnitte der Liste zeigen nur nicht-dringende (`StoreDetailView.swift:196-207`). → K6 listet dringende mit (Markierung), K4 zeigt sie; Wirkung in der Liste dort nur im Untertitel.
- **N6 Schon im Gang:** K6 zeigt Artikel, die schon über Stichwort oder Kategorie hier stehen, ausgegraut „schon hier“, nicht anhakbar (sonst würden sie unnötig zur Merkung).
- In Ordnung: `forgetAssignment` braucht kein neues Modell (Vergessen-Vermerk über `setAssignment(nil, forKey:at:)`, `Store.swift:661-664`, reist in `assignmentsJSON`, spätere Zeit gewinnt `StoreCategories.swift:162-172`); Rangfolge Merkung > Handwahl > Stichwort > Kategorie; neue Artikel übernehmen die Merkung auf allen Wegen; Umbenennen/Löschen, `move(to:)`, `adoptCategory`, Claude-Abschrift, Schlüsselgleichheit `ShoppingRoute.itemKey` = Merkungsschlüssel; Zeilenschätzungen realistisch.

**Verlauf der Schwere:** R1–R3, R6 je eine hohe; R4, R5, R7 mittlere; **R8 nur niedrige** → Gegenprüfung abgeschlossen.

## Vorschlag v9 (Stand nach Runde 8, Grundlage der Entwurfsvorschau)
- **K1 (#407):** Sortierwahl heißt in Läden mit Gängen „Gänge“; erste eigene Einrichtung stellt um; Abgleich nicht.
- **K4 „Artikel in diesem Gang“** (Gang-Detailansicht, zwischen Stichwörtern und Kategorien): offene Artikel inkl. dringender, je Zeile der Grund („von dir hierher geholt“, „über Stichwort „…““, „über Kategorie …“). Bei Merkung/Handwahl „Zurück zur Automatik“ für alle offenen Artikel des Namens (`forgetAssignment(forItemNamed:)` + automatische Kategorie, nicht „von Hand“, `lastModified`, Senden). Bei Stichwort der Satz „Bleibt hier wegen Stichwort „…“.“
- **K6 „Artikel hierher holen“** (Knopf unter K4, öffnet Blatt): nur offene Artikel des Ladens, je Name eine Zeile, nichts vorgewählt; oben „Passt vermutlich“ (K8-Sortierhilfe), darunter übrige nach Gang; Artikel schon in diesem Gang ausgegraut „schon hier“. „Holen (n)“ schreibt wie die Gang-Wahl im Artikel-Dialog an alle offenen Artikel des Namens, merkt den Gang, setzt `lastModified`, sendet.
- **K8:** Wortfamilien nur als Sortierhilfe in K6, zweisprachig.
- **K2, K3:** nur als ausdrückliche Handlung im Stichwortfeld; Holen ändert keine Stichwörter.
- **K5, K7, Anordnung unter dem Stichwortfeld (#406-Zeile zuletzt):** wie v5.
- **Grenzen für den PO:** Merkung gilt je Laden; Siri wählt den Laden selbst; Siri-Eingabe mit Menge im Namen gilt als anderer Name; ein im Laden neuer Name landet nach heutiger Regel (einmal holen genügt); abgehakte Artikel behalten nach Rücknahme den geholten Gang, bis man sie wieder aufnimmt und erneut zurücknimmt (sichtbar).
- **Alternative (verworfen, dem PO gezeigt):** v6, automatische Wortregeln aus dem Gangnamen; erreicht neue Namen ohne Zutun, bringt aber Fehlsprünge in allen Läden (Fish fingers, Schinkensteak, Lachssteak); R4–R6 ohne Konvergenz.
- **Zuschnitt (je < 250 Zeilen App-Code):** (a) K1 = #407 ~30 · (b1) Grund-Funktion, Schreibweg ins Modell, `forgetAssignment`, Senden ~110 · (b2) K6 + Sortierhilfe ~160 · (b3) K4 ~120 · (c) K2 + K3 ~140 · (d) K5 + K7 ~80.

Nächster Schritt: Entwurfsvorschau hell/dunkel (v9, Alternative v6) ins Issue, PO-Entscheidung.
