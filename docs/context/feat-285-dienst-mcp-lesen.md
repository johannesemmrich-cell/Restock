# Kontext: #285 (Epic #279, D5) – Dienst: MCP-Endpunkt mit Lesewerkzeugen und Anleitung

## Auftrag

Claude kann Restock lesen: Läden, offene Artikel, Suche, fällige Nachkäufe. Nur der Dienst (`server/`), kein App-Code,
keine Migration. Vorgaben des Auftrags: eine Workflow-Runde in dieser einen Sitzung (kein `workflow.py chain`), eigener
Worktree, keine Geheimnisse im Repo, nichts auf Hennings Geräten, Sperren der Mac-Läufe beachten (Dienst-Tests brauchen
kein Xcode).

## Stand auf `main` (f223f52)

- `server/src/mcp.ts` (11 Zeilen, D4): `mcpHandler()` ohne Werkzeuge, ohne Datenbank, Name `restock`.
- `server/src/main.ts`: `start()` ruft `mcpHandler()`; `/mcp` läuft über `mcpRoute(handler, authenticate)`, das geprüfte
  Token reist als `authInfo` (Konto in `extra.account`, gesetzt in `oauth-provider.ts`). `StartOptions.oauth.verifier`
  erlaubt Tests einen eigenen Prüfer (so in `anmeldung-rand.test.ts`).
- `server/src/transcripts.ts` (D3): `getTranscript(pool, account)` liefert die gespeicherte Abschrift oder `undefined`.
- `server/package.json`: `@modelcontextprotocol/server` 2.4.0 (Version der Vorlage), `zod` nur indirekt (4.6.7 im Lockfile).
- Tests: `server/test/*.test.ts` gegen echtes Postgres (`freshPool`, eigenes Schema je Test), Helfer `abschrift.ts`
  (Vertragsbeispiele, Bausteine), `service.ts`. Lokal ohne Docker: `server/scripts/test-local.sh` (Wegwerf-Postgres aus
  Homebrew). CI: `.github/workflows/server.yml`.

## Vertrag

`docs/vertrag/claude-verbindung.md`, Abschnitte „Was das Gerät verlässt (Abschrift)“ und „Werkzeuge für Claude“:
vier Lesewerkzeuge `overview`, `list_items`, `search_items`, `due_soon`; sie antworten aus der zuletzt gesendeten
Abschrift und nennen ihr `generatedAt`; der Dienst rechnet nichts nach und leitet nichts ab. `get_order_result` und die
Schreibwerkzeuge gehören zu D6 (#286). Beispiele: `contracts/claude/valid/transcript.json`, `transcript-leer.json`.

## Vorlagen

- Healthy Habits (`henemm/Meditationstimer` @ d3888a1): `server/src/mcp.ts` (zustandslos, `createMcpHandler`, frischer
  `McpServer` je Anfrage, Konto nur aus `authInfo`, Hülle `guarded`, `readOnlyHint`), `server/src/read-tools.ts` (reine
  Funktionen, Suche ohne Groß-/Kleinschreibung und Akzente), `server/test/mcp-client.ts` (MCP-Client im Prozess).
- Loose Ends (`henemm/loose-ends` @ df675ef): `server/src/anleitung.ts` (Text für `instructions`, höchstens 2048 Bytes),
  `server/test/mcp-anleitung.test.ts` (Länge, nur vorhandene Werkzeugnamen).

## Risiken

- Kontotrennung: Das Konto darf nur aus dem geprüften Token kommen, nie aus einem Werkzeug-Argument.
- Die Abschrift enthält Texte des Nutzers (Artikelnamen, Notizen); sie gehen als Daten an Claude, nie als Anweisung des
  Dienstes. Fehlermeldungen nennen keine fremden Inhalte.
- Die Anleitung darf in D5 keine Werkzeuge nennen, die es erst ab D6 gibt.

## Analysis

**Art:** Feature, nur Dienst. **Risiko:** mittel (Kontotrennung an einer tokengeschützten Tür; kein Schreiben, keine Migration).

### Ansatz (Empfehlung)

Vier Lesewerkzeuge nach dem Vertrag, getrennt in reine Funktionen (`read-tools.ts`) und die MCP-Hülle (`mcp.ts`), die
Anleitung in `anleitung.ts`. Der Handler bleibt zustandslos (frischer `McpServer` je Anfrage), das Konto kommt nur aus dem
geprüften Token (`authInfo.extra.account`), die einzige Datenbankabfrage ist `getTranscript(pool, konto)`.

| Datei | Art | Zweck |
|---|---|---|
| `server/src/read-tools.ts` | neu | reine Funktionen der vier Werkzeuge über einer Abschrift |
| `server/src/anleitung.ts` | neu | Text für `instructions`, höchstens 2048 Bytes |
| `server/src/mcp.ts` | ändern | `mcpHandler(pool, now)`, Werkzeuge, Hülle `guarded`, Eingabeschemas |
| `server/src/main.ts` | ändern | reicht Pool und Uhr an `mcpHandler` |
| `server/package.json`, Lockfile | ändern | `zod` 4.6.7 ausdrücklich (bisher nur indirekt vorhanden, Version der Vorlage) |
| `server/test/mcp-*.ts` | neu | Client im Prozess, Lesewerkzeuge, Anleitung, Tür mit zwei Konten |
| `docs/vertrag/claude-verbindung.md` | ergänzen | Abschnitt „Lesewerkzeuge (D5)“: Argumente und Antwortform |

### Befunde der unabhängigen Bewertung (Plan-Agent), übernommen

- **Größe:** Eine Abschrift darf 2000 Artikel tragen; `list_items` und `search_items` liefern höchstens 200 Zeilen und
  nennen `total` und `truncated`.
- **Alter:** Jede Antwort nennt neben `generatedAt` die Uhr des Dienstes (`now`) und das Alter in ganzen Stunden
  (`ageHours`, nie negativ). Das ist keine Ableitung aus den Daten der Abschrift.
- **Fremde Texte:** Artikelnamen, Notizen und Ladennamen (in geteilten Läden auch von anderen Mitgliedern) erscheinen nur
  als JSON-Werte, nie in Meldungstexten; Ablehnungen spiegeln keine Eingabe; die Anleitung sagt, dass diese Texte Daten
  sind und keine Anweisungen.
- **Kennungen:** Die Meldung für einen unbekannten Laden ist immer dieselbe, gleich ob die Kennung nirgends oder in einem
  anderen Konto existiert (es wird ohnehin nur das eigene Dokument geladen).
- **Ablehnungen** (unbekannter Laden, widersprüchliche Argumente, leere Suche) tragen `isError`; „noch keine Abschrift“
  ist keine Ablehnung, sondern eine Antwort mit Hinweis.

### Alternativen

| Variante | Vorteil | Nachteil | Urteil |
|---|---|---|---|
| Laden nur per Kennung wählen | eindeutig | Claude braucht vor jeder Liste `overview` | verworfen |
| Laden per Name **oder** Kennung | „Was steht bei Lidl?“ in einem Aufruf | Namen können doppelt sein (dann Ablehnung mit Verweis auf `overview`) | gewählt |
| Ein Werkzeug mit der ganzen Abschrift | am einfachsten | bis 256 KiB je Antwort, weicht vom Vertrag ab | verworfen |
| Kennzeichen „überfällig“ je Nachkauf | bequemer für Claude | der Dienst leitet laut Vertrag nichts ab; `now` und `dueSince` genügen | verworfen |
| Eingabeschemas ohne `zod` (JSON-Schema von Hand) | keine ausdrückliche Abhängigkeit | weicht von der Vorlage ab, `zod` ist ohnehin installiert | verworfen |

Keine frühere Entscheidung (ADR, Epic) wird gekippt.

### Abgrenzung

`get_order_result` und alle Schreibwerkzeuge: D6 (#286). Die Anleitung nennt in D5 nur die vier Lesewerkzeuge und sagt,
dass Eintragen noch nicht möglich ist; die Grundregeln für das Eintragen stehen schon drin (Akzeptanzkriterium).
