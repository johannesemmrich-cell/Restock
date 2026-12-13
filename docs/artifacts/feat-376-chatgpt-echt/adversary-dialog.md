# Adversary Dialog — feat-376-chatgpt-echt
Spec: docs/specs/services/chatgpt-lauf-pruefen.md
Datum: 2026-12-13 07:04

## Checkliste
- [x] **AC-1 Skript vorhanden und nur lesend:** `scripts/check-chatgpt-lauf.sh` besteht, ist ausführbar, beginnt mit `#!/usr/bin/env bash` und `set -euo pipefail`, und seine Abfragen sind ausschließlich `SELECT`; der Strukturtest weist jedes Schreibwort (Einfügen, Ändern, Löschen, Verwerfen, Umbauen, Leeren, Kopieren aus Datei) ab.
- [x] **AC-2 Keine Geheimnisse:** Das Skript verweist nie auf `server.env`, `secrets.env` oder eine andere Geheimnisdatei und gibt nie ganzen `payload`, `access_token`, `sub`, `account_id` oder Kennungen von Aufträgen aus; der Strukturtest belegt das textuell, der Nulllinien-Lauf belegt es an der echten Ausgabe.
- [x] **AC-3 Zugang und Parameter:** Das Skript nutzt `ssh rennwienix` für Docker, Datenbank und nginx-Protokoll; `SEIT` (UTC, ISO) ist Pflicht, `TESTNAME` hat den Standard „ChatGPT-Test 376“ und wird vor Gebrauch in SQL auf erlaubte Zeichen geprüft; ein Fehlaufruf endet mit Exit 2.
- [x] **AC-4 Sechs Schritte mit Zeit:** Die Ausgabe nennt für Dienststand, Angemeldet, Zugriffsprotokoll, Gelesen, Eingetragen und In-der-App-angekommen je „ja“ oder „nein“ mit Zeit (soweit vorhanden); Schritt 2 zeigt nur Modell, Anzahl, erste und letzte Zeit, Schritt 3 nur Zeit, Methode, Pfad ohne Query und Status, Schritt 5 nur die vier Zeitangaben und `outcome`.
- [x] **AC-5 Ausgang und Fehlerart:** Exit 0 nur, wenn alle sechs Schritte „ja“ sind; sonst Exit 1 mit „Erster fehlender Schritt: N“; Fehler von SSH, Docker oder Datenbank enden mit Exit 3 und „FEHLER (nicht nein)“ und werden nie als „nein“ gezählt.
- [x] **AC-6 Hinweise auf bekannte Risiken:** Zeigt das Zugriffsprotokoll 400 an `/oauth/auth`, 404 an einem Registrierungsweg oder 400 an `/oauth/token`, nennt die Ausgabe den Verdacht (nicht zugelassene Anmeldeart beziehungsweise Client-Authentisierung); der Hinweis „Werkzeugname wird nicht protokolliert“ steht bei Schritt 4.
- [x] **AC-7 CI-Eintrag:** `scripts/test_check_chatgpt_lauf.py` steht im Schritt „Strukturtests (Python)“ von `.github/workflows/ci.yml`, und der Test selbst prüft diesen Eintrag; der Test ist grün.
- [x] **AC-8 Nulllinien-Lauf:** Ein Lauf gegen den echten Server mit SEIT gleich jetzt belegt Schritt 1 „ja“, die Schritte 2 bis 6 „nein“, Exit 1 und „Erster fehlender Schritt: 2“; das Ergebnis (ohne Geheimnisse) steht im Bericht des Workflows.
- [x] **AC-9 Anleitung im Issue:** Der Kommentar in Issue #376 trägt den Wortlaut aus dieser Spec (acht Schritte, Befund bei fehlendem Knopf „Add custom MCP server“, Hinweis zum Löschen des Testartikels) in Alltagssprache, ohne Fachwörter wie CIMD.
- [x] **AC-10 Keine Dienst- und App-Änderung:** Das Diff berührt weder `server/`, `SmartCart/` noch `Restock.xcodeproj`; nur Skript, Test, CI-Datei und Spec (mit Kontextdatei) ändern sich.
- [x] **AC-11 Protokoll nach dem Lauf:** Nach Hennings Lauf steht ein Protokoll mit den Ergebnissen der sechs Schritte (oder der nachgewiesenen Einschränkung, z. B. fehlender Knopf) als Kommentar in #376; Issue #376 bleibt wegen Kimi offen.

## Dialog

### Runde 1
**Adversary:** Strukturtest `python3 scripts/test_check_chatgpt_lauf.py`: 14 Tests OK. Gesamtlauf `qa_gate.py --run`: 1210 Tests, 0 Fehler, 4 uebersprungen (Suite-Gesamtlauf, nicht Teil des Skripts). Fehlaufrufe ohne Netz: kein SEIT, SEIT ohne Zeit, TESTNAME mit `'`, `;`, `$(id)`, Zeilenumbruch: jeweils Exit 2. Mit gefaelschtem ssh (Wegwerfordner im Scratchpad): voller Erfolgslauf Exit 0; ssh-Ausfall bei docker inspect: "FEHLER (nicht nein)", Exit 3; ssh-Ausfall beim Zugriffsprotokoll: Exit 3 (nicht Exit 1). Zugriffsprotokoll mit 400 /oauth/auth, 404 /oauth/register, 400 /oauth/token, POST /mcp 200: beide Hinweise erscheinen; Query-Strings (`SECRET`) kommen nicht in Ausgabe und nicht in die Aufrufe; Zeile vor SEIT ausgeschlossen; Fremdpfad /other ausgeschlossen; leeres Protokoll: keine stderr-Meldung, Schritt 3 "nein", Exit 1. Alle SQL-Texte sind SELECT; `payload` nur als `payload->>'clientId'` in der Bedingung (Skript Zeile 69). Hinweis: Mein Aufruf mit leerem TESTNAME (`""`) fiel auf den Standardnamen zurueck (`${2:-...}`), lief also als echter lesender Aufruf gegen den Server; ohne Schaden, aber kein Exit 2.
**Implementierer:** (nicht beteiligt; Kontextisolation)

### Runde 2
**Adversary:** Gezielte Suche nach Bruchstellen. (a) Zeitvergleich in Schritt 3: `zeit` wird aus der Protokollzeit gebaut und ohne Umrechnung mit SEIT verglichen; bei nginx-Versatz ungleich +0000 wuerde falsch gefiltert (F001, LOW; Nulllinie zeigte kein Problem, Skript kennzeichnet den Versatz in der Ausgabe). (b) Nur `access.log`, nicht rotierte Dateien; bei Rotation mitten im Lauf fehlen Zeilen (F002, LOW, in Known Limitations nicht genannt). (c) Schritt 6 haengt an einem Auftrag mit outcome done; ohne den bleibt er "nein", spec-konform. (d) Geheimnisse: Skript enthaelt weder server-Umgebungsdatei noch access_token, account_id; Ausgabe zeigt nur Image-Tag, Zeiten, Zaehler, Pfade. (e) Nulllinie `nulllinien.txt`: Schritt 1 ja, 2 bis 6 nein, Exit 1, "Erster fehlender Schritt: 2". Wiederholung gegen den Server (versehentlich ueber meinen Leer-TESTNAME-Aufruf, lesend) ergab dasselbe Ergebnis. (f) Issue #376 letzter Kommentar: acht Schritte, Befund bei fehlendem Knopf, Loeschhinweis, kein "CIMD" (grep 0 Treffer); der Nulllinien-Satz steht als eigener Kommentar. (g) AC-10: `git diff --stat 82438df..HEAD` ohne server/, SmartCart/, Restock.xcodeproj. (h) AC-11 ist in der Spec als nachgelagert ("Nach Hennings Lauf", Definition of Done) vorgesehen, kein Bruch.
**Implementierer:** (nicht beteiligt)

### Befunde
- {id: F001, severity: LOW, category: edge_case, description: "Schritt 3 vergleicht lokale nginx-Zeit mit SEIT (UTC) ohne Umrechnung, wenn Versatz nicht +0000", evidence: "scripts/check-chatgpt-lauf.sh:98 und :105 (Code reference: scripts/check-chatgpt-lauf.sh:98)", remediation: "Versatz in UTC umrechnen oder Annahme +0000 in Known Limitations nennen"}
- {id: F002, severity: LOW, category: edge_case, description: "Nur /var/log/nginx/access.log wird gelesen, rotierte Dateien nicht", evidence: "scripts/check-chatgpt-lauf.sh:21 (Code reference: scripts/check-chatgpt-lauf.sh:21)", remediation: "in Known Limitations vermerken oder access.log.1 mitlesen"}
- {id: F003, severity: LOW, category: edge_case, description: "Leerer TESTNAME wird still durch den Standard ersetzt statt Exit 2", evidence: "scripts/check-chatgpt-lauf.sh:15 (Code reference: scripts/check-chatgpt-lauf.sh:15)", remediation: "optional; unkritisch, da lesend"}

### Bestaetigungen
- AC-1 CONFIRMED: Code reference: scripts/test_check_chatgpt_lauf.py:1 (14 Tests gruen, Schreibwort-Pruefung); Skript Kopf scripts/check-chatgpt-lauf.sh:1 und :11.
- AC-2 CONFIRMED: Code reference: scripts/check-chatgpt-lauf.sh:69, Ausgabe frei von Verbotenem (Fake- und Echtlauf).
- AC-3 CONFIRMED: Code reference: scripts/check-chatgpt-lauf.sh:18 (Exit 2 fuer alle Fehlaufrufe).
- AC-4 CONFIRMED: Code reference: scripts/check-chatgpt-lauf.sh:55 (sechs Schritte mit Zeit).
- AC-5 CONFIRMED: Code reference: scripts/check-chatgpt-lauf.sh:34 (Exit 3, nie "nein").
- AC-6 CONFIRMED: Code reference: scripts/check-chatgpt-lauf.sh:113 (beide Hinweise, Werkzeughinweis Schritt 4).
- AC-7 CONFIRMED: Code reference: .github/workflows/ci.yml:121.
- AC-8 CONFIRMED: Code reference: docs/artifacts/feat-376-chatgpt-echt/nulllinie.txt:9.
- AC-9 CONFIRMED: Issue #376 letzter Kommentar; Code reference: docs/specs/services/chatgpt-lauf-pruefen.md:150 (Wortlaut).
- AC-10 CONFIRMED: Code reference: docs/specs/services/chatgpt-lauf-pruefen.md:215 (Diff-Stat ohne server/, SmartCart/, Restock.xcodeproj).
- AC-11 AMBIGUOUS-but-planned: nachgelagert nach Hennings Lauf, laut Spec (Definition of Done) offener Punkt, kein Bruch.

### Code-Zitate
Code reference: scripts/check-chatgpt-lauf.sh:98
Code reference: scripts/test_check_chatgpt_lauf.py:1
Code reference: .github/workflows/ci.yml:121

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`)

## Verdict

VERDICT: VERIFIED

Tests: 1210 bestanden, 0 fehlgeschlagen, 4 uebersprungen; Strukturtest 14/14. Nur LOW-Befunde F001 bis F003. AC-1 bis AC-10 bewiesen, AC-11 nachgelagert laut Spec.

## Geprüfte Dateien

- sha256:2a547bc4b2d18fc20d7b8beb3b096defe878ded9a53f8ddc7fbd719519e9be65  .github/workflows/ci.yml
- sha256:6c33fbf3cb34da5b6d39de3d2286c84ce26fbc489fe63f4487b77216be86893f  scripts/check-chatgpt-lauf.sh
- sha256:e8027ae7d09a5ab71102fca3ae6f81cbc117711c5e6ee6d0f122da207d36f43e  scripts/test_check_chatgpt_lauf.py

## Prüfbasis

- base: 82438dfaf3013f3b43fd4eb27f00a48170b41806
- blob:802ee7b0489ac2dbcb3d2c93dcba98f3c7f74258  .github/workflows/ci.yml
- blob:ad0e2459f3c9c9fb64613bbd5cc251d09cb9978d  scripts/check-chatgpt-lauf.sh
- blob:aaed0849ad84cf20199ccef7badceb12c7123448  scripts/test_check_chatgpt_lauf.py
- fp:0c2cd4497a3acf4e98dd53edc3f695b375ef350dc5b8fe29ceae944bd04b5bd6  .github/workflows/ci.yml
- fp:c82036d0887a0b16f6cce9e8566c8b9627c42be0ebb5f6d939b69da5651b8419  scripts/check-chatgpt-lauf.sh
- fp:9d4aa38044a56c28edbc9fcc5bf0ce9c4e9d542466fb885561b574cb4d06e13d  scripts/test_check_chatgpt_lauf.py

## Geprüfte Dateien

- sha256:2a547bc4b2d18fc20d7b8beb3b096defe878ded9a53f8ddc7fbd719519e9be65  .github/workflows/ci.yml
- sha256:6c33fbf3cb34da5b6d39de3d2286c84ce26fbc489fe63f4487b77216be86893f  scripts/check-chatgpt-lauf.sh
- sha256:e8027ae7d09a5ab71102fca3ae6f81cbc117711c5e6ee6d0f122da207d36f43e  scripts/test_check_chatgpt_lauf.py

## Prüfbasis

- base: 82438dfaf3013f3b43fd4eb27f00a48170b41806
- blob:802ee7b0489ac2dbcb3d2c93dcba98f3c7f74258  .github/workflows/ci.yml
- blob:ad0e2459f3c9c9fb64613bbd5cc251d09cb9978d  scripts/check-chatgpt-lauf.sh
- blob:aaed0849ad84cf20199ccef7badceb12c7123448  scripts/test_check_chatgpt_lauf.py
- fp:0c2cd4497a3acf4e98dd53edc3f695b375ef350dc5b8fe29ceae944bd04b5bd6  .github/workflows/ci.yml
- fp:c82036d0887a0b16f6cce9e8566c8b9627c42be0ebb5f6d939b69da5651b8419  scripts/check-chatgpt-lauf.sh
- fp:9d4aa38044a56c28edbc9fcc5bf0ce9c4e9d542466fb885561b574cb4d06e13d  scripts/test_check_chatgpt_lauf.py

## Geprüfte Dateien

- sha256:2a547bc4b2d18fc20d7b8beb3b096defe878ded9a53f8ddc7fbd719519e9be65  .github/workflows/ci.yml
- sha256:6c33fbf3cb34da5b6d39de3d2286c84ce26fbc489fe63f4487b77216be86893f  scripts/check-chatgpt-lauf.sh
- sha256:e8027ae7d09a5ab71102fca3ae6f81cbc117711c5e6ee6d0f122da207d36f43e  scripts/test_check_chatgpt_lauf.py

## Prüfbasis

- base: 82438dfaf3013f3b43fd4eb27f00a48170b41806
- blob:802ee7b0489ac2dbcb3d2c93dcba98f3c7f74258  .github/workflows/ci.yml
- blob:ad0e2459f3c9c9fb64613bbd5cc251d09cb9978d  scripts/check-chatgpt-lauf.sh
- blob:aaed0849ad84cf20199ccef7badceb12c7123448  scripts/test_check_chatgpt_lauf.py
- fp:0c2cd4497a3acf4e98dd53edc3f695b375ef350dc5b8fe29ceae944bd04b5bd6  .github/workflows/ci.yml
- fp:c82036d0887a0b16f6cce9e8566c8b9627c42be0ebb5f6d939b69da5651b8419  scripts/check-chatgpt-lauf.sh
- fp:9d4aa38044a56c28edbc9fcc5bf0ce9c4e9d542466fb885561b574cb4d06e13d  scripts/test_check_chatgpt_lauf.py
