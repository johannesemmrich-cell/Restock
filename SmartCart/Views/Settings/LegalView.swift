import SwiftUI

enum LegalDocument: String, CaseIterable {
    case privacy = "Datenschutzerklärung"
    case terms   = "Nutzungsbedingungen"
    case imprint = "Impressum"

    var systemImage: String {
        switch self {
        case .privacy: return "lock.shield"
        case .terms:   return "doc.text"
        case .imprint: return "building.2"
        }
    }
}

// MARK: - Zerlegung in Blöcke (Issue #214)

/// Zerlegt die Rechtstexte in Absätze, Aufzählungspunkte und Trennlinien.
/// Ein einzelnes `Text` zeigt die Block-Struktur von Markdown nicht an, deshalb
/// wird jeder Block als eigenes Element dargestellt. Versteht nur das benutzte
/// Subset: Leerzeilen, `---`, Zeilen mit „- “ und Fettdruck.
enum LegalTextBlocks {
    enum Block: Equatable {
        case paragraph(String)
        case bullet(String)
        case divider
    }

    static func blocks(from markdown: String) -> [Block] {
        var result: [Block] = []
        let normalized = markdown.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        for chunk in chunks(of: normalized) {
            if chunk.count == 1, chunk[0].trimmingCharacters(in: .whitespaces) == "---" {
                result.append(.divider)
                continue
            }
            var paragraph: [String] = []
            func flush() {
                let text = paragraph.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { result.append(.paragraph(text)) }
                paragraph = []
            }
            for line in chunk {
                if line.hasPrefix("- ") {
                    flush()
                    let text = String(line.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                    if !text.isEmpty { result.append(.bullet(text)) }
                } else {
                    paragraph.append(line)
                }
            }
            flush()
        }
        return result
    }

    /// Fließtext mit Fettdruck; Zeilenumbrüche im Absatz bleiben erhalten.
    static func attributed(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }

    /// Stücke zwischen Leerzeilen (Zeilen, die nur Leerraum enthalten); leere Stücke entfallen.
    private static func chunks(of markdown: String) -> [[String]] {
        var chunks: [[String]] = []
        var current: [String] = []
        for line in markdown.components(separatedBy: "\n") {
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                if !current.isEmpty { chunks.append(current) }
                current = []
            } else {
                current.append(line)
            }
        }
        if !current.isEmpty { chunks.append(current) }
        return chunks
    }
}

struct LegalView: View {
    let document: LegalDocument
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(Self.blocks(for: document).enumerated()), id: \.offset) { _, block in
                    blockView(block)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .background(Color.canvas)
        .navigationTitle(document.rawValue)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func blockView(_ block: LegalTextBlocks.Block) -> some View {
        switch block {
        case .paragraph(let text):
            blockText(text)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .bullet(let text):
            // VoiceOver liest nur den Text des Punktes, ohne „•“.
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                blockText("•")
                    .accessibilityHidden(true)
                blockText(text)
            }
            .accessibilityElement(children: .combine)
        case .divider:
            Divider()
        }
    }

    private func blockText(_ text: String) -> some View {
        Text(LegalTextBlocks.attributed(text))
            .font(.system(size: 14))
            .foregroundStyle(.primary)
    }

    // MARK: - Content

    static func text(for document: LegalDocument) -> String {
        switch document {
        case .privacy: return privacyPolicy
        case .terms:   return termsOfUse
        case .imprint: return imprint
        }
    }

    // Je Dokument einmal zerlegt, nicht in jedem body-Durchlauf.
    private static let privacyBlocks = LegalTextBlocks.blocks(from: privacyPolicy)
    private static let termsBlocks = LegalTextBlocks.blocks(from: termsOfUse)
    private static let imprintBlocks = LegalTextBlocks.blocks(from: imprint)

    private static func blocks(for document: LegalDocument) -> [LegalTextBlocks.Block] {
        switch document {
        case .privacy: return privacyBlocks
        case .terms:   return termsBlocks
        case .imprint: return imprintBlocks
        }
    }

    // MARK: - Datenschutzerklärung

    static let privacyPolicy = """
**Datenschutzerklärung**
Stand: Dezember 2026

---

**1. Verantwortlicher**

Für die App:
Johannes Emmrich
Eichenaue 14, 48157 Münster
E-Mail: support@emmrich-business.com

Für den Dienst der freiwilligen Verbindung zu Claude (siehe „Verbindung zu Claude (freiwillig)“):
HENEMM GmbH, vertreten durch den Geschäftsführer Henning Emmrich
Eichenaue 14, 48157 Münster
E-Mail: henning@henemm.com

---

**2. Welche Daten werden verarbeitet?**

**Lokale Datenspeicherung**
Restock speichert alle Einkaufsdaten (Listen, Artikel, Geschäfte, Kaufhistorie, Preise) lokal auf deinem Gerät mittels SwiftData. Diese Daten verlassen dein Gerät nur im Rahmen der unten beschriebenen Dienste. Einen eigenen Dienst (Server) gibt es nur für die freiwillige Verbindung zu Claude, siehe „Verbindung zu Claude (freiwillig)“; ohne sie gibt es kein Konto bei uns und keinen Datenverkehr zu unserem Dienst.

**iCloud-Synchronisierung**
Wenn iCloud auf deinem Gerät aktiviert ist, werden die App-Daten über Apples CloudKit-Dienst zwischen deinen eigenen Apple-Geräten synchronisiert. Dabei gelten die Datenschutzrichtlinien von Apple (apple.com/legal/privacy). Restock hat keinen Zugriff auf diese iCloud-Daten.

**Barcode-Scanner**
Beim Scannen eines Produktbarcodes wird ausschließlich die EAN-Nummer an den Open-Food-Facts-Dienst (openfoodfacts.org) übermittelt, um den Produktnamen abzufragen. Es werden keine personenbezogenen Daten übertragen. Open Food Facts ist ein gemeinnütziges Projekt mit eigener Datenschutzrichtlinie unter world.openfoodfacts.org/privacy.

**Geteilte Listen**
Wenn du eine Einkaufsliste mit anderen teilst, werden die Listendaten (Artikelnamen, Status, Zuweisung, Preise) sowie die von dir vergebenen Anzeigenamen der Mitglieder in Apples CloudKit Public Database gespeichert. Der Zugriff erfolgt über einen Einladungscode, der ausschließlich über den Teilen-Dialog der App weitergegeben werden sollte. Es werden keine Kontodaten (z. B. Apple-ID, E-Mail) gespeichert.

**Fotos geteilter Artikel**
Fügst du einem Artikel in einer geteilten Liste ein Artikelfoto hinzu, wird das Foto ebenfalls in Apples CloudKit Public Database gespeichert und ist für alle Mitglieder dieser geteilten Liste sichtbar. Fotos von Artikeln in nicht geteilten Listen bleiben auf deinem Gerät bzw. in deiner eigenen iCloud.

**Community-Preise (jederzeit abschaltbar)**
Solange in den Einstellungen „Preise anonym mit anderen teilen" eingeschaltet ist (voreingestellt an), werden beim Bon-Scan und bei „Preis eintragen" Artikelname, Ladenkette (z. B. „Rewe"), Preis je Einheit und Datum in Apples CloudKit Public Database gespeichert — ohne deinen Namen, ohne Bonfoto, ohne Filiale oder Standort. Eine zufällige Kennung je Installation sorgt dafür, dass du je Artikel und Kette nur einen aktuellen Eintrag hältst; sie ist nicht mit deiner Apple-ID verknüpft. Preise anderer Nutzer werden nur gelesen und als „Community" angezeigt; das Lesen überträgt keine Daten über dich.

**Open Prices (nur nach ausdrücklicher Anmeldung)**
Wenn du in den Einstellungen „Bons an Open Prices beitragen" einschaltest und dich mit deinem Open-Food-Facts-Konto anmeldest, werden gespeicherte Bons an Open Prices (prices.openfoodfacts.org, ein Projekt von Open Food Facts) übertragen: das Bonfoto als Nachweis (öffentlich unter der Lizenz CC BY-SA 4.0 — decke persönliche Angaben vorher ab), die von dir gewählte Filiale als OpenStreetMap-Ort, Datum sowie je erkannter Position Produktkategorie und Preis (Lizenz ODbL). Die Filiale ist dort öffentlich sichtbar und lässt deinen ungefähren Aufenthaltsort erkennen. Dein Open-Food-Facts-Nutzername erscheint dort als Beitragender. Das Zugangstoken liegt im Schlüsselbund dieses Geräts. Ausgeschaltet oder abgemeldet wird nichts übertragen. Datenschutz: world.openfoodfacts.org/privacy.

**Verbindung zu Claude (freiwillig)**
Das ist freiwillig. Ohne sie gibt es kein Konto bei uns und keinen Datenverkehr zu unserem Dienst. Du nutzt sie, indem du dich in den Einstellungen unter „Claude“ mit „Mit Apple anmelden“ anmeldest; damit entsteht dein Konto bei uns. Dann gilt zusätzlich:

**Anmeldung**
Du meldest dich nur mit Apple an. Wir fragen Apple weder nach deinem Namen noch nach deiner E-Mail-Adresse. Gespeichert wird nur die Kennung, die Apple für dich in dieser App vergibt, und der Zeitpunkt, zu dem das Konto angelegt wurde.

**Was unser Dienst speichert**
Eine Anmeldung (Sitzung) speichern wir nur als Prüfsumme, nicht im Klartext; sie endet, wenn du sie 90 Tage nicht benutzt oder wenn du dich abmeldest. Das Zugangsmerkmal, das Apple uns bei der Anmeldung gibt, speichern wir verschlüsselt, um es beim Löschen deines Kontos bei Apple zu widerrufen. Verbindest du Claude (den Konnektor in claude.ai), speichern wir dessen Zugangsdaten ebenfalls nur als Prüfsumme.

**Abschrift deiner Einkaufslisten**
Solange du angemeldet bist, schickt die App eine Abschrift deiner Einkaufslisten an den Dienst, auch wenn du Claude noch nicht verbunden hast. Je Artikel sind das der Name, die Notiz, Menge und Einheit, die Kategorie, ob er dringend ist, und der Laden. Je Laden sind es der Name, das Symbol und ob er geteilt ist. Dazu kommen die Artikel, die du in den letzten 7 Tagen erledigt hast, und die fälligen Nachkäufe mit Name, Laden und Fälligkeitstag; sie werden aus deiner Kaufhistorie abgeleitet, die Kaufhistorie selbst wird nicht gesendet. Nicht dabei sind Fotos, Namen von Mitgliedern geteilter Läden, Preise, Bons, Menüplan und Rezepte, deine Einstellungen und der Name deines Geräts. In geteilten Läden stehen auch Artikel anderer Mitglieder darin, ohne deren Namen. Außerdem steht darin, wann die Abschrift erstellt wurde. Die App sendet beim Start, wenn du zur App zurückkehrst, kurz nach Änderungen an deinen Listen und wenn der Weckruf sie weckt. Der Dienst behält nur die jeweils neueste Abschrift; jede neuere überschreibt die vorige. Sie dient dazu, dass Claude deine Listen lesen kann, wenn du Claude verbindest. „Abmelden“ hält das Senden von diesem Gerät an; die zuletzt gesendete Abschrift bleibt beim Dienst, bis du dein Konto löschst.

**Aufträge aus Claude**
Bittest du Claude, einen Artikel hinzuzufügen, abzuhaken, zu ändern, zu verschieben oder zurückzuziehen, speichert der Dienst diesen Auftrag mit seinem Inhalt (zum Beispiel Artikelname, Notiz und Menge), bis deine App ihn übernimmt, und danach das Ergebnis. Holt deine App einen Auftrag 7 Tage lang nicht ab, wird er nicht mehr ausgeführt; gespeichert bleibt er trotzdem. Aufträge und Ergebnisse bleiben gespeichert, bis du dein Konto löschst.

**Kennung dieser Installation**
Wenn die App Aufträge von Claude abholt und deren Ergebnis meldet, schickt sie eine zufällige Kennung dieser Installation mit. Die App erzeugt sie einmal selbst und legt sie im Schlüsselbund dieses Geräts ab; sie wird nicht über iCloud abgeglichen und ist kein Merkmal des Geräts wie Seriennummer oder Werbekennung. Der Dienst vermerkt sie an dem Auftrag, den dieses Gerät übernimmt, und am Ergebnis, damit ein Auftrag jeweils an ein Gerät geht und nur dieses das Ergebnis melden kann. Sie bleibt mit dem Auftrag gespeichert, bis du dein Konto löschst. Dieselbe Kennung schickt die App auch mit, wenn sie sich für den Weckruf meldet; sie wird dann zusammen mit dem Gerätetoken gespeichert.

**Weckruf**
Damit deine App Aufträge aus Claude zügig abholt, ohne dass du sie öffnen musst, kann der Dienst sie still wecken. Dafür fragt die App nach der Anmeldung und bei jedem Start, solange du angemeldet bist, bei Apple ein Gerätetoken an und schickt es an den Dienst, zusammen mit der Art des Systems (Test oder Produktion) und der Kennung dieser Installation. Das Gerätetoken ist eine Adresse, die Apple für diese App auf diesem Gerät vergibt; es enthält weder deinen Namen noch etwas aus deinen Listen. Der Dienst speichert je Gerät eines, mit dem Zeitpunkt der letzten Meldung, höchstens zehn Geräte je Konto; kommt ein elftes dazu, fällt das älteste weg. Hinterlegt Claude einen neuen Auftrag, schickt der Dienst über den Push-Dienst von Apple (APNs) eine stille Mitteilung an deine Geräte. Sie hat einen festen Inhalt, enthält nichts aus deinen Listen und zeigt nichts an; die App holt daraufhin den Auftrag ab. Der Dienst schickt je Gerät höchstens eine solche Mitteilung in 15 Minuten. Das Gerätetoken bleibt gespeichert, bis du dich auf diesem Gerät abmeldest, bis du dein Konto löschst, bis Apple es als ungültig meldet, bis dasselbe Token bei einem anderen Konto oder Gerät gemeldet wird oder bis es als ältestes von mehr als zehn Geräten wegfällt.

**Wo**
Der Dienst läuft auf einem Server der Hetzner Online GmbH in Deutschland.

**Server-Protokolle**
Wenn du den Dienst aufrufst, schreibt der Webserver deine IP-Adresse, die aufgerufene Adresse, den Zeitpunkt und den Antwortcode in ein Protokoll. Wir brauchen es, um Fehler zu finden und Missbrauch abzuwehren (Art. 6 Abs. 1 lit. f DSGVO, berechtigtes Interesse). Die Protokolle werden nach 14 Tagen gelöscht.

**Sicherungen**
Die Datenbank des Dienstes wird nachts gesichert, verschlüsselt auf einem weiteren Rechner in Deutschland. Sicherungen werden höchstens 30 Tage aufbewahrt.

**Löschen**
In den Einstellungen unter „Claude“ löschst du mit „Konto löschen ...“ dein Konto. Das entfernt dein Konto und alle Daten, die der Dienst zu diesem Konto gespeichert hat, darunter die Abschrift deiner Listen, Aufträge und Ergebnisse und die Gerätetoken für den Weckruf, und widerruft die Anmeldung bei Apple. Vorhandene Sicherungen laufen innerhalb von 30 Tagen aus. „Abmelden“ beendet die Sitzung auf diesem Gerät und löscht das Gerätetoken dieses Geräts.

**Apple und Claude**
Bei der Anmeldung und beim Weckruf handelt Apple nach Apples Datenschutz; die stille Mitteilung stellt Apples Push-Dienst zu. Was Claude (Anthropic) mit dem macht, was du dort schreibst oder abrufst, regelt Anthropics Datenschutz, nicht dieser Text.

**In-App-Käufe**
Käufe werden ausschließlich über Apples StoreKit-Dienst abgewickelt. Restock erhält dabei keine Zahlungsinformationen oder Kontodaten.

**Keine Analyse, kein Tracking**
Restock verwendet keine Analyse-Tools, keine Werbenetzwerke und kein Tracking. Es werden keine Nutzungsdaten an Dritte weitergegeben.

---

**3. Weitergabe an Dritte**

Deine Daten werden nicht verkauft oder vermarktet. Eine Weitergabe erfolgt ausschließlich im Rahmen der oben genannten Dienste (Apple CloudKit, Open Food Facts, Open Prices, OpenStreetMap-Ortssuche) und nur in dem Umfang, der für die jeweilige Funktion notwendig ist. Nutzt du die Verbindung zu Claude, kommen Apple (Anmeldung) und Apples Push-Dienst (stille Mitteilung für den Weckruf) dazu; dabei gilt Apples Datenschutz.

---

**4. Speicherdauer**

Daten auf deinem Gerät bleiben bis zur Deinstallation der App erhalten. iCloud-Daten werden nach Apples Richtlinien verwaltet und können in den iCloud-Einstellungen gelöscht werden. Daten bei unserem Dienst (nur bei der Verbindung zu Claude) bleiben gespeichert, bis du dein Konto löschst; Ausnahmen: eine Anmeldung endet nach 90 Tagen ohne Nutzung, Server-Protokolle werden nach 14 Tagen gelöscht, Sicherungen höchstens 30 Tage aufbewahrt.

---

**5. Deine Rechte (DSGVO)**

Du hast das Recht auf:
- **Auskunft** über deine gespeicherten Daten
- **Berichtigung** unrichtiger Daten
- **Löschung** deiner Daten (Art. 17 DSGVO)
- **Einschränkung** der Verarbeitung
- **Datenportabilität**
- **Widerspruch** gegen die Verarbeitung

Für Anfragen wende dich an: support@emmrich-business.com

---

**6. Datenlöschung**

Alle lokalen Daten kannst du durch Deinstallation der App löschen. Für iCloud-Daten nutze Einstellungen → [dein Name] → iCloud auf deinem Gerät. Geteilte Listen-Daten bleiben in Apples CloudKit gespeichert, bis du uns unter der unten genannten Adresse um Löschung bittest. Dein Konto bei unserem Dienst löschst du selbst in den Einstellungen unter „Claude“ mit „Konto löschen ...“; das entfernt alle Daten, die der Dienst zu diesem Konto gespeichert hat.

---

**7. Kontakt bei Datenschutzfragen**

support@emmrich-business.com
"""

    // MARK: - Nutzungsbedingungen

    static let termsOfUse = """
**Nutzungsbedingungen**
Stand: Oktober 2026

---

**1. Geltungsbereich**

Diese Nutzungsbedingungen gelten für die iOS-App Restock (nachfolgend „App"), bereitgestellt von Johannes Emmrich.

---

**2. Leistungsumfang**

Restock bietet digitale Einkaufslisten mit folgenden Funktionen:
- Artikel hinzufügen, organisieren und abhaken
- Automatische Ladenzuweisung basierend auf Kaufhistorie
- Kassenbon-Scan und Preiserfassung
- Menüplanung (Premium)
- Geteilte Listen zur Zusammenarbeit
- Ausgaben-Analyse (Premium)

Der genaue Funktionsumfang kann sich zwischen kostenlosen und kostenpflichtigen Versionen unterscheiden.

---

**3. In-App-Käufe und Abonnements**

Bestimmte Funktionen erfordern ein Restock-Pro-Abonnement oder einen Einmalkauf. Verfügbare Optionen:

- **Monatliches Abo** — automatische Verlängerung monatlich
- **Jährliches Abo** — automatische Verlängerung jährlich
- **Einmalkauf (Lifetime)** — einmalige Zahlung, dauerhafter Zugang

**Automatische Verlängerung:** Abonnements verlängern sich automatisch, sofern nicht mindestens 24 Stunden vor Ende des aktuellen Zeitraums in den Apple-ID-Einstellungen gekündigt wird.

**Kündigung:** Abonnements können jederzeit in Einstellungen → Apple ID → Abonnements verwaltet und gekündigt werden.

**Rückerstattung:** Rückerstattungen erfolgen nach den Richtlinien von Apple. Restock kann keine direkten Rückerstattungen gewähren.

---

**4. Nutzungsrechte**

Restock räumt dir ein persönliches, nicht-übertragbares, nicht-exklusives Recht zur Nutzung der App auf deinen Apple-Geräten gemäß Apples Standard-EULA ein.

---

**5. Nutzerpflichten**

Du verpflichtest dich, die App nicht für rechtswidrige Zwecke zu verwenden und keine automatisierten Zugriffe auf verbundene Dienste durchzuführen.

---

**6. Haftungsausschluss**

Die App wird „wie sie ist" (as-is) bereitgestellt. Für folgende Punkte übernehmen wir keine Haftung:
- Richtigkeit von automatisch erfassten Preisen oder Produktinformationen
- Verfügbarkeit externer Dienste (Open Food Facts, iCloud)
- Datenverlust durch Geräteschäden oder App-Deinstallation

---

**7. Änderungen der Bedingungen**

Wir behalten uns vor, diese Bedingungen anzupassen. Bei wesentlichen Änderungen wirst du in der App informiert. Die weitere Nutzung nach einer Änderung gilt als Zustimmung.

---

**8. Anwendbares Recht**

Es gilt deutsches Recht unter Ausschluss des UN-Kaufrechts.

---

**9. Kontakt**

Bei Fragen zu diesen Nutzungsbedingungen:
support@emmrich-business.com
"""

    // MARK: - Impressum

    static let imprint = """
**Impressum**
Angaben gemäß § 5 TMG

---

**Anbieter**

Johannes Emmrich
Eichenaue 14
48157 Münster
Deutschland

E-Mail: support@emmrich-business.com

---

**Hinweis**

Da Restock eine private, nicht-kommerzielle App ist, besteht nach aktueller Rechtslage u.U. keine vollständige Impressumspflicht gemäß TMG. Es werden dennoch freiwillig Kontaktdaten bereitgestellt.

---

**Inhaltlich verantwortlich gemäß § 55 Abs. 2 RStV**

Johannes Emmrich
(Adresse s.o.)

---

**Haftung für Inhalte**

Die Inhalte dieser App wurden mit größtmöglicher Sorgfalt erstellt. Für die Richtigkeit, Vollständigkeit und Aktualität der Inhalte kann jedoch keine Gewähr übernommen werden.

---

**Externe Links**

Die App enthält Links zu externen Webseiten (z.B. Open Food Facts). Für die Inhalte dieser externen Seiten sind ausschließlich deren Betreiber verantwortlich.

---

**Urheberrecht**

Die durch den App-Entwickler erstellten Inhalte und Werke unterliegen dem deutschen Urheberrecht. Die Vervielfältigung, Bearbeitung, Verbreitung und jede Art der Verwertung außerhalb der Grenzen des Urheberrechtes bedürfen der Zustimmung des Autors.

---

**Streitschlichtung**

Wir sind nicht bereit oder verpflichtet, an Streitbeilegungsverfahren vor einer Verbraucherschlichtungsstelle teilzunehmen.
"""
}

// MARK: - Overview

struct LegalOverviewView: View {
    var body: some View {
        List {
            ForEach(LegalDocument.allCases, id: \.rawValue) { doc in
                NavigationLink {
                    LegalView(document: doc)
                } label: {
                    Label(doc.rawValue, systemImage: doc.systemImage)
                }
            }
        }
        .navigationTitle("Rechtliches")
        .navigationBarTitleDisplayMode(.inline)
    }
}
