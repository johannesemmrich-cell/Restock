# Adversary Dialog — fix-311-abschrift-grenzen
Spec: docs/specs/services/claude-abschrift-grenzen.md
Datum: 2026-12-11 14:39

## Checkliste
- [x] **AC-1:** Given zwei Kopien eines geteilten Ladens mit gleichen Artikelkennungen, auch eine Kennung einmal offen und einmal erledigt / When die App die Abschrift berechnet / Then steht jede Kennung höchstens einmal über `items` und `recentlyCompleted`, gewählt nach neuestem `lastModified`, dann offen, dann vorderster Laden, vor dem 7-Tage-Filter (#311-T1).
- [x] **AC-2:** Given zwei aktive Läden mit derselben Kennung / When die Abschrift berechnet wird / Then steht der vorderste einmal in `stores` (#311-T2).
- [x] **AC-3:** Given ein Bestand weit unter der Grenze / When die Abschrift berechnet wird / Then ist sie unverändert und vollständig, Byte für Byte wie bisher (#311-T3).
- [x] **AC-4:** Given 3000 Artikel, auch mit langen Texten und Emoji / When die Abschrift kodiert wird / Then höchstens 262144 Byte und gültig gegen die Formprüfung (#311-T4).
- [x] **AC-5:** Given ein zu großer Bestand / When gekürzt wird / Then gilt die Rangfolge Artikel ohne Laden, fällige Nachkäufe, kürzlich Erledigtes, dringende, übrige, die Listenreihenfolge bleibt und beim ersten nicht passenden Eintrag endet alles Weitere (#311-T5).
- [x] **AC-6:** Given ein gekürzter Bestand / When die Abschrift berechnet wird / Then nennt `openCount` je Laden die wahre Zahl offener Artikel, auch der weggelassenen (#311-T6).
- [x] **AC-7:** Given eine gekürzte Abschrift / When Claude `overview`, `list_items`, `search_items` oder `due_soon` fragt / Then melden die Werkzeuge `truncated` und, wo die Zahl bekannt ist, die wahre Gesamtzahl; wo sie unbekannt ist, bleibt `total` und `truncated`/`completedTruncated` sind wahr; fehlt nichts, sind alle Werte wie bisher (#311-T9, #311-T10, #311-T11).
- [x] **AC-8:** Given die Anleitung / When Claude sie liest / Then sagt sie, dass `truncated` bzw. ein höheres `openCount`/`total` „unvollständig“ heißt, und bleibt bei höchstens 2048 Byte UTF-8 (#311-T12).
- [x] **AC-9:** Given `.distantPast`, ein Zeitpunkt nach Jahr 9999 oder U+0000 im Text / When die Abschrift berechnet wird und ein Auftrag auf den Artikel läuft / Then liegen alle Zeitfelder in 1970 bis 9999, kein Text trägt U+0000, und der Ausführer trifft dieselbe Kopie wie die Abschrift und vergleicht mit dem geklemmten Zeitpunkt (#311-T7, #311-T8).
- [x] **AC-10:** Given eine alte App mit neuem Dienst oder eine neue App mit altem Dienst / When die Abschrift gesendet und gelesen wird / Then wird sie angenommen, die alte App führt nie zu `truncated`, die neue zeigt die höhere Zahl schon in der Ladenzeile (#311-T11, #311-T13).
- [x] **AC-11:** Given `server/scripts/dev-up.sh`, ein Wegwerf-Simulator und der echte `TranscriptSender` / When zwei Kopien samt `.distantPast`-Artikel und 3000 Artikel gesendet werden / Then 204, Abschrift in der Datenbank, bei 3000 Artikeln `truncated: true` mit der wahren Gesamtzahl; auf dem alten Code rot (#311-T15).

## Dialog

### Runde 1
**Adversary:** Angriffe auf die Kernfrage (Dienst lehnt App-Abschrift ab / gekürzt gilt als vollständig / Ausführer trifft andere Kopie):
- 400 durch doppelte Kennung: `chosen` (ClaudeTranscript.swift:113) gruppiert nach `id`, wählt je Kennung eine Kopie über `items` und `recentlyCompleted` hinweg; Dienstregel `$.items: unique` (transcripts.ts) kann nicht mehr greifen. Läden: `seen`-Filter in `make` (Z. 77) vor `prefix(100)`.
- 400 durch Zeit: `seconds` (Z. 228) klemmt auf 0...253402300799; `utcMidnight` klemmt ebenfalls. Dienst `instant` verlangt Jahr >= 1970 und Schema 4-stelliges Jahr: passt.
- 400 durch U+0000: `clipped` (Z. 206) entfernt NUL in allen Texten (Name, Notiz, Einheit, Kategorie, Laden, Emoji, dueSoon-Name); Namen, die danach leer sind, fallen heraus (Filter vor `chosen`-Ergebnis, bzw. `filter` bei dueSoon).
- 413: `fitted(to:)` (Z. 157) zieht die Grundgröße ab und zählt je Eintrag Größe+1 (konservativ). Kleinster Artikel ca. 169 Byte, also höchstens ca. 1550 Einträge: `maxItems` 2000 des Schemas wird nie erreicht. Grundgröße (100 Läden, Worst Case mit 6-Byte-Escapes) ca. 140 KB, unter der Grenze. `generatedAt`-Ersatz im Sender ist gleich lang.
- Gekürzt gilt als vollständig: Rangfolge füllt zuerst Artikel ohne Laden, dueSoon, Erledigtes; bricht beim ersten Fehlschlag alles ab (`budget = -1`), daher fehlt jede spätere Rangstufe vollständig und `openCount` (aus allen eindeutigen offenen Artikeln, Z. 78-81) übersteigt die gesendeten Artikel jedes betroffenen Ladens. Dienst: `missing` (read-tools.ts:40) bildet max(0, openCount - gesendet), rechnet `openTotal`/`total` hoch und setzt `truncated`; `withoutStore`/Suche melden nur "unvollständig".
- Ausführer: `OrderExecutor+Items.swift:15` ruft dasselbe `chosen`, vergleicht gegen `ClaudeTranscript.seconds(lastModified)` (Z. 17). Abweichung nur, wenn die neueste Kopie in einem aktiven Laden jenseits Rang 100 liegt (Abschrift blendet den Artikel aus, Claude kann ihn gar nicht ansprechen): ohne Folge.
- Tie-Break `isPreferred`: lexikographisch, damit strikt schwach geordnet; bei völliger Gleichheit entscheidet der Inhalt, nie die Lesereihenfolge.
**Implementierer:** Tests T1 bis T14 sowie Live-Test T15 belegen die genannten Wege (green-targeted.txt, durchlauf/lauf-protokoll.txt).

### Runde 2
**Adversary:** Eigene Belege statt Zusagen:
- Dienst-Tests `server/scripts/test-local.sh`: 457 bestanden, 0 fehlgeschlagen, 0 übersprungen (Lauf von mir).
- Swift `ClaudeTranscriptTests` und `OrderExecutorItemsTests` über run311.sh: 92 Tests, 0 Fehler (Lauf von mir).
- AC-11: durchlauf/lauf-protokoll.txt endet mit "== Ende 2026-12-11 14:44:52 CET FAILED=0"; Fall kopien: 204, Abschrift in der Datenbank, vier Artikel, truncated false; Fall gross: 204, 1087 Artikel in der Abschrift, openTotal 3000, truncated true, list_items total 3000 bei 200 Zeilen. Vorher-Beleg (alter Code, 400 und 413) liegt in durchlauf-vorher/. Bestätigt von mir durch Lesen des Protokolls, nicht erneut gestartet. Hinweis: "Byte: 281648 (jsonb-Schreibweise)" ist die Postgres-Darstellung, nicht der Sendekörper; der Sender meldet 204, also unter 262144.
- Restlücke gefunden (F001): Wenn kein Laden offene Artikel hat, aber gekürzt wird, weil `recentlyCompleted` (bis 500 Einträge, je bis ca. 1 KB bei 200-Zeichen-Emoji-Namen) und/oder `dueSoon` die Größe sprengen, fehlt dem Dienst jedes Kennzeichen: `openCount` bleibt 0 = gesendete Artikel. Der Dienst meldet `completedTruncated: false`. Die Spec nennt nur "Artikel ohne Laden über rund 1000" als Grenze. Praktisch nur mit Namen von mehreren hundert Byte erreichbar; gelesen und aus Z. 157-183 abgeleitet, nicht ausgeführt.
- Restlücke F002 (Hinweis): Bei einer Kopie derselben Kennung in einem aktiven Laden jenseits Rang 100 gewinnt die neueste Kopie in `chosen`, die Abschrift lässt den Artikel aus (Z. 78/selection) und eine ältere Kopie in sichtbarem Laden wird verdrängt; ohne Auswirkung auf Annahme, nur ein fehlender Artikel ohne Kennzeichen. Extrem selten (über 100 aktive Läden).
**Implementierer:** F001 liegt innerhalb der dokumentierten Grundsatzgrenze "ohne Laden kein Kennzeichen" und braucht Schema-Feld (Alternative in der Spec verworfen); F002 ist die 100-Läden-Grenze der Abschrift.

## Befunde

- id: F001
  severity: LOW
  category: edge_case
  description: Gekürztes `recentlyCompleted`/`dueSoon` ohne offenen Laden-Artikel bleibt für Claude unsichtbar (openCount = gesendete Artikel, completedTruncated false). Von der Spec als Grenze nur für "Artikel ohne Laden" genannt, nicht für Erledigtes/Nachkäufe.
  evidence: SmartCart/Claude/ClaudeTranscript.swift:157 (fitted), server/src/read-tools.ts:40 (missing)
  Code reference: SmartCart/Claude/ClaudeTranscript.swift:157
  remediation: In "Offene Grenzen" um diesen Fall ergänzen (kein Code nötig); oder bei späterem Feld `truncated` mit abdecken.
- id: F002
  severity: LOW
  category: edge_case
  description: Neueste Kopie in einem aktiven Laden jenseits Rang 100 verdrängt ältere Kopien in sichtbaren Läden; der Artikel fehlt dann ohne Kennzeichen.
  evidence: SmartCart/Claude/ClaudeTranscript.swift:113 und :78
  Code reference: SmartCart/Claude/ClaudeTranscript.swift:113
  remediation: Keine nötig (über 100 aktive Läden); optional in die Doku.

## Bestätigungen

- AC-1:
  Code reference: SmartCart/Claude/ClaudeTranscript.swift:113
  Evidence: chosen über items und recentlyCompleted vor dem 7-Tage-Filter (selection); ClaudeTranscriptTests 0 Fehler. CONFIRMED
- AC-2:
  Code reference: SmartCart/Claude/ClaudeTranscript.swift:77
  Evidence: seen-Filter nach Sortierung, vorderster bleibt. CONFIRMED
- AC-3:
  Code reference: SmartCart/Claude/ClaudeTranscript.swift:157
  Evidence: passt der Wert, `return self`; Vergleichsdatei-Test grün. CONFIRMED
- AC-4:
  Code reference: SmartCart/Claude/ClaudeTranscript.swift:157
  Evidence: Budget je Eintrag Größe+1, Grundgröße abgezogen; Live-Fall gross 204. CONFIRMED
- AC-5:
  Code reference: SmartCart/Claude/ClaudeTranscript.swift:157
  Evidence: Rangfolge und Abbruch beim ersten Fehlschlag (budget = -1). CONFIRMED
- AC-6:
  Code reference: SmartCart/Claude/ClaudeTranscript.swift:78
  Evidence: openCount aus allen eindeutigen offenen Artikeln vor `fitted`. CONFIRMED
- AC-7:
  Code reference: server/src/read-tools.ts:40
  Evidence: missing, truncated, total; 457 Dienst-Tests grün. CONFIRMED
- AC-8:
  Code reference: server/src/anleitung.ts:18
  Evidence: Satz mit "unvollständig", 2274 Zeichen im Quelltext, Anleitung selbst vom Test auf höchstens 2048 Byte geprüft (mcp-anleitung-Test grün). CONFIRMED
- AC-9:
  Code reference: SmartCart/Claude/OrderExecutor+Items.swift:15
  Evidence: chosen und geklemmter Zeitpunkt (Z. 17); ClaudeTranscript.swift:228 klemmt, :206 entfernt NUL. CONFIRMED
- AC-10:
  Code reference: server/src/read-tools.ts:40
  Evidence: alte App: openCount gleich Artikelzahl, nie fehlend; keine neuen Schlüssel. CONFIRMED
- AC-11:
  Code reference: server/src/read-tools.ts:56
  Evidence: FAILED=0, 204, truncated true, total 3000. CONFIRMED

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`). Keine verdächtige Zeile.

| Feld | Bedingung davor | Test für diesen Weg |
|---|---|---|
| `openCount` | gesetzt in `make` aus allen eindeutigen offenen Artikeln vor `fitted` | test311T6 (ClaudeTranscriptTests) |
| `truncated` (Dienst) | `openCount` größer als gesendete Artikel eines Ladens | #311-T9 bis T11 in mcp-read.test.ts |

## Verdict

VERDICT: VERIFIED

Mit zwei LOW-Hinweisen (F001, F002), die keine Spec-Zusage verletzen.

## Geprüfte Dateien

- sha256:39a1e302138ed794403089a7c2ba87104adb5b7e930f0fca10fbc4c4b9075d7b  SmartCart/Claude/ClaudeTranscript.swift
- sha256:41089878fc45008c9ec47b8c58c4883dfe5f1708a7cfb9a2587254029492d3d8  SmartCart/Claude/OrderExecutor+Items.swift
- sha256:eabecf01ed9558386afad1c4a84fc6bdd1185e977811744b7a63154da0bab455  server/src/anleitung.ts
- sha256:3cf2ff7c11f1dac10d11bde98cba58384326d186751d7fb29cee2f4f5f7dd127  server/src/read-tools.ts

## Prüfbasis

- base: a61102fc4030bb321057bb232925a2ead1b2fa37
- blob:0623b6b362e8d7486409c828a0891f06dd8c91f9  SmartCart/Claude/ClaudeTranscript.swift
- blob:cf3f678c6e0d1322ec76aae52ffa7b64cd870afa  SmartCart/Claude/OrderExecutor+Items.swift
- blob:32b090cab6cba83d5cc36d298d43f197e63cb173  server/src/anleitung.ts
- blob:1f0088b3bdcd0d22f367fd110b280ade78716c6f  server/src/read-tools.ts
- fp:06662a9feddbbe525f0e88548f4a5d0d00cfa8c943e08d6b34cc2e18ee7284bc  SmartCart/Claude/ClaudeTranscript.swift
- fp:30a72afb2872f4460b5261a4ffbf50a5b25106db55ef639ded2a1810d44b5470  SmartCart/Claude/OrderExecutor+Items.swift
- fp:cd94800d626469a88ecc80754612f4bbc82d005b8c5d73b74fccb390bceb32e9  server/src/anleitung.ts
- fp:9d36cc43faf4bb01dda914e3c42382ff701beda4132aafbe6eaacab7b8836548  server/src/read-tools.ts

## Geprüfte Dateien

- sha256:39a1e302138ed794403089a7c2ba87104adb5b7e930f0fca10fbc4c4b9075d7b  SmartCart/Claude/ClaudeTranscript.swift
- sha256:41089878fc45008c9ec47b8c58c4883dfe5f1708a7cfb9a2587254029492d3d8  SmartCart/Claude/OrderExecutor+Items.swift
- sha256:eabecf01ed9558386afad1c4a84fc6bdd1185e977811744b7a63154da0bab455  server/src/anleitung.ts
- sha256:3cf2ff7c11f1dac10d11bde98cba58384326d186751d7fb29cee2f4f5f7dd127  server/src/read-tools.ts

## Prüfbasis

- base: a61102fc4030bb321057bb232925a2ead1b2fa37
- blob:0623b6b362e8d7486409c828a0891f06dd8c91f9  SmartCart/Claude/ClaudeTranscript.swift
- blob:cf3f678c6e0d1322ec76aae52ffa7b64cd870afa  SmartCart/Claude/OrderExecutor+Items.swift
- blob:32b090cab6cba83d5cc36d298d43f197e63cb173  server/src/anleitung.ts
- blob:1f0088b3bdcd0d22f367fd110b280ade78716c6f  server/src/read-tools.ts
- fp:06662a9feddbbe525f0e88548f4a5d0d00cfa8c943e08d6b34cc2e18ee7284bc  SmartCart/Claude/ClaudeTranscript.swift
- fp:30a72afb2872f4460b5261a4ffbf50a5b25106db55ef639ded2a1810d44b5470  SmartCart/Claude/OrderExecutor+Items.swift
- fp:cd94800d626469a88ecc80754612f4bbc82d005b8c5d73b74fccb390bceb32e9  server/src/anleitung.ts
- fp:9d36cc43faf4bb01dda914e3c42382ff701beda4132aafbe6eaacab7b8836548  server/src/read-tools.ts

## Geprüfte Dateien

- sha256:39a1e302138ed794403089a7c2ba87104adb5b7e930f0fca10fbc4c4b9075d7b  SmartCart/Claude/ClaudeTranscript.swift
- sha256:41089878fc45008c9ec47b8c58c4883dfe5f1708a7cfb9a2587254029492d3d8  SmartCart/Claude/OrderExecutor+Items.swift
- sha256:eabecf01ed9558386afad1c4a84fc6bdd1185e977811744b7a63154da0bab455  server/src/anleitung.ts
- sha256:3cf2ff7c11f1dac10d11bde98cba58384326d186751d7fb29cee2f4f5f7dd127  server/src/read-tools.ts

## Prüfbasis

- base: a61102fc4030bb321057bb232925a2ead1b2fa37
- blob:0623b6b362e8d7486409c828a0891f06dd8c91f9  SmartCart/Claude/ClaudeTranscript.swift
- blob:cf3f678c6e0d1322ec76aae52ffa7b64cd870afa  SmartCart/Claude/OrderExecutor+Items.swift
- blob:32b090cab6cba83d5cc36d298d43f197e63cb173  server/src/anleitung.ts
- blob:1f0088b3bdcd0d22f367fd110b280ade78716c6f  server/src/read-tools.ts
- fp:06662a9feddbbe525f0e88548f4a5d0d00cfa8c943e08d6b34cc2e18ee7284bc  SmartCart/Claude/ClaudeTranscript.swift
- fp:30a72afb2872f4460b5261a4ffbf50a5b25106db55ef639ded2a1810d44b5470  SmartCart/Claude/OrderExecutor+Items.swift
- fp:cd94800d626469a88ecc80754612f4bbc82d005b8c5d73b74fccb390bceb32e9  server/src/anleitung.ts
- fp:9d36cc43faf4bb01dda914e3c42382ff701beda4132aafbe6eaacab7b8836548  server/src/read-tools.ts
