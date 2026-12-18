## Runde 3: Gegenprüfung von Vorschlag v3 (2026-12-18)

**v3 (Kurzform):** K1 Sortierwahl „Gänge“ + Umschalten; K4 Detailansicht „In diesem Gang“ mit Grund; K6 „Artikel hierher holen“ (Kern, Tipp setzt Merkung, Vorschläge = Name enthält Stamm/Stichwort irgendwo, Sammeltipp); K2 Stichwort gehört einem Gang, Herkunftsfeld, Rückgabe beim Löschen; K3 Stamm aus Gangnamen (≥4 Buchstaben, Sperrliste, Vorschau); K5 Emoji-Reihenfolge; K7 Angebot „hinter Herkunftsgang einsortieren“.

**Frische Gegenprüfung, neue Schwachstellen: ja.**
- **Hoch H1:** Sammeltipp holt Fehltreffer: „fisch“ trifft Fischstäbchen (gehört in Tiefkühl), Fischfutter, Fischsauce; „lachs“ Lachsschinken, „tee“ Teewurst, „käse“ Käsekuchen, „reis“ Preiselbeeren. Merkung hat Vorrang → Fischstäbchen landet falsch.
- **Hoch H2:** „Zurück zur Automatik“ wirkt nicht: Handwahl schreibt auch Kategorie + Vermerk „von Hand“ am Artikel (EditItemView/AddItemView), Stufe 2 liest ihn.
- **Hoch H3:** K6 nur als Merkung macht Ansichten uneinheitlich (Startseite/Alle Artikel gruppieren nach Artikel-Kategorie; nach „Gänge entfernen“ alter vs. neuer Lachs verschieden); am Artikel ändert sich nichts → kein Senden, kein lastModified (Verstoß gegen Projektregel).
- **Mittel:** Merkung statt Stichwort lässt künftige „Räucherlachs“/„Lachsfilet“ wieder bei Fleisch landen; Herkunftsfeld in K2 geht durch ältere Versionen beim nächsten Speichern verloren und muss beim Umbenennen mitgezogen werden → zu teuer; Stamm „wein“ trifft „Schwein“, „reis“ „Preis“; abgehakte Artikel/Verlauf ziehen nicht mit; Teil (b) über 250 Zeilen.
- **Niedrig:** Emoji-Reihenfolge ändert auch „Frische Säfte“/„Bio-Kühlregal“ (Tests); neuer Gang bis zum Umstellen zuletzt; Merkung gilt je exaktem Namen. In Ordnung: Siri/Widget/Teilen/Claude-Aufträge, Umbenennen/Löschen, Vorlage neu, Abgleich je Artikelschlüssel.
- Abnahme mit Korrekturen erreichbar, etwa 8 Tipps.

## Vorschlag v4 (Stand nach Runde 3)
- **K1 (#407):** In Läden mit Gängen heißt „Kategorie“ im Menü „Gänge“; erste eigene Einrichtung stellt um; Abgleich nicht. Löst die Fischtheke allein nicht.
- **K6 Artikel hierher holen (Kern):** Liste offener Artikel des Ladens plus Namen aus dem Verlauf („zuletzt gekauft“). Vorgeschlagen nur, wer Stamm/Stichwort enthält und nicht über ein längeres Stichwort eines anderen Gangs gebunden ist; Vorschläge als Liste zum Abwählen, Sammeltipp holt nur Angehaktes. Tipp je Grund: **Stichwort** → Stichwort zieht um („„lachs“ kommt aus „Frisches Fleisch & Fisch“ mit“); **Handwahl/Kategorie** → derselbe Schreibweg wie im Artikel-Dialog für alle Artikel gleichen Namens (Merkung, Kategorie, lastModified, Senden).
- **K4 In diesem Gang:** offene Artikel mit Grund; „Zurück zur Automatik“ löscht Merkung und setzt Artikel auf automatische Kategorie ohne „von Hand“.
- **K2:** Ein Stichwort hat genau einen Gang; beim Hinzufügen „Hierher holen“ verschiebt es. Kein Herkunftsfeld, keine Rückgabe.
- **K3:** Stamm aus dem Namen wie v3; Vorschau zeigt Fremd-Treffer markiert und ausschließbar („würde auch holen: Schwein (aus Fleisch)“).
- **K5:** Emoji-Reihenfolge, Tests „Fischtheke“, „Käsetheke“, „Frische Säfte“, „Tiefkühl Fisch“, „Bio-Kühlregal“.
- **K7:** Angebot, den Gang hinter den Herkunftsgang zu setzen.
- **Zuschnitt (je < 250 Zeilen App-Code):** (a) K1 = #407 · (b1) K6 ~170 · (b2) K4 ~110 · (c) K2+K3 ~150 · (d) K5+K7 ~80.

Nächster Schritt: Runde 4, frische Gegenprüfung von v4; bei „keine neuen Schwachstellen“ Entwurfsvorschau und Vorlage an den PO.
