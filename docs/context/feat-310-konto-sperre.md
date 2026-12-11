# Kontext: Ein Konto sperren, Tür und bestehende Sitzungen (Issue #310, Epic #279)

## Auftrag
Gilt weiter: `docs/context/fix-311-abschrift-grenzen.md`, Abschnitt „Auftrag des Leitstands“ samt Nachtrag. Nachtrag der Vorgängerin
(2026-12-11): Tür steht auf offen (`ALLOWED_APPLE_SUBS=*`, der Vermerk am Issue ist veraltet). Klären, wie ein einzelnes Konto gesperrt wird
(App-Sitzung und Claude-Token) und was mit Sitzungen passiert, wenn die Tür wieder eine Liste wird; das Kleinere umsetzen, wenn es die ehrliche
Antwort ist. Ausrollen erst nach neuer Rückmeldung des Leitstands (`RS_COMMIT` in henemm-infra `scripts/deploy-restock.sh`, Muster
henemm-infra#641, Rückweg `fc3e16a`, Umgebungsdatei nie anfassen). Vor dem Einreichen von 1.1 fertig. Am Ende Arbeitsordner
`fix-311-abschrift-grenzen` samt Zweig weg. Ergebnisse in zwei Sätzen an `w2A:p1`; danach eigenen Arbeitsbereich schließen.

## Analysis
**Ist.** Die Tür (`admit` in `server/src/accounts.ts`) wirkt nur beim Anmelden (`auth.ts`, `oauth-return.ts`). Eine Sitzung lebt 90 Tage gleitend, ein
Claude-Zugang 1 h, sein Refresh-Token 30 Tage rotierend, beides verlängert sich also durch Nutzung. Bei offener Tür hilft auch das Löschen der
Sitzungen nicht: das Konto meldet sich neu an. Es gibt heute kein Mittel, ein einzelnes Konto auszusperren.

**Vorbilder.** Loose Ends (`server/src/accounts.ts`, Entscheidung zu #625) und Healthy Habits haben dieselbe Lücke; beide kennen weder Sperre noch
Tür je Anfrage. Nichts zu übernehmen.

**Die App und 401.** `AccountState.withSession` beendet bei 401 die Sitzung und leert die Ablage. Danach ist „Konto löschen“ nicht mehr erreichbar und
eine neue Anmeldung scheitert an der Sperre. 401 (Wortlaut des Issues) widerspräche also der zweiten Forderung „Löschen muss immer möglich sein“.
403 behandeln alle ausgelieferten App-Fassungen als „abgelehnt“: Sitzung bleibt, Löschen bleibt, nach dem Entsperren geht es weiter.

**Löschen hebt die Sperre auf.** Der veröffentlichte Datenschutztext sagt zu, dass Löschen alles entfernt; ein Rest (Prüfsumme der Kennung) wäre ein
Bruch. Die Grenze wird benannt.

| Variante | Wirkung bei offener Tür | Wirkung bei Liste | Umfang |
|---|---|---|---|
| A Tür je Anfrage (Issue) | keine | wirft alle Nichtgenannten hinaus, auch echte Nutzer | alle Wege brauchen die Tür |
| **B Sperrfeld am Konto (gewählt)** | sperrt genau eines, sofort, ohne Neustart | Sitzungen bleiben; wer auch sie sperren will, setzt das Feld mit einem Befehl | 1 Spalte, etwa 30 Zeilen |
| C `BLOCKED_…` in der Umgebung | ja, erst nach Neustart | wie A | Umgebungsdatei, Neustart |

**Entscheidung:** B. Kippen würde sie: ein Betreiber ohne Datenbankzugang (dann Verwaltungsweg) oder wiederkehrender Missbrauch durch
Löschen und Neuanmelden (dann Prüfsummen-Liste samt Datenschutztext).

**Betroffen:** `server/migrations/007`, `accounts.ts`, `main.ts`, `app-routes.ts`, `app-device.ts`, `app-orders.ts`, `oauth-provider.ts`, Tests, Vertrag, Specs, CLAUDE.md.
