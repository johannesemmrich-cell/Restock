---
entity_id: datenschutz-claude-verbindung
type: feature
created: 2026-12-09
updated: 2026-12-09
status: draft
workflow: feat-298-datenschutz-claude
tags: [datenschutz, legalview, privacy-manifest, claude-verbindung, app-store, issue-298, epic-279]
---

# Datenschutz und Store-Angaben für die Claude-Verbindung (Issue #298, Schritt F1 von Epic #279)

## Approval

- [ ] Approved

Freigabe des Wortlauts (eigener, zweiter Schritt, siehe Abschnitt "Freigabe des Wortlauts"): steht aus. Datum und Wortlaut-Freigabe trägt Henning ein, bevor etwas in `LegalView.swift` oder `docs/appstore/datenschutz.md` eingebaut wird.

## Purpose

Die freiwillige Verbindung zu Claude (Epic #279) legt erstmals Daten auf einem eigenen Dienst ab: Konto, Abschrift der offenen Einkaufsliste, Aufträge, Kennung der Installation, Gerätetoken für den Weckruf. Die Datenschutzerklärung sagt heute noch "ausschließlich lokal", das Privacy-Manifest führt die Geräte-Kennung als nicht verknüpft. Diese Spec bringt Erklärung (Deutsch maßgeblich, Englisch übersetzt), Manifest und die Angaben für App Store Connect in Übereinstimmung mit dem, was der Dienst tatsächlich speichert, damit die Verbindung für alle geöffnet werden kann (Öffnung in F2, #299).

## Source

- **File:** `SmartCart/Views/Settings/LegalView.swift`
- **Identifier:** `static let privacyPolicy` (Literal, Z. 150 bis 230); Spiegel `docs/appstore/datenschutz.md` (`## Deutsch` wortgleich, `## English` Übersetzung); Manifest `SmartCart/PrivacyInfo.xcprivacy` (Eintrag `NSPrivacyCollectedDataTypeDeviceID`)

Analyse, Belege je Aussage und Abweichungen gegenüber der Vorlage Loose Ends: `docs/context/feat-298-datenschutz-claude.md`. Vorlage (nur gelesen, nichts geändert): `/Users/hem/Developer/loose-ends/docs/reference/datenschutz-entwurf.md`, `app-store-datenschutzangaben.md`, `app-store-texte.md`.

## Dependencies

| Entity | Type | Purpose |
|--------|------|---------|
| `docs/vertrag/claude-verbindung.md` | Vertrag | Quelle für "Was das Gerät verlässt", Anmeldung, Zustellung, Weckruf |
| `docs/context/feat-298-datenschutz-claude.md` | Kontext | Belege je Aussage, Abweichungen gegenüber Loose Ends |
| `docs/specs/views/legal-text-darstellung.md` | Spec | Darstellungsregel (nur `**Titel**\nText`-Absätze, Zählung 18 Aufzählungspunkte in `testAllThreeDocumentsHaveNoRawMarkdownLeft`) |
| `docs/specs/appstore/app-store-auftritt.md` | Spec (gesperrt) | AC-9d: App-Text und Datenschutzseite wortgleich; wird nicht geändert |
| `scripts/test_asc_texts.py` | Test | Wortgleichheit `LegalView.privacyPolicy` und `datenschutz.md` `## Deutsch` |
| `scripts/asc_check.py` | Skript (nur GET, nicht in CI) | vergleicht `datenschutz.md` mit der Live-Seite, weicht ab bis zur Aktualisierung durch den Dritten |
| `RestockTests/PrivacyManifestTests.swift` | Test | Manifest-Dokumentation und Rechtstext-Prüfungen |
| `RestockUITests/DynamicTypeUITests.swift` | UI-Test | öffnet die Rechtstexte, Stand-Literal |
| Loose Ends #625 (Vorlage) | extern, lesend | geprüfter Wortlaut, Fragebogen-Antworten |
| Epic #279, F2 #299 | Issue | Store-Block "MIT CLAUDE" und "Was ist neu" gehören zu F2 |

## Scope

### Affected Files

| File | Change Type | Description |
|------|-------------|-------------|
| `SmartCart/Views/Settings/LegalView.swift` | MODIFY | `privacyPolicy`: Stand Dezember 2026, "ausschließlich" in "Lokale Datenspeicherung" weg plus Satz zum eigenen Dienst, neuer Abschnitt "Verbindung zu Claude (freiwillig)" nach Open Prices, Ergänzungen in Abschnitt 3, 4, 6. Nutzungsbedingungen (Z. 236) bleiben Oktober 2026. |
| `docs/appstore/datenschutz.md` | MODIFY | `## Deutsch` wortgleich zu `privacyPolicy`; `## English` als Übersetzung ("Last updated: December 2026", "exclusively" weg, neuer Abschnitt) |
| `SmartCart/PrivacyInfo.xcprivacy` | MODIFY | `NSPrivacyCollectedDataTypeDeviceID`: `Linked` false zu true (Z. 86); Kommentar der Zeile angepasst |
| `RestockTests/PrivacyManifestTests.swift` | MODIFY | `documented` DeviceID true (Z. 15); Stand-Literale Z. 88 und 112 auf Dezember 2026 (Z. 89 Nutzungsbedingungen und der Parser-Test Z. 271 bis 279 mit festem String bleiben); neue Prüfungen für den Claude-Abschnitt |
| `RestockUITests/DynamicTypeUITests.swift` | MODIFY | Z. 277 Stand-Literal "Oktober 2026" zu "Dezember 2026"; Prüfung, dass der neue Abschnittstitel in der geöffneten Datenschutzerklärung als Textelement vorkommt |

### Estimated Changes

- Files: 5 (App-Code nur ein Textliteral und eine Manifest-Zeile; keine Logik, kein neues Bauteil, keine Änderung an `project.pbxproj`, `ci.yml`, Entitlements)
- LoC: +95/-12 (Literal rund +25 Zeilen mit rund 5.000 Zeichen, `datenschutz.md` rund +50 für de und en, Tests rund +30)

Nicht geändert, aber geprüft: `docs/appstore/{de,en}.md` (keine falsche Aussage, kein "kein Server"), `docs/specs/appstore/app-store-auftritt.md` (gesperrt), Server, Vertrag.

## Implementation Details

**Ansatz (Variante A, gewählt):** Den geprüften Abschnitt aus Loose Ends übernehmen und an die Restock-Abweichungen anpassen. Verworfen: B (eigener Kurztext, ungeprüfte Fristen), C (nur Verweis auf die Webseite, die ein Dritter pflegt; Wortgleichheit App und Seite ist durch AC-9d der Haupt-Spec festgelegt). Abschnitt 1 nennt nach PO-Entscheidung vom 2026-12-09 zwei Verantwortliche: Johannes Emmrich für die App, die HENEMM GmbH für den Dienst der Claude-Verbindung (wie in Loose Ends).

**Form:** Nur Absätze im Muster `**Titel**\nText`, durch Leerzeilen getrennt, keine Zeile beginnt mit "- ". Dadurch bleibt die Zählung 18 Aufzählungspunkte (Datenschutz 6 plus 6, Nutzungsbedingungen 3 plus 3, vgl. `testAllThreeDocumentsHaveNoRawMarkdownLeft`) unverändert. Die Trennlinien `---` bleiben wie im Bestand zwischen den nummerierten Abschnitten.

**Abweichungen gegenüber Loose Ends (belegt in der Kontextdatei):**

- Die Abschrift enthält zusätzlich Notiz, Menge und Einheit, Kategorie, dringend, Läden (Name, Emoji, geteilt), kürzlich Erledigtes (7 Tage) und fällige Nachkäufe (Name, Laden, Fälligkeitstag). Nie dabei: Fotos, Namen von Mitgliedern, Preise, Bons, die Kaufhistorie selbst, Menüplan und Rezepte, Einstellungen, Gerätename. In geteilten Läden stehen Artikel anderer Mitglieder darin, ohne deren Namen.
- "Abmelden" löscht in Restock das Gerätetoken dieses iPhones (A8, #295); in Loose Ends nicht.
- Aufträge verfallen für die Ausführung nach 7 Tagen, bleiben aber gespeichert bis zur Kontolöschung.
- Bezeichnungen in der App: Einstellungen, "Claude", "Mit Apple anmelden", "Abmelden", "Konto löschen ...".
- Keine Aussage zur Auftragsverarbeitung (der Hetzner-AV-Vertrag nennt nur Nutzer der App Loose Ends). "Wo": Server der Hetzner Online GmbH in Deutschland.

### Entwurf des Wortlauts (Deutsch, maßgeblich)

Änderungen an `LegalView.privacyPolicy` und `datenschutz.md` `## Deutsch`; alles nicht Genannte bleibt Wort für Wort wie heute (Abschnitt 5, 7, Barcode-Scanner, Geteilte Listen, Fotos, Community-Preise, Open Prices, In-App-Käufe, Keine Analyse).

**Kopfzeile** (Z. 152): `Stand: Dezember 2026`

**Abschnitt "1. Verantwortlicher"** (ersetzt den bisherigen Inhalt; PO-Entscheidung 2026-12-09):

> **1. Verantwortlicher**
>
> Für die App:
> Johannes Emmrich
> Eichenaue 14, 48157 Münster
> E-Mail: support@emmrich-business.com
>
> Für den Dienst der freiwilligen Verbindung zu Claude (siehe „Verbindung zu Claude (freiwillig)“):
> HENEMM GmbH, vertreten durch den Geschäftsführer Henning Emmrich
> Eichenaue 14, 48157 Münster
> E-Mail: henning@henemm.com

**Absatz "Lokale Datenspeicherung"** (ersetzt den bisherigen, ohne "ausschließlich"):

> **Lokale Datenspeicherung**
> Restock speichert alle Einkaufsdaten (Listen, Artikel, Geschäfte, Kaufhistorie, Preise) lokal auf deinem Gerät mittels SwiftData. Diese Daten verlassen dein Gerät nur im Rahmen der unten beschriebenen Dienste. Einen eigenen Dienst (Server) gibt es nur für die freiwillige Verbindung zu Claude, siehe „Verbindung zu Claude (freiwillig)“; ohne sie gibt es kein Konto bei uns und keinen Datenverkehr zu unserem Dienst.

**Neuer Abschnitt**, eingefügt direkt nach "Open Prices (nur nach ausdrücklicher Anmeldung)" und vor "In-App-Käufe":

> **Verbindung zu Claude (freiwillig)**
> Das ist freiwillig. Ohne sie gibt es kein Konto bei uns und keinen Datenverkehr zu unserem Dienst. Du nutzt sie, indem du dich in den Einstellungen unter „Claude“ mit „Mit Apple anmelden“ anmeldest; damit entsteht dein Konto bei uns. Dann gilt zusätzlich:
>
> **Anmeldung**
> Du meldest dich nur mit Apple an. Wir fragen Apple weder nach deinem Namen noch nach deiner E-Mail-Adresse. Gespeichert wird nur die Kennung, die Apple für dich in dieser App vergibt, und der Zeitpunkt, zu dem das Konto angelegt wurde.
>
> **Was unser Dienst speichert**
> Eine Anmeldung (Sitzung) speichern wir nur als Prüfsumme, nicht im Klartext; sie endet, wenn du sie 90 Tage nicht benutzt oder wenn du dich abmeldest. Das Zugangsmerkmal, das Apple uns bei der Anmeldung gibt, speichern wir verschlüsselt, um es beim Löschen deines Kontos bei Apple zu widerrufen. Verbindest du Claude (den Konnektor in claude.ai), speichern wir dessen Zugangsdaten ebenfalls nur als Prüfsumme.
>
> **Abschrift deiner Einkaufslisten**
> Solange du angemeldet bist, schickt die App eine Abschrift deiner Einkaufslisten an den Dienst, auch wenn du Claude noch nicht verbunden hast. Je Artikel sind das der Name, die Notiz, Menge und Einheit, die Kategorie, ob er dringend ist, und der Laden. Je Laden sind es der Name, das Symbol und ob er geteilt ist. Dazu kommen die Artikel, die du in den letzten 7 Tagen erledigt hast, und die fälligen Nachkäufe mit Name, Laden und Fälligkeitstag; sie werden aus deiner Kaufhistorie abgeleitet, die Kaufhistorie selbst wird nicht gesendet. Nicht dabei sind Fotos, Namen von Mitgliedern geteilter Läden, Preise, Bons, Menüplan und Rezepte, deine Einstellungen und der Name deines Geräts. In geteilten Läden stehen auch Artikel anderer Mitglieder darin, ohne deren Namen. Außerdem steht darin, wann die Abschrift erstellt wurde. Die App sendet beim Start, wenn du zur App zurückkehrst, kurz nach Änderungen an deinen Listen und wenn der Weckruf sie weckt. Der Dienst behält nur die jeweils neueste Abschrift; jede neuere überschreibt die vorige. Sie dient dazu, dass Claude deine Listen lesen kann, wenn du Claude verbindest. „Abmelden“ hält das Senden von diesem Gerät an; die zuletzt gesendete Abschrift bleibt beim Dienst, bis du dein Konto löschst.
>
> **Aufträge aus Claude**
> Bittest du Claude, einen Artikel hinzuzufügen, abzuhaken, zu ändern, zu verschieben oder zurückzuziehen, speichert der Dienst diesen Auftrag mit seinem Inhalt (zum Beispiel Artikelname, Notiz und Menge), bis deine App ihn übernimmt, und danach das Ergebnis. Holt deine App einen Auftrag 7 Tage lang nicht ab, wird er nicht mehr ausgeführt; gespeichert bleibt er trotzdem. Aufträge und Ergebnisse bleiben gespeichert, bis du dein Konto löschst.
>
> **Kennung dieser Installation**
> Wenn die App Aufträge von Claude abholt und deren Ergebnis meldet, schickt sie eine zufällige Kennung dieser Installation mit. Die App erzeugt sie einmal selbst und legt sie im Schlüsselbund dieses Geräts ab; sie wird nicht über iCloud abgeglichen und ist kein Merkmal des Geräts wie Seriennummer oder Werbekennung. Der Dienst vermerkt sie an dem Auftrag, den dieses Gerät übernimmt, und am Ergebnis, damit ein Auftrag jeweils an ein Gerät geht und nur dieses das Ergebnis melden kann. Sie bleibt mit dem Auftrag gespeichert, bis du dein Konto löschst. Dieselbe Kennung schickt die App auch mit, wenn sie sich für den Weckruf meldet; sie wird dann zusammen mit dem Gerätetoken gespeichert.
>
> **Weckruf**
> Damit deine App Aufträge aus Claude zügig abholt, ohne dass du sie öffnen musst, kann der Dienst sie still wecken. Dafür fragt die App nach der Anmeldung und bei jedem Start, solange du angemeldet bist, bei Apple ein Gerätetoken an und schickt es an den Dienst, zusammen mit der Art des Systems (Test oder Produktion) und der Kennung dieser Installation. Das Gerätetoken ist eine Adresse, die Apple für diese App auf diesem Gerät vergibt; es enthält weder deinen Namen noch etwas aus deinen Listen. Der Dienst speichert je Gerät eines, mit dem Zeitpunkt der letzten Meldung, höchstens zehn Geräte je Konto; kommt ein elftes dazu, fällt das älteste weg. Hinterlegt Claude einen neuen Auftrag, schickt der Dienst über den Push-Dienst von Apple (APNs) eine stille Mitteilung an deine Geräte. Sie hat einen festen Inhalt, enthält nichts aus deinen Listen und zeigt nichts an; die App holt daraufhin den Auftrag ab. Der Dienst schickt je Gerät höchstens eine solche Mitteilung in 15 Minuten. Das Gerätetoken bleibt gespeichert, bis du dich auf diesem Gerät abmeldest, bis du dein Konto löschst, bis Apple es als ungültig meldet, bis dasselbe Token bei einem anderen Konto oder Gerät gemeldet wird oder bis es als ältestes von mehr als zehn Geräten wegfällt.
>
> **Wo**
> Der Dienst läuft auf einem Server der Hetzner Online GmbH in Deutschland.
>
> **Server-Protokolle**
> Wenn du den Dienst aufrufst, schreibt der Webserver deine IP-Adresse, die aufgerufene Adresse, den Zeitpunkt und den Antwortcode in ein Protokoll. Wir brauchen es, um Fehler zu finden und Missbrauch abzuwehren (Art. 6 Abs. 1 lit. f DSGVO, berechtigtes Interesse). Die Protokolle werden nach 14 Tagen gelöscht.
>
> **Sicherungen**
> Die Datenbank des Dienstes wird nachts gesichert, verschlüsselt auf einem weiteren Rechner in Deutschland. Sicherungen werden höchstens 30 Tage aufbewahrt.
>
> **Löschen**
> In den Einstellungen unter „Claude“ löschst du mit „Konto löschen ...“ dein Konto. Das entfernt dein Konto und alle Daten, die der Dienst zu diesem Konto gespeichert hat, darunter die Abschrift deiner Listen, Aufträge und Ergebnisse und die Gerätetoken für den Weckruf, und widerruft die Anmeldung bei Apple. Vorhandene Sicherungen laufen innerhalb von 30 Tagen aus. „Abmelden“ beendet die Sitzung auf diesem Gerät und löscht das Gerätetoken dieses Geräts.
>
> **Apple und Claude**
> Bei der Anmeldung und beim Weckruf handelt Apple nach Apples Datenschutz; die stille Mitteilung stellt Apples Push-Dienst zu. Was Claude (Anthropic) mit dem macht, was du dort schreibst oder abrufst, regelt Anthropics Datenschutz, nicht dieser Text.

**Abschnitt 3 "Weitergabe an Dritte"** (ersetzt den Satz mit der Klammer, ergänzt einen Satz):

> Deine Daten werden nicht verkauft oder vermarktet. Eine Weitergabe erfolgt ausschließlich im Rahmen der oben genannten Dienste (Apple CloudKit, Open Food Facts, Open Prices, OpenStreetMap-Ortssuche) und nur in dem Umfang, der für die jeweilige Funktion notwendig ist. Nutzt du die Verbindung zu Claude, kommen Apple (Anmeldung) und Apples Push-Dienst (stille Mitteilung für den Weckruf) dazu; dabei gilt Apples Datenschutz.

**Abschnitt 4 "Speicherdauer"** (Satz angehängt):

> Daten auf deinem Gerät bleiben bis zur Deinstallation der App erhalten. iCloud-Daten werden nach Apples Richtlinien verwaltet und können in den iCloud-Einstellungen gelöscht werden. Daten bei unserem Dienst (nur bei der Verbindung zu Claude) bleiben gespeichert, bis du dein Konto löschst; Ausnahmen: eine Anmeldung endet nach 90 Tagen ohne Nutzung, Server-Protokolle werden nach 14 Tagen gelöscht, Sicherungen höchstens 30 Tage aufbewahrt.

**Abschnitt 6 "Datenlöschung"** (Satz angehängt):

> Alle lokalen Daten kannst du durch Deinstallation der App löschen. Für iCloud-Daten nutze Einstellungen → [dein Name] → iCloud auf deinem Gerät. Geteilte Listen-Daten bleiben in Apples CloudKit gespeichert, bis du uns unter der unten genannten Adresse um Löschung bittest. Dein Konto bei unserem Dienst löschst du selbst in den Einstellungen unter „Claude“ mit „Konto löschen ...“; das entfernt alle Daten, die der Dienst zu diesem Konto gespeichert hat.

Hinweis zur Umsetzung: In der Kontextdatei steht "Datenlöschung" als Abschnitt 6 (Überschrift "6. Datenlöschung"); die Anführungszeichen im Literal folgen dem Bestand (ASCII `"` in "Preise anonym mit anderen teilen" bleibt, neue Texte benutzen „ “). Einzelne Formulierungen dürfen beim Einbau nur nach neuer Freigabe vom Entwurf abweichen.

### Entwurf des Wortlauts (Englisch, Übersetzung)

Wortgetreu zum deutschen Entwurf, in `docs/appstore/datenschutz.md` `## English`. Die Zeile "This is a translation for convenience. In case of any discrepancy, the German version prevails." bleibt.

**Kopfzeile:** `Last updated: December 2026`

**Section "1. Controller":**

> **1. Controller**
>
> For the app:
> Johannes Emmrich
> Eichenaue 14, 48157 Münster
> Email: support@emmrich-business.com
>
> For the service of the optional connection to Claude (see "Connection to Claude (optional)"):
> HENEMM GmbH, represented by its managing director Henning Emmrich
> Eichenaue 14, 48157 Münster
> Email: henning@henemm.com

> **Local data storage**
> Restock stores all shopping data (lists, items, stores, purchase history, prices) locally on your device using SwiftData. This data only leaves your device as part of the services described below. We run a service (server) of our own only for the voluntary connection to Claude, see "Connection to Claude (voluntary)"; without it there is no account with us and no traffic to our service.

**Neuer Abschnitt** nach "Open Prices (only after explicit sign-in)" und vor "In-app purchases":

> **Connection to Claude (voluntary)**
> This is voluntary. Without it there is no account with us and no traffic to our service. You use it by signing in with "Sign in with Apple" in Settings under "Claude"; this creates your account with us. Then the following also applies:
>
> **Sign-in**
> You sign in with Apple only. We do not ask Apple for your name or your email address. What is stored is only the identifier Apple assigns to you for this app, and the time the account was created.
>
> **What our service stores**
> We store a sign-in (session) only as a checksum, not in plain text; it ends when you do not use it for 90 days or when you sign out. The token Apple gives us at sign-in is stored encrypted, so that we can revoke it with Apple when your account is deleted. If you connect Claude (the connector in claude.ai), we likewise store its access credentials only as a checksum.
>
> **Transcript of your shopping lists**
> As long as you are signed in, the app sends a transcript of your shopping lists to the service, even if you have not connected Claude yet. For each item this is the name, the note, quantity and unit, the category, whether it is urgent, and the store. For each store it is the name, the icon and whether it is shared. In addition there are the items you completed in the last 7 days and the replenishments that are due, with name, store and due day; they are derived from your purchase history, the purchase history itself is not sent. Not included are photos, names of members of shared stores, prices, receipts, meal plan and recipes, your settings and the name of your device. In shared stores, items of other members are included, without their names. It also states when the transcript was created. The app sends at start, when you return to the app, shortly after changes to your lists and when the wake-up wakes it. The service keeps only the newest transcript; each newer one overwrites the previous one. It exists so that Claude can read your lists if you connect Claude. "Sign out" stops sending from this device; the transcript last sent stays with the service until you delete your account.
>
> **Orders from Claude**
> If you ask Claude to add, check off, change, move or withdraw an item, the service stores this order with its content (for example item name, note and quantity) until your app takes it over, and then the result. If your app does not collect an order for 7 days, it is no longer executed; it stays stored nevertheless. Orders and results stay stored until you delete your account.
>
> **Identifier of this installation**
> When the app collects orders from Claude and reports their result, it sends a random identifier of this installation. The app creates it once itself and keeps it in this device's keychain; it is not synced through iCloud and is not a feature of the device such as a serial number or an advertising identifier. The service notes it on the order this device takes over and on the result, so that an order goes to one device at a time and only that device can report the result. It stays stored with the order until you delete your account. The app also sends the same identifier when it registers for the wake-up; it is then stored together with the device token.
>
> **Wake-up**
> So that your app collects orders from Claude promptly without you having to open it, the service can wake it silently. For this, after sign-in and at every start while you are signed in, the app asks Apple for a device token and sends it to the service, together with the kind of system (test or production) and the identifier of this installation. The device token is an address that Apple assigns to this app on this device; it contains neither your name nor anything from your lists. The service stores one per device, with the time of the last report, at most ten devices per account; when an eleventh is added, the oldest drops out. When Claude places a new order, the service sends a silent notification to your devices through Apple's push service (APNs). It has a fixed content, contains nothing from your lists and shows nothing; the app then collects the order. The service sends at most one such notification per device in 15 minutes. The device token stays stored until you sign out on this device, until you delete your account, until Apple reports it as invalid, until the same token is reported for another account or device, or until it drops out as the oldest of more than ten devices.
>
> **Where**
> The service runs on a server of Hetzner Online GmbH in Germany.
>
> **Server logs**
> When you call the service, the web server writes your IP address, the address called, the time and the response code to a log. We need it to find errors and to defend against abuse (Art. 6(1)(f) GDPR, legitimate interest). The logs are deleted after 14 days.
>
> **Backups**
> The service's database is backed up at night, encrypted, on another computer in Germany. Backups are kept for 30 days at most.
>
> **Deleting**
> In Settings under "Claude" you delete your account with "Delete account ...". This removes your account and all data the service has stored for that account, including the transcript of your lists, orders and results and the device tokens for the wake-up, and revokes the sign-in with Apple. Existing backups expire within 30 days. "Sign out" ends the session on this device and deletes this device's device token.
>
> **Apple and Claude**
> At sign-in and for the wake-up, Apple acts under Apple's privacy rules; the silent notification is delivered by Apple's push service. What Claude (Anthropic) does with what you write or retrieve there is governed by Anthropic's privacy policy, not by this text.

**Section 3 "Disclosure to third parties"** (sentence added):

> Your data is not sold or marketed. It is only passed on as part of the services named above (Apple CloudKit, Open Food Facts, Open Prices, OpenStreetMap location search) and only to the extent necessary for the respective function. If you use the connection to Claude, Apple (sign-in) and Apple's push service (silent notification for the wake-up) are added; Apple's privacy rules apply there.

**Section 4 "Retention period"** (sentence added):

> Data on your device is kept until the app is uninstalled. iCloud data is managed according to Apple's policies and can be deleted in the iCloud settings. Data with our service (only with the connection to Claude) stays stored until you delete your account; exceptions: a sign-in ends after 90 days without use, server logs are deleted after 14 days, backups are kept for 30 days at most.

**Section 6 "Data deletion"** (sentence added):

> You can delete all local data by uninstalling the app. For iCloud data, use Settings → [your name] → iCloud on your device. Shared list data remains stored in Apple's CloudKit until you ask us to delete it at the address given below. You delete your account with our service yourself in Settings under "Claude" with "Delete account ..."; this removes all data the service has stored for that account.

### Manifest

`SmartCart/PrivacyInfo.xcprivacy`: Eintrag `NSPrivacyCollectedDataTypeDeviceID` von `Linked` false auf true; Zweck `AppFunctionality` und `Tracking` false bleiben. Der Kommentar der Zeile nennt künftig beide Quellen (zufällige Kennung der Community-Preise und Installationskennung/Gerätetoken der Claude-Verbindung). Alle übrigen Typen bleiben unverändert (UserID, PurchaseHistory, OtherUserContent sind schon verknüpft deklariert). `RestockTests/PrivacyManifestTests.swift` `documented` (Z. 15) wird auf DeviceID verknüpft gezogen.

### Stand-Literale

Datenschutz: "Oktober 2026" zu "Dezember 2026" in `LegalView.swift` Z. 152, `datenschutz.md` Z. 6 und Z. 90 (englisch), `PrivacyManifestTests.swift` Z. 88 und 112, `DynamicTypeUITests.swift` Z. 277. Die Nutzungsbedingungen behalten "Oktober 2026" (`LegalView.swift` Z. 236, Test Z. 89).

### Lieferungen ans Issue (nach dem Einbau, als Kommentar zu #298)

1. **Fragebogen-Liste für App Store Connect (App-Datenschutz):** User ID, Device ID, Other User Content, Purchase History; je mit Nutzer verknüpft, kein Tracking, Zweck App-Funktionalität (App Functionality). Die bisherigen Datentypen (unter anderem Coarse Location für Open Prices) bleiben unverändert. Die IP-Adresse im Webserver-Protokoll ist kein eigener Typ; Name und E-Mail werden nicht erhoben (`requestedScopes = []`).
2. **Text für die Datenschutzseite** (pflegt ein Dritter): der freigegebene Wortlaut aus `docs/appstore/datenschutz.md`, deutsch und englisch, mit dem Hinweis, dass `scripts/asc_check.py` bis zur Aktualisierung der Seite abweicht.
3. **Vermerk an #299 (F2):** Der Store-Block "MIT CLAUDE" samt einem Satz, dass nur mit Claude eine Abschrift auf unserem Server in Deutschland liegt, und "Was ist neu" gehören zu F2; Claude nie in den Schlüsselwörtern (Richtlinie 2.3.7). Nicht hier, weil `scripts/test_asc_texts.py::test_values_equal_spec_wording` die Store-Texte an die gesperrte Haupt-Spec bindet.

## Freigabe des Wortlauts

Der Wortlaut oben ist ein Rechtstext. Er wird erst nach Hennings ausdrücklicher, datierter Freigabe eingebaut (Regel aus Loose Ends); die Freigabe dieser Spec allein reicht nicht. Reihenfolge: 1. Spec mit Entwurf, 2. Hennings Freigabe des Wortlauts mit Datum (hier unter Changelog eintragen) zusammen mit der Antwort auf die offene Frage zum Verantwortlichen, 3. RED, 4. Einbau, 5. GREEN und Durchlauf in der App (Einstellungen, Rechtliches, Datenschutzerklärung öffnen), 6. Issue-Kommentar mit den Lieferungen.

### Entscheidung des PO zum Verantwortlichen (2026-12-09)

Henning hat am 2026-12-09 gewählt: Die HENEMM GmbH ist Verantwortliche für den Dienst der Claude-Verbindung, Johannes Emmrich bleibt Verantwortlicher für die App (Abschnitt 1 oben). Der Dienst läuft auf `rennwienix` (Hetzner, Konto der HENEMM GmbH). Der Hetzner-AV-Vertrag vom 22.11.2026 nennt als Betroffene bisher nur Nutzer der App Loose Ends; ihn um Restock zu erweitern, ist ein Schritt der HENEMM GmbH außerhalb des Codes und wird im Issue vermerkt. Der Text trifft keine Aussage zur Auftragsverarbeitung.

## Test Plan

### Automated Tests (TDD RED)

- [ ] Test 1 (`PrivacyManifestTests`, neu, Quelltext-Prüfung): GIVEN `LegalView.swift` WHEN die Datenschutzerklärung gelesen wird THEN enthält sie die Absatztitel "Verbindung zu Claude (freiwillig)", "Anmeldung", "Abschrift deiner Einkaufslisten", "Aufträge aus Claude", "Kennung dieser Installation", "Weckruf", "Wo", "Server-Protokolle", "Sicherungen", "Löschen", "Apple und Claude" in dieser Reihenfolge nach "Open Prices" und vor "In-App-Käufe" sowie die Kernaussagen "Hetzner Online GmbH in Deutschland", "nach 14 Tagen gelöscht", "höchstens 30 Tage", "7 Tage", "Art. 6 Abs. 1 lit. f DSGVO" sowie in Abschnitt 1 "HENEMM GmbH".
- [ ] Test 2 (`PrivacyManifestTests`, neu): GIVEN die Datenschutzerklärung WHEN auf "ausschließlich lokal" geprüft wird THEN kommt die Wendung nicht vor, und "Einen eigenen Dienst (Server) gibt es nur für die freiwillige Verbindung zu Claude" kommt vor; der Satz "Keine Analyse, kein Tracking" bleibt.
- [ ] Test 3 (`PrivacyManifestTests`, angepasst): GIVEN `PrivacyInfo.xcprivacy` WHEN die erfassten Datentypen gelesen werden THEN ist `NSPrivacyCollectedDataTypeDeviceID` verknüpft (`Linked` true), kein Tracking, Zweck App-Funktionalität, und `documented` stimmt mit dem Manifest überein (alle anderen Typen unverändert).
- [ ] Test 4 (`PrivacyManifestTests`, angepasst): GIVEN die Stand-Zeilen WHEN gelesen THEN trägt die Datenschutzerklärung "Stand: Dezember 2026" und die Nutzungsbedingungen weiter "Stand: Oktober 2026".
- [ ] Test 5 (`PrivacyManifestTests`, bestehend, bleibt grün): GIVEN die drei Dokumente WHEN zerlegt THEN gibt es weiter genau 18 Aufzählungspunkte und keine Zeile eines Absatzes beginnt mit "- ".
- [ ] Test 6 (`scripts/test_asc_texts.py`, bestehend): GIVEN `LegalView.privacyPolicy` und `datenschutz.md` `## Deutsch` WHEN verglichen THEN wortgleich (AC-9d der Haupt-Spec).
- [ ] Test 7 (`DynamicTypeUITests`, angepasst): GIVEN Einstellungen, Rechtliches WHEN die Datenschutzerklärung geöffnet wird THEN gibt es ein Textelement mit Label "Verbindung zu Claude (freiwillig)" und keines, das zugleich "Stand: Dezember 2026" und "1. Verantwortlicher" enthält.
- [ ] Test 8 (grep, englisch): GIVEN `docs/appstore/datenschutz.md` WHEN durchsucht THEN steht "Last updated: December 2026" dort, "exclusively locally" fehlt, und der Abschnitt "Connection to Claude (voluntary)" folgt auf "Open Prices" vor "In-app purchases".

RED vor dem Einbau: Test 1, 2, 3, 4, 7, 8 schlagen fehl (Abschnitt fehlt, "ausschließlich lokal" steht, Manifest false, Stand Oktober). Test 5 und 6 bleiben grün, Test 6 nur, wenn Literal und Seite im selben Schritt geändert werden.

## Acceptance Criteria

- **AC-1:** Die Datenschutzerklärung in der App (`LegalView.privacyPolicy`) enthält einen eigenen Abschnitt "Verbindung zu Claude (freiwillig)", der Konto, Abschrift, Aufträge, Kennung der Installation, Weckruf mit Push-Token (Gerätetoken), Ort (Hetzner Online GmbH, Deutschland), Verantwortlicher des Dienstes (HENEMM GmbH in Abschnitt 1), Server-Protokolle (14 Tage, Art. 6 Abs. 1 lit. f DSGVO), Sicherungen (höchstens 30 Tage) und Löschen nennt. Nachweis: Unit-Test 1 und UI-Durchlauf (Einstellungen, Rechtliches, Datenschutzerklärung öffnen, neuen Abschnitt sehen, Aufnahme als Anhang).
- **AC-2:** Der Text behauptet nicht mehr, alle Daten blieben ausschließlich lokal; er sagt stattdessen, dass es einen eigenen Dienst nur für die freiwillige Verbindung zu Claude gibt. Nachweis: Unit-Test 2 und `grep -c "ausschließlich lokal" SmartCart/Views/Settings/LegalView.swift docs/appstore/datenschutz.md` liefert 0 je Datei; englisch Test 8.
- **AC-3:** Das Privacy-Manifest und die Angaben für App Store Connect stimmen mit dem überein, was der Dienst speichert: DeviceID verknüpft, UserID, OtherUserContent, PurchaseHistory verknüpft, kein Tracking, Zweck App-Funktionalität; die Fragebogen-Liste liegt als Issue-Kommentar vor. Nachweis: Unit-Test 3 und der Issue-Kommentar (Lieferung 1).
- **AC-4:** Die Datenschutzseite und der App-Text sind wortgleich und tragen den Stand Dezember 2026; der Text für die Datenschutzseite (de und en) ist als Issue-Kommentar geliefert. Nachweis: `python3 scripts/test_asc_texts.py` grün (Test 6), Unit-Test 4, Test 8 und Lieferung 2.
- **AC-5:** Die Aussagen über Abschrift, Aufträge, Weckruf und Löschen stimmen mit den Restock-Fakten überein: Abschrift mit Notiz, Menge, Kategorie, dringend, Läden, kürzlich Erledigtem (7 Tage), fälligen Nachkäufen; Aufträge für die Ausführung verfallen nach 7 Tagen und bleiben bis zur Kontolöschung gespeichert; "Abmelden" löscht das Gerätetoken dieses Geräts; Wo ohne Aussage zur Auftragsverarbeitung. Nachweis: Review jeder Aussage gegen die Belegtabelle der Kontextdatei (Zeile je Aussage), Unit-Test 1.
- **AC-6:** Der neue Text bleibt in der Darstellung sauber: nur Absätze `**Titel**\nText`, keine Zeile mit "- ", die Zählung 18 Aufzählungspunkte und die Nutzungsbedingungen (Stand Oktober 2026) bleiben unverändert. Nachweis: Unit-Test 5 und Test 4.
- **AC-7:** Scope und Freigabe: Der Diff enthält App-Code nur im Textliteral und in der Manifest-Zeile (5 Dateien aus der Scope-Tabelle), keine Änderung an `docs/specs/appstore/app-store-auftritt.md`, `docs/appstore/{de,en}.md`, `ci.yml`, `project.pbxproj`, Server oder Vertrag; der Wortlaut wird erst nach Hennings datierter Freigabe eingebaut (Changelog-Eintrag). Nachweis: `git diff --stat` gegen `origin/main`, Changelog.

## Definition of Done

- [ ] Wortlaut (de und en) von Henning ausdrücklich und datiert freigegeben, Datum im Changelog
- [ ] App-Build für den Simulator grün (Debug und Release)
- [ ] Tests 1–8 aus dem Test Plan grün, vorher rot belegt (RED); `python3 scripts/test_asc_texts.py` grün
- [ ] Volle Unit-Suite ohne neue Fehlschläge; CI grün
- [ ] UI-Durchlauf im Simulator: Einstellungen › Rechtliches › Datenschutzerklärung, neuer Abschnitt sichtbar, Aufnahme als Anhang
- [ ] `grep` belegt: keine Aussage „ausschließlich lokal“ bzw. „kein eigener Server“ mehr in App-Text und `docs/appstore/`
- [ ] Issue #298 kommentiert: Fragebogen-Liste für App Store Connect und Text für die Datenschutzseite (de und en); Vermerk an #299

## Bekannte Grenzen

- `scripts/asc_check.py` (nur GET, nicht in CI) weicht ab, bis der Dritte die Datenschutzseite mit dem freigegebenen Wortlaut aktualisiert hat; das wird im Issue vermerkt.
- Keine Obergrenze offener Aufträge je Konto (Hinweis aus D6); kein Thema des Datenschutztextes, Folge-Issue.
- Die Sicherung am Heimserver läuft mit `forget --keep-within 28d`, gezählt ab dem jüngsten Restock-Snapshot: Fällt die Sicherung länger aus, bleiben ältere Stände stehen (backup.sh alarmiert). Die Aussage "höchstens 30 Tage" gilt im Normalbetrieb; Loose Ends nutzt dafür eine strengere Regel, Restock die Habits-Regel.
- Der Hetzner-AV-Vertrag deckt bisher nur Loose-Ends-Nutzer; die Erweiterung um Restock ist Sache der HENEMM GmbH (Verantwortliche des Dienstes) und nicht im Code prüfbar.
- Server-Protokolle (14 Tage) sind für den gleichen Server in Loose Ends belegt (`/etc/logrotate.d/nginx`), für Restock aus der Konfiguration in `henemm-infra` abgeleitet; keine eigene Messung am laufenden Server.
- Die englische Übersetzung ist maßgeblich nur als Hilfe; im Zweifel gilt der deutsche Text. Nichts auf Hennings Geräten geprüft, nur Simulator.

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine
- **Rationale:** Reine Text- und Manifestanpassung ohne neue Struktur; die Entscheidung, Wortlaut und Datenschutzseite gleich zu halten, steht schon in `docs/specs/appstore/app-store-auftritt.md` (AC-9d). Die Rechtsfrage zum Verantwortlichen ist eine Entscheidung des PO, kein Architekturthema.

## Changelog

- 2026-12-09: Initial spec created (Entwurf des Wortlauts de und en, Manifest, Lieferungen, offene PO-Frage zum Verantwortlichen). Wortlaut-Freigabe durch Henning steht aus (Datum hier eintragen).
- 2026-12-09: PO-Entscheidung Verantwortlicher: HENEMM GmbH für den Dienst, Johannes Emmrich für die App; Abschnitt 1 (de und en) neu im Entwurf.
- 2026-12-09: Freigabe durch Henning in Phase 4 auf die Briefing-Frage „Gibst du den Wortlaut der Datenschutzerklärung (Deutsch und Englisch) als Rechtstext ausdrücklich frei?“; gilt als datierte Freigabe des Wortlauts.
