# Kontext: #296 Claude-Verbindung B2, Inbetriebnahme des Dienstes

Epic #279, Schritt B2, Ort Server. Abhängigkeiten geschlossen: B1 (henemm/henemm-infra#602), D6 (#286), D7 (#287), A3 (#290).
Stand `origin/main` 04ca3a7 (2026-12-07).

## Auftrag des PO (verbindlich, 2026-12-07)

- #296 in dieser einen Workflow-Runde. Pflichtlektüre: Epic #279, #296 samt Kommentaren, Vertrag, Prüfliste, henemm-infra#602
  mit `docs/restock-runbook.md`, Vorlage Healthy Habits (Meditationstimer #56, Stand d3888a1) und `docs/habits-runbook.md`.
- Apple-Portal macht Henning selbst. Zuerst alles vorbereiten, was ohne ihn geht; dann Schritt-für-Schritt-Anleitung in
  einfacher Sprache (Seite, Knopf, Name, was er danach gibt und auf welchem Weg, kein Geheimnis in Chat, Issue oder Repo).
  Erst wenn die Anleitung fertig ist, per AskUserQuestion mit Kontext fragen.
- Alles, was die App-ID bei Apple ändert, nur auf Hennings Wort (laufende Prüfung 1.0.1).
- Fertig: Tür vor erstem Start; Prüfliste mit Beleg; Sicherung samt Geheimnis-Dateien mit Rückspielprobe; Konnektor verbunden;
  Abnahme `overview` (Läden aus Simulator-Stand) in frischer Sitzung, belegt am Issue. Simulator mit dem Leitstand absprechen
  (MacBook Pro, herdr-Arbeitsbereich „Leitstand #279“); auf dem Server gibt es keinen Simulator.
- Keine Geheimnisse im Repo, nichts auf Hennings Geräten. Am Ende Issue schließen und eigenen Arbeitsbereich schließen.

## Ziel und Kriterien (Issue #296)

- Apple-Portal (Team `XK87E2B3VR`): „Sign in with Apple“ an `com.johannesemmrich.Restock`, Services ID für die Web-Anmeldung,
  eigener SIWA-Schlüssel mit Restock als Primary App ID, ein APNs-Schlüssel. Wer klickt: Henning (PO-Entscheidung 2026-12-07).
- Tür vor dem ersten Start (`ALLOWED_APPLE_SUBS` ist Pflicht, ohne startet der Dienst nicht, Prüfliste Nr. 30/E6).
- Jeder Betriebspunkt aus `docs/claude-anmeldung-pruefliste.md` mit Beleg.
- Sicherung samt Geheimnis-Dateien, Rückspielprobe.
- Konnektor in claude.ai verbunden; Abnahme mit `overview` in frischer Sitzung, Läden aus dem Simulator-Stand (Leitstand MacBook Pro).
- Betriebsschritt aus #289: Recht `com.apple.developer.applesignin` = `["Default"]` in `SmartCart/SmartCart.entitlements`, Signatur-Nachweis.

## Was es schon gibt

- **Dienst** `server/` (D1–D7): Umgebungsnamen `DATABASE_URL`, `PUBLIC_URL`, `ALLOWED_APPLE_SUBS`, `APPLE_TEAM_ID`, `APPLE_KEY_ID`,
  `APPLE_CLIENT_IDS`, `APPLE_PRIVATE_KEY`, `APPLE_TOKEN_KEY`, `APPLE_WEB_CLIENT_ID`, `OAUTH_COOKIE_KEYS`, `OAUTH_SIGNING_JWK`,
  `APNS_TEAM_ID`, `APNS_KEY_ID`, `APNS_PRIVATE_KEY`, `APNS_TOPIC` (+ `HOST`, `PORT` mit Vorgaben). APNs ohne Werte = kein Weckruf;
  Umgebung (sandbox/production) je Gerät, der Schlüssel muss beide können.
- **Betriebsstapel** in henemm-infra (B1): `restock/docker-compose.yml` (Port 8782, `env_file ./secrets/server.env`,
  `db-password` als Docker-Secret), `scripts/deploy-restock.sh` (RS_COMMIT noch auf D1-Stand 501c852, Preflight prüft nur
  `DATABASE_URL`, `PUBLIC_URL`), Sicherung (`backup.sh` nimmt `restock/secrets` in `SECRET_FILES`, eigener Snapshot `restock`),
  `restore-test-restock.sh`, Monitor-Block, Runbook `docs/restock-runbook.md`. DNS, Zertifikat, nginx-Site und fail2ban-Ausnahme
  sind schon live (#602).
- **Vorlage** Healthy Habits: `docs/habits-runbook.md` (Portal-Schritte, Tabelle server.env, Tür vorab aus vorhandenem Konto
  desselben Teams, Sicherung der Geheimnisse, Konnektor, Ende-zu-Ende).

## Befunde

- Team `XK87E2B3VR` gilt für Restock, Healthy Habits und Loose Ends: Apples `sub` ist je Team gleich, die Tür kann vorab aus dem
  vorhandenen Habits-Konto gesetzt werden (Vorbedingung: genau ein Konto, gleiche Team-ID; Wert nie ausgeben).
- Übertragung der `.p8`-Dateien ohne Chat: Henning lädt sie im Browser auf dem MacBook Pro in „Downloads“; der Server holt sie per
  SSH über Tailscale (`mbp`, geprüft: Ordner lesbar). Dort liegen schon zwei ältere `AuthKey_*.p8`; Zuordnung über die Key-ID im
  Dateinamen (Key-IDs sind keine Geheimnisse).
- Geheimnisschutz des Workflows sperrt jeden Befehl mit Umgebungsdatei; für die Arbeit an `restock/secrets` braucht es den
  vorgesehenen Staging-Modus (nur während dieser Schritte, nie Werte ausgeben).
- Signatur-Nachweis: `testflight.yml` mit `dry_run` archiviert mit `-allowProvisioningUpdates` und Freigabepflicht der Umgebung
  `testflight` (Klick des PO); sein Prüfschritt zeigt nur `aps-environment` und App-Gruppen, nicht `applesignin`. Alternative:
  Archiv auf dem MacBook Pro durch den Leitstand.
- Reihenfolge wichtig: erst Fähigkeit an der App-ID (Henning), dann Recht in den Entitlements, sonst ändert ein Archiv mit
  `-allowProvisioningUpdates` die App-ID selbst.
- Arbeitsspeicher: rund 4 GB verfügbar, Stapel braucht im Leerlauf rund 120 MB (#602).
- Offen und nicht B2: #333 („Letzter Abgleich“); Einschalten für TestFlight (`RSClaudeEnabled`, `RSServiceURL`) gehört zu E1 (#297).

## Risiken

- Apple-Portal: Services ID und SIWA-Schlüssel müssen dieselbe Primary App ID haben, sonst `invalid_client` (Lehre Habits).
- Laufende App-Prüfung von 1.0.1: Fähigkeit an der App-ID ändern nur auf Hennings Wort.
- Abnahme braucht einen Simulator, der mit Hennings Apple-Konto am echten Dienst angemeldet ist (Leitstand).

## Analysis

Stand 2026-12-07, Phase 2 (drei Erkundungen, strategische Bewertung, eigene Messung an nginx).

### Art und Umfang

Feature (Betrieb), kein App-Code außer einem Recht in den Entitlements. Zwei Repos:

| Ort | Änderung |
|---|---|
| Restock `SmartCart/SmartCart.entitlements` | `com.apple.developer.applesignin` = `["Default"]`, erst nachdem Henning die Fähigkeit an der App-ID gesetzt hat |
| Restock `scripts/test_claude_folder_targets.py` (T23, Z. 147–151) | Wächter umdrehen: Pflicht im App-Ziel, verboten in Widget- und Teilen-Ziel |
| Restock `.github/workflows/testflight.yml` (Prüfschritt Z. 59–71) | zeigt zusätzlich `applesignin`; Strukturtest `scripts/test_testflight_workflow.py` ergänzen |
| Restock `docs/claude-anmeldung-pruefliste.md` | B2-Zeilen 5, 8, 10, 11, 14–19, 27, 29 mit Beleg abhaken |
| Restock Specs A2/A3 (`claude-kontozustand.md` T23, `claude-einstellungen.md` T20) | Verbot als aufgehoben vermerken |
| henemm-infra `scripts/deploy-restock.sh` | `RS_COMMIT` auf aktuellen main; Preflight: `ALLOWED_APPLE_SUBS` Pflicht, Gruppen Apple (6), OAuth (2), APNs (4) je alle-oder-keiner |
| henemm-infra `docs/restock-runbook.md` Abschnitt 4 | vollständige Namensliste, Portal-Abschnitt (nach `habits-runbook.md`), Postgres `terse` |
| henemm-infra Postgres-Rolle des Dienstes | `log_error_verbosity = terse` (#314 Teil 3), im Stapel festgehalten und geprüft |
| henemm-infra `tests/test_restock_konfiguration.py` | Pflichtnamen und `terse` prüfen |
| Server (nicht Repo) Ordner `restock/secrets` (Umgebungsdatei, `db-password`) | anlegen (600), nur Namen prüfen, Werte nie ausgeben |

### Dienst-Umgebung (gemessen am Code)

Pflicht `PUBLIC_URL`, `DATABASE_URL`, `ALLOWED_APPLE_SUBS` (fehlt → Exit 1). Apple sechs Werte alle-oder-keiner (keiner →
`/auth/apple` 503), OAuth zwei Werte beide-oder-keiner, APNs vier Werte alle-oder-keiner (keiner → kein Weckruf, Teil →
Exit 1). Weckruf-Fehler werden geschluckt (`mcp.ts`), echte Zustellung prüft erst E1.

### Vorbedingungen aus offenen Issues (Entscheidung Tech Lead)

- **#314** verlangt die Härtung „vor der Inbetriebnahme“. Messung an nginx (2026-12-07): `Host: a?b` und `a#b` → 302 der
  Standard-Site (erreichen den Dienst nicht), `a/b` und `a b` → 400 durch nginx, `post` → 400 durch nginx, `TRACK` → wird
  durchgereicht. Teil 1 (Host-Trenner) ist hinter nginx nicht erreichbar, weil nur der exakte `server_name` an den Dienst
  geht; Teil 2 bleibt für exotische Großbuchstaben-Methoden (400 ohne `no-store`, ohne Inhalt). Teil 3 (`terse`) ist
  Datenschutz und wird **in B2 erledigt**. #314 bleibt für Teil 1/2 offen (Code-Härtung ohne Zeitdruck), mit diesem Beleg.
  Gegenprobe nach dem Start: dieselben Anfragen an den laufenden Dienst.
- **#310** (Tür auch für bestehende Sitzungen): bei genau einer erlaubten Kennung folgenlos; vor einer zweiten Kennung nötig.
  Vermerk im Issue.
- **#311** (App-Abschrift dienstfest): wirkt erst mit eingeschalteter Verbindung in TestFlight; vor E1 (#297). Vermerk im Issue.
- **#333**: nicht B2.

### Reihenfolge

1. Ohne Henning: henemm-infra (Preflight, Runbook, `terse`, Tests), Restock (Prüfschritt TestFlight, Wächter T23
   vorbereiten), Anleitung für das Apple-Portal in einfacher Sprache (Seite, Knopf, Name; `.p8` nur per Browser-Download auf
   dem MacBook Pro, Server holt per `ssh mbp`).
2. Henning: Fähigkeit an der App-ID (sein ausdrückliches Wort wegen laufender Prüfung 1.0.1), Services ID
   (`com.johannesemmrich.Restock.claude`, Domain `restock.henemm.com`, Rückweg `https://restock.henemm.com/oauth/apple/return`),
   SIWA-Schlüssel mit Primary App ID Restock, APNs-Schlüssel (Sandbox und Production). Frage per AskUserQuestion erst, wenn
   die Anleitung steht.
3. Schlüssel holen, Geheimnis-Datei im Staging-Modus anlegen; Tür aus `habits-db` (genau ein Konto, gleiche Team-ID).
4. Erster Start über `deploy-restock.sh`; Prüfliste Zeilen 5, 8, 10, 11, 14–19, 29 per `curl`/nginx sofort.
5. Sicherung samt Geheimnis-Dateien, Rückspielprobe `restore-test-restock.sh`.
6. Entitlement eintragen, T23 umdrehen, Signatur-Nachweis per `testflight.yml` `dry_run` (Freigabe-Klick PO); Rückfall:
   Archiv auf dem MacBook Pro durch den Leitstand.
7. Konnektor in claude.ai verbinden (Henning), Zeile 27 belegen; Abnahme in frischer Sitzung: `overview` liefert die Läden
   aus dem Simulator-Stand (Leitstand MacBook Pro; vorab im Quelltext klären, wie `RSClaudeEnabled` im Simulator
   eingeschaltet wird).

### Varianten (Bewertung)

| Variante | Inhalt | Mehraufwand | Risiko |
|---|---|---|---|
| V1 | #314 ganz vorab | 0,5–1 Tag Code + Tests | gering |
| **V2 (gewählt)** | #314 Teil 3 in B2, Teil 1/2 mit nginx-Beleg offen | ~1 h | gering (Messung belegt) |
| V3 | #314 ganz offen | 0 | mittel (Abschrift-Inhalte im Postgres-Log möglich) |

### Risiken der Umsetzung

- Services ID und SIWA-Schlüssel müssen dieselbe Primary App ID haben, sonst `invalid_client` (Lehre Habits).
- `-allowProvisioningUpdates` ändert die App-ID, wenn das Recht vor der Fähigkeit eingetragen ist → Reihenfolge zwingend.
- Geheimnisschutz des Plugins: Staging-Modus nur für die Geheimnis-Schritte, danach entfernen.
- Abnahme braucht die Leitstand-Sitzung auf dem MacBook Pro.
