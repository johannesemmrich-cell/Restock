# Adversary Dialog — fix-314-bruecke-haerten
Spec: docs/specs/services/claude-dienst-bruecke-haerten.md
Datum: 2026-12-14 18:57

## Checkliste
- [x] **AC-1:** Given ein `Host`-Kopf mit `/`, `?`, `#`, Leerzeichen, `@` oder `[` / When die Anfrage den Dienst erreicht / Then antwortet er 400 mit `cache-control: no-store` und `connection: close`, und keine Route läuft. Test: #314-T1
- [x] **AC-2:** Given eine HTTP/1.1-Anfrage ohne `Host` / When sie den Dienst erreicht / Then antwortet er 400 mit `cache-control: no-store`. Test: #314-T2
- [x] **AC-3:** Given gültige Hosts `localhost:port`, `127.0.0.1:port`, `[::1]:port` und Großbuchstaben / When die Anfrage gesendet wird / Then wird sie nicht abgewiesen und `/health` antwortet wie bisher. Test: #314-T3
- [x] **AC-4:** Given ein Issuer-Weg (`/oauth/…`, Discovery) mit kaputtem Host / When die Anfrage kommt / Then antwortet 400 die Brücke, bevor der Aussteller etwas aus dem Host baut. Test: #314-T4
- [x] **AC-5:** Given die Methode `TRACK` oder eine kleingeschriebene Methode / When sie gesendet wird / Then antwortet der Dienst 400 mit `no-store`, `connection: close` und leerem Körper. Test: #314-T5
- [x] **AC-6:** Given ein Kopf über der Grenze von Node / When er gesendet wird / Then antwortet der Dienst 431 mit `cache-control: no-store`. Test: #314-T6
- [x] **AC-7:** Given die Methode `CONNECT` / When sie gesendet wird / Then antwortet der Dienst 501 mit `no-store` und schließt die Verbindung. Test: #314-T7
- [x] **AC-8:** Given eine Verbindung, die mitten im Kopf abbricht / When danach eine normale Anfrage kommt / Then ist der Dienst nicht abgestürzt und antwortet 200. Test: #314-T8
- [x] **AC-9:** Given 404, `/health`, 503 vor der Migration, Metadaten und Discovery / When sie gerufen werden / Then trägt jede Antwort `cache-control: no-store`. Test: #314-T9
- [x] **AC-10:** Given `TRACE` mit gültigem Host / When gesendet / Then bleibt es 501 mit `no-store`, und `UNBUILDABLE` enthält nur noch `TRACE`. Test: #314-T10, Durchsicht
- [x] **AC-11:** Given der Prozess mit genau einer `OAUTH_*`-Variable / When er startet / Then endet er mit Exit 1 und `oauth config invalid: <Name>`, ohne Wert. Test: #314-T11
- [x] **AC-12:** Given die Doku / When #314 ausgeliefert ist / Then nennen Vertrag und Spec `claude-dienst-abschrift` die neue Reihenfolge der Brücke, die Parser-Antworten mit `no-store`, die 56-KiB-Grenze von `oidc-provider` und `log_error_verbosity = terse` statt der alten Lücke. Test: Durchsicht, `scripts/test_claude_contract.py`
- [ ] **AC-13 (nachgelagert):** Given der gemergte Stand / When er auf dem Server ausgerollt ist (neuer `RS_COMMIT` in henemm-infra, Rückweg `restock-server:82438df`, Tür und `NEW_ACCOUNTS_PER_DAY` unverändert) / Then liefert `TRACK /health` über nginx 400 mit `no-store`, `CONNECT` 501 oder 400 mit `no-store`, und die Anmeldung mit Claude und mit ChatGPT gelingt weiter. Test: Live-Prüfung nach dem Ausrollen — NACHGELAGERT

## Dialog

### Runde 1
**Adversary:** Suite `server/scripts/test-local.sh`: 488 pass, 0 fail, 0 skipped. Eigene Sonden ueber node:net gegen start()+service() (Skript /private/tmp/claude-501/-Users-hem-Developer-Restock--claude-worktrees-fix-314-bruecke-haerten/84091778-e95c-4884-be4d-dd2e7677c4aa/scratchpad/probe.ts): leerer Host, doppelter Host (beide Reihenfolgen), Tab, %2F, 256/255 Zeichen, IPv6 mit Zone, Port 99999, absolute-form, HTTP/1.0 mit/ohne Host, Pipelining gut/schlecht/gut und gut/TRACK, CONNECT mit Folgedaten, Abbruch mitten im Kopf, Expect 100, Upgrade, 70000-Byte-Kopf, kaputte Chunks. Kein Absturz, keine Route lief bei kaputtem Host (hits blieb 0 fuer alle abgewiesenen Faelle).
**Implementierer:** (nicht beteiligt)

### Runde 2
**Adversary:** Gezielt gegen Grenzen der Allowlist und Nebenwirkungen: (a) Port 99999 besteht die Regex, /app/ping wird vom zweiten Riegel (buildRequest) mit 400 no-store abgefangen, Aussteller liefert Discovery mit publicUrl-Ursprung (200) bzw. 400 invalid_request, nichts verschoben. (b) Doppelter Host: Node gilt der erste, die Pruefung nutzt denselben (req.headers.host), kein Bypass. (c) absolute-form `GET http://evil/app/ping` mit gueltigem Host: 404, Route nicht erreicht. (d) writeHead mit Array nach setHeader: in Plain-Node geprueft, doppelte Set-Cookie/Link bleiben. (e) Pipelining: gut,schlecht,gut -> 200, dann 400 close; gut,TRACK -> nur die 400 (die 404 der ersten Anfrage geht verloren, wie beim Node-Standard). (f) HTTP/1.0 ohne Host jetzt 400 (vorher akzeptiert). (g) Doku: scripts/test_claude_contract.py OK (8 Tests); Spec-Abschrift nennt terse, Vertrag nicht.
**Implementierer:** (nicht beteiligt)

### Runde 3
**Adversary:** F001 geprueft: `grep terse docs/vertrag/claude-verbindung.md` trifft Zeile 223 (`log_error_verbosity = terse`, henemm-infra#611). `git diff HEAD -- docs/vertrag/claude-verbindung.md`: nur +2 Zeilen, nichts entfernt, die Runde-1-Aenderungen (Reihenfolge, Parser-Antworten no-store, 56 KiB) sind unveraendert. `scripts/test_claude_contract.py`: OK (8 Tests). Spec: AC-13 steht als `AC-13 (nachgelagert)`, Inhalt unveraendert; bleibt offen (Live-Pruefung). F002 bis F004 bleiben LOW und akzeptabel (kein Bypass, keine Spec-Forderung verletzt). F001: BEHOBEN. AC-12 damit PROVEN.
**Implementierer:** (nicht beteiligt)

## Befunde

Finding:
  ID: F001 (BEHOBEN in Runde 3, Vertrag Zeile 223)
  Severity: MEDIUM
  Category: spec_violation
  Code reference: docs/vertrag/claude-verbindung.md:214
  Description: Der Vertrag nennt Reihenfolge, Parser-Antworten mit no-store und die 56-KiB-Grenze, aber nirgends `log_error_verbosity = terse` (grep: nur in der Spec Abschrift Zeilen 233 und 249).
  Spec requirement: AC-12 — Vertrag UND Spec Abschrift nennen `log_error_verbosity = terse`.
  Conflict: woertlich gelesen fehlt der Punkt im Vertrag. Der Vertrag hatte die alte Luecke nie, daher lesbar als Abschrift-nur; die Spec sagt aber beide.
  Remediation: ein Satz im Vertrag (Postgres-Log terse, henemm-infra#611) oder AC-12 praezisieren.

Finding:
  ID: F002
  Severity: LOW
  Category: edge_case
  Code reference: server/src/main.ts:290
  Description: HTTP/1.0 ohne Host wird jetzt mit 400 abgewiesen (vorher akzeptiert, weil requireHostHeader nur 1.1 prueft). Die Spec fordert 400 nur fuer HTTP/1.1.
  Spec requirement: AC-2 — nur HTTP/1.1 genannt.
  Conflict: moegliche Nebenwirkung auf 1.0-Healthchecks ohne Host-Kopf (curl/wget senden Host; nginx reicht ihn durch). Reproduktion: `GET /health HTTP/1.0` ohne Host -> 400.
  Remediation: bewusst festhalten oder Localhost-Fallback fuer 1.0.

Finding:
  ID: F003
  Severity: LOW
  Category: edge_case
  Code reference: server/src/main.ts:282
  Description: Port wird nur als 1 bis 5 Ziffern geprueft (99999 besteht, auch Host `[1]`); die Folgen fangen buildRequest bzw. der Aussteller mit 400 ab, ohne connection: close. Kein Bypass gefunden.
  Spec requirement: Spec-Regel 1 (positive Regel) — Portbereich nicht gefordert.
  Conflict: nur Konsistenz.
  Remediation: optional Port <= 65535.

Finding:
  ID: F004
  Severity: LOW
  Category: edge_case
  Code reference: server/src/main.ts:301
  Description: Bei Pipelining (gueltige Anfrage, danach Parserfehler) beendet onClientError den Socket mit 400, waehrend die Antwort der ersten Anfrage noch aussteht; sie geht verloren (wie beim Node-Standard).
  Spec requirement: keiner.
  Conflict: keiner, nur Hinweis.
  Remediation: keine noetig.

## Bestaetigungen

Confirmation:
  AC: AC-1
  Code reference: server/src/main.ts:290
  Evidence: validHost-Allowlist vor Route; Sonde: a?b,a/b,a#b,'a b',a@b,[ je GET/POST auf /app/ping und /oauth/*: 400, no-store, connection: close, Zaehler 0; auch Tab, leerer Host, 256 Zeichen, %zz, Unicode, IPv6-Zone
  Status: CONFIRMED

Confirmation:
  AC: AC-2
  Code reference: server/src/main.ts:249
  Evidence: requireHostHeader:false plus Pruefung Zeile 290: HTTP/1.1 ohne Host -> 400 no-store (T2 gruen)
  Status: CONFIRMED

Confirmation:
  AC: AC-3
  Code reference: server/src/main.ts:282
  Evidence: Regex laesst localhost:port, 127.0.0.1:port, [::1]:port, LOCALHOST zu; Sonde /health mit localhost und 127.0.0.1:port -> 200 no-store
  Status: CONFIRMED

Confirmation:
  AC: AC-4
  Code reference: server/src/main.ts:291
  Evidence: isIssuerPath erst nach validHost; Sonde Host a/b auf /oauth/auth und Discovery -> 400 aus der Bruecke (connection: close)
  Status: CONFIRMED

Confirmation:
  AC: AC-5
  Code reference: server/src/main.ts:301
  Evidence: onClientError: TRACK und 'get' -> rohe 400 mit no-store, connection: close, content-length: 0, Socket beendet
  Status: CONFIRMED

Confirmation:
  AC: AC-6
  Code reference: server/src/main.ts:301
  Evidence: 70000-Byte-Kopf -> 431 no-store connection: close (Sonde und T6)
  Status: CONFIRMED

Confirmation:
  AC: AC-7
  Code reference: server/src/main.ts:310
  Evidence: connect -> rohe 501, no-store, close; CONNECT mit Folgedaten: nur 501, Folgeanfrage nicht beantwortet, [CLOSED]
  Status: CONFIRMED

Confirmation:
  AC: AC-8
  Code reference: server/src/main.ts:303
  Evidence: ECONNRESET/!writable nur destroy; Sonde: halbe Zeile 'GET /hea' dann destroy, danach /health 200
  Status: CONFIRMED

Confirmation:
  AC: AC-9
  Code reference: server/src/main.ts:289
  Evidence: setHeader vor jeder Verzweigung; Sonde: 404, /health, Discovery, jwks, oauth-404, /mcp-401, Weiterleitung/Fehler des Ausstellers alle no-store, genau ein cache-control-Wert; eigene Route-Werte ueberschreiben (wie Spec); Array-writeHead verliert keine doppelten Kopfzeilen (Set-Cookie/Link geprueft)
  Status: CONFIRMED

Confirmation:
  AC: AC-10
  Code reference: server/src/main.ts:118
  Evidence: UNBUILDABLE = [TRACE]; Sonde TRACE -> 501 no-store
  Status: CONFIRMED

Confirmation:
  AC: AC-11
  Code reference: server/src/main.ts:249
  Evidence: T11 in main-doors.test.ts gruen (Suite 488/488)
  Status: CONFIRMED

Confirmation:
  AC: AC-12
  Code reference: docs/specs/services/claude-dienst-abschrift.md:233
  Evidence: Reihenfolge, Parser-Antworten no-store, 56 KiB im Vertrag; terse in der Abschrift; contract-Test OK. Vertrag Zeile 223 nennt terse seit Runde 3 (F001 behoben).
  Status: CONFIRMED

AC-13: offen, Live-Pruefung nach dem Ausrollen, nicht Teil dieser Pruefung.

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`).

## Verdict

VERDICT: VERIFIED
Tests: 488 passed, 0 failed, 0 skipped (Server); test_claude_contract.py OK.
Findings: F001 behoben; F002 bis F004 LOW, akzeptabel. AC-1 bis AC-12 bewiesen, AC-13 nachgelagert (offen).

## Geprüfte Dateien

- sha256:2770a0d9c8c81a1d6e16fd5824059c8a0f1da5e1952506cbabffb358fe7a7c99  docs/specs/services/claude-dienst-abschrift.md
- sha256:16e0f92abf21911a4bad8b5874ba16cc9dd339aae9469f76db0606340b83a891  docs/vertrag/claude-verbindung.md
- sha256:4a667508b9cac2acd8c80645f9482550c7cad5465965b889e44393a2ea8b84f9  server/src/main.ts

## Prüfbasis

- base: 97032957a7b15ffaa9efec237bb06928e69f14e5
- blob:256893fb2bce36ccb144044f6cc8d462f98250dd  docs/specs/services/claude-dienst-abschrift.md
- blob:4e07183f922e1e7b6188f7f58631e94527362793  docs/vertrag/claude-verbindung.md
- blob:424662df696fe705903888ae1debb345cc641cc2  server/src/main.ts
- fp:22c7f6461fe13836f369537ef7b1645f67fad6fec93a214ec3ec958a84e055f5  docs/specs/services/claude-dienst-abschrift.md
- fp:509ce9c7d6b22b052c998a7f2c63c752e8fce63dac48a615fe1754d7c1ae2e8d  docs/vertrag/claude-verbindung.md
- fp:3206c6dda82499cab0a86c84dbb3fe380aa280504775c517bdef13c6a76740d6  server/src/main.ts
