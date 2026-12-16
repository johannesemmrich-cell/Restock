// Testmuster aus henemm/loose-ends (Stand df675ef, LooseEndsTests/AccountSectionTests.swift), angepasst für Restock (Issue #290): XCTest statt Swift Testing, Texte aus de/en-Localizable.strings, Zeile „Letzter Abgleich“ und `AccountState.lastSync` neu.
import XCTest
@testable import Restock

/// Issue #290 (Epic #279, A3): der Einstellungsabschnitt „Claude“. Spec `docs/specs/views/claude-einstellungen.md`,
/// Test Plan T1–T6. Die Ansicht zeichnet nur, was `layout(status:problem:)` entscheidet; die Texte stehen wörtlich wie in
/// der Tabelle „Texte“ der Spec (PO-Freigabe am Issue #290, 2026-12-07).
@MainActor final class ClaudeAccountSectionTests: XCTestCase {
    typealias Layout = ClaudeAccountSection.Layout
    typealias Hint = ClaudeAccountSection.Hint
    typealias Reply = AccountWire.Reply

    /// Die 24 Schlüssel `settings.claude.*` mit dem wörtlichen deutschen und englischen Text der Spec
    /// (#377: sechs Werte nennen Claude und ChatGPT, Spec `docs/specs/views/ki-texte-claude-chatgpt.md`).
    static let texts: [(key: String, de: String, en: String)] = [
        ("header", "Claude und ChatGPT", "Claude and ChatGPT"),
        ("hint.intro",
         "Mit Apple anmelden, damit Claude oder ChatGPT deine offenen Einkaufslisten lesen und Artikel ergänzen kann. Restock zeigt dem Dienst deine Läden, offenen Artikel, kürzlich Erledigtes und fällige Nachkäufe, nie Preise, Bons, Fotos oder Kaufverlauf. Ohne Anmeldung verlässt nichts dieses iPhone.",
         "Sign in with Apple so Claude or ChatGPT can read your open shopping lists and add items. Restock shows the service your stores, open items, recently completed items and items due again, never prices, receipts, photos or purchase history. Without signing in, nothing leaves this iPhone."),
        ("hint.signedIn",
         "Claude und ChatGPT sehen deine offenen Listen, sobald du Restock dort hinzugefügt hast. Abmelden trennt nur dieses iPhone. Konto löschen entfernt alles, was der Dienst dafür von dir aufbewahrt.",
         "Claude and ChatGPT see your open lists once you have added Restock there. Signing out disconnects only this iPhone. Deleting the account removes everything the service keeps of yours for this."),
        ("hint.notAllowed", "Die Anmeldung ist gerade nicht möglich. Bitte morgen noch einmal versuchen.",
         "Signing in isn’t possible right now. Please try again tomorrow."),
        ("hint.retryLater", "Der Dienst ist gerade nicht erreichbar. Bitte später erneut versuchen.",
         "The service can't be reached right now. Please try again later."),
        // Issue #388, Spec docs/specs/services/claude-abmelden-unlesbar.md (PO-Freigabe 2026-12-16, Entwurf A)
        ("hint.signOutFailed", "Abmelden hat nicht geklappt, du bist weiter angemeldet. Bitte später erneut versuchen.",
         "Signing out didn’t work, you’re still signed in. Please try again later."),
        ("hint.deleteFailed",
         "Dein Konto wurde nicht gelöscht. Bitte später erneut versuchen. Hilft das nicht, melde dich ab und neu an.",
         "Your account wasn’t deleted. Please try again later. If that doesn’t help, sign out and sign in again."),
        ("row.signedIn", "Mit Apple angemeldet", "Signed in with Apple"),
        ("row.place", "Dieses iPhone", "This iPhone"),
        ("row.lastSync", "Letzter Abgleich", "Last sync"),
        ("lastSync.none", "noch keiner", "none yet"),
        ("signOut", "Abmelden", "Sign out"),
        ("delete", "Konto löschen …", "Delete account …"),
        ("progress.signingIn", "Anmeldung läuft …", "Signing in …"),
        ("progress.deleting", "Konto wird gelöscht …", "Deleting account …"),
        ("dialog.title", "Konto löschen?", "Delete account?"),
        ("dialog.message", "Claude und ChatGPT sehen deine Listen danach nicht mehr. Deine Listen in der App bleiben, wie sie sind.",
         "Claude and ChatGPT will no longer see your lists. Your lists in the app stay as they are."),
        ("dialog.confirm", "Konto löschen", "Delete account"),
        ("dialog.cancel", "Abbrechen", "Cancel"),
        ("signInButton", "Mit Apple anmelden", "Sign in with Apple"),
        // Issue #299 (T10), Spec docs/specs/services/claude-oeffnung.md
        ("connect.title", "Restock in Claude oder ChatGPT hinzufügen", "Add Restock to Claude or ChatGPT"),
        ("connect.text",
         "Füge Restock dort als eigene Verbindung hinzu, füge diese Adresse ein und melde dich mit Apple an.",
         "Add Restock there as a custom connection, paste this address and sign in with Apple."),
        ("connect.copy", "Kopieren", "Copy"),
        ("connect.copied", "Kopiert", "Copied"),
    ]

    private static let missing = "\u{0}MISSING"

    private func bundle(_ language: String) throws -> Bundle {
        let app = Bundle(for: Store.self)
        return try XCTUnwrap(app.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:)),
                             "\(language).lproj fehlt im App-Bündel")
    }

    private func text(_ key: String, _ language: String) throws -> String {
        try bundle(language).localizedString(forKey: key, value: Self.missing, table: nil)
    }

    // MARK: T1 – Zustand → Zeilen (AC-1, AC-4, AC-5)

    func testLayoutFollowsStateTable() {
        func row(_ button: Bool, _ enabled: Bool, _ progress: Bool, _ rows: Bool, _ hint: Hint) -> Layout {
            Layout(showsAppleButton: button, appleButtonEnabled: enabled, showsProgress: progress,
                   showsSignedInRows: rows, hint: hint)
        }
        let expected: [(AccountState.Status, AccountState.Problem?, Layout)] = [
            (.signedOut, nil, row(true, true, false, false, .intro)),
            (.signingIn, nil, row(true, false, true, false, .intro)),
            (.signedIn, nil, row(false, false, false, true, .signedIn)),
            (.signedIn, .retryLater, row(false, false, false, true, .retryLater)),
            (.signedIn, .signOutFailed, row(false, false, false, true, .signOutFailed)),
            (.signedIn, .deleteFailed, row(false, false, false, true, .deleteFailed)),
            (.deleting, nil, row(false, false, true, false, .signedIn)),
            (.notAllowed, nil, row(true, true, false, false, .notAllowed)),
            (.retryLater, nil, row(true, true, false, false, .retryLater)),
        ]
        for (status, problem, layout) in expected {
            XCTAssertEqual(ClaudeAccountSection.layout(status: status, problem: problem), layout,
                           "\(status), Problem \(String(describing: problem))")
        }
    }

    /// F388-T9: außerhalb von `signedIn` ändern die zwei Speicherprobleme nichts an der Abbildung.
    func testF388T9_StoreProblemsShowOnlyWhileSignedIn() {
        for status in [AccountState.Status.signedOut, .signingIn, .deleting, .notAllowed, .retryLater] {
            for problem in [AccountState.Problem.signOutFailed, .deleteFailed] {
                XCTAssertEqual(ClaudeAccountSection.layout(status: status, problem: problem),
                               ClaudeAccountSection.layout(status: status, problem: nil), "\(status), \(problem)")
            }
        }
    }

    func testNoActiveAppleButtonWhileARequestRuns() {
        for status in [AccountState.Status.signingIn, .deleting] {
            for problem in [nil, AccountState.Problem.retryLater] {
                let layout = ClaudeAccountSection.layout(status: status, problem: problem)
                XCTAssertFalse(layout.appleButtonEnabled, "\(status): Apple-Knopf aktiv")
                XCTAssertTrue(layout.showsProgress, "\(status): ohne Fortschrittszeile")
            }
        }
    }

    // MARK: T2 – Hinweistexte wörtlich in de und en (AC-4, AC-7)

    func testHintTextsMatchSpecInGermanAndEnglish() throws {
        let cases: [(Hint, String)] = [
            (.intro, "hint.intro"), (.signedIn, "hint.signedIn"),
            (.notAllowed, "hint.notAllowed"), (.retryLater, "hint.retryLater"),
            (.signOutFailed, "hint.signOutFailed"), (.deleteFailed, "hint.deleteFailed"),
        ]
        for (hint, suffix) in cases {
            let key = ClaudeAccountSection.hintKey(hint)
            XCTAssertEqual(key, "settings.claude.\(suffix)", "Schlüssel für \(hint)")
            let spec = try XCTUnwrap(Self.texts.first { $0.key == suffix })
            XCTAssertEqual(try text(key, "de"), spec.de, "de \(key)")
            XCTAssertEqual(try text(key, "en"), spec.en, "en \(key)")
        }
    }

    // MARK: T3 – Zeittext „Letzter Abgleich“ (AC-2)

    private func berlin() throws -> (Calendar, Date) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Berlin"))
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 18, minute: 5)))
        return (calendar, now)
    }

    func testLastSyncTextWithoutDateSaysNoneYet() throws {
        let (calendar, now) = try berlin()
        XCTAssertEqual(ClaudeAccountSection.lastSyncText(nil, now: now, calendar: calendar,
                                                         locale: Locale(identifier: "de_DE")), "noch keiner")
        XCTAssertEqual(ClaudeAccountSection.lastSyncText(nil, now: now, calendar: calendar,
                                                         locale: Locale(identifier: "en_US")), "none yet")
    }

    func testLastSyncTextTodayIsRelativeWithTime() throws {
        let (calendar, now) = try berlin()
        let today = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 14, minute: 32)))
        let de = ClaudeAccountSection.lastSyncText(today, now: now, calendar: calendar, locale: Locale(identifier: "de_DE"))
        XCTAssertTrue(de.contains("14:32"), "de ohne Uhrzeit: \(de)")
        XCTAssertTrue(de.localizedCaseInsensitiveContains("heute"), "de ohne „Heute“: \(de)")
        let en = ClaudeAccountSection.lastSyncText(today, now: now, calendar: calendar, locale: Locale(identifier: "en_US"))
        XCTAssertTrue(en.contains("2:32"), "en ohne Uhrzeit: \(en)")
        XCTAssertTrue(en.contains("PM"), "en ohne PM: \(en)")
        XCTAssertTrue(en.localizedCaseInsensitiveContains("today"), "en ohne „Today“: \(en)")
    }

    func testLastSyncTextYesterdayIsNotToday() throws {
        let (calendar, now) = try berlin()
        let yesterday = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 9, minute: 15)))
        let de = ClaudeAccountSection.lastSyncText(yesterday, now: now, calendar: calendar, locale: Locale(identifier: "de_DE"))
        XCTAssertFalse(de.localizedCaseInsensitiveContains("heute"), "gestern als „Heute“: \(de)")
        XCTAssertTrue(de.contains("09:15"), "de ohne Uhrzeit: \(de)")
        let en = ClaudeAccountSection.lastSyncText(yesterday, now: now, calendar: calendar, locale: Locale(identifier: "en_US"))
        XCTAssertFalse(en.localizedCaseInsensitiveContains("today"), "gestern als „Today“: \(en)")
    }

    // MARK: T4/T5 – AccountState.lastSync (AC-9)

    private static let base = URL(string: "https://example.test")!
    private static let syncDate = Date(timeIntervalSince1970: 1_796_000_000)

    private func make(_ replies: [Reply], token: String? = nil) -> (AccountState, InMemorySessionStore, AccountWire) {
        let wire = AccountWire(replies), store = InMemorySessionStore(token: token)
        return (AccountState(client: ServiceClient(baseURL: Self.base, transport: wire), store: store), store, wire)
    }

    private func signedInWithSync(_ replies: [Reply]) -> (AccountState, InMemorySessionStore, AccountWire) {
        let made = make(replies, token: "session-1")
        XCTAssertEqual(made.0.status, .signedIn)
        made.0.recordSync(at: Self.syncDate)
        XCTAssertEqual(made.0.lastSync, Self.syncDate, "recordSync setzt lastSync nicht")
        return made
    }

    func testRecordSyncSetsLastSync() {
        let (state, _, _) = make([], token: "session-1")
        state.recordSync(at: Self.syncDate)
        XCTAssertEqual(state.lastSync, Self.syncDate)
    }

    func testSignOutClearsLastSync() async {
        let (state, _, _) = signedInWithSync([.status(204)])
        await state.signOut()
        XCTAssertEqual(state.status, .signedOut)
        XCTAssertNil(state.lastSync, "lastSync nach Abmelden")
    }

    func testSignOutWithoutReadableTokenClearsLastSync() async throws {
        let (state, store, _) = signedInWithSync([])
        try store.clear()
        await state.signOut()
        XCTAssertEqual(state.status, .signedOut)
        XCTAssertNil(state.lastSync, "lastSync nach Abmelden ohne Token")
    }

    func testDeleteAccountSucceededClearsLastSync() async {
        let (state, _, _) = signedInWithSync([.status(204)])
        await state.deleteAccount()
        XCTAssertEqual(state.status, .signedOut)
        XCTAssertNil(state.lastSync, "lastSync nach Löschen (204)")
    }

    func testDeleteAccountUnauthorizedClearsLastSync() async {
        let (state, store, _) = signedInWithSync([.status(401)])
        await state.deleteAccount()
        XCTAssertEqual(state.status, .signedOut)
        XCTAssertNil(try store.load(), "Ablage nicht geleert")
        XCTAssertNil(state.lastSync, "lastSync nach Löschen (401)")
    }

    func testFailedDeleteKeepsLastSync() async {
        let (state, _, _) = signedInWithSync([.status(503)])
        await state.deleteAccount()
        XCTAssertEqual(state.status, .signedIn)
        XCTAssertEqual(state.lastProblem, .retryLater)
        XCTAssertEqual(state.lastSync, Self.syncDate, "gescheitertes Löschen hat lastSync verändert")
    }

    func testBeginSignInClearsOldLastSync() throws {
        let (state, _, _) = make([])
        XCTAssertEqual(state.status, .signedOut)
        state.recordSync(at: Self.syncDate)
        _ = try state.beginSignIn()
        XCTAssertNil(state.lastSync, "lastSync nach neuer Anmeldung")
    }

    func testFreshStateHasNoLastSyncAndSendsNothing() async {
        for token in [nil, "session-1"] {
            let (state, _, wire) = make([], token: token)
            XCTAssertNil(state.lastSync, "Token \(String(describing: token))")
            let sent = await wire.requests.count
            XCTAssertEqual(sent, 0, "Start hat gesendet")
        }
    }

    // MARK: #299 T11 – die Connector-Adresse ist die Dienstadresse mit /mcp (AC-6)

    func testConnectorAddressIsServiceURLPlusMCP() throws {
        for (base, expected) in [("https://example.test", "https://example.test/mcp"),
                                 ("https://example.test/", "https://example.test/mcp"),
                                 ("http://127.0.0.1:9", "http://127.0.0.1:9/mcp")] {
            let client = ServiceClient(baseURL: try XCTUnwrap(URL(string: base)), transport: AccountWire([]))
            let state = AccountState(client: client, store: InMemorySessionStore(token: nil))
            XCTAssertEqual(state.connectorAddress, expected, base)
        }
    }

    // MARK: T6 – alle Schlüssel in de und en, wörtlich (AC-7)

    func testAllClaudeKeysExistInBothLanguagesVerbatim() throws {
        XCTAssertEqual(Self.texts.count, 24)
        XCTAssertEqual(Set(Self.texts.map(\.key)).count, 24, "Schlüssel doppelt")
        for entry in Self.texts {
            let key = "settings.claude.\(entry.key)"
            XCTAssertEqual(try text(key, "de"), entry.de, "de \(key)")
            XCTAssertEqual(try text(key, "en"), entry.en, "en \(key)")
        }
    }
}
