# Adversary Dialog — feat-296-claude-dienst-inbetriebnahme
Spec: docs/specs/services/claude-dienst-inbetriebnahme.md
Datum: 2026-12-08 06:15

## Checkliste
- [x] **AC-1 (Apple-Portal):**  GIVEN die Anleitung in einfacher Sprache und Hennings Wort WHEN er im Portal (Team `XK87E2B3VR`) klickt THEN gibt es die Fähigkeit „Sign in with Apple“ an `com.johannesemmrich.Restock`, die Services ID `com.johannesemmrich.Restock.claude` (Domain `restock.henemm.com`, Rückweg `https://restock.henemm.com/oauth/apple/return`), einen eigenen SIWA-Schlüssel mit Restock als Primary App ID und einen APNs-Schlüssel für Sandbox und Production. Ohne sein ausdrückliches Wort wird an der App-ID nichts geändert.
- [x] **AC-2 (Übergabe):**  GIVEN die heruntergeladenen `.p8` auf dem MacBook Pro WHEN der Server sie holt THEN geschieht das nur per `ssh mbp` in `restock/secrets` (Dateien 600), nie über Chat, Issue oder Repo; AC-1 und die Belege nennen nur Namen und Key-IDs.
- [x] **AC-3 (Tür):**  GIVEN genau ein Konto in `habits-db` mit gleicher Team-ID WHEN `server.env` angelegt wird THEN steht `ALLOWED_APPLE_SUBS` mit dessen Kennung dort, bevor der Dienst das erste Mal startet; der Wert wird nie ausgegeben. Gibt es nicht genau ein Konto, hält der Ablauf an und es wird nicht geraten.
- [x] **AC-4 (Preflight und Stand):**  GIVEN `deploy-restock.sh` WHEN `server.env` eine Pflicht fehlt oder eine Gruppe nur zum Teil gefüllt ist THEN bricht das Skript vor dem Bau ab und nennt nur Namen (T7–T9).
- [x] **AC-5 (Postgres):**  GIVEN der Stapel WHEN er läuft THEN steht `log_error_verbosity` auf `terse`, im Stapel festgehalten und am laufenden Container belegt (T10, T14).
- [x] **AC-6 (Erster Start):**  GIVEN die Schritte 1–3 WHEN `deploy-restock.sh` läuft THEN meldet `https://restock.henemm.com/health` 200 und `/mcp` ohne Token 401 mit `WWW-Authenticate` samt `resource_metadata`.
- [x] **AC-7 (Prüfliste):**  GIVEN der laufende Dienst WHEN jede B2-Zeile der Prüfliste (5, 8, 10, 11, 14–19, 27, 29) geprüft wird THEN steht an der Zeile ein Beleg mit Datum (Befehl und Kurzergebnis, keine Werte), darunter: Netz 160.79.104.0/21 mit IPv4-Adresse unter der öffentlichen Adresse (14), fail2ban-Ausnahme für claude.ai wirksam (15, `fail2ban-client get nginx-limit-req ignoreip`), `/.well-known/*` direkt durchgereicht (16), `Host` und `X-Forwarded-Proto` gesetzt (17), SSE-Einstellungen für `= /mcp` (18), User-Agent im Zugriffsprotokoll (19), Services ID verifiziert und als `APPLE_WEB_CLIENT_ID` eingetragen (27), vereinzeltes 400 als Nicht-Fehler (29), CIMD-Adresse und Rücksprung am echten Lauf (5), `PUBLIC_URL` gleich der in Claude eingetragenen Adresse (8), 5 Minuten Wartezeit nach Änderungen (10) und die von claude.ai gesendete MCP-Revision (11). Zeile 27 ist erst mit dem verbundenen Konnektor (AC-12) belegt.
- [x] **AC-8 (Gegenprobe #314):**  GIVEN der laufende Dienst WHEN die Anfragen aus T13 gesendet werden THEN stimmt jede mit der Messung vom 2026-12-07 überein; das Ergebnis steht als Beleg in #314 (Teil 1/2 bleiben offen, mit nginx-Beleg).
- [x] **AC-9 (Sicherung):**  GIVEN der gefüllte Stapel WHEN die Sicherung läuft THEN enthält der allgemeine Snapshot `restock/secrets` samt `.p8`-Dateien und der Snapshot `restock` den Dump; `restore-test-restock.sh` spielt zurück und meldet Erfolg (Beleg am Issue, ohne Werte).
- [x] **AC-10 (Recht):**  GIVEN die Fähigkeit an der App-ID (AC-1) WHEN das Recht eingetragen wird THEN steht `com.apple.developer.applesignin` = `["Default"]` nur in `SmartCart/SmartCart.entitlements`; T1 und T2 sind grün. Wurde die Fähigkeit nicht gesetzt, wird das Recht nicht eingetragen.
- [ ] **AC-11 (Signatur-Nachweis) (nachgelagert):**  GIVEN das Recht WHEN `testflight.yml` mit `dry_run` läuft (Freigabe-Klick PO) oder das Archiv auf dem MacBook Pro gebaut wird THEN zeigt die Zusammenfassung `applesignin` im App-Ziel und in keiner Erweiterung, `TeamIdentifier=XK87E2B3VR` und die App-Gruppen; `release-build` ist grün; das Paket der laufenden Prüfung 1.0.1 bleibt unverändert. Rückfall bei fehlendem Freigabe-Klick: Archiv durch den Leitstand. — NACHGELAGERT
- [x] **AC-12 (Konnektor und Abnahme):**  GIVEN der laufende Dienst und der verbundene Konnektor in claude.ai (Henning) WHEN eine frische Sitzung `overview` aufruft THEN liefert es die Läden aus dem Simulator-Stand des Leitstands (MacBook Pro); der Beleg steht am Issue.
- [x] **AC-13 (Vermerke):**  GIVEN die Issues #310, #311, #314 WHEN B2 abgeschlossen ist THEN trägt jedes einen Kommentar: #310 folgenlos bei genau einer erlaubten Kennung, nötig vor einer zweiten; #311 wirkt erst mit eingeschalteter Verbindung, vor E1; #314 Teil 3 erledigt, Teil 1/2 offen mit nginx-Beleg.
- [x] **AC-14 (Grenzen):**  GIVEN der Abschluss WHEN der Diff beider Repos geprüft wird THEN enthält er keine Geheimnis-Werte, keinen Dienstcode, keine Änderung an #333 oder E1, und der Staging-Modus des Geheimnisschutzes ist wieder entfernt.

## Dialog

### Runde 1
**Adversary:**
Testlauf: `qa_gate.py --run` (Linux-Zweig von `scripts/qa-unit-tests.sh`): alle Python-Strukturtests der CI-Liste gruen, 0 Fehlschlaege, 0 uebersprungen (Ausgabe `docs/artifacts/feat-296-claude-dienst-inbetriebnahme/test-run-output.txt`). Die Swift-Unit-Tests laufen auf Linux nicht (Zweig sagt das selbst); sie sind fuer diese Aenderung (nur Entitlements + Python/Doku) nicht einschlaegig, aber ein gruenes Gate beweist hier nichts ueber Swift. henemm-infra: `python3 -m pytest -q tests/test_restock_konfiguration.py` = 24 passed.
Live nachgeprueft (nur lesend): `/health` 200; `POST /mcp` ohne Token 401 mit `www-authenticate ... resource_metadata="https://restock.henemm.com/.well-known/oauth-protected-resource/mcp"`; `SHOW log_error_verbosity` = terse; `fail2ban-client get nginx-limit-req ignoreip` enthaelt 160.79.104.0/21; Host `a?b`/`a#b` 302, `a/b`/`a b` 400, Methode `post` 400, `TRACK /health` 400 ohne Inhalt (nosniff); nginx-Site: `location = /mcp` mit `proxy_http_version 1.1`, `proxy_buffering off`, `proxy_read_timeout 3600s`, `proxy_set_header Host`/`X-Forwarded-Proto` in jeder Dienst-location, eigene `location =` fuer die zwei `.well-known`-Pfade; DNS: nur A-Eintrag, kein AAAA; `restock/secrets` Ordner 700, vier Dateien 600, ACL-Maske `---` (Zusatznutzer `claude-security` effektiv ohne Zugriff), Namen: zwei `AuthKey_*.p8`, `db-password`, Umgebungsdatei.
Angriffe: (1) Wachter T6 mit einzeiliger Form mit maskierten Zeilenumbruechen (Backslash-n) (so schreibt das Runbook den Schluessel in die Umgebungsdatei vor) -> NICHT erkannt (F001). (2) `check_env_names` mit CRLF, `export`-Praefix, Leerzeichen um `=`, leerem Wert in Anfuehrungszeichen, fehlender Datei, nur Pflicht ohne Gruppen -> alles fail-closed bis auf `X=""` (F005). (3) Bind-Mount der Container: Quelle liegt im infra-Worktree, `restock/secrets` existiert dort nicht mehr (F002). (4) `RS_COMMIT` gegen `origin/main` (F003). (5) `qa-unit-tests.sh`: Shebang zsh -> bash, `cd` nach oben verlegt (F004). (6) Diffs beider Repos nach Schluesselbloecken, base64-Strings >= 60 Zeichen, Apple-Kennungen, Datenbank-URLs, JWK-Feld `d`: keine Treffer; `.claude/staging` existiert in keinem der drei Pfade.
**Implementierer:** (nicht sichtbar, Kontext isoliert; Antworten stammen aus den Belegen in Issue #296 und dem Code)

### Runde 2
**Adversary:**
Nachbohren statt Uebernehmen: AC-9 (Snapshot nicht direkt auflistbar, Geheimnisschutz sperrt `restic ls`): `backup.sh` Zeilen 286-287 haengen `restock/secrets` an `SECRET_FILES`, Zeile 366 gibt `"${SECRET_FILES[@]}"` an das allgemeine `restic backup`; `/home/hem/backups/backup.log` zeigt den planmaessigen Lauf 2026-12-08 03:00-03:02 (Restock-Dump ok, allgemeiner Snapshot erfolgreich, eigener Restock-Snapshot erfolgreich), zusaetzlich der Handlauf mit Rueckspielprobe aus dem Issue. Das ist ein belastbarer indirekter Beleg (Code-Pfad + zwei erfolgreiche Laeufe), kein direkter; ich werte ihn als ausreichend, empfehle aber einen einmaligen `restic ls`-Zaehler (nur Namen) in einer Sitzung ohne Sperre als Nachtrag.
AC-11: Auf dem MacBook Pro liegt noch kein Archiv (`ssh mbp`, nur lesend: keine `*.xcarchive` unter `/tmp/rs-b2-*`); Nachweis ausstehend, laut Auftrag offen und nicht BROKEN. Strukturell belegt ist nur: Eintrag in `SmartCart/SmartCart.entitlements` (Wert `Default` im Array), Widget- und Teilen-Datei ohne das Recht, `project.yml`/`project.pbxproj` ohne das Wort, Pruefschritt in `testflight.yml` sucht `applesignin`. Ob `release-build` (Ad-hoc-Signatur `CODE_SIGN_IDENTITY=-`) mit dem Recht gruen bleibt, zeigt erst die CI; analog zu `aps-environment`/iCloud (beide ebenfalls eingeschraenkt) ist das zu erwarten.
AC-12/AC-1/AC-3: im Issue belegt (overview mit 10 Laeden, `generatedAt 2026-12-08T06:13:14Z`; Services ID, zwei Key-IDs, genau eine Kennung in der Tuer). Ich kann claude.ai und das Apple-Portal nicht selbst aufrufen; indirekt gestuetzt: Dienst startet nur mit `ALLOWED_APPLE_SUBS` (Exit 1 sonst), `/auth/apple` 200 aus dem Simulator laut Beleg, Token 200 und `/mcp` 200 im Zugriffsprotokoll.
macOS-Zweig von `qa-unit-tests.sh`: Inhalt unveraendert (Sperren, Geraetesuche, xcodebuild identisch; `${LOCKS[@]}` statt zsh-`$LOCKS`, leere-Array-Schutz fuer `set -u`), aber Shebang `#!/usr/bin/env bash` statt `#!/bin/zsh` und `cd` an den Anfang: funktional gleichwertig (kein zsh-Sonderfall mehr), jedoch auf dem Mac in dieser Sitzung nicht ausgefuehrt (F004). `ci.yml`: nur zwei Dateien in der Strukturtest-Liste ergaenzt, `test_testflight_workflow.py` braucht PyYAML (Schritt installiert es) und `plutil` nur optional (`shutil.which`).
**Adversary, Nachpruefung der Fixes (Koordinator-Runde 2):**
- F001 behoben: `scripts/test_keine_schluessel_im_repo.py` (6 Tests gruen) erkennt jetzt die einzeilige Form mit Backslash-n (`ESCAPED`, Nutzlast >= 40 Zeichen) und private JWKs (`kty` plus `d` >= 40 Zeichen, auch mit maskierten Anfuehrungszeichen); Gegenproben (Kopfzeile ohne Nutzlast, kurze Nutzlast, Platzhalter, oeffentlicher JWK, `d` ohne `kty`) bleiben ohne Treffer, das Repo selbst ist weiterhin sauber. Rest-Luecke (LOW): der gleichartige Pruefer `_key_blocks` in `tests/test_restock_konfiguration.py` (T12, infra) kennt nur die Zeilenform.
- F005 behoben: Probe mit Wegwerf-Dateien: `NAME=""` und `NAME=''` brechen den Preflight jetzt ab (nur Namen in der Meldung), `NAME="v"` ergibt rc=0.
- F002 gemildert: im infra-Worktree liegt `restock/secrets` als Symlink auf den Hauptordner (untracked). Die Bind-Quelle ist damit wieder aufloesbar. Risiko: `restock/.gitignore` hat nur `secrets/` (Verzeichnis-Muster), `git check-ignore` meldet den Symlink als NICHT ignoriert, ein `git add -A` wuerde ihn einchecken. Der Test `test_runbook_und_gitignore` ist mit Symlink rot (25 passed, 1 failed, erwartet). In einer Kopie ohne Symlink: 25 Tests gruen inklusive `test_runbook_und_gitignore` (der verbleibende rote `test_keine_geheimnisse_versioniert` in meiner Kopie ist ein Artefakt: dort ist `git ls-files` leer). Der Symlink muss vor dem Commit entfernt werden; endgueltige Loesung bleibt der Neustart aus main (am Issue belegen).
- F003 als bewusst akzeptiert (Laufzeitcode in `server/` unveraendert seit 04ca3a7).
- AC-11: Archiv auf dem MacBook Pro scheiterte (kein Xcode-Konto); Nachweis jetzt per `testflight.yml` dry_run auf dem gepushten Zweig mit Freigabe-Klick des PO. Weiterhin offen, nicht BROKEN; vor dem Merge zu belegen.
**Implementierer:** (nicht sichtbar)

### Runde 3 (Nachpruefung nach Aufsetzen auf origin/main a9d270a)
**Adversary:** Konfliktaufloesung geprueft. `git diff origin/main` fuer `docs/context/projektwissen.md` ist rein additiv (+2 Zeilen, der B2-Absatz), `scripts/test_claude_folder_targets.py` nur additiv bzw. die geplante Umkehr von T23 (Import `plistlib`, Docstring-Zusatz, T1/T2, neue Klasse `ClaudeCommissioningTests`); die A6-Inhalte von main (Absatz und Testklasse) sind unveraendert erhalten, keine Konfliktmarker. `scripts/qa-unit-tests.sh` (Linux-Zweig) laeuft vollstaendig gruen: alle Strukturtests OK, 0 Fehlschlaege, 0 uebersprungen. Nichts Neues, Verdict unveraendert.

### Runde 4 (Nachpruefung Fix des Pruefschritts, Zweig fix-296-signing-check)
**Adversary:** Nach #336 in main: dry_run 48015346994 = success (Archiv mit `-allowProvisioningUpdates` und Export gelangen, das Profil kennt jetzt das Recht). Der Pruefschritt zeigte keine Entitlements, weil `2>&1` die stderr-Zeile "Executable=..." in `plutil` leitete. Der Fix (`.github/workflows/testflight.yml:68`: `codesign -d --entitlements - --xml "$b" 2>/dev/null | plutil -p - | grep ...`) ist der uebliche Weg, `scripts/test_testflight_workflow.py` (10 Tests, 0 Fehlschlaege) prueft zusaetzlich, dass in der Zeile kein `2>&1` steht; `scripts/qa-unit-tests.sh` Linux-Zweig gruen. Nur diese zwei Dateien sind geaendert. Restrisiken (LOW): (a) Der Fix ist nur strukturell geprueft; ob `--entitlements - --xml` auf dem Runner die Eintraege liefert, zeigt erst der naechste dry_run. (b) `|| true` am Zeilenende laesst den Schritt auch bei leerer Ausgabe gruen; die leere Zusammenfassung ist das einzige Signal, `plutil`-Fehler landen nur im Log. (c) T3 prueft das Wort `--xml` nicht. Verdict unveraendert: AC-11 bleibt AMBIGUOUS/offen, bis die Zusammenfassung des naechsten dry_run `applesignin` im App-Ziel, keinen Treffer in Widget und Teilen-Erweiterung, `TeamIdentifier=XK87E2B3VR` und die App-Gruppen zeigt.

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`). Handpruefung der Felder, die die Aenderung neu schreibt: `com.apple.developer.applesignin` (einzige Schreibstelle `SmartCart/SmartCart.entitlements`; Bedingung davor: Faehigkeit an der App-ID, laut Issue von Henning gesetzt; Test fuer diesen Weg: `test_sign_in_with_apple_in_app_target` und `test_no_sign_in_with_apple_outside_app_target`), `RS_COMMIT` (einzige Schreibstelle `scripts/deploy-restock.sh`; Test `test_rs_commit...` in `tests/test_restock_konfiguration.py`), `log_error_verbosity` (einzige Schreibstelle `restock/docker-compose.yml`; Test T10 und Handpruefung `SHOW log_error_verbosity` = terse).

## Verdict

## Findings

Finding:
  ID: F001
  Severity: MEDIUM
  Category: edge_case
  Code reference: /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_keine_schluessel_im_repo.py:25
  Description: `key_blocks` meldet nur eine BEGIN-Zeile, auf die in der NAECHSTEN Zeile eine Base64-Zeile folgt. Probe mit Hilfsfunktion der Datei: normaler Block, CRLF und eingerueckter Block werden erkannt, die einzeilige Form mit maskierten Zeilenumbruechen (Backslash-n) ergibt `[]`. Genau diese Form schreibt das Runbook fuer den Apple- und den APNs-Schluessel in die Umgebungsdatei vor; ein JWK-Feld wird ebenfalls nie erkannt.
  Spec requirement: T6 / AC-14 — kein Schluesselblock im Repo (Wortlaut von T6 deckt nur die Zeilenform ab, daher keine Spec-Verletzung, aber eine Luecke im Zweck "Waechter gegen Geheimnisse")
  Conflict: Wuerde jemand die Umgebungsdatei oder eine Kopie davon einchecken, schluege der Waechter nicht an.
  Remediation: Zusaetzlich auf BEGIN-Marke gefolgt von Backslash-n oder Base64 in derselben Zeile pruefen und `"kty"` mit `"d"` (JWK); Test mit synthetischem Beispiel.

Finding:
  ID: F002
  Severity: MEDIUM
  Category: regression
  Code reference: /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/restock/docker-compose.yml:84
  Description: Der laufende Stapel wurde aus dem infra-Worktree gestartet. `docker inspect restock-db` zeigt die Bind-Quelle des Datenbank-Passworts unter `/home/hem/henemm-infra/.claude/worktrees/restock-b2-296/restock/secrets/db-password`; dieser Ordner existiert dort heute nicht (nur `docker-compose.yml` und `.gitignore`), die echten Geheimnisse liegen unter `/home/hem/henemm-infra/restock/secrets`. Die Compose-Labels zeigen ebenfalls auf den Worktree.
  Spec requirement: Definition of Done — "Aenderungen beider Repos auf main, der Dienst laeuft auf dem Stand von RS_COMMIT"
  Conflict: Bis zum Neustart aus main kann ein Neustart von Docker oder des Rechners (restart: unless-stopped) den Datenbank-Container nicht mehr starten, und nach dem Aufraeumen des Worktrees verweisen alle Compose-Befehle ins Leere.
  Remediation: Nach dem Merge zeitnah `deploy-restock.sh` aus main, danach `docker inspect` auf Bind-Quellen und Labels pruefen und am Issue belegen; vor Abschluss des Issues nicht den Worktree entfernen.

Finding:
  ID: F003
  Severity: LOW
  Category: spec_violation
  Code reference: /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/scripts/deploy-restock.sh:20
  Description: `RS_COMMIT` steht auf 04ca3a7 (main vom 2026-12-07). `origin/main` ist inzwischen a9d270a (#334, #335); in `server/` aendern die beiden Commits nur `dev-up.sh`, `dev-fixture.ts` und einen Test, kein Laufzeitcode.
  Spec requirement: T7 — RS_COMMIT auf aktuellen main, D1-D7 enthalten
  Conflict: Nicht mehr der aktuelle main; funktional gleich, aber der Kommentar "Stand ... 2026-12-07" ist ab jetzt veraltet.
  Remediation: Entweder bewusst so lassen und im Merge-Kommentar vermerken (Laufzeitcode identisch) oder auf a9d270a anheben und neu ausrollen.

Finding:
  ID: F004
  Severity: LOW
  Category: anti_pattern
  Code reference: /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/qa-unit-tests.sh:1
  Description: Der Auftrag nennt den macOS-Zweig unveraendert. Inhaltlich stimmt das (Sperren, Geraetesuche, xcodebuild identisch), aber Shebang wechselte von zsh auf `/usr/bin/env bash` (macOS: bash 3.2), die Array-Behandlung wurde angepasst und `cd` steht nun vor den Sperren. Auf dem Mac in dieser Sitzung nicht ausgefuehrt. Zudem endet der Linux-Zweig mit Exit 0, ohne Swift-Tests zu fahren (Zeile 38 sagt es nur im Text).
  Spec requirement: Auftrag — macOS-Zweig gleich lassen
  Conflict: Nicht byte-gleich; ein Fehler in bash 3.2 faende sich erst beim naechsten Mac-Lauf. Ein gruenes Linux-Gate kann Swift-Aenderungen durchlassen.
  Remediation: Einmal `scripts/qa-unit-tests.sh` auf iMac/MacBook Pro laufen lassen und das am Issue vermerken; bei Swift-Aenderungen das Gate nicht auf Linux akzeptieren.

Finding:
  ID: F005
  Severity: LOW
  Category: edge_case
  Code reference: /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/scripts/deploy-restock.sh:51
  Description: `check_env_names` wertet `NAME=""` (nur Anfuehrungszeichen) als gesetzt; Probe mit Wegwerf-Datei ergibt rc=0. Fail-closed dagegen: `export NAME=`, Leerzeichen um `=`, fehlende Datei.
  Spec requirement: AC-4 — Pflicht fehlt oder Gruppe nur zum Teil gefuellt -> Abbruch
  Conflict: Ein leerer Wert in Anfuehrungszeichen passiert den Preflight; der Dienst beendet sich dann selbst mit Exit 1 (kein stiller Fehlbetrieb).
  Remediation: Anfuehrungszeichen vor der Leerpruefung abstreifen oder als bewusst belassen im Runbook vermerken.

Finding:
  ID: F006
  Severity: LOW
  Category: anti_pattern
  Code reference: /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.claude/commands/70-deploy.md:75
  Description: Der Diff gegen 04ca3a7 enthaelt vier Aenderungen an `.claude/commands/*.md` (Plugin-Version 4.45.0 -> 4.45.1 in der Fusszeile), die nichts mit #296 zu tun haben; ebenso entfielen mit dieser Aenderung die Bereichswaechter `test_ci_unchanged` und `test_scope` aus #109 (im Docstring und im Projektwissen vermerkt, fachlich noetig, da `ci.yml` jetzt geaendert wird).
  Spec requirement: AC-14 — Diff ohne fremde Aenderungen
  Conflict: Rauschen im Diff; keine Geheimnisse und kein Dienstcode.
  Remediation: Die vier Dateien aus dem Commit ausnehmen oder getrennt committen.

## Confirmations

Confirmation:
  AC: AC-1
  Code reference: /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/artifacts/feat-296-claude-dienst-inbetriebnahme/apple-portal-anleitung.md:1
  Evidence: Anleitung steht im Wortlaut im Issue, PO-Wort fuer Schritt A am 2026-12-07 20:16 UTC; Services ID und beide Key-IDs sind in der Umgebung eingetragen (laut Issue), Apple-Anmeldung `POST /auth/apple` 200 aus dem Simulator; Portal selbst nicht einsehbar (indirekt).
  Status: CONFIRMED

Confirmation:
  AC: AC-2
  Code reference: /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/docs/restock-runbook.md:62
  Evidence: Runbook beschreibt Uebergabe nur per `ssh mbp`; live: Ordner 700, vier Dateien 600, ACL-Maske `---`; nur Key-IDs in den Belegen.
  Status: CONFIRMED

Confirmation:
  AC: AC-3
  Code reference: /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/scripts/deploy-restock.sh:35
  Evidence: `ALLOWED_APPLE_SUBS` ist Pflichtname im Preflight; Kennzahl "genau 1 Kennung aus habits-db" laut Issue-Beleg, Wert nirgends in Diff oder Artefakten.
  Status: CONFIRMED

Confirmation:
  AC: AC-4
  Code reference: /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/scripts/deploy-restock.sh:44
  Evidence: `check_env_names` laeuft im Preflight vor dem Bau (Zeile 97); Proben: fehlende Pflicht und Teilgruppe brechen ab, volle Konfiguration und "nur Pflicht" rc=0, Ausgabe nur Namen; 24 Tests gruen. Randfall F005.
  Status: CONFIRMED

Confirmation:
  AC: AC-5
  Code reference: /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/restock/docker-compose.yml:20
  Evidence: Startparameter `log_error_verbosity=terse`; live `SHOW log_error_verbosity` = terse.
  Status: CONFIRMED

Confirmation:
  AC: AC-6
  Code reference: /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/scripts/deploy-restock.sh:156
  Evidence: live `/health` 200, `POST /mcp` 401 mit `resource_metadata`; Container `restock-server:04ca3a7` und `restock-db` laufen seit rund 9 Stunden (Risiko F002).
  Status: CONFIRMED

Confirmation:
  AC: AC-7
  Code reference: /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/claude-anmeldung-pruefliste.md:20
  Evidence: Alle zwoelf B2-Zeilen tragen "Beleg (B2, 2026-12-07)", Strukturtest `test_b2_rows_carry_dated_evidence` gruen; serverseitige Zeilen 14-18 live nachgeprueft (A ohne AAAA, ignoreip, location-Eintraege); 5, 8, 11, 27, 29 stuetzen sich auf den echten Lauf aus dem Issue.
  Status: CONFIRMED

Confirmation:
  AC: AC-8
  Code reference: /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/specs/services/claude-dienst-inbetriebnahme.md:1
  Evidence: Gegenprobe heute wiederholt: `a?b`/`a#b` 302, `a/b`/`a b`/`post` 400, `TRACK` 400 ohne Inhalt; Vermerk steht in #314.
  Status: CONFIRMED

Confirmation:
  AC: AC-9
  Code reference: /home/hem/henemm-infra/scripts/backup.sh:287
  Evidence: `restock/secrets` in `SECRET_FILES`, Zeile 366 uebergibt sie an restic; Lauf 2026-12-08 03:00 laut `/home/hem/backups/backup.log` erfolgreich, Handlauf plus Rueckspielprobe laut Issue bestanden. Direkter Snapshot-Inhalt vom Geheimnisschutz gesperrt, daher indirekt; als ausreichend bewertet.
  Status: CONFIRMED

Confirmation:
  AC: AC-10
  Code reference: /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/SmartCart/SmartCart.entitlements:7
  Evidence: Recht als Array mit `Default`; Widget- und Teilen-Entitlements 0 Treffer, `project.yml`/`project.pbxproj` ohne das Wort; `test_sign_in_with_apple_in_app_target` und `test_no_sign_in_with_apple_outside_app_target` (scripts/test_claude_folder_targets.py:150) gruen; Reihenfolge Faehigkeit vor Recht gewahrt (Recht erst im Arbeitsstand nach den Key-IDs).
  Status: CONFIRMED

Confirmation:
  AC: AC-12
  Code reference: /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/testflight.yml:68
  Evidence: Beleg im Issue (overview, 10 Laeden, generatedAt 2026-12-08T06:13:14Z, Simulator-Stand); von mir nicht erneut ausfuehrbar. Der Pruefschritt in testflight.yml zeigt `applesignin` neben `aps-environment` und `application-groups` (Test `test_signing_check_shows_sign_in_with_apple` gruen).
  Status: CONFIRMED

Confirmation:
  AC: AC-13
  Code reference: /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/context/projektwissen.md:80
  Evidence: Kommentare in #310, #311, #314 (je 2026-12-08 06:13 UTC) tragen die geforderten Aussagen; #315 bekam den Mitschnitt-Beleg.
  Status: CONFIRMED

Confirmation:
  AC: AC-14
  Code reference: /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/ci.yml:121
  Evidence: Beide Diffs nach Schluesselbloecken, langen Base64-Strings, Apple-Kennungen, Datenbank-URLs, JWK-Feld durchsucht: keine Treffer (nur Spec-Pruefsummen und Test-Platzhalter "GEHEIMWERT"); kein Dienstcode (nur `server/` unveraendert), `.claude/staging` fehlt in Restock-, infra- und infra-Worktree-Pfad. ci.yml ergaenzt zwei Testdateien (Zeilen 120-121).
  Status: CONFIRMED

## Offen

AC-11 (Signatur-Nachweis): ausstehend. Der Archiv-Nachweis auf dem MacBook Pro laeuft separat; am 2026-12-08 06:20 UTC liegt dort noch kein Archiv. Kein Befund, aber ohne ihn ist die Pruefliste nicht komplett.

Weitere Code-Referenzen zur Abdeckung der geaenderten Dateien:
Code reference: /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_testflight_workflow.py:62
Code reference: /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_claude_folder_targets.py:150
Code reference: /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_keine_schluessel_im_repo.py:25
Code reference: /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/qa-unit-tests.sh:12
Code reference: /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/testflight.yml:68
Code reference: /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/ci.yml:121
Code reference: /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/SmartCart/SmartCart.entitlements:7

═══════════════════════════════════════
VERDICT: AMBIGUOUS
═══════════════════════════════════════
Ambiguous findings (require human review):
  AC-11: Signatur-Nachweis steht aus (testflight.yml dry_run mit Freigabe-Klick des PO auf dem gepushten Zweig; Archiv auf dem MacBook Pro gescheitert, kein BROKEN)
  F002: Uebergangsloesung per untracked Symlink, nicht von .gitignore erfasst; vor dem Commit entfernen, Neustart aus main am Issue belegen

Behoben und geprueft: F001, F005. Akzeptiert: F003. Offen LOW: F004, F006, T12-Pruefer in infra.
Proven points: 13/14 (AC-11 offen)
Tests: Restock alle Strukturtests gruen (0 failed, 0 uebersprungen); infra 25 passed, 1 erwarteter Fehlschlag nur wegen des Uebergangs-Symlinks
Recommendation: dry_run-Beleg nachreichen, Symlink vor Commit entfernen, Neustart aus main belegen; danach VERIFIED.

## Geprüfte Dateien

- sha256:2fe78535aa2348e274d87614a38428271440384a22636ab3e6424b7a05ba1611  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.claude/commands/70-deploy.md
- sha256:e488f972920865c7b1a8f1982107c4e0b4f1aaf28c55b3f76784b2bb8499bdea  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/ci.yml
- sha256:cb9681c947e125a3d09d90449d096af6b64da1741de4b59437f4de0296dde358  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/testflight.yml
- sha256:05b6c15b5e18b5d94ff416f005845a3e243628fc10c4ac277af2dc13d0c716e5  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/SmartCart/SmartCart.entitlements
- sha256:81446e7c1e0383c3c37e0d78a604f12ab8de764a9fbc2363d39be7ce3b557122  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/artifacts/feat-296-claude-dienst-inbetriebnahme/apple-portal-anleitung.md
- sha256:d9f3b2c13fddffa1639ef0b8e29d8b355b95e281bf93ed1ac5c13c3c10494530  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/claude-anmeldung-pruefliste.md
- sha256:ff35415836dca0d082b467c4786863db57ddf5a67dcee4cfa03c6881f463c32a  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/context/projektwissen.md
- sha256:ec3d7083b5790fc3226bd369d4fcc9f3d74b33519ae6d5a0a50cc4f20ddafda0  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/specs/services/claude-dienst-inbetriebnahme.md
- sha256:e635c9a01c83c9ed26cfbfe2c909961f14066763e2b41a5d3b4edaa6d7010030  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/qa-unit-tests.sh
- sha256:b2f1f944595fdca7267ce74ceb0536696af3a18bc61926e4f4b5d5e1d84dd6e1  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_claude_folder_targets.py
- sha256:491dea743822c138874edd3cbd87d1bbc49220dd70be6c60ddcf88d428e89b7a  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_keine_schluessel_im_repo.py
- sha256:b831dfbe8a2e6421ec3c4630ca79981126c466e7a01c1d141494c736cefe2950  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_testflight_workflow.py
- sha256:7d9b869218b764c8dc46eae10b76399cd5d96218565b4dd9324c880abbceabec  /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/docs/restock-runbook.md
- sha256:f190e3dd2e5db8b87c1a698721f4c633915ef99042bfefa1806c7ba189250fde  /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/restock/docker-compose.yml
- sha256:330d436d3e407925b8506a3a65f696a2fd174907275082a5978fcaeaae7984a2  /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/scripts/deploy-restock.sh
- sha256:b274314be9162889bbb71fe165835bccef92ba012dcb3441fdb5f5e5521da4ca  /home/hem/henemm-infra/scripts/backup.sh

## Prüfbasis

- base: 04ca3a7237c80c8db1e23d2fe575bbfe27465932
- blob:339d6cd3c2c3529784fc5e47befe7baf40082bd9  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.claude/commands/70-deploy.md
- blob:407b7662898cc043cb535e39743b3541d183d112  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/ci.yml
- blob:337a32f4785b09eeb1ac39a7026cdc3a13cb9409  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/testflight.yml
- blob:49b33de6a8e7a0dd51c79abf2289aba279b48727  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/SmartCart/SmartCart.entitlements
- blob:ba1a8ba6db9e03db1d48d90500484496663f103e  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/artifacts/feat-296-claude-dienst-inbetriebnahme/apple-portal-anleitung.md
- blob:2905cbc40701841965db3bba4d046a745869462e  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/claude-anmeldung-pruefliste.md
- blob:57aad41dbd696fa640bc323e7d4739b5c6edaff4  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/context/projektwissen.md
- blob:fa9ff278c4d13b19dd36f5020c268380201bf418  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/specs/services/claude-dienst-inbetriebnahme.md
- blob:f10bae8741986633dfdb57f8ee4b43dcf65d5a93  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/qa-unit-tests.sh
- blob:e0e9c1a290b10d745168386230472b28006dcb5e  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_claude_folder_targets.py
- blob:61ac40e47ef2daee0a507dae78e4b7239e097e02  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_keine_schluessel_im_repo.py
- blob:d8b16bbd0e1845c92885ec550808b4ea0e40e0fa  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_testflight_workflow.py
- fp:05cd9af359a2b7df1de860ffe229c8511b97a530f1f4ea1551036db51f269955  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.claude/commands/70-deploy.md
- fp:2d6ac1b5e1804b9556b1736da1997c10473aa7c78453a3ece6a2b224fada7abe  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/ci.yml
- fp:37b386e8be747efa900802d88eb752235448226c6704437dd8ec38a2b2474e32  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/testflight.yml
- fp:668c9f2ce5458d86a52ce9f55dd81daee1f2131e832eaba8a5b218ba8f83b0c5  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/SmartCart/SmartCart.entitlements
- fp:333fc9ca8a14db10e1d06e0791f0ce9151d73406cd8c2709cdb696087dcd5873  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/artifacts/feat-296-claude-dienst-inbetriebnahme/apple-portal-anleitung.md
- fp:24eb0eacb9cf521469ba234d04dfa10c64af629ef349cf9c04bd3012aebeb3d2  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/claude-anmeldung-pruefliste.md
- fp:cfcbd989bb27d700da829de77e3228e2392c0b71e8ff6d6bc71abc8fd5c4f660  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/context/projektwissen.md
- fp:680dfbfa2ccc4ec7787f44fcedeecbd40b596498a8a7d37c55d200add84c531b  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/specs/services/claude-dienst-inbetriebnahme.md
- fp:91f91669bdf9998add1eee2196f53c0e7c131ae2502bab3eb49b1c09e9dc1238  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/qa-unit-tests.sh
- fp:9ad2bcb1f793c0813c8c9df6e89fad276b6b73b75265a14c6e3a911f97bdc68b  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_claude_folder_targets.py
- fp:57c891f69b047f8edf0900aa699c8d6509a79600edcd3f9dc83613078881c61e  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_keine_schluessel_im_repo.py
- fp:2f9a064f4638c5a17f04d2b2f711acce57b0c2bbf24dfad62beb0a0181e918c6  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_testflight_workflow.py

## Geprüfte Dateien

- sha256:2fe78535aa2348e274d87614a38428271440384a22636ab3e6424b7a05ba1611  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.claude/commands/70-deploy.md
- sha256:e488f972920865c7b1a8f1982107c4e0b4f1aaf28c55b3f76784b2bb8499bdea  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/ci.yml
- sha256:cb9681c947e125a3d09d90449d096af6b64da1741de4b59437f4de0296dde358  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/testflight.yml
- sha256:05b6c15b5e18b5d94ff416f005845a3e243628fc10c4ac277af2dc13d0c716e5  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/SmartCart/SmartCart.entitlements
- sha256:81446e7c1e0383c3c37e0d78a604f12ab8de764a9fbc2363d39be7ce3b557122  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/artifacts/feat-296-claude-dienst-inbetriebnahme/apple-portal-anleitung.md
- sha256:d9f3b2c13fddffa1639ef0b8e29d8b355b95e281bf93ed1ac5c13c3c10494530  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/claude-anmeldung-pruefliste.md
- sha256:ff35415836dca0d082b467c4786863db57ddf5a67dcee4cfa03c6881f463c32a  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/context/projektwissen.md
- sha256:ec3d7083b5790fc3226bd369d4fcc9f3d74b33519ae6d5a0a50cc4f20ddafda0  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/specs/services/claude-dienst-inbetriebnahme.md
- sha256:e635c9a01c83c9ed26cfbfe2c909961f14066763e2b41a5d3b4edaa6d7010030  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/qa-unit-tests.sh
- sha256:b2f1f944595fdca7267ce74ceb0536696af3a18bc61926e4f4b5d5e1d84dd6e1  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_claude_folder_targets.py
- sha256:491dea743822c138874edd3cbd87d1bbc49220dd70be6c60ddcf88d428e89b7a  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_keine_schluessel_im_repo.py
- sha256:b831dfbe8a2e6421ec3c4630ca79981126c466e7a01c1d141494c736cefe2950  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_testflight_workflow.py
- sha256:7d9b869218b764c8dc46eae10b76399cd5d96218565b4dd9324c880abbceabec  /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/docs/restock-runbook.md
- sha256:f190e3dd2e5db8b87c1a698721f4c633915ef99042bfefa1806c7ba189250fde  /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/restock/docker-compose.yml
- sha256:330d436d3e407925b8506a3a65f696a2fd174907275082a5978fcaeaae7984a2  /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/scripts/deploy-restock.sh
- sha256:b274314be9162889bbb71fe165835bccef92ba012dcb3441fdb5f5e5521da4ca  /home/hem/henemm-infra/scripts/backup.sh

## Prüfbasis

- base: 04ca3a7237c80c8db1e23d2fe575bbfe27465932
- blob:339d6cd3c2c3529784fc5e47befe7baf40082bd9  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.claude/commands/70-deploy.md
- blob:407b7662898cc043cb535e39743b3541d183d112  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/ci.yml
- blob:337a32f4785b09eeb1ac39a7026cdc3a13cb9409  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/testflight.yml
- blob:49b33de6a8e7a0dd51c79abf2289aba279b48727  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/SmartCart/SmartCart.entitlements
- blob:ba1a8ba6db9e03db1d48d90500484496663f103e  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/artifacts/feat-296-claude-dienst-inbetriebnahme/apple-portal-anleitung.md
- blob:2905cbc40701841965db3bba4d046a745869462e  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/claude-anmeldung-pruefliste.md
- blob:57aad41dbd696fa640bc323e7d4739b5c6edaff4  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/context/projektwissen.md
- blob:fa9ff278c4d13b19dd36f5020c268380201bf418  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/specs/services/claude-dienst-inbetriebnahme.md
- blob:f10bae8741986633dfdb57f8ee4b43dcf65d5a93  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/qa-unit-tests.sh
- blob:e0e9c1a290b10d745168386230472b28006dcb5e  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_claude_folder_targets.py
- blob:61ac40e47ef2daee0a507dae78e4b7239e097e02  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_keine_schluessel_im_repo.py
- blob:d8b16bbd0e1845c92885ec550808b4ea0e40e0fa  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_testflight_workflow.py
- fp:05cd9af359a2b7df1de860ffe229c8511b97a530f1f4ea1551036db51f269955  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.claude/commands/70-deploy.md
- fp:2d6ac1b5e1804b9556b1736da1997c10473aa7c78453a3ece6a2b224fada7abe  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/ci.yml
- fp:37b386e8be747efa900802d88eb752235448226c6704437dd8ec38a2b2474e32  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/testflight.yml
- fp:668c9f2ce5458d86a52ce9f55dd81daee1f2131e832eaba8a5b218ba8f83b0c5  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/SmartCart/SmartCart.entitlements
- fp:333fc9ca8a14db10e1d06e0791f0ce9151d73406cd8c2709cdb696087dcd5873  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/artifacts/feat-296-claude-dienst-inbetriebnahme/apple-portal-anleitung.md
- fp:24eb0eacb9cf521469ba234d04dfa10c64af629ef349cf9c04bd3012aebeb3d2  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/claude-anmeldung-pruefliste.md
- fp:cfcbd989bb27d700da829de77e3228e2392c0b71e8ff6d6bc71abc8fd5c4f660  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/context/projektwissen.md
- fp:680dfbfa2ccc4ec7787f44fcedeecbd40b596498a8a7d37c55d200add84c531b  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/specs/services/claude-dienst-inbetriebnahme.md
- fp:91f91669bdf9998add1eee2196f53c0e7c131ae2502bab3eb49b1c09e9dc1238  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/qa-unit-tests.sh
- fp:9ad2bcb1f793c0813c8c9df6e89fad276b6b73b75265a14c6e3a911f97bdc68b  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_claude_folder_targets.py
- fp:57c891f69b047f8edf0900aa699c8d6509a79600edcd3f9dc83613078881c61e  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_keine_schluessel_im_repo.py
- fp:2f9a064f4638c5a17f04d2b2f711acce57b0c2bbf24dfad62beb0a0181e918c6  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_testflight_workflow.py

## Freigabe trotz AMBIGUOUS

PO 2026-12-08 (Auswahldialog): weiter trotz AMBIGUOUS; 13/14 bewiesen, AC-11 nachgelagert per testflight.yml dry_run auf dem gepushten Zweig mit Freigabe-Klick des PO, Merge des Rechts erst nach grünem Probelauf

(workflow.py override-ambiguous, 2026-12-08T06:26:12)

## Geprüfte Dateien

- sha256:2fe78535aa2348e274d87614a38428271440384a22636ab3e6424b7a05ba1611  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.claude/commands/70-deploy.md
- sha256:e488f972920865c7b1a8f1982107c4e0b4f1aaf28c55b3f76784b2bb8499bdea  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/ci.yml
- sha256:cb9681c947e125a3d09d90449d096af6b64da1741de4b59437f4de0296dde358  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/testflight.yml
- sha256:05b6c15b5e18b5d94ff416f005845a3e243628fc10c4ac277af2dc13d0c716e5  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/SmartCart/SmartCart.entitlements
- sha256:81446e7c1e0383c3c37e0d78a604f12ab8de764a9fbc2363d39be7ce3b557122  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/artifacts/feat-296-claude-dienst-inbetriebnahme/apple-portal-anleitung.md
- sha256:d9f3b2c13fddffa1639ef0b8e29d8b355b95e281bf93ed1ac5c13c3c10494530  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/claude-anmeldung-pruefliste.md
- sha256:ff35415836dca0d082b467c4786863db57ddf5a67dcee4cfa03c6881f463c32a  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/context/projektwissen.md
- sha256:f7fa9354c0e727d13ff312235460085452b11c29a7270e62bde6629f30c68523  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/specs/services/claude-dienst-inbetriebnahme.md
- sha256:e635c9a01c83c9ed26cfbfe2c909961f14066763e2b41a5d3b4edaa6d7010030  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/qa-unit-tests.sh
- sha256:b2f1f944595fdca7267ce74ceb0536696af3a18bc61926e4f4b5d5e1d84dd6e1  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_claude_folder_targets.py
- sha256:491dea743822c138874edd3cbd87d1bbc49220dd70be6c60ddcf88d428e89b7a  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_keine_schluessel_im_repo.py
- sha256:b831dfbe8a2e6421ec3c4630ca79981126c466e7a01c1d141494c736cefe2950  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_testflight_workflow.py
- sha256:7d9b869218b764c8dc46eae10b76399cd5d96218565b4dd9324c880abbceabec  /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/docs/restock-runbook.md
- sha256:f190e3dd2e5db8b87c1a698721f4c633915ef99042bfefa1806c7ba189250fde  /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/restock/docker-compose.yml
- sha256:330d436d3e407925b8506a3a65f696a2fd174907275082a5978fcaeaae7984a2  /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/scripts/deploy-restock.sh
- sha256:b274314be9162889bbb71fe165835bccef92ba012dcb3441fdb5f5e5521da4ca  /home/hem/henemm-infra/scripts/backup.sh

## Prüfbasis

- base: 04ca3a7237c80c8db1e23d2fe575bbfe27465932
- blob:339d6cd3c2c3529784fc5e47befe7baf40082bd9  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.claude/commands/70-deploy.md
- blob:407b7662898cc043cb535e39743b3541d183d112  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/ci.yml
- blob:337a32f4785b09eeb1ac39a7026cdc3a13cb9409  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/testflight.yml
- blob:49b33de6a8e7a0dd51c79abf2289aba279b48727  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/SmartCart/SmartCart.entitlements
- blob:ba1a8ba6db9e03db1d48d90500484496663f103e  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/artifacts/feat-296-claude-dienst-inbetriebnahme/apple-portal-anleitung.md
- blob:2905cbc40701841965db3bba4d046a745869462e  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/claude-anmeldung-pruefliste.md
- blob:57aad41dbd696fa640bc323e7d4739b5c6edaff4  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/context/projektwissen.md
- blob:b266d33ec4af73dc7c5c98b69624b0b27139796a  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/specs/services/claude-dienst-inbetriebnahme.md
- blob:f10bae8741986633dfdb57f8ee4b43dcf65d5a93  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/qa-unit-tests.sh
- blob:e0e9c1a290b10d745168386230472b28006dcb5e  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_claude_folder_targets.py
- blob:61ac40e47ef2daee0a507dae78e4b7239e097e02  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_keine_schluessel_im_repo.py
- blob:d8b16bbd0e1845c92885ec550808b4ea0e40e0fa  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_testflight_workflow.py
- fp:05cd9af359a2b7df1de860ffe229c8511b97a530f1f4ea1551036db51f269955  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.claude/commands/70-deploy.md
- fp:2d6ac1b5e1804b9556b1736da1997c10473aa7c78453a3ece6a2b224fada7abe  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/ci.yml
- fp:37b386e8be747efa900802d88eb752235448226c6704437dd8ec38a2b2474e32  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/testflight.yml
- fp:668c9f2ce5458d86a52ce9f55dd81daee1f2131e832eaba8a5b218ba8f83b0c5  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/SmartCart/SmartCart.entitlements
- fp:333fc9ca8a14db10e1d06e0791f0ce9151d73406cd8c2709cdb696087dcd5873  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/artifacts/feat-296-claude-dienst-inbetriebnahme/apple-portal-anleitung.md
- fp:24eb0eacb9cf521469ba234d04dfa10c64af629ef349cf9c04bd3012aebeb3d2  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/claude-anmeldung-pruefliste.md
- fp:cfcbd989bb27d700da829de77e3228e2392c0b71e8ff6d6bc71abc8fd5c4f660  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/context/projektwissen.md
- fp:56e92452f05839089e3bfcee7fbb1d10d6e9fa56c0f441a28d78cdf23e88b3cc  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/specs/services/claude-dienst-inbetriebnahme.md
- fp:91f91669bdf9998add1eee2196f53c0e7c131ae2502bab3eb49b1c09e9dc1238  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/qa-unit-tests.sh
- fp:9ad2bcb1f793c0813c8c9df6e89fad276b6b73b75265a14c6e3a911f97bdc68b  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_claude_folder_targets.py
- fp:57c891f69b047f8edf0900aa699c8d6509a79600edcd3f9dc83613078881c61e  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_keine_schluessel_im_repo.py
- fp:2f9a064f4638c5a17f04d2b2f711acce57b0c2bbf24dfad62beb0a0181e918c6  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_testflight_workflow.py

## Geprüfte Dateien

- sha256:2fe78535aa2348e274d87614a38428271440384a22636ab3e6424b7a05ba1611  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.claude/commands/70-deploy.md
- sha256:e488f972920865c7b1a8f1982107c4e0b4f1aaf28c55b3f76784b2bb8499bdea  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/ci.yml
- sha256:cb9681c947e125a3d09d90449d096af6b64da1741de4b59437f4de0296dde358  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/testflight.yml
- sha256:05b6c15b5e18b5d94ff416f005845a3e243628fc10c4ac277af2dc13d0c716e5  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/SmartCart/SmartCart.entitlements
- sha256:81446e7c1e0383c3c37e0d78a604f12ab8de764a9fbc2363d39be7ce3b557122  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/artifacts/feat-296-claude-dienst-inbetriebnahme/apple-portal-anleitung.md
- sha256:d9f3b2c13fddffa1639ef0b8e29d8b355b95e281bf93ed1ac5c13c3c10494530  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/claude-anmeldung-pruefliste.md
- sha256:ff35415836dca0d082b467c4786863db57ddf5a67dcee4cfa03c6881f463c32a  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/context/projektwissen.md
- sha256:801cf5f1301a01d1b2d37e4cdaac89de5f3ac3a44a64c57fd0db43fce54fb247  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/specs/services/claude-dienst-inbetriebnahme.md
- sha256:e635c9a01c83c9ed26cfbfe2c909961f14066763e2b41a5d3b4edaa6d7010030  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/qa-unit-tests.sh
- sha256:b2f1f944595fdca7267ce74ceb0536696af3a18bc61926e4f4b5d5e1d84dd6e1  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_claude_folder_targets.py
- sha256:491dea743822c138874edd3cbd87d1bbc49220dd70be6c60ddcf88d428e89b7a  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_keine_schluessel_im_repo.py
- sha256:b831dfbe8a2e6421ec3c4630ca79981126c466e7a01c1d141494c736cefe2950  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_testflight_workflow.py
- sha256:7d9b869218b764c8dc46eae10b76399cd5d96218565b4dd9324c880abbceabec  /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/docs/restock-runbook.md
- sha256:f190e3dd2e5db8b87c1a698721f4c633915ef99042bfefa1806c7ba189250fde  /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/restock/docker-compose.yml
- sha256:330d436d3e407925b8506a3a65f696a2fd174907275082a5978fcaeaae7984a2  /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/scripts/deploy-restock.sh
- sha256:b274314be9162889bbb71fe165835bccef92ba012dcb3441fdb5f5e5521da4ca  /home/hem/henemm-infra/scripts/backup.sh

## Prüfbasis

- base: 04ca3a7237c80c8db1e23d2fe575bbfe27465932
- blob:339d6cd3c2c3529784fc5e47befe7baf40082bd9  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.claude/commands/70-deploy.md
- blob:407b7662898cc043cb535e39743b3541d183d112  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/ci.yml
- blob:337a32f4785b09eeb1ac39a7026cdc3a13cb9409  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/testflight.yml
- blob:49b33de6a8e7a0dd51c79abf2289aba279b48727  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/SmartCart/SmartCart.entitlements
- blob:ba1a8ba6db9e03db1d48d90500484496663f103e  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/artifacts/feat-296-claude-dienst-inbetriebnahme/apple-portal-anleitung.md
- blob:2905cbc40701841965db3bba4d046a745869462e  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/claude-anmeldung-pruefliste.md
- blob:57aad41dbd696fa640bc323e7d4739b5c6edaff4  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/context/projektwissen.md
- blob:a3b99d9fb7b5363287b53167740ee3aabe40a93f  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/specs/services/claude-dienst-inbetriebnahme.md
- blob:f10bae8741986633dfdb57f8ee4b43dcf65d5a93  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/qa-unit-tests.sh
- blob:e0e9c1a290b10d745168386230472b28006dcb5e  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_claude_folder_targets.py
- blob:61ac40e47ef2daee0a507dae78e4b7239e097e02  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_keine_schluessel_im_repo.py
- blob:d8b16bbd0e1845c92885ec550808b4ea0e40e0fa  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_testflight_workflow.py
- fp:05cd9af359a2b7df1de860ffe229c8511b97a530f1f4ea1551036db51f269955  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.claude/commands/70-deploy.md
- fp:2d6ac1b5e1804b9556b1736da1997c10473aa7c78453a3ece6a2b224fada7abe  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/ci.yml
- fp:37b386e8be747efa900802d88eb752235448226c6704437dd8ec38a2b2474e32  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/testflight.yml
- fp:668c9f2ce5458d86a52ce9f55dd81daee1f2131e832eaba8a5b218ba8f83b0c5  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/SmartCart/SmartCart.entitlements
- fp:333fc9ca8a14db10e1d06e0791f0ce9151d73406cd8c2709cdb696087dcd5873  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/artifacts/feat-296-claude-dienst-inbetriebnahme/apple-portal-anleitung.md
- fp:24eb0eacb9cf521469ba234d04dfa10c64af629ef349cf9c04bd3012aebeb3d2  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/claude-anmeldung-pruefliste.md
- fp:cfcbd989bb27d700da829de77e3228e2392c0b71e8ff6d6bc71abc8fd5c4f660  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/context/projektwissen.md
- fp:c8b50445dd00f57eccc652af9b4ad5b9e80d65e65fbcd0bf3897a4f4f4cf1cfa  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/specs/services/claude-dienst-inbetriebnahme.md
- fp:91f91669bdf9998add1eee2196f53c0e7c131ae2502bab3eb49b1c09e9dc1238  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/qa-unit-tests.sh
- fp:9ad2bcb1f793c0813c8c9df6e89fad276b6b73b75265a14c6e3a911f97bdc68b  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_claude_folder_targets.py
- fp:57c891f69b047f8edf0900aa699c8d6509a79600edcd3f9dc83613078881c61e  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_keine_schluessel_im_repo.py
- fp:2f9a064f4638c5a17f04d2b2f711acce57b0c2bbf24dfad62beb0a0181e918c6  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_testflight_workflow.py

## Geprüfte Dateien

- sha256:2fe78535aa2348e274d87614a38428271440384a22636ab3e6424b7a05ba1611  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.claude/commands/70-deploy.md
- sha256:e488f972920865c7b1a8f1982107c4e0b4f1aaf28c55b3f76784b2bb8499bdea  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/ci.yml
- sha256:cb9681c947e125a3d09d90449d096af6b64da1741de4b59437f4de0296dde358  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/testflight.yml
- sha256:05b6c15b5e18b5d94ff416f005845a3e243628fc10c4ac277af2dc13d0c716e5  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/SmartCart/SmartCart.entitlements
- sha256:81446e7c1e0383c3c37e0d78a604f12ab8de764a9fbc2363d39be7ce3b557122  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/artifacts/feat-296-claude-dienst-inbetriebnahme/apple-portal-anleitung.md
- sha256:d9f3b2c13fddffa1639ef0b8e29d8b355b95e281bf93ed1ac5c13c3c10494530  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/claude-anmeldung-pruefliste.md
- sha256:f9b3bfed55abd4106e14c6738c83d81a251a9c54d17720b6923762ecdaea8b45  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/context/projektwissen.md
- sha256:801cf5f1301a01d1b2d37e4cdaac89de5f3ac3a44a64c57fd0db43fce54fb247  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/specs/services/claude-dienst-inbetriebnahme.md
- sha256:e635c9a01c83c9ed26cfbfe2c909961f14066763e2b41a5d3b4edaa6d7010030  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/qa-unit-tests.sh
- sha256:dad4daefdd85d211ff4019c3607136c113f378de6ec0c09281dc6825bd5f0756  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_claude_folder_targets.py
- sha256:491dea743822c138874edd3cbd87d1bbc49220dd70be6c60ddcf88d428e89b7a  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_keine_schluessel_im_repo.py
- sha256:b831dfbe8a2e6421ec3c4630ca79981126c466e7a01c1d141494c736cefe2950  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_testflight_workflow.py
- sha256:7d9b869218b764c8dc46eae10b76399cd5d96218565b4dd9324c880abbceabec  /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/docs/restock-runbook.md
- sha256:f190e3dd2e5db8b87c1a698721f4c633915ef99042bfefa1806c7ba189250fde  /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/restock/docker-compose.yml
- sha256:330d436d3e407925b8506a3a65f696a2fd174907275082a5978fcaeaae7984a2  /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/scripts/deploy-restock.sh
- sha256:b274314be9162889bbb71fe165835bccef92ba012dcb3441fdb5f5e5521da4ca  /home/hem/henemm-infra/scripts/backup.sh

## Prüfbasis

- base: a9d270a8d3d0eda895fe7f10500d5a614df6f364
- blob:339d6cd3c2c3529784fc5e47befe7baf40082bd9  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.claude/commands/70-deploy.md
- blob:407b7662898cc043cb535e39743b3541d183d112  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/ci.yml
- blob:337a32f4785b09eeb1ac39a7026cdc3a13cb9409  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/testflight.yml
- blob:49b33de6a8e7a0dd51c79abf2289aba279b48727  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/SmartCart/SmartCart.entitlements
- blob:ba1a8ba6db9e03db1d48d90500484496663f103e  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/artifacts/feat-296-claude-dienst-inbetriebnahme/apple-portal-anleitung.md
- blob:2905cbc40701841965db3bba4d046a745869462e  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/claude-anmeldung-pruefliste.md
- blob:2164ace06c29eed93944c96d2b5ad9ef639e15ef  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/context/projektwissen.md
- blob:a3b99d9fb7b5363287b53167740ee3aabe40a93f  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/specs/services/claude-dienst-inbetriebnahme.md
- blob:f10bae8741986633dfdb57f8ee4b43dcf65d5a93  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/qa-unit-tests.sh
- blob:0071d273f293a140493e2960d0a1d72787e6b8c2  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_claude_folder_targets.py
- blob:61ac40e47ef2daee0a507dae78e4b7239e097e02  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_keine_schluessel_im_repo.py
- blob:d8b16bbd0e1845c92885ec550808b4ea0e40e0fa  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_testflight_workflow.py
- fp:05cd9af359a2b7df1de860ffe229c8511b97a530f1f4ea1551036db51f269955  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.claude/commands/70-deploy.md
- fp:2d6ac1b5e1804b9556b1736da1997c10473aa7c78453a3ece6a2b224fada7abe  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/ci.yml
- fp:37b386e8be747efa900802d88eb752235448226c6704437dd8ec38a2b2474e32  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/testflight.yml
- fp:668c9f2ce5458d86a52ce9f55dd81daee1f2131e832eaba8a5b218ba8f83b0c5  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/SmartCart/SmartCart.entitlements
- fp:333fc9ca8a14db10e1d06e0791f0ce9151d73406cd8c2709cdb696087dcd5873  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/artifacts/feat-296-claude-dienst-inbetriebnahme/apple-portal-anleitung.md
- fp:24eb0eacb9cf521469ba234d04dfa10c64af629ef349cf9c04bd3012aebeb3d2  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/claude-anmeldung-pruefliste.md
- fp:cfcbd989bb27d700da829de77e3228e2392c0b71e8ff6d6bc71abc8fd5c4f660  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/context/projektwissen.md
- fp:c8b50445dd00f57eccc652af9b4ad5b9e80d65e65fbcd0bf3897a4f4f4cf1cfa  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/specs/services/claude-dienst-inbetriebnahme.md
- fp:91f91669bdf9998add1eee2196f53c0e7c131ae2502bab3eb49b1c09e9dc1238  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/qa-unit-tests.sh
- fp:9ad2bcb1f793c0813c8c9df6e89fad276b6b73b75265a14c6e3a911f97bdc68b  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_claude_folder_targets.py
- fp:57c891f69b047f8edf0900aa699c8d6509a79600edcd3f9dc83613078881c61e  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_keine_schluessel_im_repo.py
- fp:2f9a064f4638c5a17f04d2b2f711acce57b0c2bbf24dfad62beb0a0181e918c6  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_testflight_workflow.py

## Geprüfte Dateien

- sha256:2fe78535aa2348e274d87614a38428271440384a22636ab3e6424b7a05ba1611  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.claude/commands/70-deploy.md
- sha256:e488f972920865c7b1a8f1982107c4e0b4f1aaf28c55b3f76784b2bb8499bdea  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/ci.yml
- sha256:d990975e16df5ec58f02a1a8a94ead27c5fc26b909cad2fb8937b7efdcc5db8e  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/testflight.yml
- sha256:05b6c15b5e18b5d94ff416f005845a3e243628fc10c4ac277af2dc13d0c716e5  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/SmartCart/SmartCart.entitlements
- sha256:81446e7c1e0383c3c37e0d78a604f12ab8de764a9fbc2363d39be7ce3b557122  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/artifacts/feat-296-claude-dienst-inbetriebnahme/apple-portal-anleitung.md
- sha256:d9f3b2c13fddffa1639ef0b8e29d8b355b95e281bf93ed1ac5c13c3c10494530  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/claude-anmeldung-pruefliste.md
- sha256:f9b3bfed55abd4106e14c6738c83d81a251a9c54d17720b6923762ecdaea8b45  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/context/projektwissen.md
- sha256:801cf5f1301a01d1b2d37e4cdaac89de5f3ac3a44a64c57fd0db43fce54fb247  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/specs/services/claude-dienst-inbetriebnahme.md
- sha256:e635c9a01c83c9ed26cfbfe2c909961f14066763e2b41a5d3b4edaa6d7010030  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/qa-unit-tests.sh
- sha256:dad4daefdd85d211ff4019c3607136c113f378de6ec0c09281dc6825bd5f0756  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_claude_folder_targets.py
- sha256:491dea743822c138874edd3cbd87d1bbc49220dd70be6c60ddcf88d428e89b7a  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_keine_schluessel_im_repo.py
- sha256:b89d9b2a281738fbb08909e49bd5d6da28e696f7498b4a47e9af6cb7f00bb3e6  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_testflight_workflow.py
- sha256:7d9b869218b764c8dc46eae10b76399cd5d96218565b4dd9324c880abbceabec  /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/docs/restock-runbook.md
- sha256:f190e3dd2e5db8b87c1a698721f4c633915ef99042bfefa1806c7ba189250fde  /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/restock/docker-compose.yml
- sha256:330d436d3e407925b8506a3a65f696a2fd174907275082a5978fcaeaae7984a2  /home/hem/henemm-infra/.claude/worktrees/restock-b2-296/scripts/deploy-restock.sh
- sha256:b274314be9162889bbb71fe165835bccef92ba012dcb3441fdb5f5e5521da4ca  /home/hem/henemm-infra/scripts/backup.sh

## Prüfbasis

- base: 5d3ede8fa3765a951042c689febfa3bd345801e3
- blob:339d6cd3c2c3529784fc5e47befe7baf40082bd9  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.claude/commands/70-deploy.md
- blob:407b7662898cc043cb535e39743b3541d183d112  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/ci.yml
- blob:c6310c22c33653eea4cf360f0c28727462315b35  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/testflight.yml
- blob:49b33de6a8e7a0dd51c79abf2289aba279b48727  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/SmartCart/SmartCart.entitlements
- blob:ba1a8ba6db9e03db1d48d90500484496663f103e  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/artifacts/feat-296-claude-dienst-inbetriebnahme/apple-portal-anleitung.md
- blob:2905cbc40701841965db3bba4d046a745869462e  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/claude-anmeldung-pruefliste.md
- blob:2164ace06c29eed93944c96d2b5ad9ef639e15ef  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/context/projektwissen.md
- blob:a3b99d9fb7b5363287b53167740ee3aabe40a93f  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/specs/services/claude-dienst-inbetriebnahme.md
- blob:f10bae8741986633dfdb57f8ee4b43dcf65d5a93  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/qa-unit-tests.sh
- blob:0071d273f293a140493e2960d0a1d72787e6b8c2  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_claude_folder_targets.py
- blob:61ac40e47ef2daee0a507dae78e4b7239e097e02  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_keine_schluessel_im_repo.py
- blob:a5dd35adf04270a242399bde75d7c357c78afa4b  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_testflight_workflow.py
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.claude/commands/70-deploy.md
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/ci.yml
- fp:ca77eccc20c69b19f71083a215c68c235e02eed277298c35dffda96118e881ab  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/.github/workflows/testflight.yml
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/SmartCart/SmartCart.entitlements
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/artifacts/feat-296-claude-dienst-inbetriebnahme/apple-portal-anleitung.md
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/claude-anmeldung-pruefliste.md
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/context/projektwissen.md
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/docs/specs/services/claude-dienst-inbetriebnahme.md
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/qa-unit-tests.sh
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_claude_folder_targets.py
- fp:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_keine_schluessel_im_repo.py
- fp:b17a468cfc2ea8c73377ece91f9efccc4a6f35ca26da7c59562f880d948f8d2a  /home/hem/Restock/.claude/worktrees/feat-296-claude-dienst-inbetriebnahme/scripts/test_testflight_workflow.py
