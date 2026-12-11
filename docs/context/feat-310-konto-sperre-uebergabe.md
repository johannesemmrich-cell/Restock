# Übergabe #310 an die Nachfolgerin (2026-12-11, 18:40 MEZ)

**Nachtrag w5M nach dem roten Lauf:** Typprüfung grün, 465 Dienst-Tests, genau T1 bis T8 rot (Spalte `blocked_at` bzw. Migration 007 fehlt),
457 grün. Beleg `docs/artifacts/feat-310-konto-sperre/test-red-output.txt`, committet. Umsetzung noch nicht begonnen: weiter mit
`/50-implement #310`. Die Absätze „Stand“ und „Nächster Schritt“ hier drunter sind damit erledigt, Umsetzungsplan und Auflagen gelten.
w5K ist geschlossen; Vorgängerin ist jetzt w5M.

**Stand:** Spec automatisch freigegeben (Ampel grün, nicht von Henning getippt). Die Tests T1 bis T8 sind geschrieben, aber **noch nie gelaufen**:
`server/test/kontosperre.test.ts` (T1, T2, T4 bis T8) und am Ende von `server/test/oauth-provider.test.ts` (T3). `server/node_modules` ist installiert.

**Nächster Schritt:** `/40-tdd-red #310`: Lauf mit `server/scripts/test-local.sh`. T1 bis T8 müssen rot sein, weil die Spalte `blocked_at` fehlt
(T8, weil die Migration fehlt); alles andere grün. Erst Typprüfung. Tippfehler in meinen Tests selbst beheben.

**Umsetzung (geprüft am Code, klein halten):**
- `server/migrations/007_account_block.sql`: Spalte `blocked_at timestamptz`.
- `accounts.ts`: `isBlocked(pool, accountId)`; `admit` gibt für ein gesperrtes Konto `null`, offen wie Liste. `resolveSession` bleibt unverändert
  (Abmelden und Löschen brauchen es auch gesperrt).
- Nach der 401-Prüfung je eine Zeile mit 403: `pingRoute` (`main.ts`), `transcript` (`app-routes.ts`), `app-device.ts`, gemeinsame Prüfung in `app-orders.ts`.
- `oauth-provider.ts`: `findAccount` mit `AND blocked_at IS NULL`; `providerVerifier` braucht den Pool und wirft `InvalidToken`. Aufrufer in `main.ts` (Z. 240).
- `.github/workflows/server.yml` prüft einzelne Migrationsdateien im Abbild; 007 dort ergänzen ist sinnvoll.
- T9: neue Testmethode in `RestockTests/AccountLiveServiceTests.swift` (Fall `blocked`; die bestehende T20 darf ihn nicht ausführen) und
  `scripts/run-claude-blocked-live.sh` nach dem Muster `scripts/run-claude-resignin-live.sh` (Sperren per `mkdir`, Wegwerf-Simulator, Sperre per `psql`).
- Doku nach AC-10: Vertrag (`/app/*` 403, `/mcp`), `CLAUDE.md` (Grenze in D2, D3), Specs `claude-dienst-konto.md`, `claude-dienst-abschrift.md`, `claude-dienst-anmeldung.md`.

**Auflagen des Leitstands (w2A:p1), gelten weiter und werden bei jeder Übergabe weitergegeben:**
1. `docs/context/fix-311-abschrift-grenzen.md`, Abschnitt „Auftrag des Leitstands“ samt Nachtrag lesen.
2. Nie im Hauptordner arbeiten. Übernehmen erst, wenn alle Prüfungen sichtbar grün sind (`ship.py` nicht vorher zusammenführen lassen); ein ohne Schritte
   abgebrochener Lauf (`release-build`) wird neu angestoßen, bei Rot zuerst das Protokoll lesen.
3. Ausrollen erst nach **neuer** Rückmeldung des Leitstands; die Freigabe vom 11.12. galt nur #311. Weg: `RS_COMMIT` in henemm-infra
   `scripts/deploy-restock.sh` per eigenem Arbeitsordner und PR (Muster henemm-infra#641), dort auch Runbook `docs/restock-runbook.md` um Sperren, Freigeben
   und den Listen-Befehl ergänzen. Server: `ssh rennwienix`. Rückweg `fc3e16a`. Umgebungsdatei nie anfassen.
4. Vor dem Einreichen von 1.1 fertig. Nichts auf Hennings Geräten, kein Upload, keine sichtbaren App-Änderungen.
5. Am Issue begründen, warum das Kleinere umgesetzt ist (Abschnitt „Abgleich mit dem Issue“ der Spec), und den veralteten Vermerk zur Tür richtigstellen.
   Im Abschlusskommentar `CONTEXT_TOKENS` aus `workflow.py context` nennen (Vorgängerin w5K: 278330).
6. Am Ende: Arbeitsordner `.claude/worktrees/fix-311-abschrift-grenzen` samt Zweig weg (Inhalt ist in main), eigenen Arbeitsordner weg, Ergebnis oder
   Hindernis in zwei Sätzen per `herdr agent prompt w2A:p1 "…"`, eigenen Arbeitsbereich schließen.
7. Vorgängerin `w5K` schließen, falls noch offen (w5E ist zu).
