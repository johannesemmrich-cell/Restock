# Context: fix-393-verbindung-haelt

Issue #393, Epic #279. Frist: ausgerollt und live belegt vor dem 2026-12-26.

## Problem in zwei Sätzen
Wer Claude oder ChatGPT mit Restock verbindet, verliert die Verbindung 14 Tage nach der Anmeldung im Browser, auch bei täglicher
Nutzung. Selbst ohne diese Grenze endete sie 30 Tage nach dem Verbinden, weil die Zustimmung beim Erneuern nicht verlängert wird.

## Ursachen (Bibliothek oidc-provider 9.16.1, gelesen)
1. `expiresWithSession` ist nicht gesetzt; die Vorgabe bindet Code, Zugriffs- und Refresh-Token an die Browser-Sitzung
   (`lib/helpers/process_response_types.js:121`, geprüft in `lib/models/token_helpers.js` `checkSessionBinding`). Das Merkmal steht im
   Payload und wandert beim Erneuern mit (`lib/actions/grants/refresh_token.js:111,149`). `TTL.Session` = 14 Tage.
2. `TTL.Grant` = 30 Tage ab Zustimmung; `validateGrant` liest sie nur, nichts verlängert sie. `grant.save()` nimmt die Restlaufzeit.

## Betroffene Dateien
| Datei | Rolle |
|---|---|
| `server/src/oauth-provider.ts` | Einstellungen des Ausstellers, `TTL`, `rotateRefreshToken`, `issueRefreshToken` |
| `server/src/oauth-adapter.ts` | Ablage `oauth_records` (Ablauf in `expires_at` und im Payload `exp`) |
| `server/migrations/` | nächste Nummer 008 |
| `server/test/oauth-provider.test.ts` | Testhelfer `issuer`, `signIn`, `tokenCall`, `mcpPost` |
| `docs/vertrag/claude-verbindung.md` | Aussteller-Wege, Regeln |

## Was weiter sofort wirkt (läuft nicht über die Sitzung)
Kontosperre (`findAccount`, `providerVerifier`), Konto löschen (Kaskade), Widerruf und Wiederverwendung eines alten Refresh-Tokens
(`revokeByGrantId`). Abmelden in der App trennt die Verbindung nicht (bestehende Produktentscheidung, vom Leitstand bestätigt).

## Lösung und Alternativen
- **Gewählt:** `expiresWithSession: async () => false`; bei jeder Ausgabe eines Refresh-Tokens (Code einlösen, Erneuern) wird die
  Zustimmung auf 30 Tage ab jetzt gesetzt, mit einem reinen UPDATE vor dem Verbrauchen des alten Tokens; Migration 008 entfernt die
  Bindung aus bestehenden Token.
- **Alternative zur Migration:** das Merkmal beim Lesen im Adapter weglassen. Ohne Datenänderung, aber dauerhafter Sondercode.
- **Alternative zur Verlängerung:** sehr lange `TTL.Grant` (z. B. 10 Jahre). Einfacher, lässt aber Zustimmungen ungenutzter Verbindungen
  jahrelang liegen und hilft den zwei bestehenden (Ablauf 2027-01-11/12) nicht.
- **Verworfen:** längere `TTL.Session`: verlängert nur Browser-Cookies, heilt die Ursache nicht.
- Gekippte frühere Entscheidung: „Grant 30 Tage“ fest ab Zustimmung in `claude-dienst-anmeldung.md` (D4, #284).

## Risiken
- `grant.save()` würde eine gleichzeitig widerrufene Zustimmung wiederbeleben (Upsert); deshalb nur UPDATE, 0 Zeilen = `invalid_grant`.
- Rückweg-Abbild 3ca7909: kennt Migration 008 nicht, ignoriert unbekannte Namen in `schema_migrations`; umgestellte Token gelten dort weiter.
  Neu angelegte Verbindungen während eines Rückfalls tragen die Bindung wieder.
- Ein gestohlenes Refresh-Token lebt mit der Nutzung weiter; Schutz bleibt die Rotation mit Erkennung der Wiederverwendung.

## Analysis

- **Art:** Bugfix am Dienst, keine App-Änderung. **Risiko:** mittel (Zugang zu Nutzerdaten, zwei bestehende Verbindungen in Produktion).
- **Umfang:** `oauth-provider.ts` (+~20), `oauth-adapter.ts` (+~15), Migration 008 (~8), Vertrag, Tests. Deutlich unter 250 Zeilen.
- **Nachweis im Test:** Sitzungszeile löschen (heute 401 und `invalid_grant`); Alterung durch Zurückdatieren der Zeilen
  (`expires_at`, `payload.exp`, `payload.iat`), weil die Bibliothek `Date.now()` benutzt und keine Uhr annimmt.
- **Nachweis live:** vor dem Ausrollen Sicherung und Ablauf-Daten lesen (nur Daten, keine Kennungen); danach Bindung bei allen Token weg,
  Zustimmung nach der nächsten Erneuerung auf +30 Tage, `/mcp` 200 ohne neues Verbinden. Endgültig nach dem 2026-12-27 nachlesen; vorher
  an einer Kopie der Datenbank belegen, dass ohne Sitzungszeilen erneuert werden kann.
- **Schwesterdienste** (Healthy Habits, Loose Ends): gleicher Code, je ein eigenes Issue.
