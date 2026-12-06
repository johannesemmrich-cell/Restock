# Adversary Dialog — feat-287-weckruf
Spec: docs/specs/services/claude-dienst-weckruf.md
Datum: 2026-12-06 17:14

## Checkliste
- [x] **Input:** Sitzung, `X-Device`, Token und Umgebung. **Output:** 204; später `wake(account)` je neuem Auftrag.
- [x] **Side effects:** Zeile je Gerät; höchstens eine stille Mitteilung je Gerät und 15 Minuten; ungültige Token verschwinden; Konto löschen räumt per CASCADE.
- [x] **AC-1:** Given eine gültige Sitzung und `X-Device` / When `POST /app/device` mit gültigem Token und Umgebung / Then 204 und genau eine Zeile; dasselbe Gerät erneut ersetzt sie (`last_woken_at` bleibt); ein Token, das schon einem anderen Konto oder Gerät gehörte, zieht dorthin um (nie zwei Zeilen mit demselben Token); über 10 Geräte je Konto weichen die ältesten.
- [x] **AC-2:** Given ungültige Anfragen / When ohne Bearer, mit unbekannter Sitzung, ohne oder mit ungültigem `X-Device`, falschem Content-Type, zu großem Body, kaputtem JSON, falschem Token (kein Hex, ungerade, zu kurz/lang) oder unbekannter Umgebung / Then je 401/400/415/413/400 ohne Körper, `cache-control: no-store`, nichts gespeichert; andere Methode 405 mit `allow: POST`.
- [x] **AC-3:** Given ein Konto mit zwei Geräten / When `wake(account)` / Then geht an jedes Gerät genau eine stille Mitteilung (Schein-Empfänger: `content-available`, Thema, `background`, Priorität 5, gültiges ES256-JWT mit `iss`/`kid`, richtiger Ursprung je Umgebung); Geräte anderer Konten bekommen nichts.
- [x] **AC-4:** Given ein Gerät, das gerade geweckt wurde / When innerhalb von 15 Minuten mehrfach (auch gleichzeitig) `wake` / Then geht keine weitere hinaus, genau ein späterer Weckruf zum Ende des Fensters wird geplant und dann gesendet; nach Neustart des Waker-Objekts (neue Instanz, gleiche Datenbank) gilt die Grenze weiter.
- [x] **AC-5:** Given Apple antwortet 410 `Unregistered`, 400 `BadDeviceToken` oder 400 `DeviceTokenNotForTopic` / When `wake` / Then ist genau diese Zeile gelöscht (andere Geräte bleiben, eine inzwischen neu registrierte Zeile mit anderem Token ebenso); bei 5xx, 429, anderem 4xx, Zeitüberschreitung oder Verbindungsfehler bleibt sie, und `wake` wirft nie.
- [x] **AC-6:** Given Apple antwortet `403 ExpiredProviderToken` / When `wake` / Then wird das JWT einmal erneuert und der Versand einmal wiederholt (nicht bei jungem JWT), sonst nicht.
- [x] **AC-7:** Given keine `APNS_*`-Variable gesetzt / When der Dienst startet und `/app/device` sowie `wake` benutzt werden / Then läuft der Dienst, `/app/device` speichert, `wake` sendet nichts und wirft nicht (Abholen bleibt beim Öffnen der App); bei halber Konfiguration oder unlesbarem Schlüssel Exit 1, Meldung nennt nur den Variablennamen.
- [x] **AC-8:** Given ein Konto mit Gerät neben einem zweiten Konto / When `POST /auth/delete` / Then bleibt keine `device_tokens`-Zeile des Kontos, das zweite bleibt unberührt (`konto.test.ts` findet die Tabelle über `account_id`).
- [x] **AC-9:** Given die Logs / When Weckrufe laufen (auch fehlgeschlagene) / Then steht darin kein Token, keine Konto- oder Geräte-ID, kein Schlüssel und keine Nutzlast.

## Dialog

### Runde 1
**Adversary:** Alle 11 Punkte gegen Code gelesen; Testlauf test-docker.sh: 201 Tests, 0 Fehler, 0 uebersprungen; npm run typecheck gruen. Angriffe: Parallelitaet claimWake (Einzelstatement UPDATE, Test mit gleichzeitigen Aufrufen), Token-Umzug, Kappung 10, Pruefreihenfolge 405/401/400/415/413, Logs, halbe Konfiguration (Prozesstest Exit 1).
**Implementierer:** -

### Runde 2
**Adversary:** Tiefer: JWT-Erneuerung (young/old, paralleler Erneuerer liefert cached.jwt), veralteter Row-Snapshot in pace (Verzoegerung faellt auf volles Fenster zurueck, unkritisch), Timeout/Session-Fehler in http2Send (alle Pfade reject, session.destroy im finally), Konto-Loeschen. Einzig gefunden: F001 (LOW, Race bei gleichem Token).
**Implementierer:** -
Confirmation:
  AC: Input/Output
  Code reference: server/src/app-device.ts:352
  Evidence: 204 nach putDevice; wake-Schnittstelle in server/src/main.ts:163-164 vorhanden, von D6 aufzurufen.
  Status: CONFIRMED

Confirmation:
  AC: Side effects
  Code reference: server/src/devices.ts:281
  Evidence: claimWake atomar per UPDATE ... RETURNING; CASCADE in server/migrations/003_device_tokens.sql:10.
  Status: CONFIRMED

Confirmation:
  AC: AC-1
  Code reference: server/src/devices.ts:234
  Evidence: Token-Umzug per DELETE + UNIQUE, Upsert ohne last_woken_at, Kappung auf 10 behaelt geschriebene Zeile (Zeile 247-251). Tests devices.test.ts + http.test.ts gruen.
  Status: CONFIRMED

Confirmation:
  AC: AC-2
  Code reference: server/src/app-device.ts:339
  Evidence: Reihenfolge 405,401,400(X-Device),415,413,400 wie Spec; Body zaehlt waehrend des Lesens (readLimited), no-store immer.
  Status: CONFIRMED

Confirmation:
  AC: AC-3
  Code reference: server/src/apns.ts:144
  Evidence: Header background/prio 5/Topic, Nutzlast content-available, Ursprung je Umgebung, JWT ES256 mit kid/iss (Zeile 53-57).
  Status: CONFIRMED

Confirmation:
  AC: AC-4
  Code reference: server/src/apns.ts:165
  Evidence: claimWake in DB, genau ein planned-Eintrag je Geraet, Verzoegerung bis Fensterende, Neustart-Test vorhanden.
  Status: CONFIRMED

Confirmation:
  AC: AC-5
  Code reference: server/src/apns.ts:156
  Evidence: Nur 410 Unregistered/400 BadDeviceToken/DeviceTokenNotForTopic droppen, dropToken filtert Token+Umgebung (devices.ts:274); wake faengt alles (apns.ts:191-200).
  Status: CONFIRMED

Confirmation:
  AC: AC-6
  Code reference: server/src/apns.ts:132
  Evidence: Erneuerung nur bei ExpiredProviderToken und JWT >=20 min, genau ein Retry; Wiederverwendung 50 min.
  Status: CONFIRMED

Confirmation:
  AC: AC-7
  Code reference: server/src/main.ts:217
  Evidence: apnsFromEnvOrExit: Exit 1 mit Variablenname (apns.ts:29-33, 36-49); ohne Konfig No-op (apns.ts:127). Prozesstest gruen.
  Status: CONFIRMED

Confirmation:
  AC: AC-8
  Code reference: server/migrations/003_device_tokens.sql:10
  Evidence: ON DELETE CASCADE; konto.test.ts/http.test.ts AC-8 gruen.
  Status: CONFIRMED

Confirmation:
  AC: AC-9
  Code reference: server/src/apns.ts:93
  Evidence: Logzeilen enthalten nur Status, Umgebung, validierte Apple-UUIDs; Fehler-Logs ohne Fehlertext (apns.ts:160); main.ts:38 loggt nur uebergebene Strings.
  Status: CONFIRMED

Finding:
  ID: F001
  Severity: LOW
  Category: edge_case
  Code reference: server/src/devices.ts:239
  Description: Zwei gleichzeitige putDevice mit demselben Token fuer verschiedene Geraete: beide DELETEs finden nichts, der zweite INSERT scheitert am UNIQUE(token) (23505) und wird zu 500 ohne Koerper.
  Spec requirement: AC-1 — nie zwei Zeilen mit demselben Token
  Conflict: Invariante bleibt gewahrt (kein Doppel), nur ein seltener 500 statt 204; App wiederholt. Nicht spec-verletzend, nicht reproduziert (nur per Code-Analyse).
  Remediation: optional ON CONFLICT/Retry oder Advisory-Lock je Token.


## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`). Schreibstellen: device_tokens.last_woken_at nur durch claimWake (devices.ts:281), Bedingung: letzte Weckung NULL oder >=15 min her; Test: apns.test.ts AC-4 und devices.test.ts claimWake parallel.

## Verdict

═══════════════════════════════════════
VERDICT: VERIFIED
═══════════════════════════════════════
Tests: 201 passed, 0 failed, 0 uebersprungen; typecheck gruen.
Checklist: 11/11 proven. Einziger Fund F001 LOW (Race bei gleichem Token, 500 statt 204, Invariante bleibt).

## Geprüfte Dateien

- sha256:ebedf035d483308820ca204d66b06e7515986db5554561cee86fb39d562a312d  server/migrations/003_device_tokens.sql
- sha256:f177faa59dd8f58b308d0bc749ea425d0e10920b4f1e7bb7d00c5a2eb1a92e3f  server/src/apns.ts
- sha256:7ecf70f16c08816830560fa10b610ce6c222650f6cae17d1c73d372ec7a857e0  server/src/app-device.ts
- sha256:cefd17df7beb5c9310e0abb3d5cd4751503027b35609a6f6c450d8795418480e  server/src/devices.ts
- sha256:2ff57f5108a8dd9c868c50b86a6b3b8d3fc08d2b2700bff34dfcd7f71f7413ef  server/src/main.ts

## Prüfbasis

- base: eb6ee97c105970f12551d29917506999f627b91d
- blob:df81d5f45e8ccb51e6385363a0d314dda8e18830  server/migrations/003_device_tokens.sql
- blob:2f5394cae46289969edfedb26df915c6a1bfbe4a  server/src/apns.ts
- blob:acfa23524ab1f067f60207e4e9bfbc6b8675821e  server/src/app-device.ts
- blob:b294b0ee47ba7151742ff58b2c82be692c7c558f  server/src/devices.ts
- blob:062e0105e6fed0103f6edddd18a8697ae5ab2ea3  server/src/main.ts
- fp:e725c9dfec0bee5ffb43ba9665e311e07703f0a9629d12cd5778df660f73fd38  server/migrations/003_device_tokens.sql
- fp:51a95276cc460a261aef0244073080944919148f4e4e81be5898aacacacde7ef  server/src/apns.ts
- fp:92aec3e0d1a987a69c3e2f7c68bb54515bf43dd382c3b7b88fd29b5eba8a2f15  server/src/app-device.ts
- fp:98f8b02ffce7fbd0dbc2a4a5d32e0930059de2afc36f7a0a6fd55dc6e67fb173  server/src/devices.ts
- fp:9f46a72ad586f2b927152356f451d6bce7f2b678feb1a719730fed8af38b1230  server/src/main.ts

## Geprüfte Dateien

- sha256:ebedf035d483308820ca204d66b06e7515986db5554561cee86fb39d562a312d  server/migrations/003_device_tokens.sql
- sha256:f177faa59dd8f58b308d0bc749ea425d0e10920b4f1e7bb7d00c5a2eb1a92e3f  server/src/apns.ts
- sha256:7ecf70f16c08816830560fa10b610ce6c222650f6cae17d1c73d372ec7a857e0  server/src/app-device.ts
- sha256:cefd17df7beb5c9310e0abb3d5cd4751503027b35609a6f6c450d8795418480e  server/src/devices.ts
- sha256:2ff57f5108a8dd9c868c50b86a6b3b8d3fc08d2b2700bff34dfcd7f71f7413ef  server/src/main.ts

## Prüfbasis

- base: eb6ee97c105970f12551d29917506999f627b91d
- blob:df81d5f45e8ccb51e6385363a0d314dda8e18830  server/migrations/003_device_tokens.sql
- blob:2f5394cae46289969edfedb26df915c6a1bfbe4a  server/src/apns.ts
- blob:acfa23524ab1f067f60207e4e9bfbc6b8675821e  server/src/app-device.ts
- blob:b294b0ee47ba7151742ff58b2c82be692c7c558f  server/src/devices.ts
- blob:062e0105e6fed0103f6edddd18a8697ae5ab2ea3  server/src/main.ts
- fp:e725c9dfec0bee5ffb43ba9665e311e07703f0a9629d12cd5778df660f73fd38  server/migrations/003_device_tokens.sql
- fp:51a95276cc460a261aef0244073080944919148f4e4e81be5898aacacacde7ef  server/src/apns.ts
- fp:92aec3e0d1a987a69c3e2f7c68bb54515bf43dd382c3b7b88fd29b5eba8a2f15  server/src/app-device.ts
- fp:98f8b02ffce7fbd0dbc2a4a5d32e0930059de2afc36f7a0a6fd55dc6e67fb173  server/src/devices.ts
- fp:9f46a72ad586f2b927152356f451d6bce7f2b678feb1a719730fed8af38b1230  server/src/main.ts

## Geprüfte Dateien

- sha256:ebedf035d483308820ca204d66b06e7515986db5554561cee86fb39d562a312d  server/migrations/003_device_tokens.sql
- sha256:f177faa59dd8f58b308d0bc749ea425d0e10920b4f1e7bb7d00c5a2eb1a92e3f  server/src/apns.ts
- sha256:7ecf70f16c08816830560fa10b610ce6c222650f6cae17d1c73d372ec7a857e0  server/src/app-device.ts
- sha256:cefd17df7beb5c9310e0abb3d5cd4751503027b35609a6f6c450d8795418480e  server/src/devices.ts
- sha256:2ff57f5108a8dd9c868c50b86a6b3b8d3fc08d2b2700bff34dfcd7f71f7413ef  server/src/main.ts

## Prüfbasis

- base: eb6ee97c105970f12551d29917506999f627b91d
- blob:df81d5f45e8ccb51e6385363a0d314dda8e18830  server/migrations/003_device_tokens.sql
- blob:2f5394cae46289969edfedb26df915c6a1bfbe4a  server/src/apns.ts
- blob:acfa23524ab1f067f60207e4e9bfbc6b8675821e  server/src/app-device.ts
- blob:b294b0ee47ba7151742ff58b2c82be692c7c558f  server/src/devices.ts
- blob:062e0105e6fed0103f6edddd18a8697ae5ab2ea3  server/src/main.ts
- fp:e725c9dfec0bee5ffb43ba9665e311e07703f0a9629d12cd5778df660f73fd38  server/migrations/003_device_tokens.sql
- fp:51a95276cc460a261aef0244073080944919148f4e4e81be5898aacacacde7ef  server/src/apns.ts
- fp:92aec3e0d1a987a69c3e2f7c68bb54515bf43dd382c3b7b88fd29b5eba8a2f15  server/src/app-device.ts
- fp:98f8b02ffce7fbd0dbc2a4a5d32e0930059de2afc36f7a0a6fd55dc6e67fb173  server/src/devices.ts
- fp:9f46a72ad586f2b927152356f451d6bce7f2b678feb1a719730fed8af38b1230  server/src/main.ts
