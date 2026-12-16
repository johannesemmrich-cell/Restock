# Vertrag Claude-Verbindung, Version 1 (Issue #280, Epic #279)

Restock zeigt Claude seine Einkaufslisten und nimmt Änderungen von Claude an, ohne dass iCloud aufhört, die einzige
Datenhaltung zu sein (ADR `docs/adr/0001-claude-verbindung.md`). Ein eigener Dienst hält je Konto nur zwei Dinge: die
**Abschrift** (was Claude sehen darf; die App rechnet und sendet sie) und die **Auftragswarteschlange** (was Claude ändern will;
die App holt ab, führt auf dem Gerät aus und meldet ein **Ergebnis**). Dieser Text legt Form und Bedeutung aller drei fest.
Dienst (D1–D7) und App (A1–A8) halten sich an ihn; eine Änderung am Format ist eine neue Version oder eine Ergänzung, die
zuerst hier samt Beispiel unter `contracts/claude/` steht, nie zuerst im Code.

Freigabe des Product Owners: 2026-12-06 (Abfrage in der Sitzung zu #280, Kommentar am Issue). Freigegeben sind die Liste
„was das Gerät verlässt“, die Werkzeugliste, „Doppelte überspringen und melden“ und „Absender ist der Nutzer“.

Vorlagen: Loose Ends `docs/reference/claude-abschrift-vertrag.md` (Stand df675ef), Healthy Habits
`DOCS/vertrag/lieferformat.md` (Stand d3888a1). Übernommen sind Grundregeln, Ablehnungsgründe, „höchstens einmal
wirksam“ und „erwarteter Stand“; neu für Restock sind Läden, Stapel-Auftrag, Doppelte, geteilte Läden und `lastModified`
als erwarteter Stand.

## Dateien

| Datei | Inhalt |
|---|---|
| `contracts/claude/schema/transcript-v1.schema.json` | Form der Abschrift (JSON Schema 2020-12) |
| `contracts/claude/schema/order-v1.schema.json` | Form eines Auftrags, genau eine der sechs Arten |
| `contracts/claude/schema/result-v1.schema.json` | Form eines Ergebnisses |
| `contracts/claude/valid/*.json` | gültige Beispiele; Testfälle für Dienst und App |
| `contracts/claude/invalid/*.json` | ungültige Beispiele, je Datei ein Formfehler; Dienst muss sie abweisen |
| `scripts/test_claude_contract.py` | Strukturtest (gehört in die CI-Liste „Strukturtests (Python)“): Beispiele gegen Schema und Zusatzregeln, Blöcke dieses Texts gegen die Beispiele |

Die Dateinamen beginnen mit `transcript`, `order-<Art>` oder `result`. Die ` ```json`-Blöcke unten stehen wörtlich auch
als Beispieldatei; weicht einer ab, schlägt der Strukturtest fehl.

## Allgemein

- JSON in UTF-8, Schlüssel sortiert. Zeitpunkte in ISO 8601, UTC, ganze Sekunden (`2026-12-06T09:00:00Z`), ohne
  Bruchteile; verglichen wird in ganzen Sekunden.
- Kennungen sind UUIDs in Großbuchstaben, wie die App sie führt (`ShoppingItem.id`, `Store.id`).
- Ein fehlender optionaler Wert fehlt als Schlüssel; nie `null`. Ein unbekannter Schlüssel ist ein Formfehler.
- `version` ist 1. Der Dienst weist eine andere Version und jede andere Form schon beim Annehmen ab; die App prüft
  dieselbe Form noch einmal (zweite Wand) und meldet dann `invalid`.

## Was das Gerät verlässt (Abschrift)

Die App rechnet die Abschrift auf dem Gerät, mit denselben Regeln wie ihre Ansichten; der Dienst rechnet nichts nach und
leitet nichts ab. Eine Abschrift je Konto; der Dienst ersetzt sie nur durch eine mit neuerem `generatedAt`, eine gleich
alte oder ältere bleibt ohne Wirkung. Höchstens 256 KiB (262144 Byte); einen größeren Bestand kürzt die App selbst, siehe
„Eindeutig und gekürzt“.

- `version`, `generatedAt` (Zeitpunkt der Berechnung).
- `stores`: alle aktiven Läden in der Reihenfolge der Startseite. Je Laden `id`, `name`, `emoji` (darf leer sein),
  `shared` (ist ein geteilter Laden) und `openCount` (wahre Zahl seiner offenen Artikel, auch der bei einer Kürzung
  weggelassenen). Deaktivierte Läden fehlen ganz, samt ihren Artikeln.
- `items`: alle offenen Artikel. Je Artikel `id`, `storeID` (fehlt = Artikel ohne Laden, wie die Karte „Ohne Laden“ der
  Startseite), `name`, `quantity` (Zahl, wie `quantityAmount`), `unit` (darf leer sein), `category` (in einem Laden mit
  Gängen der Name des Gangs oder „Sonstiges“, sonst die angezeigte Kategorie), `urgent`, `note` (fehlt, wenn leer),
  `lastModified` (Änderungszeitpunkt des Artikels, siehe unten) und `addedByClaude` (der Artikel kam über einen Auftrag
  `add_items` auf diesem Gerät, siehe „Absender“).
- `recentlyCompleted`: Artikel, die in den letzten 7 Tagen vor `generatedAt` abgehakt wurden, jüngste zuerst. Je Eintrag
  `id`, `storeID` (optional), `name`, `completedAt`, `lastModified`. Sie sind nötig, damit Claude ein Abhaken
  zurücknehmen kann (`uncheck`). Hat ein anderes Mitglied eines geteilten Ladens abgehakt, ist `completedAt` der
  Änderungszeitpunkt des Artikels (`lastModified`), weil der Abgleich kein eigenes Abhakdatum trägt.
- `dueSoon`: fällige Nachkäufe, genau die des Banners „Bald nachkaufen“ (dieselben Filter: ausgeblendet, „Hab noch“,
  schon auf der Liste). Je Eintrag `name`, `storeID` (der Laden, den die App für diesen Artikel wählen würde; fehlt, wenn
  sie keinen wählt) und `dueSince` (der Tag, ab dem der Nachkauf fällig ist; liegt bei „bald fällig“ bis zum Ende des
  Fälligkeitsfensters in der Zukunft).

**Eindeutig und gekürzt (#311).** Damit der Dienst eine Abschrift nicht wegen des Bestands abweist, gilt in der App:

- Jede Ladenkennung steht höchstens einmal in `stores`, jede Artikelkennung höchstens einmal über `items` und
  `recentlyCompleted` zusammen. Gibt es mehrere Kopien (zwei Kopien eines geteilten Ladens), zählt unter denen in einem
  aktiven oder in keinem Laden die mit dem neuesten `lastModified`, bei Gleichstand die offene, dann die im vordersten
  Laden. Ein Auftrag trifft genau diese Kopie.
- Alle Zeitpunkte liegen zwischen 1970 und 9999 (Werte außerhalb werden auf die Grenze gesetzt; ein Auftrag vergleicht
  `expectedLastModified` mit demselben Wert), U+0000 wird aus Texten entfernt.
- Passt die Abschrift nicht in 262144 Byte, füllt die App in dieser Rangfolge auf: Artikel ohne Laden, fällige Nachkäufe,
  kürzlich Erledigtes (jüngste zuerst), dringende Artikel, übrige Artikel in Listenreihenfolge. Beim ersten Eintrag, der
  nicht passt, endet alles Weitere. Die Reihenfolge in den Listen bleibt.
- Kennzeichen einer gekürzten Abschrift: Das `openCount` eines Ladens ist größer als die Zahl seiner Artikel in `items`.
  Ein eigenes Feld gibt es nicht. Grenze: Hat kein Laden einen offenen Artikel, zeigt nichts die Kürzung an;
  dazu braucht es allein an Artikeln ohne Laden, Nachkäufen und Erledigtem mehr als 262144 Byte (rund 1000 Artikel).

**Nie in der Abschrift, nie beim Dienst:** Fotos, Mitgliedernamen geteilter Läden (auch nicht „hinzugefügt von“,
„abgehakt von“, „zugewiesen an“), Preise jeder Art (geschätzt, gelernt, aus Bons, Community), Bons und ihr Text, die
vollständige Kaufhistorie (Kaufdatensätze, Kaufabstände, Statistik), Menüplan und Rezepte, Entwickler-Daten (Feedback,
Todos, Diagnose, Entwicklermodus), Einstellungen, Gerätename und Anzeigename. Die ungültigen Beispiele
`transcript-preis`, `-foto`, `-mitglieder`, `-hinzugefuegt-von` und `-kaufhistorie` halten das fest. Mehr Felder sind
eine Version 2 und brauchen vorher die Freigabe des PO und den Datenschutztext (F1).

Geteilte Läden: Ihre Artikel stehen in der Abschrift wie die eigenen, auch die von anderen Mitgliedern eingetragenen,
aber ohne jeden Namen eines Mitglieds (PO 2026-12-06).

```json
{
  "dueSoon": [
    {
      "dueSince": "2026-12-04T00:00:00Z",
      "name": "Kaffee",
      "storeID": "5A0C0000-0000-4000-8000-000000000001"
    },
    {
      "dueSince": "2026-12-08T00:00:00Z",
      "name": "Duschgel"
    }
  ],
  "generatedAt": "2026-12-06T09:00:00Z",
  "items": [
    {
      "addedByClaude": false,
      "category": "Kühlregal",
      "id": "1E7E0000-0000-4000-8000-000000000001",
      "lastModified": "2026-12-05T18:12:40Z",
      "name": "Milch",
      "quantity": 2,
      "storeID": "5A0C0000-0000-4000-8000-000000000001",
      "unit": "l",
      "urgent": false
    },
    {
      "addedByClaude": true,
      "category": "Fleisch & Wurst",
      "id": "1E7E0000-0000-4000-8000-000000000002",
      "lastModified": "2026-12-06T08:55:02Z",
      "name": "Hackfleisch",
      "note": "für Lasagne",
      "quantity": 500,
      "storeID": "5A0C0000-0000-4000-8000-000000000001",
      "unit": "g",
      "urgent": true
    },
    {
      "addedByClaude": false,
      "category": "Sonstiges",
      "id": "1E7E0000-0000-4000-8000-000000000003",
      "lastModified": "2026-12-04T07:30:00Z",
      "name": "Bananen",
      "quantity": 1,
      "storeID": "5A0C0000-0000-4000-8000-000000000001",
      "unit": "",
      "urgent": false
    },
    {
      "addedByClaude": false,
      "category": "Zahnpflege",
      "id": "1E7E0000-0000-4000-8000-000000000004",
      "lastModified": "2026-12-03T20:01:15Z",
      "name": "Zahnpasta",
      "quantity": 1,
      "storeID": "5A0C0000-0000-4000-8000-000000000002",
      "unit": "",
      "urgent": false
    },
    {
      "addedByClaude": false,
      "category": "Lebensmittel",
      "id": "1E7E0000-0000-4000-8000-000000000005",
      "lastModified": "2026-12-06T07:45:00Z",
      "name": "Geschenkpapier",
      "quantity": 1,
      "unit": "",
      "urgent": false
    }
  ],
  "recentlyCompleted": [
    {
      "completedAt": "2026-12-05T17:40:00Z",
      "id": "1E7E0000-0000-4000-8000-000000000006",
      "lastModified": "2026-12-05T17:40:00Z",
      "name": "Butter",
      "storeID": "5A0C0000-0000-4000-8000-000000000001"
    }
  ],
  "stores": [
    {
      "emoji": "🛒",
      "id": "5A0C0000-0000-4000-8000-000000000001",
      "name": "Lidl",
      "openCount": 3,
      "shared": false
    },
    {
      "emoji": "🧴",
      "id": "5A0C0000-0000-4000-8000-000000000002",
      "name": "dm",
      "openCount": 1,
      "shared": true
    }
  ],
  "version": 1
}
```

### Annahme der Abschrift durch den Dienst

Die App legt die Abschrift mit `POST /app/transcript` ab: Sitzung im Kopf `Authorization: Bearer …`, Inhaltstyp
`application/json` (als Parameter höchstens `charset=utf-8`), Körper höchstens 262144 Byte (256 KiB). Keine Antwort hat
einen Körper, jede trägt `Cache-Control: no-store`, keine Ablehnung nennt ihren Grund. Die erste Verletzung in dieser
Reihenfolge ist die Antwort:

| Antwort | Wann |
|---|---|
| 400 mit `Connection: close` | `Host` fehlt oder ist kein Name, keine IPv4- und keine `[IPv6]`-Adresse mit optionalem Port (etwa mit `/ ? # @`, Leerzeichen oder `[`), höchstens 255 Zeichen; die erste Prüfung, vor dem Abzweig zum Aussteller (`/oauth/…`, Discovery) und vor jeder Route (#314) |
| 501 | Methode `TRACE` (danach, noch vor jeder anderen Prüfung, auch ohne Sitzung) |
| 413 | Körper über 1 MiB (ebenso) |
| 400 | unbrauchbare Anfragezeile oder eine Anfrage, die sich nicht bauen lässt (ebenso) |
| 503 | der Dienst ist noch nicht bereit |
| 401 mit `WWW-Authenticate: Bearer` | keine, eine unbekannte oder eine abgelaufene Sitzung, bei jeder Methode |
| 403 | das Konto ist gesperrt (#310, siehe „Anmeldung von Claude“, Regel „Gesperrtes Konto“), bei jeder Methode |
| 405 mit `Allow: POST` | andere Methode als `POST` |
| 415 | Inhaltstyp fehlt oder ist ein anderer |
| 413 | Körper über 262144 Byte |
| 400 | Inhalt abgewiesen (siehe unten) |
| 204 | angenommen; auch, wenn der Dienst schon eine gleich alte oder neuere Abschrift hält (dann ohne Wirkung) |
| 500 | Fehler des Dienstes (jede unerwartete Ausnahme, auch eine Prüfung der Datenbank, die der Dienst-Prüfer nicht kannte); der Dienst loggt nur „transcript failed“, nie Inhalt |

Reihenfolge der Brücke für alle Wege (#314): Host-Prüfung, dann der Abzweig zum Aussteller (`/oauth/…`, Discovery), dann die
Brücke (`TRACE`, 1 MiB, unbaubare Anfrage) und die Route. Jede Antwort des Dienstes trägt `Cache-Control: no-store`, auch 404,
503, `/health`, Discovery und `jwks` des Ausstellers.

Was schon der HTTP-Parser des Dienstes abweist, bekommt eine Antwort ohne Körper mit `Cache-Control: no-store` und
`Connection: close`: 400 für eine unbekannte oder kleingeschriebene Methode wie `TRACK` oder eine kaputte Anfrage, 431 für einen
Kopf über der Grenze von Node, 408 bei Zeitüberschreitung der Anfrage; danach schließt der Dienst die Verbindung. `CONNECT`
ergibt 501 mit `Cache-Control: no-store`, danach schließt der Dienst die Verbindung. Der Aussteller (`oidc-provider`) begrenzt
Körper an seinen Wegen selbst auf 56 KiB (Bestand, unverändert).
Postgres läuft mit `log_error_verbosity = terse` (henemm-infra#611), damit Fehlermeldungen keine Werte aus Anfragen ins Log
schreiben; eine von einer Prüfung der Datenbank abgelehnte Zeile erscheint dort nicht.

Mit 400 weist der Dienst ab, was kein strenges UTF-8 ist (auch ein BOM am Anfang), kein JSON ist, die Form des Schemas
verletzt oder in einem Text U+0000 oder ein einzelnes Surrogat trägt. Führt das JSON einen Schlüssel doppelt, gilt der
letzte. Über die Form hinaus weist er ab:

- einen Zeitpunkt (`generatedAt`, `lastModified`, `completedAt`, `dueSince`), den es im Kalender nicht gibt (30. Februar,
  Stunde 24, Sekunde 60) oder der vor 1970 liegt;
- ein `generatedAt`, das mehr als 15 Minuten nach der Uhr des Dienstes liegt (genau 15 Minuten sind erlaubt);
- eine doppelte Ladenkennung in `stores` und eine doppelte Artikelkennung über `items` und `recentlyCompleted` zusammen;
- eine `storeID` in `items`, `recentlyCompleted` oder `dueSoon`, die keinen Laden aus `stores` nennt.

Er rechnet weiterhin nichts nach: `openCount`, das 7-Tage-Fenster von `recentlyCompleted`, `lastModified` gegen
`generatedAt` und Reihenfolgen prüft er nicht. Die Mengengrenze von 2000 Artikeln ist über diesen Weg nicht erreichbar:
ein Artikel braucht mindestens rund 185 Byte, rund 1000 bis 1400 Artikel füllen je nach Textlänge die 262144 Byte. Mehr
sendet die App nicht (seit #311 kürzt sie vorher); eine ältere App erhält 413.

#### Verhalten der App beim Senden der Abschrift

Festgelegt mit Issue #292 (A5), Einzelheiten in `docs/specs/services/claude-abschrift-senden.md`. Die App sendet nur mit
angemeldeter Sitzung (Kontozustand `signedIn`); ohne Kontozustand startet nichts, ohne Sitzung wird weder gerechnet noch
gesendet.

Auslöser: der Start der App und jeder Wechsel in den Vordergrund (sofort), jedes Speichern und jeder beendete,
erfolgreiche iCloud-Import (2 Sekunden nach dem letzten dieser Auslöser). Es laufen nie zwei Sendungen zugleich; ein
Auslöser während einer Sendung führt nach deren Ende zu genau einer weiteren. Eine Abschrift, deren Inhalt bis auf
`generatedAt` dem zuletzt angenommenen gleicht, wird nicht erneut gesendet; der Merker dafür lebt nur im Prozess, je
App-Start geht mindestens eine Sendung hinaus. Der Merker gilt nur für die Sitzung, mit der gesendet wurde (#342): nach
jeder neuen Anmeldung, auch nach Konto löschen oder einer abgelaufenen Sitzung, geht beim nächsten Auslöser die Abschrift
hinaus, auch wenn sie unverändert ist. Folgt eine Sendung in derselben Sekunde auf eine angenommene, liegt ihr
`generatedAt` mindestens eine Sekunde später.

| Antwort | Was die App tut |
|---|---|
| 204 | merkt sich den Inhalt als angenommen |
| 400, 413, 415 und jede andere 4xx außer 401, 409 und 429 | merkt sich den Inhalt als abgelehnt und sendet ihn nicht erneut, bis er sich ändert; nach der Ablehnung wird nichts gekürzt (das geschieht vor dem Senden) |
| 401 | beendet die Sitzung (Ablage leeren, Kontozustand `signedOut`); weitere Auslöser senden nichts, bis neu angemeldet ist |
| 5xx, Netzfehler, Zeitüberschreitung | kein Merker, der nächste Auslöser versucht es erneut |
| 409, 429, 2xx außer 204, 3xx, unlesbare Antwort | kein Merker, der nächste Auslöser versucht es erneut |

Der Ablehnungs-Merker fällt beim Wechsel in den Vordergrund (dann genau ein weiterer Versuch): Die App kann eine 400
wegen vorgehender Geräteuhr nicht von einer 400 wegen des Inhalts unterscheiden. Ein Lesefehler der Sitzungsablage
beendet die Sitzung nie; die Sendung entfällt und der nächste Auslöser versucht es erneut. Kein Fehlschlag wird in einer
Schleife wiederholt, und keiner hält die App auf.

## Aufträge

Ein Auftrag ist eine Änderung, die Claude auslöst. Jeder trägt `version`, `id` (feste Kennung, von Claude bzw. dem Dienst
vergeben) und `kind`. Die App führt ihn auf dem Gerät **wie eine Änderung des Nutzers** aus: über dieselben Wege wie die
Ansichten (Hinzufügen wie die Schnell-Eingabe, Abhaken wie der Tipp auf die Zeile samt Kaufdatensatz, Widget-Aktualisierung
und Push geteilter Läden). Es gibt genau sechs Arten; Löschen fremder Artikel, Läden anlegen, Preise, Namen und
Kategorien ändern gibt es nicht.

| Art | Felder | Wirkung |
|---|---|---|
| `add_items` | `lines` (1–50, je `id` und `text`), optional `storeID` | jede Zeile wird wie eine Eingabe der Schnell-Eingabe erfasst |
| `check_off` | `itemID`, `expectedLastModified` | ein offener Artikel wird abgehakt |
| `uncheck` | `itemID`, `expectedLastModified` | ein abgehakter Artikel wird wieder offen |
| `update_item` | `itemID`, `expectedLastModified`, `fields` (mindestens einer von `quantity`, `unit`, `note`, `urgent`) | Menge, Einheit, Notiz (leer = entfernen), dringend |
| `move_item` | `itemID`, `expectedLastModified`, `storeID` | ein offener Artikel wechselt in einen anderen aktiven Laden |
| `withdraw_item` | `itemID`, `expectedLastModified` | ein von Claude hinzugefügter, noch offener Artikel wird entfernt |

### `add_items`

- `text` ist eine Zeile wie in der Schnell-Eingabe (`500 g Hackfleisch`, `2 Dosen Tomaten`); die App zerlegt sie mit
  derselben Regel (`QuickAddParser`). Bleibt danach kein Name übrig, ist die Zeile `invalid`, die anderen Zeilen laufen
  trotzdem.
- Mit `storeID` landen alle Zeilen in diesem Laden; ohne entscheidet die App je Zeile wie die Schnell-Eingabe
  (`AssignmentService`, Standard-Läden, gemerkte Korrekturen). Findet sie keinen Laden, landet der Artikel ohne Laden.
  Ein unbekannter oder deaktivierter `storeID` lehnt den ganzen Auftrag mit `missing` ab.
- **Doppelte** (PO 2026-12-06): Steht im Ziel-Laden schon ein offener Artikel mit demselben Namen, entsteht kein zweiter
  Eintrag; die Zeile meldet `duplicate` mit der Kennung des vorhandenen Artikels, und Claude kann die Menge per
  `update_item` ändern. „Derselbe Name“ heißt: gleich nach der formalen Regel der Nachkauf-Logik
  (`ReplenishmentItemIdentity.formalKey`: Groß-/Kleinschreibung, Leerraum, Satzzeichen an den Rändern), nie unscharf.
  Bei Artikeln ohne Laden gilt dasselbe unter den Artikeln ohne Laden. Zwei gleiche Zeilen im selben Auftrag: die
  zweite meldet `duplicate` auf die erste.
- **Jede Zeile höchstens einmal wirksam:** Die App merkt sich je ausgeführter Zeilenkennung das Ergebnis (lokal in der
  App-Gruppe, mindestens 30 Tage). Kommt derselbe Auftrag oder dieselbe Zeile noch einmal (Rückholen nach 10 min,
  zweites Gerät, Wiederholung), liefert die App das gemerkte Ergebnis und legt nichts an. Das schließt die Lücke aus
  Loose Ends, wo ein zurückgeholtes `capture` doppelt erfasst werden konnte.
- Kein Mengenvorschlag aus der Kaufhistorie, keine Preise von Claude; der Preis entsteht wie bei der Schnell-Eingabe.

```json
{
  "id": "0D0E0000-0000-4000-8000-000000000001",
  "kind": "add_items",
  "lines": [
    {
      "id": "11AE0000-0000-4000-8000-000000000001",
      "text": "500 g Hackfleisch"
    },
    {
      "id": "11AE0000-0000-4000-8000-000000000002",
      "text": "2 Dosen Tomaten"
    },
    {
      "id": "11AE0000-0000-4000-8000-000000000003",
      "text": "Lasagneplatten"
    },
    {
      "id": "11AE0000-0000-4000-8000-000000000004",
      "text": "Milch"
    }
  ],
  "version": 1
}
```

### Aufträge auf vorhandene Artikel

`check_off`, `uncheck`, `update_item`, `move_item` und `withdraw_item` tragen den **erwarteten Stand**
`expectedLastModified`: den `lastModified` des Artikels aus der Abschrift. Stimmt er auf dem Gerät nicht mehr (in ganzen
Sekunden), wird nichts geändert und der Auftrag ist `stale`; Claude liest die Abschrift neu und entscheidet erneut. So
wird auch ein Auftrag, der ein zweites Mal ankommt, nie ein zweites Mal wirksam: die erste Ausführung hat `lastModified`
schon weitergesetzt.

Zusätzlich zur Form prüft die App die Bedeutung, in dieser Reihenfolge, und schreibt erst danach in einem Zug:

1. Form (`invalid`).
2. Artikel bzw. Ziel-Laden auf dem Gerät vorhanden und aktiv (`missing`).
3. Erwarteter Stand (`stale`).
4. Zustand passt zur Art (`invalid`): `check_off`, `update_item`, `move_item` und `withdraw_item` nur an offenen
   Artikeln, `uncheck` nur an abgehakten; `move_item` nicht in den Laden, in dem der Artikel schon steht;
   `withdraw_item` nur an Artikeln mit `addedByClaude`; `update_item` ohne jede tatsächliche Änderung.

`update_item`: `quantity` größer 0 bis 9999 (die App schreibt `quantityAmount` und die Anzeige `quantity`, die Mengenquelle
wird „vom Nutzer“), `unit` eine Einheit der Schnell-Eingabe oder leer (eine unbekannte ist `invalid`;
Schreibweise wie genannt, Maßkürzel klein; nur andere Groß-/Kleinschreibung ist keine Änderung), `note` bis 500 Zeichen
(leer entfernt die Notiz), `urgent`. Namen, Kategorie, Laden und Preis ändert `update_item` nicht.

`move_item`: wie „Laden ändern“ in der App, ohne die Wahl als Korrektur für künftige Zuordnungen zu merken (die Korrektur
merkt sich nur eine Entscheidung des Nutzers in der App).

`withdraw_item`: entfernt den Artikel wie das Löschen in der App. Nur eigene Einträge von Claude; Artikel, die der Nutzer
oder andere Mitglieder eingetragen haben, löscht Claude nie.

```json
{
  "expectedLastModified": "2026-12-05T18:12:40Z",
  "fields": {
    "note": "",
    "quantity": 3,
    "unit": "l",
    "urgent": true
  },
  "id": "0D0E0000-0000-4000-8000-000000000005",
  "itemID": "1E7E0000-0000-4000-8000-000000000001",
  "kind": "update_item",
  "version": 1
}
```

### Absender

Ein Auftrag ist eine Änderung des Nutzers (PO 2026-12-06): „hinzugefügt von“ und „abgehakt von“ tragen den Namen des
Nutzers wie bei einer Eingabe in der App; andere Mitglieder geteilter Läden sehen keinen Unterschied. Dass ein Artikel
über Claude kam, merkt sich die App nur lokal (App-Gruppe, Liste der Artikelkennungen aus `add_items`), nicht in
SwiftData und nicht in CloudKit; daraus entsteht `addedByClaude`. Folge: Auf einem zweiten Gerät desselben Kontos ist
`addedByClaude` falsch, und dort kann Claude einen eigenen Eintrag nicht zurückziehen. Restock ist iPhone-only; das ist
in Version 1 hingenommen.

Die Liste gehört zu dem Konto, über das die Artikel kamen. Wird das Konto gelöscht, leert die App die Liste samt Zeilen- und
Ergebnis-Ledger. Abmelden und eine abgelaufene Sitzung ändern nichts. Meldet sich danach eine andere Apple-ID an, leert die App die Liste,
bevor die neue Sitzung gilt; die Artikel bleiben, gelten aber als Einträge des Nutzers, und Claude kann sie nicht mehr zurückziehen. Ist das
vorige Konto nicht bekannt, gilt es als ein anderes.

### Geteilte Läden

Ein Auftrag läuft auf dem Gerät wie eine Änderung des Nutzers und reist danach über den bestehenden Abgleich geteilter
Läden (`SyncCoordinator`, öffentliche CloudKit-Datenbank) zu den anderen Mitgliedern. Der Dienst spricht nie mit
CloudKit, weder privat noch öffentlich. Eine Änderung eines anderen Mitglieds, die nach der Abschrift eintrifft, setzt
`lastModified` (der Abgleich übernimmt den Zeitpunkt des Absenders) und macht einen Auftrag auf denselben Artikel `stale`.

### Zustellung

Der Dienst vergibt jeden Auftrag an genau ein Gerät, ohne zugesagte Reihenfolge. Ein vergebener Auftrag ohne Ergebnis
geht nach 10 Minuten beim nächsten Abholen erneut hinaus (Muster Loose Ends); deshalb ist „höchstens einmal wirksam“
Pflicht der App (Zeilen-Ledger bei `add_items`, erwarteter Stand bei allen anderen, zusätzlich ein Ergebnis-Ledger je
Auftragskennung bei allen sechs Arten). Ein zweites Ergebnis zum selben
Auftrag ändert beim Dienst nichts.

Eine App-Version, die eine Art noch nicht ausführt, meldet kein Ergebnis für sie; der Auftrag bleibt offen. Das gilt für
Arten einer künftigen Version; die App mit Issue #294 führt alle sechs aus. `invalid` wäre
sachlich falsch und endgültig, denn der Auftrag ist gültig und die App kann ihn nur noch nicht ausführen. Er bleibt beim
Dienst offen, geht nach 10 Minuten erneut hinaus und verfällt nach 7 Tagen (`expired`). Eine Art außerhalb der sechs verletzt
dagegen das Schema und wird `rejected` mit `invalid` gemeldet.

Ergänzung D6 (Issue #286):

- **Nur das haltende Gerät meldet.** Ein Ergebnis nimmt der Dienst nur von dem Gerät an, an das der Auftrag zuletzt vergeben
  wurde; jedes andere Gerät bekommt 409. Geht ein Auftrag nach 10 Minuten an ein zweites Gerät, meldet dieses; ein spätes
  Ergebnis des ersten wird mit 409 abgewiesen und geht verloren.
- **Verfall.** Ein Auftrag ohne Ergebnis wird 7 Tage nach dem Anlegen nicht mehr ausgegeben, auch nicht erneut;
  `get_order_result` meldet ihn dann als `expired`. Der Dienst löscht ihn dabei nicht. Ein Ergebnis hat Vorrang: Ein Auftrag
  mit Ergebnis bleibt `done` bzw. `rejected`, und ein Ergebnis des haltenden Geräts, das erst nach den 7 Tagen eintrifft, wird
  gespeichert und ersetzt `expired`.
- Der Dienst gibt die Aufträge eines Kontos in der Reihenfolge ihres Anlegens aus; die App verlässt sich nicht darauf.

## Ergebnis

Jeder Auftrag bekommt genau ein Ergebnis: `orderID`, `outcome` (`done` oder `rejected`), bei Ablehnung `reason`
(`invalid`, `missing`, `stale`), wo ein Artikel betroffen ist `itemID`, und bei `add_items` statt `itemID` die Liste `lines`
mit je `lineID`, `outcome` (`added`, `duplicate`, `invalid`), bei `added` und `duplicate` `itemID` und, wenn der Artikel in
einem Laden steht, `storeID`.

- `invalid`: Form verletzt (falsche Version, Pflichtfeld fehlt, unbekannter Schlüssel, unbekannte Einheit) oder der
  Zustand passt nicht zur Art (siehe Prüfreihenfolge).
- `missing`: Auf dem Gerät gibt es den Artikel oder den Ziel-Laden nicht (mehr), oder der Laden ist deaktiviert.
- `stale`: Der erwartete Stand stimmt nicht mehr.

Bei jeder Ablehnung bleibt das Gerät unverändert. `add_items` ist `done`, sobald die Form stimmt und der Laden (falls
genannt) existiert, auch wenn einzelne Zeilen `invalid` oder `duplicate` sind.

```json
{
  "lines": [
    {
      "itemID": "1E7E0000-0000-4000-8000-000000000002",
      "lineID": "11AE0000-0000-4000-8000-000000000001",
      "outcome": "duplicate",
      "storeID": "5A0C0000-0000-4000-8000-000000000001"
    },
    {
      "itemID": "1E7E0000-0000-4000-8000-000000000007",
      "lineID": "11AE0000-0000-4000-8000-000000000002",
      "outcome": "added",
      "storeID": "5A0C0000-0000-4000-8000-000000000001"
    },
    {
      "itemID": "1E7E0000-0000-4000-8000-000000000008",
      "lineID": "11AE0000-0000-4000-8000-000000000003",
      "outcome": "added",
      "storeID": "5A0C0000-0000-4000-8000-000000000001"
    },
    {
      "itemID": "1E7E0000-0000-4000-8000-000000000001",
      "lineID": "11AE0000-0000-4000-8000-000000000004",
      "outcome": "duplicate",
      "storeID": "5A0C0000-0000-4000-8000-000000000001"
    }
  ],
  "orderID": "0D0E0000-0000-4000-8000-000000000001",
  "outcome": "done"
}
```

```json
{
  "itemID": "1E7E0000-0000-4000-8000-000000000001",
  "orderID": "0D0E0000-0000-4000-8000-000000000003",
  "outcome": "rejected",
  "reason": "stale"
}
```

## Abholen und Ergebnis (D6, Issue #286)

Einzelheiten: `docs/specs/services/claude-dienst-auftraege.md`. Die App holt Aufträge mit `POST /app/orders/claim` ab und meldet
das Ergebnis mit `POST /app/orders/result`. Beide Wege verlangen die App-Sitzung (`Authorization: Bearer …`) und den Kopf
`X-Device` (UUID der Installation, beliebige Schreibung, gespeichert und verglichen klein). Jede Antwort trägt
`Cache-Control: no-store`; keine Ablehnung hat einen Körper oder nennt ihren Grund. Die erste Verletzung in dieser Reihenfolge
ist die Antwort:

| Antwort | `/app/orders/claim` | `/app/orders/result` |
|---|---|---|
| 503 | Dienst noch nicht bereit | ebenso |
| 405 mit `Allow: POST` | andere Methode | ebenso |
| 401 mit `WWW-Authenticate: Bearer` | keine oder ungültige Sitzung | ebenso |
| 403 | das Konto ist gesperrt (#310); kein Auftrag wird ausgegeben | ebenso; kein Ergebnis wird gespeichert |
| 400 | `X-Device` fehlt oder ist keine UUID | ebenso |
| 415 | – (ein Körper wird nicht gelesen) | Inhaltstyp nicht `application/json` |
| 413 | – | Körper über 65536 Byte |
| 400 | – | kein strenges UTF-8, kein JSON, Form des Ergebnisses verletzt |
| 204 | kein offener Auftrag | Ergebnis gespeichert, oder Wiederholung desselben Geräts (ohne Wirkung) |
| 200 | ein Auftrag: Körper ist das Auftragsdokument ohne Umschlag (`application/json`, Schlüssel sortiert) | – |
| 409 | – | dieses Gerät hält den Auftrag nicht (auch: unbekannt, fremdes Konto, inzwischen an ein anderes Gerät vergeben) |
| 500 | Fehler des Dienstes | ebenso |

Ein Abruf gibt höchstens einen Auftrag aus; die App ruft, bis 204 kommt. Das Gerät muss nicht für den Weckruf angemeldet sein.
Ein Auftrag kommt unverändert und mit derselben Kennung, auch bei der erneuten Ausgabe nach 10 Minuten. Der Körper von
`result` ist genau ein Ergebnis nach dem Abschnitt „Ergebnis“. Eine Wiederholung desselben Geräts ändert das gespeicherte
Ergebnis nicht, auch nicht mit anderem Inhalt. Konto löschen (`POST /auth/delete`) entfernt alle Aufträge des Kontos samt
Ergebnissen.

**Formprüfung des Dienstes.** Der Dienst prüft Auftrag und Ergebnis nur auf ihre Form, nie auf ihre Bedeutung, und ein Ergebnis
nicht gegen seinen Auftrag (Art, Zeilenkennungen). Maßgeblich sind die Schemata `order-v1.schema.json` und
`result-v1.schema.json`; Längen zählen in Unicode-Zeichen. Dazu gelten Regeln, die ein Schema nicht ausdrückt:

- Auftrag: `expectedLastModified` ist ein Zeitpunkt, den es im Kalender gibt, ab 1970 (kein 30. Februar, keine Stunde 24);
  kein Text (`text` einer Zeile, `unit`, `note`) enthält U+0000 oder ein einzelnes Surrogat; keine Zeilenkennung kommt in
  `lines` doppelt vor.
- Ergebnis: keine `lineID` kommt doppelt vor; eine Zeile mit `added` oder `duplicate` trägt `itemID`; eine Zeile mit `invalid`
  trägt weder `itemID` noch `storeID`; ein Ergebnis trägt nie `lines` und `itemID` zugleich.

## Werkzeuge für Claude

Der Dienst (D5, D6) bietet Claude genau diese Werkzeuge. Lesende antworten aus der zuletzt gesendeten Abschrift und nennen
ihr `generatedAt`; schreibende legen einen Auftrag ab und antworten mit seiner Kennung, nicht mit dem Ergebnis (das
liefert die App später, abzufragen mit `get_order_result`).

| Werkzeug | Art | Was es tut |
|---|---|---|
| `overview` | lesen | Läden mit Zahl offener Artikel, dringende Artikel und fällige Nachkäufe auf einen Blick. |
| `list_items` | lesen | Offene Artikel eines Ladens (oder aller Läden, oder ohne Laden), optional mit den in 7 Tagen erledigten. |
| `search_items` | lesen | Sucht offene und kürzlich erledigte Artikel über alle Läden nach einem Wort im Namen. |
| `due_soon` | lesen | Fällige und bald fällige Nachkäufe mit dem Laden, den die App wählen würde. |
| `get_order_result` | lesen | Stand eines Auftrags: wartet, erledigt (je Zeile bei `add_items`) oder abgelehnt mit Grund. |
| `add_items` | schreiben | Trägt eine oder mehrere Zeilen ein (z. B. die Zutaten eines Rezepts), optional in einen bestimmten Laden. |
| `check_off` | schreiben | Hakt einen offenen Artikel ab; mit `undo` hebt es ein Abhaken wieder auf (Auftrag `uncheck`). |
| `update_item` | schreiben | Ändert Menge, Einheit, Notiz oder „dringend“ eines offenen Artikels. |
| `move_item` | schreiben | Verschiebt einen offenen Artikel in einen anderen Laden. |
| `withdraw_item` | schreiben | Zieht einen eigenen, noch offenen Eintrag von Claude zurück. |

Nicht vorgesehen: Löschen fremder Artikel, Läden anlegen, ändern oder deaktivieren, Preise lesen oder setzen, Namen oder
Kategorien ändern, Menüplan, Rezepte, Kaufhistorie (späterer Ausbau nach der Abnahme E1, eigenes Issue).

### Lesewerkzeuge (D5, Issue #285)

Einzelheiten: `docs/specs/services/claude-dienst-mcp-lesen.md`. Der Dienst antwortet nur aus der Abschrift des Kontos, das im
geprüften Token steht; kein Werkzeug nimmt ein Konto als Argument.

- **Kopf jeder Antwort mit Abschrift:** `generatedAt` (unverändert aus der Abschrift), `now` (Uhr des Dienstes) und `ageHours`
  (ganze Stunden dazwischen, nie negativ). Mehr rechnet der Dienst nicht; dazu löst er nur `storeID` in den Namen des Ladens
  auf (`store`).
- **Ohne Abschrift** antwortet jedes Lesewerkzeug mit `{"transcript": "missing", "message": …}` und dem Hinweis, dass Restock
  einmal auf dem iPhone geöffnet werden muss. Das ist keine Ablehnung.
- **Listen** stehen in der Reihenfolge der Abschrift und enden nach 200 Zeilen; `total` nennt die Gesamtzahl, `truncated`
  sagt, ob etwas fehlt: weil die Antwort nach 200 Zeilen endet oder weil schon die App gekürzt hat (#311).
- **Gekürzte Abschrift:** Je Laden fehlen `openCount` minus seine Artikel in `items`, nie unter 0. `overview` und
  `list_items` (ein Laden oder alle) zählen die Fehlenden in `openTotal` und `total` mit. Bei `withoutStore: true` und in
  `search_items` ist die Zahl unbekannt: `total` bleibt die gefundene Zahl, `truncated` ist wahr, sobald irgendwo etwas
  fehlt. Ebenso `completedTruncated` in `list_items` und `search_items`, weil auch Erledigtes fehlen kann.
- **Ablehnungen** des Dienstes sind feste Sätze mit `isError`; sie enthalten nie einen Wert aus der Abschrift und nie den
  Text eines inneren Fehlers. Artikelnamen, Notizen und Ladennamen gehen nur als Daten an Claude. Die Eingabeprüfung der
  MCP-Bibliothek nennt bei einem Formfehler den Namen des unbekannten Arguments oder Werkzeugs, den der Aufrufer selbst
  gesendet hat, nie einen Wert.

| Werkzeug | Argumente | Antwort (nach dem Kopf) |
|---|---|---|
| `overview` | keine | `stores`, `openTotal`, `truncated`, `withoutStore`, `urgent` mit `urgentTotal`, `dueSoon`, `recentlyCompletedTotal` |
| `list_items` | höchstens eines von `store` (Name), `storeID`, `withoutStore: true`; dazu `includeCompleted` | `scope` (`all`, `store`, `withoutStore`), bei `store` die Ladenzeile, `items`, `total`, `truncated`; auf Wunsch `completed`, `completedTotal`, `completedTruncated` |
| `search_items` | `query` (1 bis 100 Zeichen; jedes Wort muss im Namen vorkommen, ohne Groß-/Kleinschreibung und Akzente) | `items`, `total`, `truncated`, `completed`, `completedTotal`, `completedTruncated` |
| `due_soon` | keine | `dueSoon`, `total`, `truncated` |

Ein Ladenname wird ohne Groß-/Kleinschreibung und Akzente verglichen; tragen mehrere Läden den Namen, verlangt der Dienst die
`storeID`. Ein unbekannter Laden ergibt immer denselben Satz, gleich ob es die Kennung nirgends oder in einem anderen Konto
gibt. Die Anleitung, die Claude bei der Verbindung erhält, steht in `server/src/anleitung.ts` (höchstens 2048 Bytes).

### Schreibwerkzeuge (D6, Issue #286)

Einzelheiten: `docs/specs/services/claude-dienst-auftraege.md`. Jedes Schreibwerkzeug legt genau einen Auftrag für das Konto
aus dem geprüften Token an; kein Werkzeug nimmt ein Konto als Argument. Der Dienst vergibt die Auftragskennung und bei
`add_items` je Zeile eine Zeilenkennung (zufällige UUID in Großbuchstaben), prüft nur die Form des fertigen Auftrags und führt
nie selbst etwas aus. Kennungen dürfen in beliebiger Schreibung kommen und werden in Großbuchstaben gewandelt.
`expectedLastModified` ist der `lastModified` des Artikels, wie Claude ihn in `list_items` oder `search_items` gelesen hat.

| Werkzeug | Argumente | Auftrag |
|---|---|---|
| `add_items` | `lines` (1 bis 50 Texte, je 1 bis 200 Zeichen, nicht nur Leerraum), optional `storeID` | `add_items` |
| `check_off` | `itemID`, `expectedLastModified`, optional `undo` | `check_off`, mit `undo: true` `uncheck` |
| `update_item` | `itemID`, `expectedLastModified`, `fields` (mindestens eines von `quantity`, `unit`, `note`, `urgent`) | `update_item` |
| `move_item` | `itemID`, `expectedLastModified`, `storeID` | `move_item` |
| `withdraw_item` | `itemID`, `expectedLastModified` | `withdraw_item` |
| `get_order_result` | `orderID` | – (liest) |

- **Antwort eines Schreibwerkzeugs:** `orderID` und `state: "pending"`, bei `add_items` dazu `lines` mit je `lineID` und `text`
  in der Reihenfolge der Eingabe. Nie das Ergebnis.
- **Antwort von `get_order_result`:** `orderID`, `kind` und `state` (`pending`, `done`, `rejected` oder `expired`); bei
  `rejected` dazu `reason` (`invalid`, `missing`, `stale`); bei `done` und `rejected` `itemID`, wenn das Ergebnis eines trägt;
  bei `done` eines `add_items` dazu `lines` aus dem Ergebnis. `pending` gilt auch, während ein Gerät den Auftrag hält. Der Text
  des Auftrags geht nie zurück.
- **Ablehnungen** sind feste Sätze mit `isError` ohne jeden Wert aus Eingabe oder Daten:
  „Eingabe ungültig. Kennungen und lastModified unverändert aus list_items oder search_items übernehmen.“ (ein
  Schreibwerkzeug, dessen Auftrag die Form des Vertrags verletzt, samt den Zusatzregeln unter „Abholen und Ergebnis“) und
  „Auftrag nicht gefunden.“ (`get_order_result`: unbekannt, fremdes Konto oder ein Text, der keine UUID ist). Ein unbekanntes
  Argument oder ein falscher Typ wird schon von der Eingabeprüfung der MCP-Bibliothek abgewiesen; ein Fehler der Datenbank
  ergibt den Satz „nicht erreichbar“ der Lesewerkzeuge. In jedem dieser Fälle wird nichts gespeichert und niemand geweckt.
- **Weckruf:** Nach jedem gespeicherten Auftrag weckt der Dienst die Geräte des Kontos genau einmal (Abschnitt „Weckruf“),
  ohne darauf zu warten; ein Fehler dort ändert weder Antwort noch Auftrag.
- **Anmerkungen:** Die fünf Schreibwerkzeuge tragen `readOnlyHint: false`, `destructiveHint: false`, `idempotentHint: false`;
  `get_order_result` ist schreibgeschützt.

### Verhalten der App beim Abholen

Festgelegt mit Issue #293 (A6), Einzelheiten in `docs/specs/services/claude-auftraege-abholen.md`. Die App holt nur mit
angemeldeter Sitzung (Kontozustand `signedIn`) ab; ohne Kontozustand startet nichts, ohne Sitzung geht keine Anfrage hinaus
und die Installations-Kennung wird weder gelesen noch angelegt. Ausgeführt werden alle sechs Arten (seit Issue #294, A7;
Einzelheiten der fünf Arten auf vorhandene Artikel in `docs/specs/services/claude-auftraege-ausfuehren.md`).

Auslöser: der Start der App und jeder Wechsel in den Vordergrund, jeweils erst senden (Abschrift), danach abholen. Speichern
und iCloud-Import holen nie ab: Das Ausführen eines Auftrags speichert selbst, und das löst genau eine weitere Sendung aus,
aber kein weiteres Abholen. Es laufen nie zwei Durchgänge zugleich; ein Auslöser während eines Laufs führt zu genau einer
weiteren Runde. Ein Durchgang holt höchstens 15 Aufträge ab (`limitReached`), der Rest folgt beim nächsten Anlass. Die
Installations-Kennung ist eine UUID im Schlüsselbund unter eigenem Dienstnamen, nur auf diesem Gerät; sie wird einmal angelegt
und nie ersetzt, ist sie nicht lesbar, geht keine Anfrage hinaus.

| Antwort / Lage | Was die App tut |
|---|---|
| `claim` 200 mit Auftrag | führt aus, meldet, holt den nächsten ab |
| `claim` 204 | Durchgang beendet |
| 401 (abholen oder melden) | beendet die Sitzung (Ablage leeren, Kontozustand `signedOut`); weitere Anlässe holen nichts ab, bis neu angemeldet ist |
| `result` 409 | lässt das Ergebnis fallen (der Auftrag gehört einem anderen Gerät oder ist unbekannt); die lokale Änderung und das Ledger bleiben, die App holt weiter ab |
| 429, 5xx, Netzfehler, Zeitüberschreitung | Durchgang endet, keine Wiederholung; der nächste Anlass kommt von außen. Geschah es beim Melden, bleibt der Auftrag ausgeführt, die erneute Ausgabe liefert dasselbe Ergebnis aus dem Ledger |
| andere 4xx, `claim` 409, 2xx außer 200 und 204, 3xx, unlesbare Antwort | Durchgang endet |
| Auftragskennung nicht lesbar | meldet nichts, Durchgang endet |
| Auftrag mit lesbarer Kennung, Form verletzt (auch Art außerhalb der sechs) | meldet `rejected` mit `invalid`, ändert nichts |
| Auftrag auf einen Artikel, dessen erwarteter Stand nicht mehr stimmt / den es nicht gibt / dessen Zustand nicht zur Art passt | meldet `rejected` mit `stale` / `missing` / `invalid` und der `itemID`, ändert nichts |
| Speichern scheitert | rollt zurück (ein gesetzter Löschvermerk wird zurückgenommen), meldet nichts, Durchgang endet; der Auftrag kommt nach 10 Minuten wieder |

Jede Zeile von `add_items` wirkt höchstens einmal: Die App schreibt erst nach dem erfolgreichen Speichern, zuerst die Liste der
von Claude angelegten Artikel, dann je Zeilenkennung das Ergebnis samt Datum in das Ledger (App-Gruppe, in der App 60 Tage,
der Vertrag verlangt mindestens 30). Kommt eine Zeile noch einmal, liefert die App ihr gemerktes Ergebnis und legt nichts an.
Doppelte (Kurzform): Schlüssel ist Laden plus `formalKey` des Namens, verglichen mit den offenen Artikeln im Ziel-Laden (ohne
Laden bilden die offenen Artikel ohne Laden eine eigene Gruppe); nie unscharf, abgehakte zählen nicht, die zweite gleiche Zeile
im selben Auftrag meldet `duplicate` auf die erste. Ein Lesefehler der Sitzungsablage beendet die Sitzung nie; der Durchgang
endet und der nächste Anlass versucht es erneut. Kein Fehlschlag wird in einer Schleife wiederholt, und keiner hält die App auf.

Jeder ausgeführte Auftrag wirkt höchstens einmal, auch für die fünf Arten auf Artikeln: Die App merkt sich je Auftragskennung das
gemeldete Ergebnis samt Datum in einem Ergebnis-Ledger (App-Gruppe, in der App 60 Tage, der Vertrag verlangt mindestens 30), nach dem
Speichern und vor dem Melden. Gemerkt werden `done` und jede Ablehnung aus der Prüfung des Zustands (`stale`, `missing`, `invalid`),
nicht eine verletzte Form und nicht ein Lese- oder Speicherfehler. Kommt der Auftrag noch einmal (die Rückmeldung ging verloren), liefert
die App nach der Formprüfung das gemerkte Ergebnis, ohne erneut zu prüfen, zu speichern oder abzugleichen. Restrisiken: Ein anderes
Gerät hat das Ledger nicht und prüft neu (dort bleibt es bei `stale` bzw. `missing`); stürzt die App zwischen dem Speichern und dem
Schreiben des Ledgers ab, ergibt die Wiederholung `stale` (bei `add_items` greift das Zeilen-Ledger wie beschrieben).

## Befund `lastModified` (Prüfung D0, Stand `main` 2026-12-06)

Der erwartete Stand trägt nur, wenn jede Änderung eines Artikels `lastModified` setzt. Geprüft wurden alle Schreibstellen
an `ShoppingItem` in `SmartCart/`.

Setzen `lastModified`: Anlegen (`ShoppingItem.init`), Abhaken und Aufheben (`markCompleted`, `markPending`; dahin laufen
Liste, Alle-Artikel, Widget-Warteschlange und Intent), Bearbeiten (`EditItemView.save`), Dringend und Zuweisen per Wischen
(`StoreDetailView`), Kategorie- und Gang-Änderungen in `Store` (Umbenennen, Löschen, Übernehmen), KI-Preisschätzung,
Abgleich geteilter Läden (übernimmt den Zeitpunkt des Absenders).

**Lücken, Aufgabe für A7 (#294), vor dem ersten Auftrag mit erwartetem Stand zu schließen, mit Test; alle vier geschlossen mit Issue #294:**

`add_items` trägt keinen erwarteten Stand und ist von den Lücken nicht betroffen; deshalb gehören sie nicht zu A6 (#293).
A7 baut für `move_item` den view-freien Weg „Artikel in Laden verschieben“, an dem zwei der vier Lücken (Laden ändern,
`assign`) hängen.

1. `QuickAddTargetViews.swift`, `assign(_:to:remember:)`: Artikel ohne Laden bekommt einen Laden, ohne `lastModified`.
   Geschlossen mit Issue #294: schreibt über `ShoppingItem.move(to:)`, das `lastModified` setzt.
2. `HomeView.swift`, `correctQuickAddStore(to:)`: „Laden ändern“ im Hinweis nach der Schnell-Eingabe, ohne `lastModified`.
   Geschlossen mit Issue #294: schreibt über `ShoppingItem.move(to:)`, das `lastModified` setzt.
3. `ReceiptScannerView.swift` (Lernen aus dem Bon, Fall `.rateOnly`): setzt `unit = "g"`, ohne `lastModified`.
   Geschlossen mit Issue #294: setzt `lastModified`, wenn die Einheit vorher nicht schon `g` war.
4. `CommunityPriceService.apply`: setzt bei `unitOverride` die Einheit, ohne `lastModified`.
   Geschlossen mit Issue #294: setzt `lastModified`, wenn `unitOverride` von der bisherigen Einheit abweicht.

1 und 2 ändern den Laden, 3 und 4 die Einheit; beides sind Felder der Abschrift. Ohne Korrektur könnte ein `update_item`
oder `move_item` auf einem veralteten Stand durchgehen. Reine Preisänderungen ohne Einheit setzen `lastModified` nicht;
das ist richtig, weil Preise nicht in der Abschrift stehen. Grenze: Zwei Änderungen in derselben Sekunde sind nicht
unterscheidbar (Genauigkeit der Abschrift).

## Anmeldung von Claude (D4, Issue #284)

Der Dienst ist OAuth-2.1-Aussteller und zugleich die geschützte Ressource `<PUBLIC_URL>/mcp`. claude.ai meldet sich mit einem
Client ID Metadata Document an (kein Client-Geheimnis, PKCE mit S256 ist Pflicht), der Nutzer meldet sich im Browser mit Apple an und
sieht die Zustimmungsseite. Die Apple-Kennung ist dieselbe wie bei der App-Anmeldung, also dasselbe Konto; eine Kennung, die die Tür
abweist, bekommt kein Token. Die Tür (#299) ist `ALLOWED_APPLE_SUBS`: entweder eine Liste von Apple-Kennungen oder `*` für jedes
Apple-Konto, dann mit höchstens `NEW_ACCOUNTS_PER_DAY` neuen Konten in 24 Stunden (Vorgabe 20); Bestandskonten kommen dabei auch
über der Grenze hinein. Einzelheiten und Antworten je Weg: `docs/specs/services/claude-dienst-anmeldung.md`,
Betriebspunkte: `docs/claude-anmeldung-pruefliste.md`.

Zugelassene Programme (#375, `docs/specs/services/claude-dienst-ki-liste.md`), jedes nur mit seinem eigenen Rücksprung:

| Programm | Kennung (`client_id`) | Rücksprung (`redirect_uri`) |
|---|---|---|
| Claude | `https`-Adresse auf `claude.ai` (Client ID Metadata Document, wird abgerufen) | `https://claude.ai/api/mcp/auth_callback` |
| ChatGPT | genau `https://chatgpt.com/oauth/client.json` (fest im Dienst eingetragen, nichts wird abgerufen) | `https://chatgpt.com/connector_platform_oauth_redirect` |

Jedes andere Programm wird abgewiesen, bevor der Dienst etwas abruft; das gilt auch für jede andere Adresse auf `chatgpt.com`. Beide melden
sich öffentlich an (`none`, kein Client-Geheimnis, PKCE mit S256).

| Weg | Wer ruft | Kurz |
|---|---|---|
| `GET /.well-known/oauth-protected-resource/mcp` | claude.ai | Metadaten der Ressource: `resource` = `<PUBLIC_URL>/mcp`, genau ein Aussteller (Ursprung von `PUBLIC_URL`), `bearer_methods_supported: ["header"]`, keine Scopes |
| `GET /.well-known/oauth-authorization-server`, `GET /.well-known/openid-configuration` | claude.ai | Metadaten des Ausstellers: nur `S256`, nur `none`, `client_id_metadata_document_supported: true`; die feste Liste erscheint dort nicht |
| `GET /oauth/auth` | Browser | Beginn; `client_id` und `redirect_uri` genau wie in der Liste der zugelassenen Programme (Claude oder ChatGPT), `resource` nur `<PUBLIC_URL>/mcp` |
| `GET /oauth/interaction/<uid>` | Browser | leitet zu Apple weiter (Anmeldung) oder zeigt die Zustimmungsseite |
| `POST /oauth/apple/return` | Apple (`form_post`) | Rückweg; endet mit 303 auf `finish` und einem einmaligen Ticket |
| `GET /oauth/interaction/<uid>/finish` | Browser | schließt die Anmeldung mit Cookie und Ticket ab |
| `POST /oauth/interaction/<uid>/confirm`, `/abort` | Browser | „Zulassen“ gewährt `restock` und `offline_access`, „Ablehnen“ endet mit `access_denied` |
| `POST /oauth/token` | claude.ai | Code gegen Zugriffs-Token (1 h) und Refresh-Token (30 Tage ab Ausgabe, rotiert; das alte ergibt `invalid_grant`); beides verlängert die Verbindung, siehe „Dauer der Verbindung“ |
| `POST /oauth/token/revocation`, `GET /oauth/jwks` | claude.ai | Widerruf, öffentlicher ES256-Schlüssel |
| `POST`/`GET`/`DELETE /mcp` | claude.ai | MCP hinter dem Zugriffs-Token; seit D5 mit den vier Lesewerkzeugen, seit D6 mit den Schreibwerkzeugen |

Regeln, auf die sich App und Dienst verlassen:

- **Zwei getrennte Türen.** Das Sitzungstoken der App gilt nur an den App-Wegen (`/app/*`, `/auth/*`), das Token von Claude nur an
  `/mcp`. Ein App-Sitzungstoken an `/mcp` ergibt 401; ein Claude-Token an `/app/ping`, `/app/transcript`, `/app/orders/claim`, `/app/orders/result` und `/auth/delete` ergibt 401.
- **`POST /auth/logout` antwortet mit einem `Authorization: Bearer …`-Kopf immer 204** (seit D2; auch bei einem unbekannten Token,
  die Antwort verrät nie, ob es galt). Ohne diesen Kopf 401, mit einer anderen Methode 405. Ein Claude-Token dort bewirkt nichts:
  es bleibt gültig, und keine Sitzung endet.
  Seit A8 (Issue #295) darf die Anfrage den Kopf `X-Device` tragen (UUID der Installation, beliebige Schreibung, wie bei
  `/app/device`): Gilt die Sitzung und ist `X-Device` eine UUID, löscht der Dienst die Zeile (Konto der Sitzung, Gerät) in
  `device_tokens`, danach endet die Sitzung. Ein fehlendes, ungültiges oder fremdes `X-Device` (kein Gerät dieses Kontos), eine
  unbekannte Sitzung und ein Claude-Token bewirken nichts außer dem unveränderten 204; die Antwort verrät nie, ob etwas
  gelöscht wurde. Gelöscht wird immer nur mit dem Konto der Sitzung, nie mit einem Wert aus der Anfrage.
- **Gesperrtes Konto** (#310): Der Betreiber kann ein einzelnes Konto in der Datenbank sperren (`accounts.blocked_at`); kein
  HTTP-Weg setzt oder zeigt das. Ab der nächsten Anfrage antworten alle `/app/*` mit 403 ohne Körper und lesen und schreiben keine
  Nutzdaten, `/mcp` antwortet 401 `invalid_token`, das Erneuern des Zugangs ergibt `invalid_grant`, und eine neue Anmeldung (App
  oder Claude) wird abgewiesen wie an der Tür. Abmelden (`/auth/logout`) und Konto löschen (`/auth/delete`) gehen weiter; deshalb 403
  und nicht 401: Die App behält ihre Sitzung. Nach der Freigabe gelten Sitzung und Claude-Zugang wieder, soweit nicht abgelaufen
  oder von Claude verworfen. Die Tür selbst regelt nur das Anmelden: Wer von der Liste fällt, behält seine Sitzung, bis das Konto
  gesperrt wird. Einzelheiten: `docs/specs/services/claude-dienst-kontosperre.md`.
- **Dauer der Verbindung** (#393): Eine genutzte Verbindung hält ohne Höchstdauer. Das Einlösen des Codes und jede Erneuerung des
  Zugangs setzen ihr Ende auf 30 Tage ab diesem Zeitpunkt; ein abgewiesener Versuch verlängert nichts. Sie endet nach 30 Tagen ohne
  Erneuerung (dann `invalid_grant`, der Nutzer verbindet neu) und sofort, wenn der Nutzer sein Konto löscht, das Programm sein
  Refresh-Token widerruft oder ein schon verbrauchtes Refresh-Token noch einmal kommt. Bei Kontosperre wird sie sofort abgewiesen und
  nicht verlängert; was nach einer Freigabe gilt, steht unter „Gesperrtes Konto“. Das Ende der Browser-Sitzung und das Abmelden in der App (`/auth/logout`) beenden sie nicht.
  Einzelheiten: `docs/specs/services/claude-dienst-verbindungsdauer.md`.
- **Widerruf:** `POST /oauth/token/revocation` beendet ein Zugriffs-Token (danach `/mcp` 401) oder ein Refresh-Token (danach
  `invalid_grant`); ein unbekanntes Token ergibt 200 ohne Wirkung. Pushed Authorization Requests (`/oauth/request`) sind
  abgeschaltet (404).
- **Adressen des Ausstellers** in beiden Discovery-Dokumenten tragen immer den Ursprung von `PUBLIC_URL`, nie den `Host`- oder
  `X-Forwarded-Host`-Kopf der Anfrage.
- **`/mcp` ohne gültiges Token** antwortet 401 mit `WWW-Authenticate: Bearer …` samt `resource_metadata` auf den Metadatenpfad und
  dem Körper `invalid_token`, nie mit einem MCP-Körper.
- **MCP-Revisionen an `/mcp`** (#315): Der Dienst bedient 2026-07-28 (die sendet claude.ai; ohne `initialize`, jede Anfrage trägt die
  Revision in `_meta` und im Kopf `MCP-Protocol-Version`) und weiter 2025-03-26, 2025-06-18 und 2025-11-25 mit `initialize`.
  Widersprüchliche, unvollständige oder unbekannte Angaben zu 2026-07-28 und neuer ergeben 400 mit `-32020`, `-32602` oder `-32022`.
  Einzelheiten: `docs/specs/services/claude-dienst-bibliotheken.md`.
- **Verbindung trennen** (`POST /auth/delete`) löscht auch alles, was der Aussteller vom Konto hält; jedes Claude-Token des Kontos
  ist danach ungültig.
- **Recht:** genau eines, `restock`. Was Claude damit darf und was nicht, steht in „Werkzeuge für Claude“; die Zustimmungsseite
  verspricht nicht mehr als diese Liste.
- Ohne die Schlüssel des Ausstellers (`OAUTH_COOKIE_KEYS`, `OAUTH_SIGNING_JWK`, beide oder keiner) antworten seine Wege 503 und
  `/mcp` lehnt jedes Token ab.

## Weckruf (D7, Issue #287)

Der Weckruf beschleunigt das Abholen, er ersetzt es nie: Die App holt Aufträge immer auch beim Öffnen ab. Ob und wann iOS
die App nach einer stillen Mitteilung wirklich weckt, entscheidet das System (Stromsparmodus, vom Nutzer beendete App);
der Dienst sagt nichts zu.

**Gerät anmelden:** `POST /app/device` mit Sitzung (`Authorization: Bearer …`), Kopf `X-Device` (UUID der Installation,
beliebige Schreibung, gespeichert klein) und JSON-Körper `{"environment": "sandbox" | "production", "token": "<hex>"}`;
`token` ist das APNs-Gerätetoken als Hex, gerade Länge, 64 bis 200 Zeichen. Keine weiteren Schlüssel nötig, unbekannte
werden nicht gelesen. Prüfreihenfolge, erste Verletzung antwortet: andere Methode 405 (`allow: POST`), keine oder
ungültige Sitzung 401, gesperrtes Konto 403 (#310), `X-Device` fehlt oder keine UUID 400, Content-Type nicht `application/json` 415, Körper über
16 KiB 413, kein JSON, kein Objekt oder falsche Form 400. Erfolg 204. Jede Antwort ohne Körper und mit
`cache-control: no-store`; eine Ablehnung nennt nie die gescheiterte Prüfung und speichert nichts.

**Speichern:** eine Zeile je (Konto, Gerät); dasselbe Gerät erneut ersetzt Token und Umgebung (der Zeitpunkt des letzten
Weckrufs bleibt). Ein Token gehört genau einem Gerät: meldet es ein anderes Gerät oder Konto an, zieht es dorthin um. Über
10 Geräte je Konto weichen die ältesten, nie das gerade gemeldete. Konto löschen (`POST /auth/delete`) entfernt alle
Geräte des Kontos. Ein täglicher Aufräumlauf entfernt Zeilen ohne gültige Sitzung und lange nicht gemeldete (siehe „Gerät
entfernen“). Die App meldet ihr Token nach jeder Vergabe durch iOS neu (auch unverändert, das ist harmlos).

**Senden:** Legt der Dienst einen Auftrag an (D6), weckt er jedes Gerät des Kontos mit einer stillen Mitteilung: Nutzlast
`{"aps": {"content-available": 1}, "restock": {"v": 1}}`, `apns-push-type: background`, `apns-priority: 5`, Thema = Bundle-ID
der App. Je Gerät höchstens eine Mitteilung in 15 Minuten (Grenze in der Datenbank, sie übersteht einen Neustart des
Dienstes); ein Weckruf innerhalb des Fensters plant genau einen späteren zum Fensterende (nur im Speicher). Antwortet Apple
`410 Unregistered`, `400 BadDeviceToken` oder `400 DeviceTokenNotForTopic`, löscht der Dienst genau diese Zeile; jede
andere Antwort lässt sie stehen. Die App wertet den Schlüssel `restock` nur als Anstoß zum Abholen, nie als Inhalt.

**Ohne APNs-Einstellungen** (`APNS_TEAM_ID`, `APNS_KEY_ID`, `APNS_PRIVATE_KEY`, `APNS_TOPIC`: alle oder keine) speichert der
Dienst Geräte weiter, sendet aber nichts; die App merkt davon nichts außer späterem Abholen.

**Gerät entfernen** (A8, Issue #295; Aufräumlauf #389): einen eigenen Weg dafür gibt es nicht. Die App sendet beim Abmelden
(`POST /auth/logout`) den Kopf `X-Device`; der Dienst löscht damit die Zeile dieses Geräts (siehe „Anmeldung von Claude“).
Meldet sich die App offline ab, bleibt die Zeile bis zum nächsten Anmelden desselben Geräts (es ersetzt sie), bis Apple das
Token als ungültig meldet (410, der Dienst entfernt sie) oder bis zum Aufräumlauf. Der läuft nach jedem Start des Dienstes und
danach täglich und löscht eine Zeile, wenn ihr Konto keine gültige Sitzung mehr hat (90 Tage ungenutzt oder keine) und die
letzte Meldung des Geräts über eine Stunde her ist, oder wenn sich das Gerät seit 90 Tagen nicht gemeldet hat, auch bei sonst
aktivem Konto. Meldet es sich wieder über `POST /app/device`, steht es wieder da. Ein Weckruf an eine abgemeldete App holt
nichts ab (kein Konto, keine Sitzung).

### Verhalten der App beim Weckruf

Festgelegt in `docs/specs/services/claude-geraet-weckruf.md` (A8, Issue #295):

- **Anmelden meldet das Token:** Bei jedem Übergang nach „angemeldet“ fordert die App ein Gerätetoken bei iOS an und meldet
  es über `POST /app/device` (Kleinbuchstaben-Hex), einmal je Paar (Token, Umgebung) und Sitzung (nach Abmelden und erneutem Anmelden also wieder); ein Fehlschlag wird beim
  nächsten Anlass wiederholt. Das Token wird nie bei iOS abgemeldet (das schaltete auch die CloudKit-Mitteilungen geteilter
  Läden ab).
- **Schlüssel `restock` ist nur Anstoß:** Allein sein Vorhandensein macht eine Mitteilung zum Weckruf; sein Inhalt wird nie
  gelesen. Die App sendet dann die Abschrift und holt Aufträge ab wie beim Öffnen. Jede andere Mitteilung (auch CloudKit)
  läuft den bisherigen Weg.
- **Frist 20 s:** Endet das Abholen nicht in 20 Sekunden, meldet die App iOS das Ende trotzdem; das Abholen läuft weiter.
- **Nie ein Fehlerergebnis an iOS:** nur „neue Daten“ oder „keine Daten“, damit iOS spätere Weckrufe nicht drosselt.
- **Umgebungsmarke `RSApsEnvironment`** in der Info.plist: nur der Text `production` ist `production`, alles andere
  (auch fehlend) `sandbox`. Debug-Builds tragen `sandbox`, Release-Builds `production`.

## Was dieser Vertrag nicht regelt

Die HTTP-Wege zwischen App und Dienst stehen oben: `/app/transcript` unter „Annahme der Abschrift durch den Dienst“,
`/app/orders/claim` und `/app/orders/result` unter „Abholen und Ergebnis“, `/app/device` unter „Weckruf“. Nicht geregelt sind
das Löschen alter Aufträge und eine Obergrenze offener Aufträge je Konto (Öffnung für alle, F1). Anmeldung (D2, D4) und Betrieb (B1, B2) haben eigene Specs; die Wege der Anmeldung von Claude stehen oben nur als
Übersicht.
