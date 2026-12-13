---
entity_id: chatgpt-lauf-pruefen
type: feature
created: 2026-12-13
updated: 2026-12-13
status: draft
workflow: feat-376-chatgpt-echt
tags: [feature, skript, chatgpt, mcp, pruefung, claude-verbindung]
---

# Prüfskript und Anleitung für den ersten echten ChatGPT-Lauf (Issue #376, Epic #359 S3)

## Approval

- [ ] Approved

Offenlegung für die Freigabe:

1. **Kein App-Code, keine Dienständerung.** Geliefert werden ein nur lesendes Prüfskript, sein Strukturtest, ein Eintrag in der
   CI-Liste und ein Kommentar im Issue #376. In der App ändert sich nichts Sichtbares.
2. **Das Skript liest nur.** Es greift per `ssh rennwienix` auf den Server zu, fragt die Datenbank ausschließlich mit `SELECT`
   und liest das gemeinsame nginx-Zugriffsprotokoll. Es liest nie `server.env` und gibt nie Token, Kontokennungen oder ganze
   Datensätze aus.
3. **Den echten Lauf macht Henning selbst** in ChatGPT im Web. Der Artikel „ChatGPT-Test 376“ landet dabei in seiner echten
   Liste; er löscht ihn danach selbst (steht in der Anleitung).
4. **Der Befund kann auch „geht nicht“ lauten** (Abo ohne eigene MCP-Server, andere Anmeldeart von ChatGPT). Das gilt als
   Ergebnis des Protokolls, nicht als Fehler dieses Workflows.
5. **Issue #376 bleibt offen**, solange Kimi zurückgestellt ist; dieser Workflow liefert das ChatGPT-Protokoll.

## Purpose

Der Dienst lässt ChatGPT seit dem Stand 82438df zu (CIMD-Client `https://chatgpt.com/oauth/client.json`), belegt ist aber nur
die Anmeldeseite, kein echter Lauf. Diese Änderung macht den Lauf prüfbar: Henning verbindet ChatGPT, liest, trägt einen
Testartikel ein, und ein wiederholbares Skript belegt danach am Dienst je Schritt „ja“ oder „nein“ mit Zeit, oder zeigt die
Stelle, an der es hing.

## Source

- Issue #376 (Epic #359, S3: „Jede zugelassene KI end-to-end verbinden, lesen, eintragen“); AC des Issues: je KI ein Protokoll
  (verbunden, gelesen, eingetragen) oder die nachgewiesene Einschränkung.
- Kontext und freigegebene Analyse (Variante A): `docs/context/feat-376-chatgpt-echt.md`.
- Vertrag `docs/vertrag/claude-verbindung.md`; ADR `docs/adr/0001-claude-verbindung.md` (nur CIMD, kein DCR).
- Schemata: `server/migrations/005_oauth.sql` (`oauth_records`), `006_orders.sql` (`orders`), `003_transcripts.sql` (`transcripts`).
- Formvorbilder: `scripts/run-claude-limits-live.sh` (Skript), `scripts/test_keine_schluessel_im_repo.py` (Strukturtest).
- Neue Dateien: `scripts/check-chatgpt-lauf.sh` (Identifier: ganzes Skript), `scripts/test_check_chatgpt_lauf.py`.

## Dependencies

| Abhängigkeit | Art | Wofür |
|---|---|---|
| Dienst-Stand 82438df auf dem Server (henemm-infra#664, Restock#381) | Vorgänger, ausgerollt 2026-12-13 | ChatGPT-Client zugelassen; Skript prüft, dass er läuft |
| ADR-0001, Vertrag `claude-verbindung.md` | Entscheidung, Vertrag | nur CIMD, kein DCR; Ablauf von Anmeldung, Aufträgen, Ergebnis |
| `ssh rennwienix` (Schlüsselanmeldung des Nutzers `hem`, Gruppe `adm`) | Zugang | Docker, Datenbank, nginx-Protokoll |
| Container `restock-server`, `restock-db` (postgres 18) | Dienst | `docker exec restock-db psql -U restock -d restock -Atc …` |
| `/var/log/nginx/access.log` | Datei auf dem Server | Zugriffe von ChatGPT (gemeinsames Protokoll ohne Host-Feld) |
| `.github/workflows/ci.yml`, Schritt „Strukturtests (Python)“ | CI | führt den neuen Strukturtest aus |
| Henning mit ChatGPT im Web | Mensch | macht den Lauf (nicht Teil der automatischen Tests) |

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine neue; ADR-0001 bleibt maßgeblich.
- **Rationale:** Es wird nichts am Dienst und nichts an der Anmeldeart geändert. Wählt ChatGPT statt CIMD die Variante mit
  `callback_id` oder DCR, ist das eine Frage an den PO (wie bei Kimi) und kein Teil dieses Workflows.

Alternativen:

| Variante | Entscheidung | Grund |
|---|---|---|
| **A: Prüfskript + Anleitung** | gewählt | wiederholbar für die nächste KI; Nachweis vom Werkzeug statt von Hand |
| B: Abfragen einmal von Hand nach Hennings Lauf | verworfen | weniger Aufwand, aber nicht wiederholbar, Nachweis handgesetzt |
| C: Werkzeugaufrufe im Dienst protokollieren (Werkzeug, Client) | nicht jetzt | ändert Dienstcode und Datenschutztext; eigenes Issue, falls Zugriffsprotokoll plus Bericht nicht reichen |

## Scope

### Affected Files

| Datei | Änderung | Beschreibung |
|---|---|---|
| `scripts/check-chatgpt-lauf.sh` | CREATE | nur lesendes Prüfskript über `ssh rennwienix`, sechs Schritte |
| `scripts/test_check_chatgpt_lauf.py` | CREATE | Strukturtest des Skripts (nur lesend, keine Geheimnisse) |
| `.github/workflows/ci.yml` | MODIFY | Test in die Liste „Strukturtests (Python)“ |
| Issue #376 | Kommentar | Anleitung für Henning (Wortlaut unten), nach dem Lauf das Protokoll |

Nicht dazu: Dienstcode, App-Code, Protokollierung von Werkzeugaufrufen (Variante C), DCR, Kimi, Gerätetests.

### Estimated Changes

- Dateien: 3 im Repo plus ein Issue-Kommentar; App-Code 0 Zeilen.
- LoC: Skript etwa 80 bis 110, Test etwa 60, CI +1.

## Implementation Details

### Aufruf und Parameter

`scripts/check-chatgpt-lauf.sh [SEIT] [TESTNAME]`

- `SEIT`: Zeitpunkt in UTC, ISO 8601 (z. B. `2026-12-13T07:00:00Z`). Ohne Angabe bricht das Skript mit Hinweis ab (Exit 2),
  damit Altzeilen nicht als Beleg gelten.
- `TESTNAME`: Standard `ChatGPT-Test 376`. Der Name wird vor der Verwendung in SQL geprüft (nur Buchstaben, Ziffern, Leerzeichen,
  Bindestrich, Punkt; sonst Exit 2) und nie ungeprüft in eine Anweisung gesetzt.
- Die Datenbank wird mit `ssh rennwienix docker exec restock-db psql -U restock -d restock -Atc "<SELECT>"` gefragt; die
  Nutzdaten laufen nie über eine Datei auf dem Server.

### Die sechs Schritte (je „ja“ oder „nein“ mit Zeit)

1. **Dienststand:** Image-Tag des laufenden Containers `restock-server` (`docker inspect`) und `/health` (Statuscode, `migrated`).
   „ja“, wenn der Container läuft und `/health` 200 liefert. In der Nulllinie dürfen weitere Stände als 82438df folgen; der Tag
   wird nur ausgegeben, nicht gegen eine feste Zahl verglichen.
2. **Angemeldet:** `oauth_records` je `model` mit `payload->>'clientId' = 'https://chatgpt.com/oauth/client.json'` und
   `created_at >= SEIT`; ausgegeben werden nur Modell, Anzahl, erste und letzte Zeit. „ja“, wenn mindestens ein Eintrag besteht.
3. **Zugriffsprotokoll:** `/var/log/nginx/access.log` ab SEIT; Zeilen mit Kennung `ChatGPT` oder `OpenAI` (ohne Beachtung der
   Groß- und Kleinschreibung) auf `/.well-known/oauth-*`, `/oauth/*` und `/mcp`. Ausgegeben werden nur Zeit, Methode, Pfad ohne
   Query und Status. „ja“, wenn mindestens eine Zeile besteht. Zeigt es 400 an `/oauth/auth` oder 404 an einem Registrierungsweg,
   steht der Hinweis „ChatGPT nutzt eine nicht zugelassene Anmeldeart (callback_id oder DCR)“; 400 an `/oauth/token` mit dem
   Hinweis „Client-Authentisierung (private_key_jwt?)“.
4. **Gelesen:** mindestens ein `POST /mcp` mit Status 200 durch ChatGPT im Zugriffsprotokoll. Der Dienst protokolliert den
   Werkzeugnamen nicht; die Ausgabe sagt das ausdrücklich, und Hennings Bericht („ChatGPT zeigt die Liste“) ergänzt den Beleg.
5. **Eingetragen:** `orders` mit `kind = 'add_items'`, `doc::text ILIKE '%TESTNAME%'` und `created_at >= SEIT`; ausgegeben werden
   `created_at`, `claimed_at`, `reported_at` und `result->>'outcome'` je Auftrag (nie `doc`, nie die Kennung des Kontos). „ja“,
   wenn ein Auftrag besteht und `outcome` gleich `done` ist; besteht er ohne Ergebnis, steht „liegt bereit, App hat ihn noch
   nicht abgeholt“ beziehungsweise „abgeholt, ohne Ergebnis“.
6. **In der App angekommen:** `transcripts.generated_at` liegt nach `reported_at` des Auftrags aus Schritt 5, und die Abschrift
   enthält den Testnamen (`doc::text ILIKE`); ausgegeben wird nur ja oder nein mit der Zeit `generated_at`.

Ein Schritt, dessen Vorgänger „nein“ ist, wird trotzdem gefragt und ausgegeben (das Protokoll soll die ganze Lage zeigen).

### Ausgang und Fehlerunterscheidung

- Exit 0, wenn alle sechs Schritte „ja“ sind.
- Exit 1 sonst, mit der Zeile „Erster fehlender Schritt: N (Name)“.
- Exit 2 bei falschem Aufruf (kein SEIT, ungültiger Name); Exit 3 bei Fehlern von SSH, Docker oder Datenbank, mit der Zeile
  „FEHLER (nicht nein): …“. Ein Fehler wird nie als „nein“ gezählt. Der Fehlertext enthält nur die Art des Fehlers, nie
  Ausgaben der Datenbank mit Nutzdaten.
- Zeiten in der Ausgabe in UTC.

### Was nie ausgegeben oder gelesen wird

Token, `sub`, `account_id`, ganzer `payload`, ganzes `doc`, Kennungen von Aufträgen, Inhalt von `server.env` oder anderen
Geheimnisdateien. `server.env` wird nie gelesen, auch nicht zum Vergleich. Abfragen sind ausschließlich `SELECT`
(kein `INSERT`, `UPDATE`, `DELETE`, `DROP`, `ALTER`, `TRUNCATE`, `COPY … FROM`).

### Strukturtest `scripts/test_check_chatgpt_lauf.py`

Python `unittest` wie `test_keine_schluessel_im_repo.py`; liest das Skript als Text, führt es nicht aus. Prüft: Datei vorhanden
und ausführbar; Kopf `#!/usr/bin/env bash` und `set -euo pipefail`; Verbotsliste der Schreib-Wörter (ohne Beachtung der Schreibweise,
nur in SQL-Texten); keine Verweise auf `server.env`, `secrets.env`, `.env`; keine Ausgabe von `payload` als Ganzes, `access_token`,
`sub`, `account_id` (jedes `payload` nur als `payload->>'clientId'` in der Bedingung); `ssh rennwienix` kommt vor; der
Testname ist Parameter mit Standard `ChatGPT-Test 376`; der Eintrag im CI-Schritt „Strukturtests (Python)“ steht.
Die Verbotswörter werden im Test aus Teilen zusammengesetzt, damit die Testdatei selbst nicht trifft.

### Anleitung für Henning (Wortlaut für den Kommentar in #376)

> **ChatGPT einmal echt mit Restock verbinden (Anleitung für Henning)**
>
> Das machst du am Computer im Browser (in der ChatGPT-App auf dem Handy geht es nicht). Es dauert etwa zehn Minuten.
>
> 1. Öffne ChatGPT im Web und gehe auf chatgpt.com/plugins.
> 2. Tippe auf das Plus und wähle „Add custom MCP server“.
> 3. Name: „Restock“. Adresse: `https://restock.henemm.com/mcp`. Anmeldung: OAuth, ohne feste Zugangsdaten (nichts eintragen).
> 4. Wenn ChatGPT dich zur Anmeldung schickt: „Mit Apple anmelden“ und der Verbindung zustimmen.
> 5. Schreibe in ChatGPT: „Zeig mir meine Restock-Liste.“ ChatGPT sollte deine Läden und Artikel nennen.
> 6. Schreibe: „Trag bei [einem Laden deiner Wahl] den Artikel ‚ChatGPT-Test 376‘ ein.“ ChatGPT fragt vorher nach; bestätige.
> 7. Öffne Restock danach auf deinem iPhone selbst. Erst dann übernimmt die App den Eintrag.
> 8. Lösche den Artikel „ChatGPT-Test 376“ danach selbst in Restock.
>
> Fehlt der Knopf „Add custom MCP server“ oder lässt ChatGPT die Verbindung nicht zu, ist das schon das Ergebnis: Offiziell gilt
> die Funktion nur für Business, Enterprise und Edu. Versuch es einfach; ein „geht bei meinem Abo nicht“ ist ein gültiger Befund.
> Schreib mir dann kurz, was du gesehen hast (Wortlaut der Meldung), und sag Bescheid, sobald du fertig bist oder es nicht ging.
> Ich lasse danach ein Prüfskript laufen und schreibe das Protokoll hierher.

(Der Platzhalter in Schritt 6 ist Teil des Wortlauts an Henning: er wählt den Laden selbst.)

### Ablauf der Umsetzung

1. Spec freigeben. 2. Strukturtest schreiben, rot (Skript fehlt). 3. Skript schreiben, Test grün. 4. CI-Liste ergänzen.
5. Nulllinien-Lauf gegen den Server mit SEIT gleich jetzt: Schritte 2 bis 6 „nein“, Schritt 1 „ja“, Exit 1 mit „Erster fehlender
   Schritt: 2“; Ausgabe prüfen, dass keine verbotene Angabe darin steht. 6. Anleitung als Kommentar in #376 setzen.
7. Nach Hennings Lauf: Skript mit SEIT gleich Beginn seines Laufs fahren, Protokoll als Kommentar in #376.

## Test Plan

### Automated Tests (TDD RED)

- [ ] Test 1: GIVEN das Skript fehlt WHEN `scripts/test_check_chatgpt_lauf.py` läuft THEN schlägt die Prüfung auf Vorhandensein
  und Ausführbarkeit fehl (rot), und nach dem Anlegen des Skripts besteht sie.
- [ ] Test 2: GIVEN der Text des Skripts WHEN auf Schreib-SQL (Einfügen, Ändern, Löschen, Verwerfen, Umbauen, Leeren, Kopieren
  aus Datei) geprüft wird THEN gibt es keinen Treffer.
- [ ] Test 3: GIVEN der Text des Skripts WHEN auf Geheimnisdateien und verbotene Ausgaben geprüft wird THEN gibt es weder einen
  Verweis auf `server.env` oder `secrets.env` noch eine Ausgabe von ganzem `payload`, `access_token`, `sub` oder `account_id`.
- [ ] Test 4: GIVEN der Text des Skripts WHEN der Zugang geprüft wird THEN steht `ssh rennwienix` darin, der Testname ist
  Parameter mit Standard `ChatGPT-Test 376`, und `SEIT` ist Pflicht.
- [ ] Test 5: GIVEN `.github/workflows/ci.yml` WHEN der Schritt „Strukturtests (Python)“ gelesen wird THEN steht
  `scripts/test_check_chatgpt_lauf.py` darin.
- [ ] Test 6: GIVEN der Server vor Hennings Lauf WHEN das Skript mit SEIT gleich jetzt läuft THEN ist Schritt 1 „ja“, sind die
  Schritte 2 bis 6 „nein“, endet es mit Exit 1 und nennt Schritt 2 als ersten fehlenden (Nulllinien-Lauf, von Hand protokolliert).
- [ ] Test 7: GIVEN SSH ist nicht erreichbar WHEN das Skript läuft THEN endet es mit Exit 3 und „FEHLER (nicht nein)“,
  nicht mit Exit 1 (Fehlerfall, von Hand mit ungültigem Host geprüft).

## Acceptance Criteria

- **AC-1 Skript vorhanden und nur lesend:** `scripts/check-chatgpt-lauf.sh` besteht, ist ausführbar, beginnt mit
  `#!/usr/bin/env bash` und `set -euo pipefail`, und seine Abfragen sind ausschließlich `SELECT`; der Strukturtest weist jedes
  Schreibwort (Einfügen, Ändern, Löschen, Verwerfen, Umbauen, Leeren, Kopieren aus Datei) ab.
- **AC-2 Keine Geheimnisse:** Das Skript verweist nie auf `server.env`, `secrets.env` oder eine andere Geheimnisdatei und gibt
  nie ganzen `payload`, `access_token`, `sub`, `account_id` oder Kennungen von Aufträgen aus; der Strukturtest belegt das
  textuell, der Nulllinien-Lauf belegt es an der echten Ausgabe.
- **AC-3 Zugang und Parameter:** Das Skript nutzt `ssh rennwienix` für Docker, Datenbank und nginx-Protokoll; `SEIT` (UTC, ISO)
  ist Pflicht, `TESTNAME` hat den Standard „ChatGPT-Test 376“ und wird vor Gebrauch in SQL auf erlaubte Zeichen geprüft;
  ein Fehlaufruf endet mit Exit 2.
- **AC-4 Sechs Schritte mit Zeit:** Die Ausgabe nennt für Dienststand, Angemeldet, Zugriffsprotokoll, Gelesen, Eingetragen und
  In-der-App-angekommen je „ja“ oder „nein“ mit Zeit (soweit vorhanden); Schritt 2 zeigt nur Modell, Anzahl, erste und letzte
  Zeit, Schritt 3 nur Zeit, Methode, Pfad ohne Query und Status, Schritt 5 nur die vier Zeitangaben und `outcome`.
- **AC-5 Ausgang und Fehlerart:** Exit 0 nur, wenn alle sechs Schritte „ja“ sind; sonst Exit 1 mit „Erster fehlender Schritt: N“;
  Fehler von SSH, Docker oder Datenbank enden mit Exit 3 und „FEHLER (nicht nein)“ und werden nie als „nein“ gezählt.
- **AC-6 Hinweise auf bekannte Risiken:** Zeigt das Zugriffsprotokoll 400 an `/oauth/auth`, 404 an einem Registrierungsweg
  oder 400 an `/oauth/token`, nennt die Ausgabe den Verdacht (nicht zugelassene Anmeldeart beziehungsweise
  Client-Authentisierung); der Hinweis „Werkzeugname wird nicht protokolliert“ steht bei Schritt 4.
- **AC-7 CI-Eintrag:** `scripts/test_check_chatgpt_lauf.py` steht im Schritt „Strukturtests (Python)“ von
  `.github/workflows/ci.yml`, und der Test selbst prüft diesen Eintrag; der Test ist grün.
- **AC-8 Nulllinien-Lauf:** Ein Lauf gegen den echten Server mit SEIT gleich jetzt belegt Schritt 1 „ja“, die Schritte 2 bis 6
  „nein“, Exit 1 und „Erster fehlender Schritt: 2“; das Ergebnis (ohne Geheimnisse) steht im Bericht des Workflows.
- **AC-9 Anleitung im Issue:** Der Kommentar in Issue #376 trägt den Wortlaut aus dieser Spec (acht Schritte, Befund bei
  fehlendem Knopf „Add custom MCP server“, Hinweis zum Löschen des Testartikels) in Alltagssprache, ohne Fachwörter wie CIMD.
- **AC-10 Keine Dienst- und App-Änderung:** Das Diff berührt weder `server/`, `SmartCart/` noch `Restock.xcodeproj`; nur
  Skript, Test, CI-Datei und Spec (mit Kontextdatei) ändern sich.
- **AC-11 Protokoll nach dem Lauf:** Nach Hennings Lauf steht ein Protokoll mit den Ergebnissen der sechs Schritte (oder der
  nachgewiesenen Einschränkung, z. B. fehlender Knopf) als Kommentar in #376; Issue #376 bleibt wegen Kimi offen.

## Definition of Done

- Strukturtest erst rot (Skript fehlt), dann grün; Python-Strukturtests der CI-Liste lokal grün.
- Nulllinien-Lauf gegen den echten Server mit Ausgabe ohne verbotene Angaben im Workflow-Bericht (AC-8).
- Anleitung als Kommentar in #376 (AC-9); Leitstand `w2A:p3` „startklar“ gemeldet.
- Änderung über PR mit grüner CI auf `main`; Spec auf `status: active`, Kurzverweis in `docs/context/projektwissen.md`.
- Nach Hennings Lauf: Protokoll in #376 (AC-11); Issue bleibt wegen Kimi offen.

## Known Limitations

- **Gelesen** ist nur indirekt belegt: der Dienst protokolliert den Werkzeugnamen nicht, es zählt `POST /mcp` mit 200 plus
  Hennings Bericht. Genauer wäre Variante C (eigenes Issue, falls nötig).
- Das nginx-Protokoll hat kein Host-Feld; deshalb Filter auf ChatGPT/OpenAI-Kennung und Restock-Pfade. Eine fremde Seite mit
  gleichen Pfaden auf demselben Rechner könnte einen Treffer erzeugen; die Altzeilen vor dem Lauf werden über SEIT ausgeschlossen.
- Welche App-Instanz den Auftrag ausführt, ist offen; Schritt 6 belegt nur, dass eine neue Abschrift mit dem Testnamen beim
  Dienst liegt.
- Der Testartikel liegt bis zum Löschen in Hennings echter Liste (in der Anleitung genannt).
- **Risiken:** ChatGPT wählt `callback_id`-Kennung oder DCR (dann 400 an `/oauth/auth` beziehungsweise kein Registrierungsweg,
  sichtbar in Schritt 3); ChatGPT erwartet `private_key_jwt` (400 am Token-Weg, sichtbar in Schritt 3); Hennings Abo erlaubt keinen
  eigenen MCP-Server (Befund, kein Fehler). Die DCR-Frage ginge an den PO, nicht in diesen Workflow.

## Changelog

- 2026-12-13: Erstfassung (Workflow `feat-376-chatgpt-echt`).
