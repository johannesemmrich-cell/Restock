# Durchlauf AC-13 / T16 – Befund (#290)

- Datum: 2026-12-07, 17:45–17:49 Uhr MEZ; erneuter Lauf nach dem Testfix für T14 (Zeile unter der Navigationsleiste), ersetzt den Lauf von 14:00 auf 7abaa80
- Commit: `38bb67974a4c77d20ae1514bb4096a02fe849215` (Umsetzung #290 plus main mit Sender und Auslöser der Abschrift, Testfix T14)
- „Letzter Abgleich“ zeigt weiter „noch keiner“: der Sender aus #292 ruft `recordSync(at:)` nicht, Folge-Issue #333
- Stand: committet; `scripts/run-claude-settings-walkthrough.sh` bricht ab, wenn App-, Test- oder Dienst-Code uncommittet ist, und schreibt den HEAD ins Protokoll
- Simulator: `Restock-Validate-272` (6728F5AB-712F-46E0-A1D1-2047A9771C8E), Erscheinungsbild per `xcrun simctl ui … appearance`, am Ende wieder `light`
- Dienst: `server/scripts/dev-up.sh`, **je Fall ein frischer Start mit eigener Wegwerf-Datenbank und einer Sitzung** (10 Starts, je Selbstprüfung „mit Sitzung 204, ohne 401“), nach jedem Fall per SIGTERM beendet, Ordner entfernt
- Test: `RestockUITests/ClaudeSettingsUITests/testWalkthroughAgainstLocalService` per `scripts/run-claude-settings-walkthrough.sh` (`xcodebuild test-without-building`) mit `TEST_RUNNER_RESTOCK_CLAUDE_UI_{SERVICE,TOKEN,CASE,SHOTS,XXXL,EN}`; jeder der 10 Läufe „Executed 1 test, with 0 failures“, nicht übersprungen
- Bilder: aus dem echten Lauf (`shot()` schreibt dieselbe Aufnahme als `XCTAttachment` und in den SHOTS-Ordner), unverändert kopiert

## Gegenprobe am Dienst (`GET /app/ping`, Kopf `Authorization: Bearer <Sitzung>`, außerhalb des Tests)

Der Dienst antwortet bei gültiger Sitzung **204** (nicht 200; so auch die Selbstprüfung von `dev-up.sh`).

| Fall | vor dem Test | nach dem Test | Erwartung |
|---|---|---|---|
| a Fehler hell / dunkel | 204 / 204 | 401 / 401 | Abmelden im Test trennt die Sitzung |
| b verbunden hell / dunkel | 204 / 204 | 204 / 204 | Sitzung bleibt gültig (Gegenprobe) |
| b verbunden größte Schrift | 204 | 204 | dto. |
| b verbunden englisch | 204 | 204 | dto. |
| c Abmelden hell / dunkel | 204 / 204 | **401 / 401** | AC-13 (c) erfüllt |
| d Konto löschen hell / dunkel | 204 / 204 | **401 / 401** | AC-13 (d) erfüllt |

Zusatzprobe `/auth/apple` (frischer `dev-up.sh`, ohne Apple-Variablen): `POST /auth/apple` → **503**. Im Fall a zeigt die App daraufhin den Satz „Der Dienst ist gerade nicht erreichbar. Bitte später erneut versuchen.“ (vom Test geprüft und im Bild sichtbar).

## Bilder

| Datei | Was zu sehen ist | Befund |
|---|---|---|
| `a-fehler-hell.png` | Abschnitt CLAUDE nach Abmelden und Tipp auf „Mit Apple anmelden“ (Ersatzknopf): Knopf, darunter „Der Dienst ist gerade nicht erreichbar. Bitte später erneut versuchen.“ | sichtbar, vollständig, lesbar |
| `a-fehler-dunkel.png` | wie oben, dunkel | sichtbar, vollständig, lesbar |
| `b-verbunden-hell.png` | CLAUDE verbunden: „Mit Apple angemeldet · Dieses iPhone“, „Letzter Abgleich · noch keiner“, „Abmelden“, „Konto löschen …“, Hinweis „Claude sieht deine offenen Listen. Abmelden trennt nur dieses iPhone. Konto löschen entfernt alles, was der Dienst für Claude von dir aufbewahrt.“ | sichtbar, vollständig, lesbar |
| `b-verbunden-dunkel.png` | wie oben, dunkel | sichtbar, vollständig, lesbar |
| `b-verbunden-groesste-schrift-hell.png` | verbunden in größter Schrift (AccessibilityXXXL): Zeilen umbrechen untereinander („Mit Apple angemeldet“ / „Dieses iPhone“, „Letzter Abgleich“ / „noch keiner“, „Abmelden“, „Konto löschen …“), nichts abgeschnitten innerhalb der Zeilen | sichtbar, lesbar; Ausschnitt der Scrollposition: oberste Zeile reicht unter die Titelleiste, Hinweistext beginnt unten und läuft aus dem Bild (bei dieser Schriftgröße nur per Scrollen ganz lesbar, Erreichbarkeit prüft T14); kein Layoutfehler |
| `b-verbunden-englisch-hell.png` | verbunden englisch: „Signed in with Apple · This iPhone“, „Last sync · none yet“, „Sign out“, „Delete account …“, englischer Hinweis, Titel „Settings“/„Done“ | sichtbar, vollständig, lesbar; Nebenbefund außerhalb von #290: „Support kontaktieren“ und „Rechtliches“ bleiben im Englischen deutsch (bestehender Code in `SettingsView`, nicht durch #290 geändert) |
| `c-abmelden-vorher-hell.png` | verbunden vor dem Abmelden (wie b) | sichtbar, vollständig, lesbar |
| `c-abmelden-nachher-hell.png` | nach „Abmelden“: nicht verbunden, „Mit Apple anmelden“ und Einführungstext inkl. „Ohne Anmeldung verlässt nichts dieses iPhone.“ | sichtbar, vollständig, lesbar |
| `c-abmelden-vorher-dunkel.png` | wie vorher hell, dunkel | sichtbar, vollständig, lesbar |
| `c-abmelden-nachher-dunkel.png` | wie nachher hell, dunkel | sichtbar, vollständig, lesbar |
| `d-loeschen-rueckfrage-hell.png` | Rückfrage „Konto löschen?“ mit „Claude sieht deine Listen danach nicht mehr. Deine Listen in der App bleiben, wie sie sind.“, Knöpfe „Abbrechen“ und „Konto löschen“ (rot) | sichtbar, vollständig, lesbar |
| `d-loeschen-rueckfrage-dunkel.png` | wie oben, dunkel | sichtbar, vollständig, lesbar |
| `d-loeschen-nachher-hell.png` | nach Bestätigung: nicht verbunden, „Mit Apple anmelden“ und Einführungstext | sichtbar, vollständig, lesbar |
| `d-loeschen-nachher-dunkel.png` | wie oben, dunkel | sichtbar, vollständig, lesbar |
