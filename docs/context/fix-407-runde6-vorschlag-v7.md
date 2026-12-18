## Runde 6: Gegenprüfung von Vorschlag v6 (2026-12-18)

**Frische Gegenprüfung (Teilagent, nur lesen), neue Schwachstellen: ja, wieder eine hohe.**
- **Hoch H1:** Englischer Fischstäbchen-Schutz unmöglich: Stichwörter sind genau ein Wort (`StoreCategories.swift:480-484`), Namen werden an jedem Nicht-Buchstaben zerlegt (`:263-265`); „fish fingers“ kann nie Stichwort sein, Vorlagen-Ergänzungen erreichen eingerichtete Läden nicht. Mit K8 landet „Fish fingers“ über „fish“ in der Fischtheke.
- **Mittel:** M1 Gleichstand „Lachssteak“ (lachs 5 = steak 5) → früherer Gang (Fleisch) gewinnt; v6-Beispiel „thunfisch 9“ setzt ein Stichwort voraus, das keine Vorlage hat. M2 Abwahl schützt nicht vor neu angelegten Familien-Stichwörtern („thunfisch“ schlägt „fisch“; englisch wirkt Abwahl nie). M3 K9' bringt echten Fehlsprung: „Schinkensteak“ (rohes Fleisch) → Kühltheke.
- **Niedrig:** Mehrwortnamen nicht als Stichwort; englische Familienwörter treffen jedes Einzelwort („Cheese crackers“, „Fruit tea“, „Cod liver oil“); Namens-Stichwörter wachsen ohne Rückbau; „Kalbsbries“ → Käse.
- In Ordnung: Form-Endungen gegen alle Vorlagen-Stichwörter sonst unauffällig, deutsche Fischstäbchen, Lachsschinken, Rumpsteak, Filet-Formen, Bindestrich-Namen, Abwahl ohne Merkung, Reihenfolge der Teile.

## Bewertung des Verlaufs
Runde 4–6 greifen immer die **automatischen Wortregeln** an (Familien als Stichwörter, Wortformen, Zuschnitte, Abwahl-Logik um umziehende Stichwörter). Jede Regel behebt Fälle und erzeugt neue Fehlsprünge in allen Läden; das konvergiert nicht. Ursache: Der Vorschlag versucht, aus dem Gangnamen automatisch zu erraten, was der Nutzer meint, und schreibt das als dauerhafte Regel fest.

## Vorschlag v7 (Vereinfachung, Stand nach Runde 6)
Grundsatz: **Raten nur als Vorschlag, wirksam wird nur, was der Nutzer anhakt; geschrieben wird über den Weg, den es heute schon gibt.** Keine neue Zuordnungsregel, keine automatisch angelegten oder verschobenen Stichwörter.
- **K1 (#407):** unverändert.
- **K6 Artikel hierher holen (Kern):** In der Gang-Detailansicht „Artikel hierher holen“: Liste der offenen Artikel des Ladens und der zuletzt gekauften Namen, **nichts vorgewählt**. Oben „Passt vermutlich“: Name enthält den Stamm des Gangnamens oder ein Wort der Familie (K8, de/en, nur zum Sortieren der Liste, Fehltreffer schaden nicht). Darunter alle übrigen nach Gang. Holen schreibt je angehaktem Namen **genau das, was heute die Gang-Wahl im Artikel-Dialog schreibt** (`EditItemView.applyCategory`, Zweig `isStationChoice`): Kategorie = Gang, „von Hand“, Merkung im Laden, für alle offenen Artikel gleichen Namens, mit `lastModified` und Senden. Künftige Artikel gleichen Namens (auch über Siri, Teilen, Claude) folgen über die Merkung (`rememberedCategory`, `Store.swift:693-698`), wie heute nach Wahl im Dialog.
- **K8 Familien:** nur noch Sortierhilfe in K6, kein Stichwort. Zweisprachig.
- **K9/K9' entfallen.** Stichwort-Trefferregel bleibt wie heute.
- **K4 In diesem Gang:** offene Artikel mit Grund (Merkung, Handwahl, Stichwort „…“, Kategorie). Bei Merkung/Handwahl „Zurück zur Automatik“ (Merkung weg, automatische Kategorie, nicht „von Hand“); bei Stichwort der Satz „Bleibt hier wegen Stichwort „…“.“
- **K2, K3:** wie v5, aber nur als **ausdrückliche** Handlung im Stichwortfeld (Hinzufügen verschiebt sichtbar; Vorschlag aus dem Gangnamen mit Vorschau „würde auch holen: …“, Fremd-Treffer ausschließbar). Holen (K6) verändert keine Stichwörter.
- **K5, K7, Anordnung unter dem Stichwortfeld (#406-Zeile zuletzt):** wie v5.
- **Bewusste Grenze (dem PO nennen):** Ein Name, der im Laden noch nie vorkam (erstes „Zanderfilet“), landet nach der heutigen Regel (meist Fleisch-Gang). Einmal holen oder im Artikel umstellen genügt, danach bleibt er. Wer Varianten dauerhaft automatisch will, legt ein Stichwort an (K2/K3).
- **Alternative (verworfen, für den PO):** v6, automatische Wortregeln; erreicht mehr Fälle ohne Zutun, verursacht aber nachweislich Fehlsprünge in allen Läden (Schinkensteak, Fish fingers, Lachssteak), Runde 4–6 ohne Konvergenz.
- **Zuschnitt (je < 250 Zeilen App-Code):** (a) K1 = #407 ~30 · (b1) Grund-Funktion + Schreibweg aus dem Dialog ins Modell ~90 · (b2) K6 + K8-Sortierhilfe ~180 · (b3) K4 ~110 · (c) K2 + K3 ~140 · (d) K5 + K7 ~80. Messung Fischtheke: alle fünf Fisch-Artikel mit fünf Haken in einem Schritt geholt, Fischstäbchen nicht vorgewählt und bleibt, nach Neuanlegen „Lachs“ per Siri-Weg in der Fischtheke.

Nächster Schritt: Runde 7, frische Gegenprüfung von v7.
