## Runde 5: Gegenprüfung von Vorschlag v5 (2026-12-18)

**Frische Gegenprüfung (Teilagent, nur lesen), neue Schwachstellen: ja (keine hohe, fünf mittlere).** Belege stichprobenartig bestätigt (`StoreCategories.swift:270` „endet auf“, `KeywordIndex.swift:106` „enthält“, „steak“ in allen drei Vorlagen).
- **M5:** Fugen- und Pluralformen gehen an K8/K9 vorbei: „Forellenfilet“ → Rest „forellen“ endet nicht auf „forelle“; „Heringsfilet“, „Makrelen“, „Schollen“, „Lachsfilets“, „Steaks“. Fallen über die Kategorie in den Fleisch-Gang.
- **M6:** K9 legt das Vorlagen-Stichwort „steak“ still („Rumpsteak“ träfe nur noch „rump“); Rest = leer ungeregelt.
- **M7:** K9 ist eine globale Regeländerung: sortiert in allen Läden ohne Ansage um („Wurstscheiben“, „Schinkenwürfel“ → Kühltheke; „Käsewürfel“ → Käse), ältere Versionen sortieren geteilte Listen anders.
- **M8:** K8 nur deutsch; „Fish counter“, „Salmon“, „Tuna“, „Prawns“, „Cod“ fehlen.
- **M9:** Merkung für Abgewählte (M3-Lösung) wirkt über `rememberedCategory` (`Store.swift:693-698`) bei jedem Neuanlegen als „von Hand“, auch für Siri/Teilen/Claude; in Sonstiges bindet sie dauerhaft.
- **Niedrig:** N5 5/5 erst nach Teil (c) erreichbar, Reihenfolge; N6 (b2) zu knapp; N7 Fehltreffer anderer Familien („muscheln“ → Nudelmuscheln, „salat“ → Thunfischsalat, „semmel“); N8 Familienliste doppelt zu `AssignmentService`.
- In Ordnung: Fischstäbchen, Lachsschinken, „loin“, „rücken“, „stücke“, Matjes-Umzug sichtbar, Leberkäse, ältere Versionen lesen K8-Stichwörter als normale Stichwörter, KeywordIndex unberührt, #406-Zeile zuletzt.

**Verlauf der Schwere:** Runde 1–3 je mindestens eine hohe Schwachstelle, Runde 4 und 5 keine hohe mehr. Die mittleren betreffen jetzt nur noch die neuen Wort-Regeln und die Abwahl.

## Vorschlag v6 (Stand nach Runde 5)
- **K1 (#407):** unverändert.
- **K9 entfällt.** Ersatz **K9' Wortformen (nur für Stichwörter):** Ein Stichwort trifft ein Wort, das darauf endet (wie heute) **oder** auf Stichwort + Form-Endung (-n, -s, -e, -en, -es) **oder** auf Stichwort [+ Fuge -n/-s/-en] + „filet“/„filets“/„steak“/„steaks“/„loin“. Nichts wird abgeschnitten: „Rumpsteak“ trifft „steak“ wie heute (gegen M6); kein Rest-leer-Fall. Längstes getroffenes Stichwort gewinnt („Thunfischsteak“: „thunfisch“ 9 > „steak“ 5). Schmale Zuschnitt-Liste ohne scheiben/würfel/stücke (gegen M7). Die verbleibende Umsortierung wird als Test-Liste festgeschrieben und dem PO als Folge genannt; ältere Versionen sortieren geteilte Listen für diese Namen anders (kein Datenverlust, dokumentiert).
- **K8 Wortfamilien zweisprachig (gegen M8):** Leitwörter de/en (fisch/fish, käse/cheese, fleisch/meat, wurst/sausage, brot/bread, obst/fruit, gemüse/vegetables) mit Gliedern beider Sprachen (u. a. salmon, tuna, prawns, shrimp, cod, trout, mackerel, herring). Mehrwort-Namen („Fish fingers“) prüfen jedes Wort; „fish fingers“ als längeres Tiefkühl-Stichwort in der Vorlage ergänzen. Ohne Fehltreffer-Glieder: „miesmuscheln“/„venusmuscheln“ statt „muscheln“, kein „salat“, kein „semmel“ (gegen N7). Fehltreffer-Test je Familie.
- **K6 Abwahl ohne Merkung (gegen M9):** Träfe ein umziehendes Stichwort einen abgewählten Artikel, zieht dieses Stichwort nicht um. Die angehakten Artikel, die nur dieses Stichwort hergebracht hätte, bekommen ihren eigenen Namen als Stichwort im neuen Gang („räucherfisch“), damit gleichnamige künftige Artikel folgen. Keine Merkung, keine „von Hand“-Wirkung. Die Vorschau sagt es: „„fisch“ bleibt bei „Frisches Fleisch & Fisch“, weil du Backfisch abgewählt hast.“ Sonst K6 wie v5.
- **K4, K2, K3, K5, K7, Anordnung unter dem Stichwortfeld:** wie v5.
- **Zuschnitt (je < 250 Zeilen App-Code, Reihenfolge, gegen N5/N6):** (a) K1 = #407 ~30 · (b1) Grund-Funktion + Schreibweg ins Modell ~90 · (b2) K9' Wortformen ~50 (+ Umsortier-Testliste) · (b3) K8 Familien-Tabelle + Vorschlagslogik im Modell ~120 · (b4) K6 Ansicht ~150 · (b5) K4 ~110 · (c) K2 + K3 ~140 · (d) K5 + K7 ~80. Messung 5/5 Fischtheke gilt ab (b4), beide Sprachen.
- **N8:** Familien-Tabelle ist eigene Quelle; Abgleich mit `AssignmentService` per Test (jedes Fisch-Glied wird dort als Lebensmittel erkannt).

Nächster Schritt: Runde 6, frische Gegenprüfung von v6.
