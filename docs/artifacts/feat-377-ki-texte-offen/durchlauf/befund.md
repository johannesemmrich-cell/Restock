# Befund Durchlauf #377 (T5/AC-7): Texte nennen Claude und ChatGPT

Lauf: `scripts/run-claude-settings-walkthrough.sh docs/artifacts/feat-377-ki-texte-offen/durchlauf Restock-Validate-272 '^(b|d)-'`
gegen `server/scripts/dev-up.sh`, Stand HEAD `f7f9838` (App-, Test- und Dienst-Code committet), Simulator Restock-Validate-272.
Ergebnis: FAILED=0, alle sechs Fälle je 1 Test, 0 Fehlschläge (`lauf-protokoll.txt`).

Ergänzung größte Schrift: Das Bild `b-verbunden-groesste-schrift-hell.png` zeigt in AccessibilityXXXL nur Überschrift,
„Mit Apple angemeldet“ und „Letzter Abgleich“. Verbindungs-Titel, -Text und Hinweis liegen darunter. Deshalb wurde derselbe
Fall (`^b-verbunden-groesste`) noch einmal gefahren, gleicher HEAD und gleiches Gerät, FAILED=0 (`lauf-protokoll-xxxl-ergaenzung.txt`).
Dabei lief `xcrun simctl io <dev> screenshot` jede Sekunde mit. Zwei dieser Bilder aus dem Scrollen des Tests sind übernommen
(`-verbinden`, `-hinweis`). Die größte Schrift setzt der Test per Startargument `UICTContentSizeCategoryAccessibilityXXXL`.

Jedes Bild wurde einzeln angesehen.

| Bild | Variante | Sichtbare neue Texte | Befund |
|---|---|---|---|
| `b-verbunden-hell.png` | angemeldet, hell, de | Überschrift „CLAUDE UND CHATGPT“, „Restock in Claude oder ChatGPT hinzufügen“, „Füge Restock dort als eigene Verbindung hinzu, füge diese Adresse ein und melde dich mit Apple an.“, Hinweis „Claude und ChatGPT sehen deine offenen Listen, sobald du Restock dort hinzugefügt hast. Abmelden trennt nur dieses iPhone. Konto löschen entfernt alles, was der Dienst dafür von dir aufbewahrt.“ | sichtbar, vollständig, lesbar |
| `b-verbunden-dunkel.png` | angemeldet, dunkel, de | dieselben vier Texte wie hell | sichtbar, vollständig, lesbar |
| `b-verbunden-groesste-schrift-hell.png` | angemeldet, hell, XXXL, de | Überschrift „CLAUDE UND CHATGPT“ | Überschrift sichtbar, vollständig, lesbar. Die übrigen neuen Texte liegen unterhalb des Bildausschnitts, siehe die zwei folgenden Bilder. Das ist kein Mangel der App (der Abschnitt ist per Scrollen erreichbar), sondern der Ausschnitt der Aufnahme. |
| `b-verbunden-groesste-schrift-hell-verbinden.png` | angemeldet, hell, XXXL, de (Ergänzung) | „Restock in Claude oder ChatGPT hinzufügen“ (automatisch getrennt als „hin-zufügen“), „Füge Restock dort als eigene Verbindung hinzu, füge diese Adresse ein und melde dich mit Apple an.“ | sichtbar, vollständig, lesbar; nichts abgeschnitten |
| `b-verbunden-groesste-schrift-hell-hinweis.png` | angemeldet, hell, XXXL, de (Ergänzung) | Hinweis „Claude und ChatGPT sehen deine offenen Listen, sobald du Restock dort hinzugefügt hast. Abmelden trennt nur dieses iPhone. Konto löschen entfernt alles, was der Dienst dafür von dir aufbewahrt.“ | sichtbar, vollständig, lesbar |
| `b-verbunden-englisch-hell.png` | angemeldet, hell, en | „CLAUDE AND CHATGPT“, „Add Restock to Claude or ChatGPT“, „Add Restock there as a custom connection, paste this address and sign in with Apple.“, „Claude and ChatGPT see your open lists once you have added Restock there. Signing out disconnects only this iPhone. Deleting the account removes everything the service keeps of yours for this.“ | sichtbar, vollständig, lesbar |
| `d-loeschen-rueckfrage-hell.png` | Rückfrage Konto löschen, hell | „Claude und ChatGPT sehen deine Listen danach nicht mehr. Deine Listen in der App bleiben, wie sie sind.“, dahinter Überschrift und Hinweis | sichtbar, vollständig, lesbar |
| `d-loeschen-rueckfrage-dunkel.png` | Rückfrage Konto löschen, dunkel | wie hell | sichtbar, vollständig, lesbar |
| `d-loeschen-nachher-hell.png` | nach dem Löschen (nicht angemeldet), hell | „CLAUDE UND CHATGPT“, Hinweis „Mit Apple anmelden, damit Claude oder ChatGPT deine offenen Einkaufslisten lesen und Artikel ergänzen kann. …“ | sichtbar, vollständig, lesbar |
| `d-loeschen-nachher-dunkel.png` | nach dem Löschen (nicht angemeldet), dunkel | wie hell | sichtbar, vollständig, lesbar |

Kein Mangel an den neuen Texten gefunden. Die Adresse in den Bildern ist die lokale Adresse des Testdienstes (`127.0.0.1`, je Lauf ein anderer Port).
