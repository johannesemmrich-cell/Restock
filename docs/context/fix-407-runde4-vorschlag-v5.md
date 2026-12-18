## Runde 4: Gegenprüfung von Vorschlag v4 (2026-12-18)

**Frische Gegenprüfung (Teilagent, nur lesen), neue Schwachstellen: ja (keine hohe, drei mittlere).** Belege stichprobenartig im Code bestätigt.
- **Mittel M1:** K6 schlägt aus „fisch“ nur „Thunfisch“ vor. „Lachs“, „Forelle“, „Garnelen“ hängen an eigenen Stichwörtern von „Frisches Fleisch & Fisch“ (`StoreCategories.swift:316-318`), „Seelachsfilet“ trifft gar keins. K6 allein holt 1 von 5 Fisch-Artikeln.
- **Mittel M2:** Stichwörter treffen nur, wenn ein Wort darauf **endet** (`StoreCategories.swift:270`). „Lachsfilet“, „Seelachsfilet“, „Thunfischfilet“ fallen über die Kategorie „Fleisch & Wurst“ (`AssignmentService+Category.swift:359-363`, „filet“, „lachs“) in den Fleisch-Gang. Die Merkung gilt nur je exaktem Namen (`Store.swift:346`). Die v4-Annahme „Stichwort zieht um → künftige Artikel folgen“ stimmt für diese Namen nicht.
- **Mittel M3:** Abwählen wirkt beim Grund „Stichwort“ nicht: der Umzug von „fisch“ nimmt auch abgewählte „Backfisch“ mit.
- **Niedrig:** N1 Platz unter dem Stichwortfeld neben der #406-Hinweiszeile ungeregelt; K2 ersetzt `.accepted(others:)` (`StationSetupView.swift:722`, UI-Tests). N2 „Zurück zur Automatik“ hilft nicht gegen ein bindendes Stichwort. N3 Grund-Funktion fehlt (`station(...)` liefert nur den Namen), Schreibweg aus `EditItemView.swift:484-509` muss ins Modell → Reihenfolge der Teile. N4 bestehende doppelte Stichwörter ohne Übergang, Gleichstand gewinnt weiter der frühere Gang.
- In Ordnung: `move(to:)`, Merken über Gang-Namen, Siri/Widget/Teilen/Claude über `rememberedCategory`, Umbenennen, Abgleich, Fischstäbchen bleibt Tiefkühl, K1-Weg über `applyStationConfig`, Verlauf aus `completedItems`.

## Vorschlag v5 (Stand nach Runde 4)
- **K1 (#407):** unverändert (Sortierwahl „Gänge“, erste eigene Einrichtung stellt um, Abgleich nicht).
- **K8 Wortfamilien (neu, gegen M1):** feste Tabelle (Regel, kein Modell) von Familien mit Leitwort und Gliedern, zum Start „fisch“ (fisch, lachs, seelachs, thunfisch, forelle, garnelen, shrimps, crevetten, scholle, dorsch, kabeljau, makrele, hering, matjes, zander, muscheln, tintenfisch), „käse“, „fleisch“, „wurst“, „brot“, „obst“, „gemüse“. Trifft der Stamm des Gangnamens ein Leitwort, schlägt K6 die ganze Familie vor. Messung: Fischtheke-Fall 5/5 statt 1/5; Fehltreffer per Test (Fischstäbchen bleibt über das längere Stichwort Tiefkühl).
- **K9 Zuschnitt-Wörter (neu, gegen M2):** Endet ein Wort auf ein Zuschnitt-Wort aus fester Liste (filet, steak, loin, rücken, scheiben, würfel, stücke), zählt für Stichwörter der Teil davor („Lachsfilet“ → „lachs“, „Thunfischsteak“ → „fisch“). Sonst bleibt „endet auf“ („Lachsschinken“ → „schinken“, Kühltheke). Längstes Stichwort gewinnt wie heute.
- **K6 Artikel hierher holen (Kern):** Vorschläge aus Stamm, Stichwörtern und Familie (K8); offene Artikel plus „zuletzt gekauft“. Vor dem Tipp je Stichwort sichtbar, wen es mitnimmt („„fisch“ nimmt außerdem mit: Backfisch“). Abgewählte Artikel, die ein umziehendes Stichwort trotzdem träfe, werden auf ihren bisherigen Gang gemerkt (gegen M3). Tipp je Grund wie v4 (Stichwort zieht um; Handwahl/Kategorie über den gemeinsamen Schreibweg für alle Artikel gleichen Namens). Familienglieder ohne bisheriges Stichwort kommen als Stichwort in den neuen Gang.
- **K4 In diesem Gang:** offene Artikel mit Grund. Bei Grund „Stichwort“ steht der Satz „Bleibt hier wegen Stichwort „fisch“.“ statt „Zurück zur Automatik“ (gegen N2); bei Merkung/Handwahl wie v4.
- **K2:** Ein Stichwort hat genau einen Gang; Hinzufügen verschiebt es und ersetzt die bisherige Meldung „steht auch in …“. Bestehende Doppel bleiben, bis „Hierher holen“ oder Hinzufügen sie auflöst (N4); Gleichstand-Regel unverändert, dokumentiert.
- **K3:** Stamm aus dem Gangnamen, Vorschau mit markierten Fremd-Treffern wie v4.
- **Anordnung unter dem Stichwortfeld (N1):** Eingabefeld → Meldung (K2) → Vorschau (K3) → Hinweiszeile #406 immer zuletzt. Zeilen in K4/K6 ohne Wischaktion.
- **K5, K7:** unverändert.
- **Zuschnitt (je < 250 Zeilen App-Code, Reihenfolge):** (a) K1 = #407 ~30 · (b1) Grund-Funktion + Schreibweg ins Modell ~90 · (b2) K8 + K6 ~200 · (b3) K4 ~110 · (c) K2 + K3 + K9 ~170 · (d) K5 + K7 ~80.

Nächster Schritt: Runde 5, frische Gegenprüfung von v5.
