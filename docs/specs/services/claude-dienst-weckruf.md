---
entity_id: claude-dienst-weckruf
type: feature
created: 2026-12-06
updated: 2026-12-06
status: draft
workflow: feat-287-weckruf
tags: [feature, server, node, postgres, apns, claude-verbindung]
---

# Claude-Verbindung: Weckruf an die App, Schritt D7 (Issue #287, Epic #279)

## Architektur-Entscheidung (ADR)

**ADR-Nr.:** keine

Begründung: Übernahme eines bewährten Musters aus Loose Ends, keine neue Grundsatzentscheidung.

## Approval

- [ ] Approved

Offenlegung für die Freigabe:

1. **Rein technischer Schritt im Dienst (`server/`), kein App-Code, keine Produktfrage.** Die Kriterien des Issues sind geschärft, nicht gestrichen (Abgleich unten).
2. **Was der Weckruf ist:** eine stille Mitteilung (ohne Text, Ton und Anzeige) an die App, damit sie einen neuen Auftrag im Hintergrund abholt. iOS entscheidet, ob und wann die App wirklich geweckt wird; der Dienst garantiert nichts. Ohne Weckruf holt die App beim Öffnen ab (Rückfall, bleibt immer gültig).
3. **Drossel in der Datenbank statt im Arbeitsspeicher** (Abweichung von der Vorlage Loose Ends, dort Speicher): Der Zeitpunkt der letzten stillen Mitteilung je Gerät steht in `device_tokens.last_woken_at` und wird atomar vergeben. Grund: Ein Neustart des Dienstes darf die 15-Minuten-Grenze nicht vergessen (Lehre #960: iOS drosselt zu häufige stille Mitteilungen).
4. **Keine Abhängigkeit von D3 (#283):** Die kleine Formprüfung für das Gerät ist hier eigen, nicht aus `transcripts.ts`.
5. **Die Schnittstelle `deps.waker.wake(accountId)`** ist hier fertig und bewiesen; aufgerufen wird sie erst von D6 (Auftrag anlegen). Kein Auftrag entsteht in D7.
6. **Echte Zustellung ist nicht prüfbar** vor E1 (Gerätetest, APNs-Schlüssel); in D7 nur gegen einen Schein-Empfänger. Offene Grenze, bewusst benannt.

## Purpose

Die App meldet ihr Push-Token (`POST /app/device`, je Gerät eine Zeile). Legt der Dienst später einen Auftrag an (D6), ruft er `waker.wake(account)`: an jedes Gerät des Kontos geht höchstens eine stille Mitteilung je 15 Minuten; Token, die Apple als ungültig meldet, werden entfernt. Fehlt die APNs-Konfiguration, ist der Waker ein No-op und der Dienst läuft unverändert weiter.

Vorlage: Loose Ends (`henemm/loose-ends` @ df675ef): `server/src/apns.ts`, `devices.ts`, `migrations/008_device_tokens.sql`, Route `/app/device` aus `app-routes.ts`, Tests `apns.test.ts`, `devices.test.ts`. Übernommen mit Anpassungen (Herkunftszeile in Zeile 1 jeder Datei): Nutzlast-Schlüssel `restock` statt `looseends`, eigene Formprüfung, Drossel in der Datenbank.

## Source

- **Neu:** `server/migrations/003_device_tokens.sql`, `server/src/apns.ts`, `server/src/devices.ts`, `server/src/app-device.ts` (Route), Tests `apns.test.ts`, `devices.test.ts`
- **Erweitert:** `server/src/main.ts` (`ROUTES`, `RouteDeps`: `waker`, Konfiguration aus der Umgebung), `server/test/fixtures.ts` (`OWN_TABLES`), `http.test.ts`, `konto.test.ts` (Löschen räumt `device_tokens`), `main.test.ts` (Exit 1), `docs/vertrag/claude-verbindung.md` (Abschnitt „Weckruf“), `CLAUDE.md`
- **Identifier:** `POST /app/device`; Umgebung `APNS_TEAM_ID`, `APNS_KEY_ID`, `APNS_PRIVATE_KEY`, `APNS_TOPIC` (alle oder keine); `deps.waker.wake(accountId): Promise<void>`

## Dependencies

| Entity | Type | Purpose |
|--------|------|---------|
| D2 (#282) | Basis | `accounts`, Sitzung (`resolveSession`, `bearerToken`), `deleteAccount` |
| Loose Ends @ df675ef | Vorlage | `apns.ts`, `devices.ts`, Migration, Route |
| `node:http2`, `node:crypto` | runtime | keine neue Abhängigkeit |
| D6 (Epic #279, Auftragswarteschlange) | Aufrufer | ruft `wake` beim Anlegen eines Auftrags (nicht in D7) |
| App (A-Schritte) | Gegenstück | meldet Token mit Kopf `X-Device` (UUID) |

## Scope

### Nicht-Scope

Kein Anlegen von Aufträgen (D6), kein Swift-Code (App registriert sich später), kein Deploy, kein echter APNs-Schlüssel im Repo, keine sichtbaren Mitteilungen (nur `content-available`), keine Zustellung an Geräte außerhalb des Kontos.

### Affected Files

| File | Change Type | Description |
|------|-------------|-------------|
| `server/migrations/003_device_tokens.sql` | CREATE | `device_tokens` je (Konto, Gerät), `last_woken_at` |
| `server/src/devices.ts` | CREATE | Formprüfung, `putDevice`, `listTokens`, `dropToken`, `claimWake` |
| `server/src/apns.ts` | CREATE | Konfiguration, ES256-Anbieter-JWT, HTTP/2-Versand, `createWaker` |
| `server/src/app-device.ts` | CREATE | Route `POST /app/device` |
| `server/src/main.ts` | MODIFY | Route, `waker` in `RouteDeps`, APNs-Konfiguration, Exit 1 bei halber Konfiguration |
| `server/test/fixtures.ts` | MODIFY | `OWN_TABLES` um `device_tokens` |
| `server/test/apns.test.ts`, `devices.test.ts` | CREATE | siehe Test Plan |
| `server/test/http.test.ts`, `konto.test.ts`, `main.test.ts` | MODIFY | Weg über HTTP, Löschen |
| `docs/vertrag/claude-verbindung.md`, `CLAUDE.md` | MODIFY | Abschnitt Weckruf |

### Estimated Changes

Ca. 10 Dateien, +700 Zeilen, davon rund 350 Übernahme; kein Swift-Code.

## Implementation Details

### POST /app/device

Reihenfolge: Methode (405 mit `allow: POST`), Sitzung (401), Kopf `X-Device` ist eine UUID (400), Content-Type JSON (415), Body höchstens 16 KiB (413), Form (400): `{ "token": hex, gerade Länge 64…200 Zeichen, "environment": "sandbox" | "production" }`. Dann `putDevice` in einer Transaktion: ein Token, das zu einem anderen Konto/Gerät gehörte, verlässt dort die Zeile (ein Token gehört genau einem Gerät); die Zeile des Geräts wird geschrieben (Upsert), `last_woken_at` bleibt bei einem Upsert erhalten; über 10 Geräte je Konto weichen die ältesten (nie die gerade geschriebene). Antwort 204, jede Antwort `cache-control: no-store`, Ablehnungen ohne Körper und ohne Hinweis auf die fehlgeschlagene Prüfung.

### Weckruf

`createWaker({ config, pool, send, now, log, origins, minGapMs, schedule })` liefert `wake(account)`; wirft nie. Je Gerät des Kontos: `claimWake` setzt atomar `UPDATE device_tokens SET last_woken_at = now WHERE account_id=… AND device=… AND (last_woken_at IS NULL OR last_woken_at <= now - 15 min) RETURNING …`; nur wer die Zeile bekommt, sendet. Wer sie nicht bekommt, plant genau einen späteren Weckruf zum Ende des Fensters (im Speicher, höchstens einer je Gerät, `unref`), der das Gerät neu liest und dann wie oben vergibt; ein Weckruf, den es nicht mehr gibt, entfällt. Nutzlast `{"aps":{"content-available":1},"restock":{"v":1}}`, `apns-push-type: background`, `apns-priority: 5`, Thema `APNS_TOPIC`. Anbieter-JWT (ES256, P-256) wird 50 Minuten wiederverwendet, bei `403 ExpiredProviderToken` einmal erneuert (frühestens nach 20 Minuten Alter). Antwort `410 Unregistered`, `400 BadDeviceToken` oder `400 DeviceTokenNotForTopic` löscht genau die Zeile mit diesem Token in dieser Umgebung; jede andere Antwort lässt sie stehen. Zeitgrenze 5 s je Versand. Logzeilen nennen nur Status, Umgebung und Apples ids, nie Token, Konto oder Nutzlast.

### Konfiguration

`apnsConfigFromEnv`: keine der vier Variablen gesetzt → `undefined`, der Waker ist ein No-op (`wake` lädt nichts und sendet nichts); einige gesetzt oder ein Schlüssel, der kein lesbarer EC-P-256-Schlüssel ist → Fehler, Prozess endet mit Exit 1, Meldung nennt nur den Variablennamen. `/app/device` speichert auch ohne Konfiguration.

### Migration

`003_device_tokens.sql`: `device_tokens (account_id text REFERENCES accounts ON DELETE CASCADE, device text, token text UNIQUE, environment text CHECK, updated_at timestamptz, last_woken_at timestamptz NULL, PRIMARY KEY (account_id, device))`. Die Nummer 003 wird vor dem Einreichen mit D3/D6 abgeglichen (lückenlos, keine Doppelung).

## Expected Behavior

- **Input:** Sitzung, `X-Device`, Token und Umgebung. **Output:** 204; später `wake(account)` je neuem Auftrag.
- **Side effects:** Zeile je Gerät; höchstens eine stille Mitteilung je Gerät und 15 Minuten; ungültige Token verschwinden; Konto löschen räumt per CASCADE.

## Definition of Done

- [ ] AC-1 bis AC-9 durch Tests belegt, alle Tests des Dienstes grün gegen echtes Postgres (`server/scripts/test-docker.sh` bzw. `test-local.sh`), Typprüfung grün, `server.yml` grün.
- [ ] Schlüsselmuster-Test grün, kein Schlüssel im Repo (der Test erzeugt seinen eigenen).
- [ ] Vertrag um den Abschnitt „Weckruf“ ergänzt, `CLAUDE.md` ergänzt, offene Grenzen genannt.

## Acceptance Criteria

- **AC-1:** Given eine gültige Sitzung und `X-Device` / When `POST /app/device` mit gültigem Token und Umgebung / Then 204 und genau eine Zeile; dasselbe Gerät erneut ersetzt sie (`last_woken_at` bleibt); ein Token, das schon einem anderen Konto oder Gerät gehörte, zieht dorthin um (nie zwei Zeilen mit demselben Token); über 10 Geräte je Konto weichen die ältesten.
- **AC-2:** Given ungültige Anfragen / When ohne Bearer, mit unbekannter Sitzung, ohne oder mit ungültigem `X-Device`, falschem Content-Type, zu großem Body, kaputtem JSON, falschem Token (kein Hex, ungerade, zu kurz/lang) oder unbekannter Umgebung / Then je 401/400/415/413/400 ohne Körper, `cache-control: no-store`, nichts gespeichert; andere Methode 405 mit `allow: POST`.
- **AC-3:** Given ein Konto mit zwei Geräten / When `wake(account)` / Then geht an jedes Gerät genau eine stille Mitteilung (Schein-Empfänger: `content-available`, Thema, `background`, Priorität 5, gültiges ES256-JWT mit `iss`/`kid`, richtiger Ursprung je Umgebung); Geräte anderer Konten bekommen nichts.
- **AC-4:** Given ein Gerät, das gerade geweckt wurde / When innerhalb von 15 Minuten mehrfach (auch gleichzeitig) `wake` / Then geht keine weitere hinaus, genau ein späterer Weckruf zum Ende des Fensters wird geplant und dann gesendet; nach Neustart des Waker-Objekts (neue Instanz, gleiche Datenbank) gilt die Grenze weiter.
- **AC-5:** Given Apple antwortet 410 `Unregistered`, 400 `BadDeviceToken` oder 400 `DeviceTokenNotForTopic` / When `wake` / Then ist genau diese Zeile gelöscht (andere Geräte bleiben, eine inzwischen neu registrierte Zeile mit anderem Token ebenso); bei 5xx, 429, anderem 4xx, Zeitüberschreitung oder Verbindungsfehler bleibt sie, und `wake` wirft nie.
- **AC-6:** Given Apple antwortet `403 ExpiredProviderToken` / When `wake` / Then wird das JWT einmal erneuert und der Versand einmal wiederholt (nicht bei jungem JWT), sonst nicht.
- **AC-7:** Given keine `APNS_*`-Variable gesetzt / When der Dienst startet und `/app/device` sowie `wake` benutzt werden / Then läuft der Dienst, `/app/device` speichert, `wake` sendet nichts und wirft nicht (Abholen bleibt beim Öffnen der App); bei halber Konfiguration oder unlesbarem Schlüssel Exit 1, Meldung nennt nur den Variablennamen.
- **AC-8:** Given ein Konto mit Gerät neben einem zweiten Konto / When `POST /auth/delete` / Then bleibt keine `device_tokens`-Zeile des Kontos, das zweite bleibt unberührt (`konto.test.ts` findet die Tabelle über `account_id`).
- **AC-9:** Given die Logs / When Weckrufe laufen (auch fehlgeschlagene) / Then steht darin kein Token, keine Konto- oder Geräte-ID, kein Schlüssel und keine Nutzlast.

### Abgleich mit dem Issue

Issue-Kriterium 1 → AC-1, AC-2, AC-5; 2 → AC-3, AC-4; 3 → AC-7; 4 → alle Tests gegen Schein-Empfänger, Grenze „echte Zustellung erst E1“ unten.

## Test Plan

Gegen echtes Postgres, eigenes Schema je Test: `devices.test.ts` (Formprüfung, Upsert, Umzug, Höchstzahl, `claimWake` atomar bei parallelen Aufrufen), `apns.test.ts` (Konfiguration, JWT-Prüfung mit eigenem Schlüsselpaar, Schein-`send`, Drossel mit Scheinuhr und `schedule`, Entfernen, Erneuern, Logs), `http.test.ts` (ganzer Weg über HTTP), `konto.test.ts` (Löschen), `main.test.ts` (Exit 1 bei halber Konfiguration). Der Versand über `node:http2` wird gegen einen lokalen HTTP/2-Schein-Server geprüft (kein Netz).

## Known Limitations

- **Echte Zustellung nicht geprüft:** kein echter APNs-Schlüssel, kein Gerät; erst E1. iOS darf stille Mitteilungen jederzeit verzögern oder auslassen (Stromsparmodus, App vom Nutzer beendet): der Weckruf ist nur eine Beschleunigung, die Garantie bleibt das Abholen beim Öffnen.
- Der spätere Weckruf liegt nur im Speicher; ein Neustart dazwischen verliert ihn, der nächste Auftrag weckt dann wieder (Drossel in der Datenbank bleibt).
- D6 ruft `wake` noch nicht; bis dahin sendet der Dienst nie.
- Migrationsnummer 003 hängt am Abgleich mit D3/D6.

## Changelog

- 2026-12-06: Erstfassung (Workflow feat-287-weckruf).
