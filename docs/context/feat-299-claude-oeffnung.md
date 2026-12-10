# Kontext: Claude-Verbindung F2, Öffnung für alle (Issue #299, Epic #279)

Stand `main` @ 0a12dc5, 2026-12-10.

## Problem und Ziel
Nur Henning kann Restock mit Claude verbinden: Der Dienst weist jedes andere Apple-Konto ab, die Connector-Adresse steht
nirgends, und die Notizen für Apples Prüfer sagen noch, es gebe kein Konto. Danach: Jeder verbindet Restock kostenlos,
höchstens 20 neue Konten je 24 Stunden, Bestandskonten nie betroffen; die Unterlagen für die App-Prüfung liegen bereit.

## Schon erfüllt, nicht erneut bauen
| Kriterium | Beleg |
|---|---|
| Abschnitt „Claude“ ohne Entwicklermodus sichtbar | `SettingsView.swift:309` hängt nur an `account`; `ClaudeSettingsUITests.testClaudeSectionVisibleWithoutDebugArguments` (#344) |
| Keine Pro-Sperre | kein Bezug auf `PremiumService` im Abschnitt; PO 2026-12-10: kostenlos für alle |
| UI-Tests samt größter Schrift und Englisch | `testLargestTextKeepsEverythingReachable`, `testEnglishTexts` (#290) |
| Datenschutztext, Manifest, Angaben für den Fragebogen | #298 (Kommentare am Issue) |

## Offen
1. **Tür** (`server/src/accounts.ts`): `allowedSubsFromEnv` lehnt `*` ab, `admit` kennt nur die Liste.
2. **Adresse in der App** (PO 2026-12-10, Kommentar am Issue), dazu der Satz bei einer Abweisung.
3. **Review-Notizen** `docs/appstore/review-notes.md` (Stand 1.0, „no account registration“).
4. **Store-Texte** `docs/appstore/{de,en}.md`: Block „MIT CLAUDE“, Werbetext, „Was ist neu“ (Vermerk aus #298).
   `scripts/test_asc_texts.py` vergleicht wörtlich mit der gesperrten Spec `app-store-auftritt.md` und verbietet
   „was ist neu“ in den Sprachdateien.
5. **Bildschirmaufnahme**: nur auf einem echten iPhone, nur auf Hennings Wort; hier entsteht das Drehbuch.

## Vorlage
Loose Ends #625: S5a (`server/src/accounts.ts`, Commit bf1fccf: `Door`, `admitOpen`, `doorFromEnv`, `NEW_ACCOUNTS_PER_DAY`),
S5d (`docs/reference/app-review-notizen.md`, `app-store-texte.md`). Unterschied: In Restock ist die Tür Pflicht, ein „erstes
Konto“ gibt es nicht. Loose Ends nennt die Adresse nur auf der Produktseite.

## Betrieb
henemm-infra `scripts/deploy-restock.sh` baut einen festen Stand (`RS_COMMIT`, heute 04ca3a7). Der neue Stand bringt außer der
Tür nur das Entfernen der Gerätezeile beim Abmelden mit (#295, `auth.ts`, `devices.ts`). Werte stehen in
`restock/secrets/server.env`. Öffnen erst nach Merge und grünen Prüfläufen, vorher Meldung an den Leitstand.

## Risiken und Nachbarn
- Grenze erreicht heißt: auch Apples Prüfer wird abgewiesen. Der Wert ist Betriebssache und ohne Code änderbar.
- Kein Kontingent je Konto für Abschrift und Aufträge, nur Körpergrenzen, nginx-Zonen und fail2ban (wie Loose Ends).
- #310 (Tür und bestehende Sitzungen) ist bei offener Tür gegenstandslos, solange niemand ausgesperrt werden soll.
- #311 (doppelte Kennungen, Abschrift über 256 KiB) trifft mit der Öffnung auch fremde Nutzer.

## Analysis
- **Typ:** Feature. **Risiko:** mittel (Zugang öffnet sich für alle), kleiner Code-Umfang nach erprobter Vorlage.
- **Empfehlung:** `ALLOWED_APPLE_SUBS=*` öffnet, `NEW_ACCOUNTS_PER_DAY` (Vorgabe 20) begrenzt; Liste bleibt der zweite Modus.
- **Alternative:** Einladungscode statt offener Tür. Verworfen: braucht Feld in der App und Serverprüfung, der Prüfer bräuchte
  den Code, und es widerspricht „für alle“. Kippt keine ADR.
- **Adresse:** kommt aus der Dienstadresse der App (`ServiceClient.baseURL` + `/mcp`), nicht als zweite Konstante.
- **Reihenfolge:** Dienst, App, Texte; danach Ausrollen mit geschlossener Tür, dann Tür öffnen.

## Übergabe an die Umsetzung (2026-12-10)
- **Tests committet, RED belegt** (`docs/artifacts/feat-299-claude-oeffnung/red-*.txt`). Testdateien nicht neu schreiben.
- **Dienst:** Vorlage `git -C ~/Developer/loose-ends show bf1fccf -- server/src` (`Door`, `admitOpen`, `doorFromEnv`). Feldname `allowedSubs`
  bleibt, nur der Typ wird `Door`; `ACCOUNT_LOCK_ID` verschieden von `MIGRATE_LOCK_ID`. `start()` wirft `allowedSubs` auch bei
  `{ open: true }` ohne gültige Grenze. `allowedSubsFromEnv` entfällt. Meldung `door invalid: <VARIABLE>`.
- **App:** `AccountState.connectorAddress: String` aus `client.baseURL`. Kennungen `claude.address`, `claude.copyAddress`. DEBUG-Argument
  `-claudeCopiedSecondsForUITests 10` verlängert „Kopiert“ (Vorgabe 2 s), nie im Release.
- **Texte:** `docs/appstore/neu-in-1.1.md` mit `## de` und `## en`; `review-notes.md` behält den Abschnitt `## notes`.
- **Lokaler Testlauf:** Gerät `Restock-Validate-272`, `-derivedDataPath build/dd-qa`, beide Sperren nehmen.
- henemm-infra: `deploy-restock.sh` und Runbook fehlen im lokalen Stand von `~/Developer/henemm-infra`, erst dort aktualisieren.

## Übergabe an die Validierung (2026-12-10)
- **Fertig und committet:** Dienst, App, Texte, Doku; Prüfung VERIFIED, 1170 Unit-Tests, 453 Dienst-Tests, `ClaudeSettingsUITests` grün.
- **Offen vor dem Merge:** Durchlauf gegen den lokalen Dienst auf committetem Stand (DoD):
  `scripts/run-claude-settings-walkthrough.sh docs/artifacts/feat-299-claude-oeffnung/durchlauf/dienst` (eigener Unterordner, das Skript
  löscht PNGs im Ziel). Wartet auf beide Sperren; Healthy Habits belegt sie oft.
- **Nach dem Merge:** henemm-infra liegt lokal nicht als Repo vor (`~/Developer/henemm-infra` enthält nur `.claude`), also frisch klonen oder
  auf dem Server arbeiten. `RS_COMMIT` auf den Merge-Stand; Runbook: Tabelle `ALLOWED_APPLE_SUBS` (Liste oder `*`), neue Zeile
  `NEW_ACCOUNTS_PER_DAY` (optional, nur mit `*`), Abschnitt Öffnen, Schließen, Zurückrollen; prüfen, ob `check_env_names` im Deploy-Skript
  den neuen Namen zulässt. Ausrollen mit alter Tür, Leitstand (`leitstand-279`, Arbeitsbereich w2A) melden, dann öffnen. Nie Werte ausgeben.
- **Issue #299 bleibt offen** bis zur Bildschirmaufnahme (Drehbuch `docs/appstore/bildschirmaufnahme.md`).
- `scripts/test_promo_removed.py` ist lokal rot (zählt Textschlüssel, war schon vor #299 rot, läuft nicht in der CI).
