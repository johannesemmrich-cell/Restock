---
entity_id: claude-dienst-inbetriebnahme
type: feature
created: 2026-12-07
updated: 2026-12-07
status: draft
workflow: feat-296-claude-dienst-inbetriebnahme
tags: [feature, betrieb, server, apple-portal, claude-verbindung]
---

# Claude-Verbindung: Inbetriebnahme des Dienstes, Schritt B2 (Issue #296, Epic #279)

## Approval

- [ ] Approved

Offenlegung für die Freigabe:

1. **Kaum App-Code.** Die App bekommt nur ein Recht in den Entitlements („Mit Apple anmelden“). Der Rest ist Betrieb auf dem Server und Handarbeit im Apple-Portal.
2. **Zwei Repos:** dieses Repo (Recht, Wächter, Prüfschritt, Prüfliste, Specs) und `henemm/henemm-infra` (Deploy-Skript, Runbook, Postgres-Einstellung, Tests). Beide Änderungen laufen über eigene Pull Requests.
3. **Apple-Portal klickt Henning** nach einer schriftlichen Anleitung in einfacher Sprache. Die Fähigkeit „Sign in with Apple“ an der App-ID ändert die App bei Apple, während Version 1.0.1 in Prüfung ist; sie wird nur auf Hennings ausdrückliches Wort gesetzt (Frage erst, wenn die Anleitung fertig ist).
4. **Geheimnisse** (Apple-Schlüssel, Datenbank-Passwort, Cookie- und Signaturschlüssel) stehen nie im Chat, in Issues oder im Repo. Sie liegen nur in `restock/secrets/` auf dem Server (Ordner 700, Dateien 600). Spec, Tests und Belege nennen nur Namen, nie Werte.
5. **Reihenfolge ist zwingend:** erst die Fähigkeit an der App-ID, dann das Recht in den Entitlements; sonst ändert ein Archiv mit `-allowProvisioningUpdates` die App-ID selbst.
6. **Außerhalb dieses Schritts:** #333 („Letzter Abgleich“) und E1 (#297, Einschalten für TestFlight: `RSClaudeEnabled`, `RSServiceURL`).

## Purpose

Der Claude-Dienst (`server/`, D1–D7) läuft bisher nur in Tests. Dieser Schritt nimmt ihn unter `https://restock.henemm.com` in Betrieb: Apple-Portal und Schlüssel, die Tür (`ALLOWED_APPLE_SUBS`) vor dem ersten Start, der erste Start über den Betriebsstapel, jeder Betriebspunkt der Prüfliste mit Beleg, Sicherung samt Geheimnissen mit Rückspielprobe, das Recht „Mit Apple anmelden“ in der App und am Ende eine Abnahme: Claude liest über den verbundenen Konnektor die Läden aus einem Simulator-Stand.

## Source

- Issue #296, Epic #279; Vorgänger B1 (henemm/henemm-infra#602), D6 (#286), D7 (#287), A3 (#290), alle geschlossen.
- Vertrag `docs/vertrag/claude-verbindung.md`, Prüfliste `docs/claude-anmeldung-pruefliste.md` (Abschnitt „Für B2 (#296) in einem Zug“), ADR `docs/adr/0001-claude-verbindung.md`.
- Vorlage Healthy Habits: `docs/habits-runbook.md` und `scripts/deploy-habits.sh` in henemm-infra (Portal-Schritte, Tabelle `server.env`, Tür vorab, Sicherung, Konnektor).
- Betriebsstapel (B1) in henemm-infra: `restock/docker-compose.yml`, `scripts/deploy-restock.sh`, `docs/restock-runbook.md`, `scripts/restore-test-restock.sh`, `tests/test_restock_konfiguration.py`.
- Vorgaben für das Recht: Spec `claude-kontozustand.md` (AC-12, T23) und `claude-einstellungen.md` (T20), die das Recht ausdrücklich an B2 verwiesen haben.
- Kontext und Analyse: `docs/context/feat-296-claude-dienst-inbetriebnahme.md`.

## Dependencies

| Abhängigkeit | Art | Wofür |
|---|---|---|
| B1 (henemm-infra#602) Betriebsstapel, DNS, Zertifikat, nginx, fail2ban | Vorgänger, live | Stapel `restock`, Port 8782, Außenpfade |
| D1–D7 (#281–#287) Dienst | Vorgänger, auf `main` | Umgebungsnamen, Preflight-Liste, Prüfliste |
| A3 (#290) Einstellungsabschnitt | Vorgänger, auf `main` | Anmelde-Taste setzt die Fähigkeit voraus |
| Apple Developer Portal, Team `XK87E2B3VR` | extern, Handarbeit Henning | Fähigkeit, Services ID, zwei Schlüssel |
| Healthy-Habits-Konto (`habits-db`) | vorhanden | Quelle der Tür (gleiches Team, gleiche `sub`) |
| MacBook Pro (`ssh mbp`, Ordner „Downloads“) | vorhanden | Übergabe der `.p8`-Dateien ohne Chat |
| Workflow `testflight.yml` (`dry_run`) oder Archiv auf MacBook Pro | vorhanden | Signatur-Nachweis |
| claude.ai (Konnektor, Henning) | extern | Verbinden und Abnahme |
| Leitstand MacBook Pro (Simulator) | andere Sitzung | Abnahme mit Simulator-Stand |
| E1 (#297) | Nachfolger | schaltet die Verbindung für TestFlight ein |

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine neue; ADR-0001 (`docs/adr/0001-claude-verbindung.md`) bleibt gültig.
- **Rationale:** Betrieb und Konfiguration nach dem erprobten Muster von Healthy Habits; es fällt keine neue Grundsatzentscheidung. Technische Entscheidungen dieses Schritts:

| Frage | Entscheidung | Alternative (verworfen) |
|---|---|---|
| #314 vor der Inbetriebnahme | Variante V2: Teil 3 (`log_error_verbosity = terse`, Datenschutz) wird hier erledigt; Teil 1 und 2 bleiben offen mit nginx-Beleg | V1 ganz vorab (0,5–1 Tag Code, ohne Gewinn hinter nginx); V3 ganz offen (Abschrift-Inhalte könnten im Postgres-Log stehen) |
| Übergabe der `.p8` | Browser-Download auf dem MacBook Pro, Server holt per `ssh mbp` | Chat, Mail, Repo: verboten |
| Signatur-Nachweis | `testflight.yml` mit `dry_run` (Freigabe-Klick des PO in der Umgebung `testflight`) | Rückfall: Archiv auf dem MacBook Pro durch den Leitstand |
| Tür | Wert aus dem vorhandenen Habits-Konto, wenn genau ein Konto existiert und die Team-ID gleich ist | Wert von Henning abfragen: unnötig und gefährdet die Geheimhaltung |

## Scope

**Dazu gehört:** Anleitung und Klicks im Apple-Portal (Fähigkeit an der App-ID, Services ID, SIWA-Schlüssel, APNs-Schlüssel), Übergabe der Schlüssel per `ssh mbp`, Tür vor dem ersten Start, Preflight und Runbook in henemm-infra, Postgres `terse`, erster Start, alle B2-Zeilen der Prüfliste mit Beleg, Gegenprobe der #314-Messung, Sicherung samt Geheimnis-Dateien mit Rückspielprobe, Recht `applesignin` in den Entitlements mit Wächter und Signatur-Nachweis, Konnektor in claude.ai mit Abnahme per `overview`, Vermerke in #310, #311, #314 (Einzelheiten: Abschnitte „Reihenfolge und Abhängigkeiten“ und „Acceptance Criteria“ dieser Spec). **Nicht dazu:** Code-Härtung #314 Teil 1/2, #310, #311 (nur Vermerke), #333, E1 (#297), echte Zustellung eines Weckrufs (prüft E1), jede Änderung am Vertrag oder am Dienstcode.

### Affected Files

| Ort | Datei | Änderung |
|---|---|---|
| Restock | `SmartCart/SmartCart.entitlements` | MODIFY: `com.apple.developer.applesignin` = `["Default"]`, erst nach der Fähigkeit an der App-ID |
| Restock | `scripts/test_claude_folder_targets.py` | MODIFY: Wächter T23 umdrehen (Pflicht im App-Ziel, verboten in Widget- und Teilen-Ziel) |
| Restock | `.github/workflows/testflight.yml` | MODIFY: Prüfschritt zeigt zusätzlich `applesignin` |
| Restock | `scripts/test_testflight_workflow.py` | MODIFY: Strukturtest auf `applesignin` im Prüfschritt |
| Restock | `scripts/test_keine_schluessel_im_repo.py`, `.github/workflows/ci.yml` | CREATE/MODIFY: Wächter T6, in die Liste „Strukturtests (Python)“ |
| Restock | `docs/claude-anmeldung-pruefliste.md` | MODIFY: B2-Zeilen 5, 8, 10, 11, 14–19, 27, 29 mit Beleg abgehakt |
| Restock | `docs/specs/services/claude-kontozustand.md`, `docs/specs/views/claude-einstellungen.md` | MODIFY: Verbot (T23 bzw. T20-Bezug) als aufgehoben vermerkt |
| Restock | `docs/context/projektwissen.md` | MODIFY: ein Absatz mit Verweis auf diese Spec |
| Restock | `docs/artifacts/feat-296-claude-dienst-inbetriebnahme/` | CREATE: Anleitung für das Apple-Portal, Belege ohne Geheimnisse |
| henemm-infra | `scripts/deploy-restock.sh` | MODIFY: `RS_COMMIT` auf aktuellen `main`; Preflight erweitert |
| henemm-infra | `docs/restock-runbook.md` | MODIFY: Abschnitt 4 mit vollständiger Namensliste, neuer Portal-Abschnitt, `terse` |
| henemm-infra | `restock/docker-compose.yml` | MODIFY: `-c log_error_verbosity=terse` im Postgres-Start |
| henemm-infra | `tests/test_restock_konfiguration.py` | MODIFY: Pflichtnamen, Gruppen, `terse` |
| Server (nicht im Repo) | `restock/secrets/server.env`, `restock/secrets/db-password`, `restock/secrets/*.p8` | CREATE: Dateien 600, Ordner 700, nur Namen prüfen |

### Estimated Changes

- Dateien: rund 11 im Restock-Repo, 4 in henemm-infra.
- Zeilen: etwa +150/-20 Restock (ohne Anleitung), +120/-15 henemm-infra. Kein Dienstcode.

## Implementation Details

### Reihenfolge und Abhängigkeiten

1. **Ohne Henning:** henemm-infra (Preflight, Runbook, `terse`, Tests) und Restock (Prüfschritt `testflight.yml`, Strukturtest, Wächter T23 als Entwurf, der erst mit dem Recht grün werden darf); Anleitung für das Apple-Portal in einfacher Sprache (Seite, Knopf, Name, was Henning danach gibt und auf welchem Weg).
2. **Henning:** erst jetzt per Rückfrage mit Kontext. Er setzt (a) die Fähigkeit „Sign in with Apple“ an `com.johannesemmrich.Restock` (nur auf sein ausdrückliches Wort), (b) die Services ID `com.johannesemmrich.Restock.claude` mit Domain `restock.henemm.com` und Rückweg `https://restock.henemm.com/oauth/apple/return`, (c) einen eigenen SIWA-Schlüssel mit Restock als Primary App ID (dieselbe wie die Services ID, sonst `invalid_client`), (d) einen APNs-Schlüssel für Sandbox und Production. Die `.p8`-Dateien lädt er im Browser auf dem MacBook Pro in „Downloads“.
3. **Server:** `.p8` per `ssh mbp` holen (Zuordnung über die Key-ID im Dateinamen; es liegen dort ältere Schlüssel), `restock/secrets` im Staging-Modus anlegen (Geheimnisschutz des Workflows nur für diese Schritte lockern, danach entfernen), Tür aus `habits-db`.
4. **Erster Start** über `deploy-restock.sh`; Prüfliste per `curl` und nginx-Protokoll.
5. **Sicherung** samt `restock/secrets`, Rückspielprobe `restore-test-restock.sh`.
6. **Recht in den Entitlements** (erst nach 2(a)), Wächter T23 scharf, Signatur-Nachweis.
7. **Konnektor** in claude.ai (Henning), Abnahme in frischer Sitzung.
8. **Vermerke** in #310, #311, #314.

Zwingend: 2(a) vor 6; 2 vor 3; 3 vor 4; 4 vor 5 (die Sicherung soll den gefüllten Stand tragen); 4 vor 7.

### Umgebungsnamen und Preflight

Pflicht: `DATABASE_URL`, `PUBLIC_URL`, `ALLOWED_APPLE_SUBS` (fehlt: der Dienst endet mit Exit 1). Gruppen je alle-oder-keiner:

| Gruppe | Namen | Folge bei keinem / bei Teil |
|---|---|---|
| Apple (6) | `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_CLIENT_IDS`, `APPLE_PRIVATE_KEY`, `APPLE_TOKEN_KEY`, `APPLE_WEB_CLIENT_ID` | keiner: `/auth/apple` 503 |
| OAuth (2) | `OAUTH_COOKIE_KEYS`, `OAUTH_SIGNING_JWK` | keiner: keine Claude-Anmeldung |
| APNs (4) | `APNS_TEAM_ID`, `APNS_KEY_ID`, `APNS_PRIVATE_KEY`, `APNS_TOPIC` | keiner: kein Weckruf; Teil: Exit 1 |

Der Preflight von `deploy-restock.sh` ruft dafür die neue Funktion `check_env_names <datei>` mit der Umgebungsdatei in `restock/secrets` auf; sie prüft nur Namen, nie Werte, und bricht bei fehlender Pflicht oder angebrochener Gruppe ab (die Meldung nennt Namen, keine Werte). Für den Betrieb ist der Sollzustand: alle drei Gruppen vollständig.

### Postgres `terse`

Der Start des Datenbank-Containers enthält `-c log_error_verbosity=terse` (Datenschutz, #314 Teil 3). Festgelegt als Startparameter im Stapel statt als Einstellung an der Datenbank-Rolle (Abweichung von der Analyse-Formulierung): so steht der Wert versioniert in `docker-compose.yml`, gilt für jede Verbindung und überlebt eine Rückspielung ohne Rollen-Einstellungen. Das Runbook beschreibt die Gegenprobe per `SHOW log_error_verbosity` im laufenden Container.

### Entitlement und Wächter

`SmartCart/SmartCart.entitlements` erhält `com.apple.developer.applesignin` mit dem Wert `Default`. Die Dateien des Widget-Ziels und des Teilen-Ziels bekommen es nicht. T23 prüft künftig: im App-Ziel Pflicht, in den anderen Zielen verboten. `project.yml` und `project.pbxproj` enthalten das Wort weiterhin nicht (das Recht steht nur in der Entitlements-Datei).

### Signatur-Nachweis

`testflight.yml` mit `dry_run` archiviert mit `-allowProvisioningUpdates`; der Prüfschritt zeigt `applesignin` zusätzlich zu `aps-environment` und App-Gruppen. Der Lauf braucht den Freigabe-Klick des PO in der Umgebung `testflight`. Rückfall: Archiv auf dem MacBook Pro durch den Leitstand, Prüfung mit `codesign -d --entitlements`. `release-build` bleibt grün.

### Abnahme

Schalter für den Simulator: Die App liest `RSClaudeEnabled` und `RSServiceURL` aus der Info.plist (`ServiceClient.swift`). Der Leitstand baut für die Abnahme einen lokalen Debug-Stand mit `RSClaudeEnabled = true` und `RSServiceURL = https://restock.henemm.com`, ohne Änderung im Repo (Standard bleibt `false`; das Einschalten für TestFlight ist E1). Vor der Abnahme wird dieser Weg im Quelltext bestätigt und als Beleg am Issue vermerkt (AC-12). Der Leitstand (MacBook Pro, herdr-Arbeitsbereich „Leitstand #279“) meldet einen Simulator mit Hennings Apple-Konto am echten Dienst an; Henning verbindet den Konnektor in claude.ai; eine frische Sitzung ruft `overview` auf und erhält die Läden aus dem Simulator-Stand. Auf dem Server gibt es keinen Simulator.

## Test Plan

### Automated Tests (TDD RED)

Rot werden die Python-Strukturtests, die vor der Umsetzung noch den alten Stand prüfen. Dienst-Tests (`server/test/`) ändern sich nicht.

Restock, `scripts/test_claude_folder_targets.py` und `scripts/test_testflight_workflow.py` (laufen in CI im Schritt „Strukturtests (Python)“):

- [ ] T1: GIVEN `SmartCart/SmartCart.entitlements` WHEN gelesen THEN enthält sie `com.apple.developer.applesignin` mit dem Wert `Default` (RED, bis das Recht eingetragen ist).
- [ ] T2: GIVEN die Entitlements von Widget- und Teilen-Ziel, `project.yml` und `project.pbxproj` WHEN durchsucht THEN kommt `applesignin` dort nicht vor (bleibt grün, Wächter; T1 und T2 ersetzen den heutigen `test_no_sign_in_with_apple_capability` in `scripts/test_claude_folder_targets.py`).
- [ ] T3: GIVEN `.github/workflows/testflight.yml` WHEN der Schritt „Check signing (dry run)“ gelesen wird THEN sucht er `applesignin` neben `aps-environment` und `application-groups` (RED, bis der Schritt ergänzt ist).
- [ ] T4: GIVEN `docs/claude-anmeldung-pruefliste.md` WHEN gelesen THEN trägt jede B2-Zeile (5, 8, 10, 11, 14–19, 27, 29) einen Beleg-Vermerk mit Datum und kein „Betrieb (B2)“ steht mehr ohne Beleg (RED bis zur Beleg-Runde; Prüfung nur auf Form, nie auf Werte).
- [ ] T5: GIVEN `docs/specs/services/claude-kontozustand.md` und `docs/specs/views/claude-einstellungen.md` WHEN gelesen THEN vermerken beide das Verbot als aufgehoben durch #296.
- [ ] T6: GIVEN alle versionierten Dateien des Restock-Repos WHEN geprüft THEN ist keine Datei mit Endung `.p8` versioniert, und keine Datei enthält einen Schlüsselblock, also eine Zeile `-----BEGIN … PRIVATE KEY-----`, auf die unmittelbar eine Base64-Zeile mit mindestens 40 Zeichen folgt (Wächter gegen Geheimnisse, neuer Test `scripts/test_keine_schluessel_im_repo.py`, in die CI-Liste „Strukturtests (Python)“; Erwähnungen wie `AuthKey_*.p8` in Doku und Workflows sind erlaubt; bleibt grün).

henemm-infra, `tests/test_restock_konfiguration.py`:

- [ ] T7: GIVEN `scripts/deploy-restock.sh` WHEN gelesen THEN steht `RS_COMMIT` auf 40 Hexzeichen, die nicht der alte D1-Stand `501c852…` sind (RED); fachlich muss der Commit auf `main` des Restock-Repos liegen und D1–D7 enthalten (in der Umsetzung per `git merge-base --is-ancestor` geprüft und am Issue belegt).
- [ ] T8: GIVEN das Skript WHEN gelesen THEN prüft der Preflight `ALLOWED_APPLE_SUBS` als Pflicht und die Gruppen Apple (6 Namen), OAuth (2 Namen), APNs (4 Namen) je alle-oder-keiner, alle Namen exakt wie in der Tabelle oben (RED).
- [ ] T9: GIVEN der Preflight WHEN die neue Funktion `check_env_names <datei>` gegen Muster-Dateien in einem Wegwerf-Ordner läuft (der Test lädt das Skript per `source`; `main` läuft nur bei direktem Aufruf, Schutz `[[ "${BASH_SOURCE[0]}" == "$0" ]]`; die Funktion liest nur Namen links vom `=`) THEN endet er bei fehlender Pflicht, bei Teil-Gruppe und bei voller Konfiguration mit den erwarteten Ergebnissen, und keine Ausgabe enthält einen Wert (RED).
- [ ] T10: GIVEN `restock/docker-compose.yml` WHEN geparst THEN enthält der Postgres-Start `log_error_verbosity=terse` neben `shared_buffers=128MB` und `max_connections=20` (RED).
- [ ] T11: GIVEN `docs/restock-runbook.md` WHEN gelesen THEN nennt Abschnitt 4 alle 15 Namen aus „Umgebungsnamen und Preflight“ (die 3 Pflichtnamen aus dem Text und die 12 Namen der Gruppentabelle) und zusätzlich `HOST` und `PORT` als optional mit Vorgabe und ein Abschnitt zum Apple-Portal mit Services ID, Rückweg und Primary App ID enthält keine Werte (RED).
- [ ] T12: GIVEN alle versionierten Dateien von henemm-infra (`git ls-files`) WHEN geprüft THEN ist keine Datei unter `restock/secrets/` und keine `.p8`-Datei versioniert, und keine Datei enthält einen Schlüsselblock wie in T6 (neuer Test in `tests/test_restock_konfiguration.py`; der bestehende `test_runbook_und_gitignore` mit `secrets/` in `restock/.gitignore` bleibt; bleibt grün).

Handprüfung mit Beleg am Issue (kein CI):

- [ ] T13: GIVEN der laufende Dienst WHEN die Anfragen der #314-Messung (`Host: a?b`, `Host: a#b`, `Host: a/b`, `Host: a b`, Methode `post`, Methode `TRACK`) gesendet werden THEN stimmt das Ergebnis mit der Messung der Analyse überein (302 der Standard-Site, 400 durch nginx, `TRACK` wird an den Dienst durchgereicht) und die Antwort des Dienstes auf `TRACK` ist ein 4xx ohne Inhalt und ohne Fehlerbild; der genaue Status wird als Beleg in #314 festgehalten.
- [ ] T14: GIVEN der laufende Datenbank-Container WHEN `SHOW log_error_verbosity` gefragt wird THEN lautet die Antwort `terse`.

## Acceptance Criteria

- **AC-1 (Apple-Portal):** GIVEN die Anleitung in einfacher Sprache und Hennings Wort WHEN er im Portal (Team `XK87E2B3VR`) klickt THEN gibt es die Fähigkeit „Sign in with Apple“ an `com.johannesemmrich.Restock`, die Services ID `com.johannesemmrich.Restock.claude` (Domain `restock.henemm.com`, Rückweg `https://restock.henemm.com/oauth/apple/return`), einen eigenen SIWA-Schlüssel mit Restock als Primary App ID und einen APNs-Schlüssel für Sandbox und Production. Ohne sein ausdrückliches Wort wird an der App-ID nichts geändert.
- **AC-2 (Übergabe):** GIVEN die heruntergeladenen `.p8` auf dem MacBook Pro WHEN der Server sie holt THEN geschieht das nur per `ssh mbp` in `restock/secrets` (Dateien 600), nie über Chat, Issue oder Repo; AC-1 und die Belege nennen nur Namen und Key-IDs.
- **AC-3 (Tür):** GIVEN genau ein Konto in `habits-db` mit gleicher Team-ID WHEN `server.env` angelegt wird THEN steht `ALLOWED_APPLE_SUBS` mit dessen Kennung dort, bevor der Dienst das erste Mal startet; der Wert wird nie ausgegeben. Gibt es nicht genau ein Konto, hält der Ablauf an und es wird nicht geraten.
- **AC-4 (Preflight und Stand):** GIVEN `deploy-restock.sh` WHEN `server.env` eine Pflicht fehlt oder eine Gruppe nur zum Teil gefüllt ist THEN bricht das Skript vor dem Bau ab und nennt nur Namen (T7–T9).
- **AC-5 (Postgres):** GIVEN der Stapel WHEN er läuft THEN steht `log_error_verbosity` auf `terse`, im Stapel festgehalten und am laufenden Container belegt (T10, T14).
- **AC-6 (Erster Start):** GIVEN die Schritte 1–3 WHEN `deploy-restock.sh` läuft THEN meldet `https://restock.henemm.com/health` 200 und `/mcp` ohne Token 401 mit `WWW-Authenticate` samt `resource_metadata`.
- **AC-7 (Prüfliste):** GIVEN der laufende Dienst WHEN jede B2-Zeile der Prüfliste (5, 8, 10, 11, 14–19, 27, 29) geprüft wird THEN steht an der Zeile ein Beleg mit Datum (Befehl und Kurzergebnis, keine Werte), darunter: Netz 160.79.104.0/21 mit IPv4-Adresse unter der öffentlichen Adresse (14), fail2ban-Ausnahme für claude.ai wirksam (15, `fail2ban-client get nginx-limit-req ignoreip`), `/.well-known/*` direkt durchgereicht (16), `Host` und `X-Forwarded-Proto` gesetzt (17), SSE-Einstellungen für `= /mcp` (18), User-Agent im Zugriffsprotokoll (19), Services ID verifiziert und als `APPLE_WEB_CLIENT_ID` eingetragen (27), vereinzeltes 400 als Nicht-Fehler (29), CIMD-Adresse und Rücksprung am echten Lauf (5), `PUBLIC_URL` gleich der in Claude eingetragenen Adresse (8), 5 Minuten Wartezeit nach Änderungen (10) und die von claude.ai gesendete MCP-Revision (11). Zeile 27 ist erst mit dem verbundenen Konnektor (AC-12) belegt.
- **AC-8 (Gegenprobe #314):** GIVEN der laufende Dienst WHEN die Anfragen aus T13 gesendet werden THEN stimmt jede mit der Messung vom 2026-12-07 überein; das Ergebnis steht als Beleg in #314 (Teil 1/2 bleiben offen, mit nginx-Beleg).
- **AC-9 (Sicherung):** GIVEN der gefüllte Stapel WHEN die Sicherung läuft THEN enthält der allgemeine Snapshot `restock/secrets` samt `.p8`-Dateien und der Snapshot `restock` den Dump; `restore-test-restock.sh` spielt zurück und meldet Erfolg (Beleg am Issue, ohne Werte).
- **AC-10 (Recht):** GIVEN die Fähigkeit an der App-ID (AC-1) WHEN das Recht eingetragen wird THEN steht `com.apple.developer.applesignin` = `["Default"]` nur in `SmartCart/SmartCart.entitlements`; T1 und T2 sind grün. Wurde die Fähigkeit nicht gesetzt, wird das Recht nicht eingetragen.
- **AC-11 (Signatur-Nachweis) (nachgelagert):** GIVEN das Recht WHEN `testflight.yml` mit `dry_run` läuft (Freigabe-Klick PO) oder das Archiv auf dem MacBook Pro gebaut wird THEN zeigt die Zusammenfassung `applesignin` im App-Ziel und in keiner Erweiterung, `TeamIdentifier=XK87E2B3VR` und die App-Gruppen; `release-build` ist grün; das Paket der laufenden Prüfung 1.0.1 bleibt unverändert. Rückfall bei fehlendem Freigabe-Klick: Archiv durch den Leitstand.
- **AC-12 (Konnektor und Abnahme):** GIVEN der laufende Dienst und der verbundene Konnektor in claude.ai (Henning) WHEN eine frische Sitzung `overview` aufruft THEN liefert es die Läden aus dem Simulator-Stand des Leitstands (MacBook Pro); der Beleg steht am Issue.
- **AC-13 (Vermerke):** GIVEN die Issues #310, #311, #314 WHEN B2 abgeschlossen ist THEN trägt jedes einen Kommentar: #310 folgenlos bei genau einer erlaubten Kennung, nötig vor einer zweiten; #311 wirkt erst mit eingeschalteter Verbindung, vor E1; #314 Teil 3 erledigt, Teil 1/2 offen mit nginx-Beleg.
- **AC-14 (Grenzen):** GIVEN der Abschluss WHEN der Diff beider Repos geprüft wird THEN enthält er keine Geheimnis-Werte, keinen Dienstcode, keine Änderung an #333 oder E1, und der Staging-Modus des Geheimnisschutzes ist wieder entfernt.

## Definition of Done

- [ ] AC-1 bis AC-14 erfüllt, jeder Beleg am Issue #296 (ohne Geheimnis-Werte). Abhängigkeit: AC-1, AC-2 und AC-12 brauchen Henning (Apple-Portal, claude.ai) und AC-12 den Leitstand-Simulator; ohne sie bleibt das Issue offen.
- [ ] T1–T6 grün in der Restock-CI („Strukturtests (Python)“), T7–T12 grün in den Tests von henemm-infra; T13 und T14 als Handprüfung belegt.
- [ ] Änderungen beider Repos auf `main`, der Dienst läuft auf dem Stand von `RS_COMMIT`.
- [ ] Vermerke in #310, #311, #314 geschrieben (AC-13).
- [ ] Die Anleitung für das Apple-Portal steht mit ihrem Wortlaut als Kommentar im Issue #296 (nicht nur als Link), mit nur Namen und Key-IDs.
- [ ] `docs/context/projektwissen.md` mit einem Absatz und Verweis auf diese Spec ergänzt.
- [ ] Staging-Modus des Geheimnisschutzes entfernt (AC-14).
- [ ] Issue #296 end-to-end geschlossen, eigener Arbeitsbereich geschlossen.

## Risiken

- **Primary App ID:** Services ID und SIWA-Schlüssel müssen dieselbe Primary App ID haben, sonst `invalid_client` (Lehre Habits). Die Anleitung nennt es ausdrücklich.
- **Laufende Prüfung 1.0.1:** Die Fähigkeit an der App-ID ändert die App bei Apple. Nur auf Hennings ausdrückliches Wort; das Release-Paket bleibt unverändert.
- **Reihenfolge:** Recht vor Fähigkeit lässt `-allowProvisioningUpdates` die App-ID selbst ändern. AC-10 macht die Fähigkeit zur Vorbedingung.
- **Schlüssel verwechselt:** Auf dem MacBook Pro liegen ältere `AuthKey_*.p8`; Zuordnung nur über die Key-ID aus dem Portal.
- **Tür:** Mehr als ein oder kein Habits-Konto, oder abweichende Team-ID: Ablauf hält an, Rückfrage an Henning nur mit der Sachlage, nie mit dem Wert.
- **Geheimnisschutz des Workflows** sperrt Befehle mit Umgebungsdatei: Staging-Modus nur für die Geheimnis-Schritte, danach entfernen (AC-14).
- **Arbeitsspeicher:** rund 4 GB verfügbar, der Stapel braucht im Leerlauf rund 120 MB (#602); der bestehende Speicher-Check des Preflights (verfügbar mindestens 600 MB, unverändert, nicht Teil dieser Spec) bleibt.
- **Backup-Zeit** 02:45–03:30 Europe/Berlin: kein Deploy.
- **Abnahme** hängt am Leitstand-Simulator und an Henning (Konnektor); ohne beide bleibt AC-12 offen und das Issue wird nicht geschlossen.
- **Cache von claude.ai** (5 Minuten) kann ein Ergebnis verzögern; nach jeder Änderung warten.
- **Weckruf-Fehler** werden im Dienst geschluckt; echte Zustellung prüft erst E1. In B2 gilt nur: APNs-Werte vollständig und der Dienst startet.

## Out of Scope

- #314 Teil 1 (Host-Trenner) und Teil 2 (Großbuchstaben-Methoden): bleiben offen, hinter nginx nicht erreichbar bzw. ohne Inhalt.
- #310 (Tür auch für bestehende Sitzungen) und #311 (App-Abschrift dienstfest): nur Vermerke.
- #333 („Letzter Abgleich“) und E1 (#297): Einschalten für TestFlight.
- Upload, Einreichen und Preise bei Apple; TestFlight-Upload; Änderungen am Dienstcode, am Vertrag oder an den Schemata.
- Tests auf Hennings Geräten.

## Known Limitations

- Die Prüfliste-Belege gelten für den Stand der Inbetriebnahme; später geänderte nginx- oder Apple-Einstellungen sind nicht mit abgedeckt.
- Die echte Zustellung eines Weckrufs ist unbelegt bis E1.
- Eine zweite erlaubte Kennung braucht vorher #310.

## Changelog

- 2026-12-07: Initial spec created
- 2026-12-07: Definition of Done ergänzt, Scope ausgeschrieben, T6, T9, T11, T12 und T13 präzisiert, `terse` als Startparameter begründet, Simulator-Schalter und DoD-Abhängigkeiten ergänzt; Anleitung im Issue, T2-Ersatz und T7-Herkunft präzisiert (Validierung)
- 2026-12-08: AC-11 als nachgelagert markiert (PO-Entscheidung 2026-12-08): Das Archiv auf dem MacBook Pro scheitert ohne Xcode-Konto; der Nachweis läuft per `testflight.yml` mit `dry_run` auf dem gepushten Zweig und steht vor dem Merge am Issue.
