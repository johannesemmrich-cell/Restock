---
entity_id: claude-dienst-konto
type: feature
created: 2026-12-06
updated: 2026-12-06
status: draft
workflow: feat-282-dienst-konto
tags: [feature, server, node, postgres, apple, auth, claude-verbindung]
---

# Claude-Verbindung: Konto, Apple-Anmeldung, Sitzung, Tür, Schritt D2 (Issue #282, Epic #279)

## Approval

- [ ] Approved

Offenlegung für die Freigabe:

1. **Rein technischer Schritt im Dienst (`server/`), kein App-Code, keine Produktfrage.** Die Acceptance Criteria des Issues sind
   hier geschärft, nicht gestrichen (Abgleich unten, Abschnitt „Abgleich mit dem Issue“).
2. **Die Tür ist eine Liste:** `ALLOWED_APPLE_SUBS=a,b` (zugelassene Apple-Kennungen) ist Pflicht; ohne gesetzte Liste startet der
   Dienst nicht (Lehre L-AC-8b aus Healthy Habits; die Vorlage ließ ohne Liste „nur das erste Konto“ zu, das entfällt). Die offene
   Form mit Tagesgrenze aus Loose Ends (`*`, `NEW_ACCOUNTS_PER_DAY`) ist bewusst **nicht** Teil dieser Runde: Der Epic sieht sie erst mit der
   Öffnung (F1) vor, sie kommt dort dazu.
3. **Apple-Konfiguration bleibt optional im Prozess:** Ohne `APPLE_*` antwortet `POST /auth/apple` 503, Abmelden und Löschen
   gehen trotzdem (wie in der Vorlage). Fehlerhafte `APPLE_*`-Werte beenden den Dienst mit Exit 1.
4. **Alternative (verworfen):** Kopplung per Code statt „Mit Apple anmelden“ (Epic, Entscheidung 2).
5. **Testbarkeit auf dem iMac:** Die Tests laufen lokal gegen ein Wegwerf-Postgres (Homebrew, `scripts/test-local.sh`), kein Docker.
6. **Basis:** Zweig von PR #307 (D1). Der PR dieser Spec wird erst nach dessen Übernahme eingereicht.

## Purpose

Die App kann sich beim Dienst anmelden: Sie schickt das Apple-Identitätstoken samt Nonce und Autorisierungscode an
`POST /auth/apple`; der Dienst prüft Token selbst (Aussteller, Empfänger, Nonce, Ablauf, Signatur gegen Apples Schlüssel),
löst den Code bei Apple ein (Refresh-Token verschlüsselt ablegen), prüft die Tür und gibt ein Sitzungstoken aus (90 Tage
gleitend). Abmelden beendet genau eine Sitzung; Konto löschen entfernt alles zum Konto und widerruft das Apple-Token.

Vorlagen: Healthy Habits (`henemm/Meditationstimer` @ d3888a1: `auth.ts`, `accounts.ts`, `apple.ts`, `apple-client.ts`,
`apple-jwks.ts`, `apple-vault.ts`, Migration 005 und Tests), Tür-Muster aus Loose Ends (`henemm/loose-ends` @ df675ef, nur die Liste).
Kennungen: Bundle-ID `com.johannesemmrich.Restock`, Team `XK87E2B3VR` (nur als Konfiguration, nie im Code).

## Source

- **Neu:** `server/src/apple.ts`, `apple-client.ts`, `apple-jwks.ts`, `apple-vault.ts`, `auth.ts`,
  `server/migrations/002_apple_tokens.sql`
- **Erweitert:** `server/src/accounts.ts` (`admit`, `allowedSubsFromEnv`, `endSession`, `deleteAccount`), `server/src/main.ts`
  (Konfiguration, Tür, Auth-Routen), `server/scripts/dev-up.sh` (Tür für den Testmodus), `CLAUDE.md`
- **Identifier:** `POST /auth/apple`, `POST /auth/logout`, `POST /auth/delete`; Umgebung `ALLOWED_APPLE_SUBS`,
  `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_CLIENT_IDS`, `APPLE_PRIVATE_KEY`, `APPLE_TOKEN_KEY`

## Dependencies

| Entity | Type | Purpose |
|--------|------|---------|
| D1 (#281, PR #307) | Basis | Gerüst, `accounts`, `sessions`, Tests gegen Postgres |
| Healthy Habits @ d3888a1, Loose Ends @ df675ef | Vorlage | Tür (nur Liste); Dateien siehe oben; jede nennt in Zeile 1 Herkunft und Anpassung |
| `node:crypto`, `fetch` | runtime | keine neue Abhängigkeit |
| Client A1 (`SmartCart/Claude/ServiceClient.swift`) | Gegenstück | ruft genau diese drei Wege auf |

## Scope

### Nicht-Scope

Kein OAuth von Claude (D4), keine Abschrift (D3), keine MCP-Werkzeuge (D5, D6), kein Weckruf (D7), kein Web-Anmeldefluss
(`APPLE_WEB_CLIENT_ID` wird gelesen, aber noch nirgends benutzt), kein Deploy, kein Swift-Code, kein Eintrag echter Schlüssel.

### Affected Files

| File | Change Type | Description |
|------|-------------|-------------|
| `server/src/apple.ts`, `apple-client.ts`, `apple-jwks.ts`, `apple-vault.ts` | CREATE | wortgleich zur Vorlage, Herkunftszeile |
| `server/src/auth.ts` | CREATE | Vorlage, `allowedSubs` wird `door` |
| `server/src/accounts.ts` | MODIFY | Tür, Abmelden, Löschen |
| `server/src/main.ts` | MODIFY | Auth-Routen, Konfiguration, Pflicht der Tür |
| `server/migrations/002_apple_tokens.sql` | CREATE | `apple_tokens` je (Konto, Client) |
| `server/scripts/dev-up.sh` | MODIFY | setzt `ALLOWED_APPLE_SUBS` auf die Fixture-Kennung |
| `server/test/*.test.ts` | CREATE/MODIFY | siehe Tests |
| `CLAUDE.md` | MODIFY | Abschnitt ergänzt |

### Estimated Changes

Ca. 15 Dateien, +1700 Zeilen, davon rund 900 Übernahme; kein Swift-Code.

## Implementation Details

### POST /auth/apple

Reihenfolge der Vorlage: Methode (405), Content-Type JSON (415), Body höchstens 16 KiB (413), Form (400: drei nichtleere Strings
`identityToken`, `nonce`, `code`), Identitätstoken prüfen (401; Schlüssel nicht verfügbar 503), Code einlösen (immer, sobald
das Token hält; 401/503), gleiche `sub`, Tür (`admit`, sonst 401 und Logzeile „account refused“), Refresh-Token AES-256-GCM
verschlüsselt je (Konto, Client) speichern, zuletzt `createSession`. Antwort `{ "sessionToken": "…" }` mit `cache-control: no-store`.
Jede Ablehnung ist ein nackter Status ohne Körper und ohne Hinweis, welche Prüfung fehlschlug.

### Tür

**Überholt seit #299:** `doorFromEnv` ersetzt `allowedSubsFromEnv`, und genau `*` öffnet die Tür mit Tagesgrenze
(`docs/specs/services/claude-oeffnung.md`). Der Absatz beschreibt den Stand von D2.
**Ergänzt seit #310:** Die Tür regelt nur das Anmelden; bestehende Sitzungen einer gestrichenen Kennung bleiben. Ein einzelnes Konto
sperrt der Betreiber über `accounts.blocked_at` (`docs/specs/services/claude-dienst-kontosperre.md`); `admit` weist es dann immer ab.

`allowedSubsFromEnv(env)`: `ALLOWED_APPLE_SUBS` fehlt oder ist leer → Fehler (Prozess endet mit Exit 1, Meldung nennt nur den Namen);
sonst kommagetrennte Liste, getrimmt, kein leerer Eintrag, kein `*`. `admit` legt nur für Kennungen auf der Liste ein Konto an oder gibt das
bestehende zurück; alles andere ist `null` und nichts wird geschrieben. `start()` verlangt die Liste und wirft ohne sie.

### Abmelden und Löschen

`POST /auth/logout`: beendet genau diese Sitzung, 204 auch für unbekannte, 401 ohne Bearer. `POST /auth/delete`: Sitzung prüfen
(401), in einer Transaktion Konto sperren, Apple-Token-Zeilen lesen, Konto löschen (Sitzungen und `apple_tokens` fallen per
Fremdschlüssel), dann je Zeile das Token bei Apple widerrufen, best effort: Apples Antwort ändert die Antwort (204) nie.
`deleteAccount` räumt künftige Tabellen der Folgeschritte selbst (Abschrift D3, Aufträge D6); jeder solche Schritt ergänzt sie dort samt Test.

### Migration

`002_apple_tokens.sql`: `apple_tokens (account_id, client_id, refresh_token_enc, created_at)`, Schlüssel `(account_id, client_id)`,
Fremdschlüssel `ON DELETE CASCADE`.

## Expected Behavior

- **Input:** Identitätstoken, Nonce, Code einer zugelassenen Apple-Kennung. **Output:** 200 `{sessionToken}`, mit dem `GET /app/ping` 204 liefert.
- **Side effects:** Konto (einmal je Kennung), verschlüsseltes Refresh-Token, Sitzung (Hash). Nie Klartext von Token oder E-Mail.

## Definition of Done

- Alle Tests des Dienstes grün gegen echtes Postgres (`server/scripts/test-local.sh`: Typprüfung und Tests), der CI-Ablauf `server.yml` grün.
- AC-1 bis AC-10 durch Tests belegt; Schlüsselmuster-Test grün; kein Geheimnis im Repo.
- Der Testmodus `dev-up.sh` startet mit Tür und besteht seine Selbstprüfung.
- Übernommene Dateien nennen Herkunft und Anpassung in Zeile 1; `CLAUDE.md` ergänzt.

## Acceptance Criteria

- **AC-1:** Given eine zugelassene Apple-Kennung und ein gültiges Identitätstoken samt Code / When `POST /auth/apple` / Then 200 mit Sitzungstoken, das Konto gibt es je Kennung genau einmal (auch bei Gleichzeitigkeit) und das Token öffnet `GET /app/ping` mit 204.
- **AC-2:** Given ein Identitätstoken mit falschem Aussteller, falschem Empfänger (auch der Web-Kennung), falscher Nonce, abgelaufen, noch nicht gültig, falscher Signatur/Algorithmus/`kid` oder kaputt / When `POST /auth/apple` / Then je 401 ohne Körper, ohne Sitzung und ohne neues Konto; ist Apples Schlüsselliste nicht erreichbar, 503.
- **AC-3:** Given ein gültiges Identitätstoken / When Apple den Code ablehnt (401), nicht erreichbar ist (503) oder eine andere `sub` liefert (401) / Then entsteht keine Sitzung.
- **AC-4:** Given eine Sitzung / When sie innerhalb von 90 Tagen genutzt wird / Then verlängert sie sich; eine abgelaufene wird weder verlängert noch akzeptiert.
- **AC-5:** Given der Dienst startet ohne `ALLOWED_APPLE_SUBS` / When der Prozess startet oder `start()` ohne Tür aufgerufen wird / Then Exit 1 bzw. Fehler, die Meldung nennt nur den Namen; mit Liste kommt nur hinein, wer darauf steht (auch ein bestehendes Konto, dessen Kennung von der Liste fällt, nicht mehr); `*` ist als Eintrag ungültig.
- **AC-6:** Given zwei Sitzungen eines Kontos / When `POST /auth/logout` mit einer / Then endet genau diese (andere bleiben), 204 auch für unbekannte Token, 401 ohne Bearer, 405 bei anderer Methode.
- **AC-7:** Given ein Konto mit Sitzungen und Apple-Token neben einem zweiten Konto / When `POST /auth/delete` / Then bleibt in keiner Tabelle mit Spalte `account_id` eine Zeile des Kontos, das zweite Konto bleibt unberührt, das Apple-Token wird mit der Client-Kennung widerrufen, für die es ausgestellt wurde; scheitert Apple, bleibt die Antwort 204 und das Konto gelöscht; ein zweiter Aufruf liefert 401.
- **AC-8:** Given die Testsuite / When sie läuft / Then gegen echtes Postgres, Apple ist ein Schein-Aussteller (eigenes RSA-Paar, Schein-`fetch`), und der Dienst kennt keinen Testmodus-Schalter.
- **AC-9:** Given das Repo / When der Schlüsselmuster-Test läuft und `dev-up.sh` startet / Then keine Geheimnisse im Repo, und der Testmodus startet mit gesetzter Tür und besteht seine Selbstprüfung (`/app/ping` 204 mit, 401 ohne Sitzung; Beleg im Validierungslauf).
- **AC-10:** Given fehlerhafte `APPLE_*`-Einstellungen / When der Dienst startet / Then Exit 1, die Meldung nennt nur den Variablennamen.

### Abgleich mit dem Issue

Issue-Kriterium 1 → AC-1, AC-2, AC-3, AC-4; 2 → AC-5; 3 → AC-6, AC-7; 4 → AC-8.

## Test Plan

Gegen echtes Postgres: `accounts.test.ts` (Tür, Abmelden, Löschen, 002), `apple*.test.ts` (Prüfung, Einlösen, Schlüsselcache, Verschlüsselung; aus der Vorlage), `auth.test.ts` (HTTP-Wege mit Schein-Apple), `door.test.ts`
(Umgebung), `main.test.ts` (Pflicht der Tür, Prozess-Exit), bestehende Tests mit Tür.

## Known Limitations

- Echtes Apple (Schlüssel, Services-ID) wird erst bei der Inbetriebnahme (B2) geprüft; hier nur der Schein-Aussteller.
- Der Web-Anmeldefluss (D4) ist nicht gebaut.
- `deleteAccount` kennt nur die Tabellen von D1/D2.
