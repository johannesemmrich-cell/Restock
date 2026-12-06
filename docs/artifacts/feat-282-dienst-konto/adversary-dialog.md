# Adversary Dialog — feat-282-dienst-konto
Spec: docs/specs/services/claude-dienst-konto.md
Datum: 2026-12-06 15:11

## Checkliste
- [x] **Input:** Identitätstoken, Nonce, Code einer zugelassenen Apple-Kennung. **Output:** 200 `{sessionToken}`, mit dem `GET /app/ping` 204 liefert.
- [x] **Side effects:** Konto (einmal je Kennung), verschlüsseltes Refresh-Token, Sitzung (Hash). Nie Klartext von Token oder E-Mail.
- [x] **AC-1:** Given eine zugelassene Apple-Kennung und ein gültiges Identitätstoken samt Code / When `POST /auth/apple` / Then 200 mit Sitzungstoken, das Konto gibt es je Kennung genau einmal (auch bei Gleichzeitigkeit) und das Token öffnet `GET /app/ping` mit 204.
- [x] **AC-2:** Given ein Identitätstoken mit falschem Aussteller, falschem Empfänger (auch der Web-Kennung), falscher Nonce, abgelaufen, noch nicht gültig, falscher Signatur/Algorithmus/`kid` oder kaputt / When `POST /auth/apple` / Then je 401 ohne Körper, ohne Sitzung und ohne neues Konto; ist Apples Schlüsselliste nicht erreichbar, 503.
- [x] **AC-3:** Given ein gültiges Identitätstoken / When Apple den Code ablehnt (401), nicht erreichbar ist (503) oder eine andere `sub` liefert (401) / Then entsteht keine Sitzung.
- [x] **AC-4:** Given eine Sitzung / When sie innerhalb von 90 Tagen genutzt wird / Then verlängert sie sich; eine abgelaufene wird weder verlängert noch akzeptiert.
- [x] **AC-5:** Given der Dienst startet ohne `ALLOWED_APPLE_SUBS` / When der Prozess startet oder `start()` ohne Tür aufgerufen wird / Then Exit 1 bzw. Fehler, die Meldung nennt nur den Namen; mit Liste kommt nur hinein, wer darauf steht (auch ein bestehendes Konto, dessen Kennung von der Liste fällt, nicht mehr); `*` ist als Eintrag ungültig.
- [x] **AC-6:** Given zwei Sitzungen eines Kontos / When `POST /auth/logout` mit einer / Then endet genau diese (andere bleiben), 204 auch für unbekannte Token, 401 ohne Bearer, 405 bei anderer Methode.
- [x] **AC-7:** Given ein Konto mit Sitzungen und Apple-Token neben einem zweiten Konto / When `POST /auth/delete` / Then bleibt in keiner Tabelle mit Spalte `account_id` eine Zeile des Kontos, das zweite Konto bleibt unberührt, das Apple-Token wird mit der Client-Kennung widerrufen, für die es ausgestellt wurde; scheitert Apple, bleibt die Antwort 204 und das Konto gelöscht; ein zweiter Aufruf liefert 401.
- [x] **AC-8:** Given die Testsuite / When sie läuft / Then gegen echtes Postgres, Apple ist ein Schein-Aussteller (eigenes RSA-Paar, Schein-`fetch`), und der Dienst kennt keinen Testmodus-Schalter.
- [x] **AC-9:** Given das Repo / When der Schlüsselmuster-Test läuft und `dev-up.sh` startet / Then keine Geheimnisse im Repo, und der Testmodus startet mit gesetzter Tür und besteht seine Selbstprüfung (`/app/ping` 204 mit, 401 ohne Sitzung; Beleg im Validierungslauf).
- [x] **AC-10:** Given fehlerhafte `APPLE_*`-Einstellungen / When der Dienst startet / Then Exit 1, die Meldung nennt nur den Variablennamen.

## Dialog

### Runde 1
**Adversary:** Je AC Beweis (Test + Codestelle) gefordert und geprüft; Suite selbst gefahren (172/172 grün, `./scripts/test-local.sh`), `dev-up.sh` selbst gestartet.
- AC-1: Code reference: server/src/auth.ts:65 (signIn: Token, Einlösen, gleiche sub, Tür, Token ablegen, Sitzung zuletzt); Code reference: server/src/accounts.ts:10 (ein Statement, ON CONFLICT, Gleichzeitigkeit); Test `auth: rundweg anmelden`, `konto.test.ts` (8 parallele admit). Beleg ok.
- AC-2: Code reference: server/src/apple.ts:93 (Reihenfolge malformed, alg vor Schlüsselsuche, kid, Signatur, Claims) und apple.ts:69 (iss, aud nur App-IDs, exp mit 60 s Toleranz, iat, Nonce per SHA-256 + timingSafeEqual); Code reference: server/src/apple-jwks.ts:53 (fail-closed: abgelaufener Cache + Fehler = keys_unavailable -> 503, auth.ts:67). Web-Kennung ist nicht in `audiences` (apple.ts:108). Test `auth: identity-token abgelehnt`. Beleg ok.
- AC-3: Code reference: server/src/apple-client.ts:90 (redeemCode: 401/503 getrennt über `unavailable`), auth.ts:68-70; Test `auth: einloesen scheitert`, `auth: sub weicht ab`, `auth: createSession zuletzt`. Beleg ok.
- AC-4: Code reference: server/src/accounts.ts:31 (UPDATE ... WHERE last_used_at > now() - 90 Tage, abgelaufene Zeile weder verlängert noch gelöscht); Test accounts.test.ts:81 (Grenze genau). Beleg ok.
- AC-5: Code reference: server/src/accounts.ts:56 (Pflicht, getrimmt, leer und `*` ungültig, Fehler trägt nur den Namen, Stack ohne Wert), accounts.ts:42 (admit), Code reference: server/src/main.ts:148 (start() wirft ohne Set vor Pool und Port) und main.ts:193-200 (Prozess: Exit 1); Tests konto.test.ts:33/47/62, config.test.ts:58 (echter Prozess). Beleg ok.
- AC-6: Code reference: server/src/auth.ts:97 (405 zuerst, 401 ohne Bearer, 204 sonst), accounts.ts:65; Test `auth: abmelden`, konto.test.ts:69. Beleg ok.
- AC-7: Code reference: server/src/accounts.ts:76 (Transaktion, Konto FOR UPDATE, Token-Zeilen FOR UPDATE, Cascade), Code reference: server/src/apple-vault.ts:40 (23503 -> false), auth.ts:106-141 (Widerruf je Zeile mit eigener client_id, Antwort immer 204). Tests konto.test.ts:89 (alle Tabellen mit account_id, per Katalog), `auth: loeschen*`. Beleg ok.
- AC-8: Test-Helfer Schein-Apple (eigenes RSA-Paar, Schein-fetch), echtes Postgres; testmodus.test.ts:20 sperrt dynamischen Umgebungszugriff; kein Schalter in main.ts:5-30. Beleg ok.
- AC-9/AC-10: `dev-up.sh` selbst gestartet: "Selbstprüfung /app/ping: mit Sitzung 204, ohne 401", Aufräumen sauber; Code reference: server/src/apple.ts:32 (Fehler nennen nur Variablennamen), main.ts:189-206 (halbe APPLE_*-Gruppe = Exit 1, `logError` mit Meldung nur Variablenname); apple.ts:19-30 meldet nie Schlüsselinhalt. Beleg ok.
- Alle Startwege: `package.json start`, Dockerfile und dev-up.sh rufen `main.ts`; Tür wird nur dort gelesen, kein zweiter Weg.

**Implementierer:** Nicht befragt (Prüfer arbeitet ohne Rückfrage); die Spec und die Tests sind die Gegenseite. Keine Rücknahme nötig.

### Runde 2
**Adversary:** Angriffe und Randfälle durchgegangen.
- Nonce-Wiederverwendung: Der Dienst führt keinen Nonce-Speicher (Code reference: server/src/apple.ts:76, nur Hash-Vergleich mit dem vom Client gelieferten Wert). Ein erneut vorgelegtes Identitätstoken scheitert nur, weil Apple den Code ein zweites Mal ablehnt (apple-client.ts:90, auth.ts:68). Ausreichend, solange Apple Codes einmalig macht; mit dem Schein-Aussteller nicht belegbar. -> F4.
- ALLOWED_APPLE_SUBS: Einträge getrimmt, Vergleich exakt und groß/klein-sensitiv (accounts.ts:59, `Set.has`), Leerzeichen/`a,,b`/`a,`/`*`/`a,*` -> Exit 1. Andere Schreibweise passt nicht = zu streng, nicht zu offen. Ok.
- Tür-Umgehung bei bestehendem Konto: admit prüft Liste vor findOrCreate (accounts.ts:43), also kein Wiedereintritt nach Streichung. ABER: `resolveSession` (accounts.ts:31) und `/app/ping` fragen die Liste nicht; bereits ausgegebene Sitzungen eines gestrichenen Kontos bleiben bis zu 90 Tage gleitend gültig. Von AC-5 nicht verlangt (dort nur Anmeldung), aber eine Lücke im Sinn der Tür. -> F1.
- Abgelehnte Kennung: Das Einlösen läuft vor der Tür (auth.ts:68 vor :71). Das Apple-Refresh-Token eines abgelehnten Nutzers wird nie widerrufen und nie gespeichert; ebenso bei „Konto zwischendurch gelöscht“ (auth.ts:78). -> F2.
- Sitzungsablauf: abgelaufene Zeile bleibt in der Tabelle (accounts.ts:27-37), keine Aufräumung; gleitend ohne absolute Obergrenze. Spec-konform. -> F3 (Hinweis).
- Löschen mit parallelen Anmeldungen: Konto-Sperre plus FOR UPDATE auf Token-Zeilen (accounts.ts:80-90); Anmeldung nach Löschung: `storeRefreshToken` -> 23503 -> 401 (apple-vault.ts:51, auth.ts:78); `createSession` nach gelöschtem Konto wirft FK-Fehler -> 500 ohne Körper, keine Sitzung. Tests `auth: loeschen rennen`, `zwei loeschungen gleichzeitig`. Ok. Stürzt der Prozess zwischen COMMIT und Widerruf, bleibt das Apple-Token ungewidert (auth.ts:136-139; Spec: best effort). -> F3.
- Logs/Fehlertexte: nur feste Ereignisse (auth.ts:9), `account refused` ohne sub, Test `auth: log ohne geheimnisse`; main.ts:204 gibt `error.message` aus, die Meldungen aus apple.ts enthalten nur Namen. Ok.
- Methode/Reihenfolge: ohne Apple-Konfiguration liefert auch GET /auth/apple 503 statt 405 (auth.ts:86 vor :87); harmlos.
- `extraRoutes` (main.ts:159) kann Auth-Routen ersetzen; nur von Tests genutzt, `main()` übergibt nichts (main.ts:224). Ok.
- Verschlüsselung: AES-256-GCM, Konto als AAD, Version im Blob (apple-vault.ts:12-36); fremder Konto-AAD und Manipulation -> null, Widerruf übersprungen statt Absturz. Ok.

**Implementierer:** Nicht befragt; F1 bis F4 sind Hinweise, die der Implementierer entscheiden kann (Spec deckt sie nicht ab).

## Herkunft der Vorbedingungen

keine (alle Beweise stammen aus eigenen Läufen: Suite 172/172 und dev-up.sh; kein Zustand aus dem Verlauf des Implementierers übernommen).

## Belegte Codestellen (Zitate, je Zeile)

Code reference: server/src/accounts.ts:42
Code reference: server/src/apple-client.ts:90
Code reference: server/src/apple-jwks.ts:53
Code reference: server/src/apple-vault.ts:40
Code reference: server/src/apple.ts:76
Code reference: server/src/auth.ts:65
Code reference: server/src/main.ts:148

## Verdict

**VERIFIED** (mit Hinweisen, kein AC verletzt).

Findings:
- id: F1; severity: MEDIUM; category: Tür/Sitzungen; description: Wird eine Kennung von `ALLOWED_APPLE_SUBS` gestrichen, bleiben ihre bestehenden Sitzungen gültig (bis 90 Tage gleitend), nur die Neuanmeldung wird abgewiesen; evidence: Code reference: server/src/accounts.ts:31 (resolveSession ohne Listenprüfung), server/src/main.ts:121; remediation: Entscheidung dokumentieren (Spec nennt nur die Anmeldung) oder Sitzungen beim Start/Bearbeiten der Liste gegen die Liste prüfen; wirkt erst mit D3+ (Abschrift), da /app/ping nichts preisgibt.
- id: F2; severity: LOW; category: Apple-Token; description: Das Refresh-Token, das Apple bei abgelehnter Kennung, abweichender sub oder zwischendurch gelöschtem Konto ausgibt, wird nicht widerrufen; evidence: Code reference: server/src/auth.ts:68-78; remediation: bei Ablehnung nach erfolgreichem Einlösen best-effort `revokeToken` oder Tür vor Einlösen (Spec legt Reihenfolge fest, dann Spec ändern).
- id: F3; severity: LOW; category: Löschen; description: Absturz zwischen COMMIT und Widerruf lässt das Apple-Token ungewidert (kein Wiederholungsweg); evidence: Code reference: server/src/auth.ts:136-139, server/src/accounts.ts:92; remediation: als bekannte Grenze in die Spec (Known Limitations) aufnehmen.
- id: F4; severity: LOW; category: Nonce; description: Kein Nonce-Speicher; Schutz gegen Wiedervorlage ruht allein auf der Einmaligkeit des Codes bei Apple, im Test mit Schein-Apple nicht prüfbar; evidence: Code reference: server/src/apple.ts:76; remediation: in Known Limitations nennen, echte Prüfung bei B2.

## Geprüfte Dateien

- sha256:49220a9001b87de6477f5d6e10a76f178387a398435bf11f7428d2a086989d6b  server/src/accounts.ts
- sha256:1d7b80e692f464b1bbae9da1c57992a4168768ee2501818bf3eb2e1380b36f44  server/src/apple-client.ts
- sha256:5f65599dca389d95c2e497abf2d1b957239c4479941e52d58ef12dededb657d7  server/src/apple-jwks.ts
- sha256:04bd05f3915d7b055aa06b1710bdbaf2e083ac394340a6f4233e8b3b63b3ec0e  server/src/apple-vault.ts
- sha256:5883f73ccbc1dbb3e5d4cab0d475b51037a17dbf2cc2a79256453e5d77b3b1a7  server/src/apple.ts
- sha256:b36ce99cc8f92965a88b75bafe862b5f287f6134a04b6b50a2c4602ad7dd22ee  server/src/auth.ts
- sha256:7c10fe795009db2a4d15441438729298a11b53af705f273268ce5c3a1a81a8d4  server/src/main.ts

## Prüfbasis

- base: 51cb725797b43e4fd7555e7ea21d12dd11dffccb
- blob:c2cb4c556076ca36836ca63aae2d7dfe62390cfb  server/src/accounts.ts
- blob:32ecc05c72fcab7a31b91a068ff7e603046a54a9  server/src/apple-client.ts
- blob:779d15e35beb312942539fef17e3d38e154cf45a  server/src/apple-jwks.ts
- blob:2f27e264b285ca9da681090e610c4d6128c63826  server/src/apple-vault.ts
- blob:8f1ec55d46ef55224c630ddecfd5469413dbdd92  server/src/apple.ts
- blob:a4fe97d6bc23056fa30368658dfaf8056045c91c  server/src/auth.ts
- blob:7294a576ec9ceaca62dc1737307f6a782cf0876d  server/src/main.ts
