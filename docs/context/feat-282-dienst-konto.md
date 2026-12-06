# Context: feat-282-dienst-konto (Issue #282, Epic #279, Schritt D2)

## Request Summary
Der Dienst in `server/` bekommt Konto, „Mit Apple anmelden“ (`POST /auth/apple`), Sitzung (90 Tage gleitend), Abmelden, Konto löschen und die Tür (`ALLOWED_APPLE_SUBS` Pflicht).

## Related Files
| File | Relevance |
|------|-----------|
| server/src/accounts.ts | Gerüst (D1): nur findOrCreate, createSession, resolveSession; es fehlen admit, endSession, deleteAccount, Tür aus der Umgebung |
| server/src/main.ts | Route-Tabelle ROUTES, `start()`, `main()`; Apple/Tür-Konfiguration kommt hierhin |
| server/migrations/001_accounts.sql | accounts, sessions; es fehlt apple_tokens |
| server/test/*.ts | Tests gegen echtes Postgres (`DATABASE_URL`), Schema je Test |
| server/scripts/dev-up.sh, dev-fixture.ts | Testmodus: startet den Dienst ohne Apple; muss künftig `ALLOWED_APPLE_SUBS` setzen |
| SmartCart/Claude/ServiceClient.swift | App-Client (A1) ruft `auth/apple`, `auth/logout`, `auth/delete` |
| docs/vertrag/claude-verbindung.md | Vertrag |

## Vorlagen (lokal geklont)
- Healthy Habits `server/src` @ d3888a1: auth.ts, apple.ts, apple-client.ts, apple-jwks.ts, apple-vault.ts, accounts.ts, Migration 005; Tests auth/apple/apple-client/apple-jwks/apple-vault/accounts.
- Loose Ends @ df675ef: Tür mit Tagesgrenze (`Door`, `admitOpen`, `doorFromEnv`).

## Existing Patterns
- Übernommene Dateien tragen in Zeile 1 Herkunft und Anpassung.
- Tests laufen nie ohne Postgres; ein Schema je Test (`test/db.ts`, `test/service.ts`).
- Fehlermeldungen nennen nur Variablennamen, nie Werte.

## Risks & Considerations
- Dienst-Tests lokal: Postgres 18 per Homebrew vorhanden (`scripts/test-local.sh`), Docker fehlt.
- Tür ist Pflicht: `dev-up.sh` und bestehende Start-Tests müssen eine Liste setzen.
- Deletion muss künftig weitere Tabellen räumen (D3–D6); hier nur accounts, sessions, apple_tokens.

## Analysis

### Type
Feature (Dienst, Cloud-Schritt, nur `server/`, Tests, Spec, ein Eintrag in CLAUDE.md).

### Affected Files (with changes)
| File | Change Type | Description |
|------|-------------|-------------|
| server/src/apple.ts, apple-client.ts, apple-jwks.ts, apple-vault.ts | CREATE | Übernahme aus Healthy Habits @ d3888a1 |
| server/src/auth.ts | CREATE | Übernahme; Routen /auth/apple, /auth/logout, /auth/delete |
| server/src/accounts.ts | MODIFY | admit/Door (Loose Ends @ df675ef), endSession, deleteAccount, doorFromEnv (Pflicht) |
| server/src/main.ts | MODIFY | Apple-Konfiguration, Tür Pflicht (Start bricht ohne Liste ab), auth-Routen |
| server/migrations/002_apple_tokens.sql | CREATE | apple_tokens je (Konto, Client) |
| server/test/*.ts | CREATE/MODIFY | Tests gegen echtes Postgres, Schein-Aussteller für Apple |
| server/scripts/dev-up.sh | MODIFY | `ALLOWED_APPLE_SUBS` für den Testmodus |
| CLAUDE.md, docs/specs/services/claude-dienst-konto.md | MODIFY/CREATE | Abschnitt, Spec |

### Scope Assessment
Dienstcode ist TypeScript, kein App-Code (Scoping-Limit gilt für App-Code); der Umfang liegt bei Übernahmen. Risiko: MEDIUM (Anmeldung/Sicherheit, aber geprüfte Vorlage).

### Technical Approach
Übernahme der Vorlagen mit Herkunftszeile; Tür: Liste Pflicht, optional „*“ mit Tagesgrenze (Loose Ends). Apple-Konfiguration optional (ohne sie 503 an /auth/apple, Löschen geht trotzdem). Tests laufen lokal gegen Wegwerf-Postgres (`scripts/test-local.sh`), kein Docker nötig.
Alternative: eigene Kopplung per Code statt Apple (verworfen, Epic-Entscheidung 2).

### Open Questions
- keine
