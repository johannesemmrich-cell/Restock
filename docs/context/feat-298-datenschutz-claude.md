# Kontext #298 (F1): Datenschutz und Store-Angaben für die Claude-Verbindung

Stand 2026-12-09. Gesammelt aus Epic #279, Issue #298 (samt Hinweis aus D6), Vertrag `docs/vertrag/claude-verbindung.md`,
`server/`, Inbetriebnahme #296, henemm-infra (`docs/restock-runbook.md`, `docs/backup-offsite.md`, `scripts/backup.sh`,
`scripts/restic-prune-heimserver.sh`, `nginx/`, `restock/docker-compose.yml`, Stand main 2026-12-09) und der Vorlage
Loose Ends #625 (`docs/reference/datenschutz-entwurf.md`, `docs/reference/app-store-datenschutzangaben.md`,
`docs/reference/app-store-texte.md`, Stand e263551).

## Entscheidungen aus Loose Ends (übernommen, nichts neu erfunden)

- Eigener Abschnitt „Wenn du die Verbindung zu Claude nutzt“ mit den Absätzen Anmeldung, Was unser Dienst speichert,
  Abschrift, Aufträge, Kennung dieser Installation, Weckruf, Wo, Server-Protokolle, Sicherungen, Löschen, Apple und Claude.
- Aufträge und Ergebnisse: keine Frist, „bis du dein Konto löschst“ (LE-Wortlaut). Damit ist Punkt 1 des D6-Hinweises
  entschieden, ohne Dienst-Schritt.
- Sicherungen „höchstens 30 Tage“, Server-Protokolle 14 Tage, Rechtsgrundlage Art. 6 Abs. 1 lit. f DSGVO.
- Etikett (App Privacy): User ID, Device ID, Other User Content, je verknüpft, kein Tracking, App Functionality.
  IP-Adresse im nginx-Protokoll kein eigener Typ. Name/E-Mail nicht (requestedScopes = []).
- Store-Beschreibung: eigener Block „MIT CLAUDE, WENN DU WILLST“ und ein Satz, dass nur mit Claude eine Abschrift auf
  unserem Server in Deutschland liegt; Claude nie in den Schlüsselwörtern (Richtlinie 2.3.7).
- Wortlaut der Rechtstexte erst nach Hennings ausdrücklicher, datierter Freigabe (Auto-Freigabe der Spec reicht nicht).

## Abweichungen Restock gegenüber Loose Ends (aus Code belegt)

- Abschrift enthält zusätzlich Notizen (`note`), Menge/Einheit, Kategorie, dringend, Läden (Name, Emoji, geteilt),
  kürzlich Erledigtes (7 Tage) und fällige Nachkäufe (Name, Laden, Fälligkeitstag; abgeleitet aus der Kaufhistorie).
  Nie: Fotos, Mitgliedernamen, Preise, Bons, Kaufhistorie selbst, Menüplan/Rezepte, Einstellungen, Gerätename
  (Vertrag „Was das Gerät verlässt“). Geteilte Läden: Artikel anderer Mitglieder stehen darin, ohne deren Namen.
- „Abmelden“ löscht in Restock das Gerätetoken dieses Geräts (A8, #295; `POST /auth/logout` mit `X-Device`), in LE nicht.
- Aufträge verfallen für die Ausführung nach 7 Tagen (`expired`), bleiben aber gespeichert.
- Kennung der Installation: `SmartCart/Claude/OrderPuller.swift:10` (`UUID()`), Schlüsselbund
  `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` (`KeychainSessionStore.swift:47`).
- Auslöser Senden: `TranscriptTrigger.swift` (`didBecomeActive`, `ModelContext.didSave`, 2 s Entprellung) und Weckruf.
- Bezeichnungen in der App: Einstellungen › „Claude“, „Mit Apple anmelden“, „Abmelden“, „Konto löschen …“.
- Verantwortlicher der Restock-Texte ist Johannes Emmrich (support@emmrich-business.com); der Dienst läuft auf
  `rennwienix` (Hetzner, Konto der HENEMM GmbH). Der Hetzner-AV-Vertrag vom 22.11.2026 nennt als Betroffene nur
  „Nutzer der App Loose Ends“. → offene Rechtsfrage an den PO (nicht im Code lösbar).

## Dienst-Angaben mit Beleg

| Aussage | Beleg |
|---|---|
| Nur Apple-Kennung + Anlagezeit, kein Name, keine E-Mail | `server/migrations/001_accounts.sql`, `SmartCart/Views/Settings/ClaudeAccountSection.swift:132` (`requestedScopes = []`) |
| Sitzung nur als SHA-256, endet nach 90 Tagen ohne Nutzung | `server/src/accounts.ts:6,27` |
| Apple-Token verschlüsselt (AES-256-GCM), Widerruf beim Löschen | `server/src/apple-vault.ts`, `server/migrations/002_apple_tokens.sql`, `deleteAccount` |
| Claude-Zugangsdaten nur als Prüfsumme | `server/migrations/005_oauth.sql` (Kennungen SHA-256), `server/src/oauth-adapter.ts:11` |
| Neueste Abschrift je Konto, kein Verlauf | `server/migrations/003_transcripts.sql`, `putTranscript` |
| Aufträge mit Text, Notiz, Kennungen, Ergebnis; kein Löschen bis Konto löschen | `server/migrations/006_orders.sql`, Vertrag „Zustellung“ (Verfall 7 Tage ohne Löschen) |
| Gerätetoken je Gerät, höchstens 10, 15-min-Grenze, Löschung bei 410/400 | `server/src/devices.ts:10`, Vertrag „Weckruf“, `server/src/apns.ts` |
| Abmelden löscht das Token dieses Geräts | Vertrag „Anmeldung von Claude“ (A8), `server/src/auth.ts` |
| Konto löschen entfernt alles | `server/src/accounts.ts` `deleteAccount`, `konto.test.ts`, Epic-Abnahme (alle sechs Tabellen 0 Zeilen) |
| Server Hetzner, Deutschland | henemm-infra `docs/restock-runbook.md` (A-Eintrag 178.104.143.19 = rennwienix), #296 |
| nginx-Protokoll IP, Adresse, Zeit, Code; 14 Tage | henemm-infra `nginx/nginx.conf:40` (Standard-`access_log`), `nginx/restock.henemm.com.conf` ohne eigenes Log; `/etc/logrotate.d/nginx` `rotate 14` (Beleg LE `docs/artifacts/feat-615-s4e-datenschutz/protokolle.txt`, gleicher Server) |
| Dienstprotokoll ohne Personendaten | `server/src/main.ts:56-59` und Aufrufer (nur feste Ereignisse) |
| Sicherung nachts, verschlüsselt (restic) auf Heimserver in Deutschland, 30 Tage | henemm-infra `docs/backup-offsite.md` Abschnitt Restock (`forget --tag restock --keep-within 28d`), `scripts/backup.sh:416-428`, Rückspielprobe #296; Hetzner-Voll-Image 7 Tage |

## Offene Grenzen (an den PO bzw. ins Issue)

- `--keep-within 28d` zählt ab dem jüngsten Restock-Snapshot: fällt die Sicherung länger aus, bleiben ältere stehen
  (backup.sh alarmiert). LE hat dafür eine strengere Regel; Restock nutzt die Habits-Regel.
- Keine Obergrenze offener Aufträge je Konto (D6-Hinweis Punkt 2) – kein Datenschutztext-Thema, Folge-Issue.
- AV-Vertrag Hetzner deckt nur Loose-Ends-Nutzer; Verhältnis Verantwortlicher (Johannes Emmrich) zum Betreiber des
  Servers (HENEMM GmbH) ungeklärt.

## Plan der Vorgängersitzung (Stand Phase 2)

- Store-Texte `docs/appstore/{de,en}.md` geprüft: keine falsche Aussage (keine „kein Server“-Behauptung, „werbefrei,
  kein Tracking“ stimmt). Den LE-Block „MIT CLAUDE“ nicht hier einbauen: `test_asc_texts.py::test_values_equal_spec_wording`
  bindet die Texte an die gesperrte Haupt-Spec `docs/specs/appstore/app-store-auftritt.md`; Block samt „Was ist neu“
  gehört zu F2 (#299), dort vermerken.
- Einzige Aussage „ausschließlich lokal“ steht in LegalView und datenschutz.md (Abschnitt „Lokale Datenspeicherung“, de/en).
- Manifest: einzig nötige Änderung `NSPrivacyCollectedDataTypeDeviceID` Linked false → true (Installationskennung und
  APNs-Token hängen am Konto; LE: verknüpft). UserID, OtherUserContent, PurchaseHistory (fällige Nachkäufe sind
  Kauftendenzen) sind schon verknüpft deklariert. `PrivacyManifestTests.documented` mitziehen.
- Datenschutzerklärung (LegalView `privacyPolicy` = `datenschutz.md` „## Deutsch“, wortgleich, `test_asc_texts.py` AC-9d):
  „Stand: Dezember 2026“ (Tests mit „Oktober 2026“ für die Erklärung anpassen, Nutzungsbedingungen bleiben Oktober);
  „Lokale Datenspeicherung“ ohne „ausschließlich“ plus Satz „Einen eigenen Dienst (Server) gibt es nur für die freiwillige
  Verbindung zu Claude“; neuer Abschnitt **Verbindung zu Claude (freiwillig)** nach Open Prices mit den LE-Absätzen,
  angepasst an die Abweichungen oben (Abmelden löscht Token dieses iPhones; Notizen, Menge, Kategorie, kürzlich
  Erledigtes, fällige Nachkäufe in der Abschrift; 7-Tage-Verfall der Ausführung); Abschnitte 3 (Apples Push-Dienst),
  4 (Speicherdauer Dienst) und 6 („Konto löschen“) ergänzen. Englisch als Übersetzung in `## English`.
- Keine Aussage zu Auftragsverarbeitung (Hetzner-AV deckt nur LE) → PO-Frage im Freigabe-Schritt.
- Wortlaut braucht Hennings ausdrückliche, datierte Freigabe per AskUserQuestion (LE-Regel), vor dem Einbau.
- Issue-Kommentar am Ende: Fragebogen-Liste (User ID, Device ID, Other User Content, Purchase History, je verknüpft,
  bisherige Typen unverändert) und Text für die Datenschutzseite (pflegt ein Dritter).

## Analysis

Stand 2026-12-09 (Phase 2, Sitzung nach w3F). Drei Suchläufe (Dateien, Specs, Abhängigkeiten) und eine strategische
Bewertung; Plan oben bestätigt, mit folgenden Ergänzungen.

### Type
Feature (Texte und Manifest, keine Logik).

### Affected Files (with changes)

| File | Change Type | Description |
|------|-------------|-------------|
| `SmartCart/Views/Settings/LegalView.swift` | MODIFY | `privacyPolicy` (Z. 150–230): Stand Dezember 2026, „ausschließlich lokal“ weg, neuer Abschnitt „Verbindung zu Claude (freiwillig)“, Abschnitte 3, 4, 6 ergänzt. Nutzungsbedingungen (Z. 236) bleiben Oktober. |
| `docs/appstore/datenschutz.md` | MODIFY | `## Deutsch` wortgleich zu `privacyPolicy`; `## English` als Übersetzung (Z. 90 „Last updated“, Z. 105 „exclusively locally“). |
| `SmartCart/PrivacyInfo.xcprivacy` | MODIFY | DeviceID `Linked` false → true (Z. 86). Alle anderen Typen schon passend (UserID, PurchaseHistory, OtherUserContent verknüpft). |
| `RestockTests/PrivacyManifestTests.swift` | MODIFY | `documented` DeviceID true (Z. 15); Stand Datenschutz Z. 88, 112 → Dezember; neue Prüfungen Claude-Abschnitt und Wegfall „ausschließlich lokal“. Z. 89 (Nutzungsbedingungen) und Z. 271–279 (Parser mit festem String) bleiben. |
| `RestockUITests/DynamicTypeUITests.swift` | MODIFY | Z. 277 Stand-Literal „Oktober 2026“ → Dezember. |

Unverändert, aber geprüft: `scripts/test_asc_texts.py` (AC-9d Wortgleichheit), `scripts/asc_check.py` (vergleicht
datenschutz.md mit der Live-Seite, nur GET, nicht in CI → weicht ab, bis der Dritte die Seite aktualisiert; im Issue
vermerken), Store-Texte `docs/appstore/{de,en}.md` (keine Server-Aussage; Block „MIT CLAUDE“ → F2 #299).

### Scope Assessment
- App-Code: nur Textliteral (~+20 Zeilen, ~5.000 Zeichen) und eine Manifest-Zeile; Tests ~+30 Zeilen.
- Risiko: niedrig technisch; inhaltlich mittel (Rechtstext, Freigabe nötig).

### Technical Approach
- Variante A (gewählt): LE-Abschnitt übernehmen, an Restock-Abweichungen anpassen. Alternative B (eigener Kurztext)
  verworfen: neuer Wortlaut ohne LE-Prüfung, Lücken bei Fristen; C (nur Verweis auf Webseite) verworfen: Seite pflegt
  ein Dritter, Wortgleichheit App/Seite ist ADR-artig festgelegt (`app-store-auftritt.md` AC-9d). A kippt nur, wenn
  der PO einen anderen Verantwortlichen wählt (dann Abschnitt 1 neu).
- Nur Absätze im Muster `**Titel**\nText`, keine Aufzählungspunkte → die Zählung 18 in
  `testAllThreeDocumentsHaveNoRawMarkdownLeft` bleibt gültig; keine Zeile mit „- “ beginnen lassen.
- „Wo“ neutral: „auf einem Server der Hetzner Online GmbH in Deutschland“; keine Aussage zu Auftragsverarbeitung.
- Abweichungen gegenüber LE (Pflicht): Abschrift mit Notizen, Menge/Einheit, Kategorie, dringend, Läden,
  kürzlich Erledigtes (7 Tage), fällige Nachkäufe; geteilte Läden: Artikel anderer Mitglieder ohne Namen;
  „Abmelden“ löscht das Gerätetoken dieses iPhones; Aufträge verfallen für die Ausführung nach 7 Tagen, bleiben gespeichert.

### Reihenfolge
1. Spec mit Entwurf des Wortlauts (de + en). 2. PO-Freigabe des Wortlauts mit Datum (AskUserQuestion), zusammen mit
der Frage zum Verantwortlichen. 3. RED. 4. Einbau. 5. GREEN, Durchlauf (Datenschutzerklärung in der App öffnen).
6. Issue-Kommentar: Fragebogen-Liste + Text für die Datenschutzseite; Vermerk an #299.

### Open Questions (PO, im Freigabe-Schritt)
- Verantwortlicher: Johannes Emmrich bleibt (Server bei HENEMM GmbH als Dienstleister) / HENEMM GmbH wird
  Verantwortliche / vorerst offen lassen. Hetzner-AV um Restock erweitern? Rechtsfrage, nicht im Code lösbar.
