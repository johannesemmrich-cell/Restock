# Sichtprüfung #406 (Phase 7, 2026-12-18)

Simulator Restock-406 (iPhone, iOS 27.2), Stand a6f70f9, vorübergehender Hilfstest (nicht committet), Seed `-seedStationStoreForUITests`.

| Fall | hell | dunkel | Befund |
|---|---|---|---|
| Gang „Käse“ mit Stichwörtern | sicht-mit-stichwoertern-hell.png | sicht-mit-stichwoertern-dunkel.png | Fußzeile „Zum Entfernen nach links wischen.“ grau unter der Karte, gut lesbar |
| Meldung sichtbar („wurst“ steht auch in …) | sicht-meldung-hell.png | sicht-meldung-dunkel.png | Meldung in der Karte, Fußzeile direkt darunter; bei offener Tastatur erst nach leichtem Ziehen sichtbar (bekannte Grenze der Spec) |
| Gang „Obst & Gemüse“ ohne Stichwörter | sicht-ohne-stichwoerter-hell.png | sicht-ohne-stichwoerter-dunkel.png | „noch leer“, keine Fußzeile |
| Englisch | sicht-englisch-hell.png | – | „Swipe left to remove.“ (Label per Assertion geprüft) |

Ergebnis: bestanden.
