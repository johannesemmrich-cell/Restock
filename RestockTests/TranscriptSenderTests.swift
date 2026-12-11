// Testmuster aus henemm/loose-ends (Stand df675ef, LooseEndsTests/ClaudeSyncTests.swift, Sende-Teil), angepasst für Restock (Issue #292): XCTest, Merker für unveränderte und abgelehnte Abschrift, 401 beendet die Sitzung.
import SwiftData
import XCTest
@testable import Restock

/// Gemeinsamer Aufbau für Sender- und Auslöser-Tests: In-Memory-Container ohne CloudKit, Kontozustand am Fake-Dienst.
@MainActor enum TranscriptFixtures {
    static let base = URL(string: "https://example.test")!

    static func container() throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: config)
    }

    static func account(
        _ replies: [AccountWire.Reply], token: String? = "T1"
    ) -> (AccountState, InMemorySessionStore, AccountWire) {
        let wire = AccountWire(replies), store = InMemorySessionStore(token: token)
        return (AccountState(client: ServiceClient(baseURL: base, transport: wire), store: store), store, wire)
    }

    /// Legt einen offenen Artikel ohne Laden an und speichert wirklich (`ModelContext.didSave`).
    static func addItem(_ name: String, to container: ModelContainer) throws {
        container.mainContext.insert(ShoppingItem(name: name))
        try container.mainContext.save()
    }
}

/// Issue #292 (Epic #279, A5): der Sender der Abschrift, jede Zeile der Tabelle aus
/// `docs/specs/services/claude-abschrift-senden.md`. Der echte Dienst wird nie angesprochen.
@MainActor final class TranscriptSenderTests: XCTestCase {
    typealias Reply = AccountWire.Reply
    typealias Status = AccountState.Status

    private var container: ModelContainer!
    private var nowValue = ISO8601DateFormatter().date(from: "2026-12-07T09:00:00Z")!
    /// Wie oft der Sender die Uhr gelesen hat: der Zähler dafür, dass er geladen und gerechnet hat.
    private var nowCalls = 0

    private let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    override func setUp() async throws {
        container = try TranscriptFixtures.container()
        nowCalls = 0
    }

    override func tearDown() async throws {
        container = nil
    }

    private func sender(_ account: AccountState) -> TranscriptSender {
        TranscriptSender(account: account, container: container, now: { [unowned self] in
            self.nowCalls += 1
            return self.nowValue
        }, calendar: utc)
    }

    private func make(
        _ replies: [Reply], token: String? = "T1"
    ) -> (TranscriptSender, AccountState, InMemorySessionStore, AccountWire) {
        let (account, store, wire) = TranscriptFixtures.account(replies, token: token)
        return (sender(account), account, store, wire)
    }

    private func add(_ name: String) throws { try TranscriptFixtures.addItem(name, to: container) }

    private func transcript(_ request: URLRequest) throws -> ClaudeTranscript {
        try ClaudeTranscript.decode(try XCTUnwrap(request.httpBody))
    }

    // MARK: A5-T7 – ohne angemeldete Sitzung wird weder gesendet noch gerechnet

    func testA5T7_NotSignedInSendsNothingAndLoadsNothing() async throws {
        try add("Milch")
        func check(_ account: AccountState, _ wire: AccountWire, _ label: String) async {
            let before = await wire.requests.count
            let ending = await sender(account).send()
            XCTAssertEqual(ending, .notSignedIn, label)
            XCTAssertEqual(nowCalls, 0, "\(label): der Sender hat geladen oder gerechnet")
            let after = await wire.requests.count
            XCTAssertEqual(after, before, label)
        }

        let (signedOut, _, outWire) = TranscriptFixtures.account([], token: nil)
        await check(signedOut, outWire, "signedOut")

        let (signing, _, signingWire) = TranscriptFixtures.account([], token: nil)
        _ = try signing.beginSignIn()
        await check(signing, signingWire, "signingIn")
        XCTAssertEqual(signing.status, .signingIn)

        for (reply, status) in [(Reply.status(401), Status.notAllowed), (.status(503), .retryLater)] {
            let (account, _, wire) = TranscriptFixtures.account([reply], token: nil)
            _ = try account.beginSignIn()
            await account.completeSignIn(identityToken: "id", code: "c")
            XCTAssertEqual(account.status, status)
            await check(account, wire, "\(status)")
            XCTAssertEqual(account.status, status)
        }

        let (deleting, _, deleteWire) = TranscriptFixtures.account([.status(204)])
        await deleteWire.onFirst {
            XCTAssertEqual(deleting.status, .deleting)
            let ending = await self.sender(deleting).send()
            XCTAssertEqual(ending, .notSignedIn, "deleting")
            XCTAssertEqual(self.nowCalls, 0, "deleting")
        }
        await deleting.deleteAccount()
        let deleteSent = await deleteWire.requests.count
        XCTAssertEqual(deleteSent, 1, "nur der Lösch-Request")
    }

    // MARK: A5-T8 – Token fehlt wirklich / Ablage nicht lesbar (getrennt)

    func testA5T8a_TrulyMissingTokenEndsNotSignedInAndSignedOut() async throws {
        try add("Milch")
        let (sender, account, store, wire) = make([.status(204)])
        try store.clear()
        let ending = await sender.send()
        XCTAssertEqual(ending, .notSignedIn)
        XCTAssertEqual(account.status, .signedOut)
        let sent = await wire.requests.count
        XCTAssertEqual(sent, 0)
    }

    func testA5T8b_UnreadableStoreStopsWithoutSigningOutAndTheNextSendGoesOut() async throws {
        try add("Milch")
        let (sender, account, store, wire) = make([.status(204)])
        store.failNext(load: true)
        let first = await sender.send()
        XCTAssertEqual(first, .stopped(.sessionUnreadable))
        XCTAssertEqual(account.status, .signedIn)
        XCTAssertEqual(store.token, "T1")
        var sent = await wire.requests.count
        XCTAssertEqual(sent, 0)
        let second = await sender.send()
        XCTAssertEqual(second, .done)
        sent = await wire.requests.count
        XCTAssertEqual(sent, 1)
    }

    // MARK: A5-T9 – eine Sendung mit dem Artikel und dem Token des Kontozustands

    func testA5T9_SignedInSendsTheTranscriptWithTheAccountsToken() async throws {
        try add("Milch")
        let (sender, account, _, wire) = make([.status(204)])
        let ending = await sender.send()
        XCTAssertEqual(ending, .done)
        let requests = await wire.requests
        XCTAssertEqual(requests.count, 1)
        let request = try XCTUnwrap(requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path(), "/app/transcript")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer T1")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        let sentTranscript = try transcript(request)
        XCTAssertEqual(sentTranscript.items.map(\.name), ["Milch"])
        XCTAssertEqual(sentTranscript.generatedAt, nowValue)
        XCTAssertEqual(account.status, .signedIn)
    }

    // MARK: A5-T10 – unveränderter Inhalt geht nicht erneut hinaus

    func testA5T10_UnchangedContentIsNotSentAgainChangedContentIs() async throws {
        try add("Milch")
        let (sender, _, _, wire) = make([.status(204), .status(204)])
        let first = await sender.send()
        XCTAssertEqual(first, .done)
        nowValue += 60
        let second = await sender.send()
        XCTAssertEqual(second, .unchanged)
        var sent = await wire.requests.count
        XCTAssertEqual(sent, 1)
        try add("Brot")
        let third = await sender.send()
        XCTAssertEqual(third, .done)
        let requests = await wire.requests
        sent = requests.count
        XCTAssertEqual(sent, 2)
        XCTAssertEqual(Set(try transcript(try XCTUnwrap(requests.last)).items.map(\.name)), ["Milch", "Brot"])
    }

    // MARK: A5-T11 – endgültige Ablehnung: nicht erneut, bis sich der Inhalt ändert

    func testA5T11_RejectionIsRememberedUntilTheContentChanges() async throws {
        try add("Milch")
        for code in [400, 413, 415, 404] {
            let (sender, account, _, wire) = make([.status(code), .status(204)])
            let first = await sender.send()
            XCTAssertEqual(first, .rejected(code), "\(code)")
            nowValue += 60
            let second = await sender.send()
            XCTAssertEqual(second, .rejected(code), "\(code)")
            var sent = await wire.requests.count
            XCTAssertEqual(sent, 1, "\(code)")
            XCTAssertEqual(account.status, .signedIn, "\(code)")
            try add("Neu nach \(code)")
            let third = await sender.send()
            XCTAssertEqual(third, .done, "\(code)")
            sent = await wire.requests.count
            XCTAssertEqual(sent, 2, "\(code)")
        }
    }

    // MARK: A5-T12 – Netz und 5xx: der nächste Auslöser holt nach

    func testA5T12_ServerErrorAndOfflineAreRetriedByTheNextSend() async throws {
        try add("Milch")
        let cases: [(Reply, TranscriptSender.Ending)] = [
            (.status(503), .stopped(.serverError)), (.status(500), .stopped(.serverError)),
            (.offline, .stopped(.unavailable)),
        ]
        for (reply, expected) in cases {
            let (sender, account, store, wire) = make([reply, .status(204)])
            let first = await sender.send()
            XCTAssertEqual(first, expected, "\(reply)")
            XCTAssertEqual(account.status, .signedIn, "\(reply)")
            XCTAssertEqual(store.token, "T1", "\(reply)")
            let second = await sender.send()
            XCTAssertEqual(second, .done, "\(reply)")
            let sent = await wire.requests.count
            XCTAssertEqual(sent, 2, "\(reply)")
        }
    }

    // MARK: A5-T13 – gleiche Uhrsekunde: generatedAt der zweiten Sendung liegt später

    func testA5T13_SecondSendInTheSameSecondGetsALaterGeneratedAt() async throws {
        try add("Milch")
        let (sender, _, _, wire) = make([.status(204), .status(204)])
        let first = await sender.send()
        try add("Brot")
        let second = await sender.send()
        XCTAssertEqual([first, second], [.done, .done])
        let requests = await wire.requests
        XCTAssertEqual(requests.count, 2)
        guard requests.count == 2 else { return }
        let earlier = try transcript(requests[0]).generatedAt, later = try transcript(requests[1]).generatedAt
        XCTAssertGreaterThanOrEqual(later.timeIntervalSince(earlier), 1)
        XCTAssertLessThan(later.timeIntervalSince(earlier), 60)
    }

    // MARK: A5-T14 – Quelltextprüfung der Protokollzeilen und der Zuständigkeiten (AC-9, AC-1b, AC-5a)

    private func source(_ name: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent("SmartCart/Claude/\(name)"), encoding: .utf8)
    }

    func testA5T14_LogLinesNameOnlyCasesAndSenderAndTriggerNeverTouchTheStore() throws {
        let forbidden = try NSRegularExpression(
            pattern: #"\\\(\s*(error\b|String\(describing:\s*error\)|[^)]*(localizedDescription|token|body|data|url|transcript|request|nonce))"#,
            options: [.caseInsensitive]
        )
        var loggerLines = 0
        for name in ["TranscriptSender.swift", "TranscriptTrigger.swift", "AccountState.swift"] {
            for line in try source(name).components(separatedBy: "\n") where line.contains("logger.") {
                loggerLines += 1
                let range = NSRange(line.startIndex..., in: line)
                XCTAssertNil(forbidden.firstMatch(in: line, range: range), "\(name): \(line)")
            }
        }
        XCTAssertGreaterThan(loggerLines, 0)

        let account = try source("AccountState.swift")
        XCTAssertTrue(account.contains(#""session unknown at service""#), "Logtext von dropSession ist nicht neutral")
        XCTAssertFalse(account.contains("delete: session unknown"))

        let sender = try source("TranscriptSender.swift"), trigger = try source("TranscriptTrigger.swift")
        XCTAssertTrue(sender.contains(#"category: "claude-transcript""#), "Protokoll-Kategorie fehlt")
        XCTAssertTrue(sender.contains("logger."), "der Sender protokolliert den Ausgang nicht")
        for (name, text) in [("TranscriptSender.swift", sender), ("TranscriptTrigger.swift", trigger)] {
            for needle in ["developerMode", "SessionStoring", ".load(", "ServiceClient(", "KeychainSessionStore"] {
                XCTAssertFalse(text.contains(needle), "\(name) enthält \(needle)")
            }
        }
    }

    // MARK: A5-T15 – vorübergehende und uneingeordnete Antworten setzen keinen Merker

    func testA5T15_UnclassifiedAnswersStopWithoutMarker() async throws {
        try add("Milch")
        for reply in [Reply.status(200), .status(302), .status(409), .status(429), .invalid, .unknown] {
            let (sender, account, _, wire) = make([reply, reply])
            let first = await sender.send()
            let second = await sender.send()
            XCTAssertEqual([first, second], [.stopped(.serviceError), .stopped(.serviceError)], "\(reply)")
            XCTAssertEqual(account.status, .signedIn, "\(reply)")
            let sent = await wire.requests.count
            XCTAssertEqual(sent, 2, "\(reply)")
        }
        let (sender, _, _, wire) = make([.cancel, .status(204)])
        let cancelled = await sender.send()
        XCTAssertEqual(cancelled, .stopped(.cancelled))
        let after = await sender.send()
        XCTAssertEqual(after, .done)
        let sent = await wire.requests.count
        XCTAssertEqual(sent, 2)
    }

    // MARK: A5-T16 – der Ablehnungs-Merker fällt beim Wechsel in den Vordergrund, der Erfolgs-Merker nicht

    func testA5T16_ForgetRejectionAllowsOneMoreTryButKeepsSuccess() async throws {
        try add("Milch")
        let (rejected, _, _, rejectedWire) = make([.status(400), .status(204)])
        let first = await rejected.send()
        XCTAssertEqual(first, .rejected(400))
        rejected.forgetRejection()
        let second = await rejected.send()
        XCTAssertEqual(second, .done)
        var sent = await rejectedWire.requests.count
        XCTAssertEqual(sent, 2)

        let (done, _, _, doneWire) = make([.status(204), .status(204)])
        let sentOnce = await done.send()
        XCTAssertEqual(sentOnce, .done)
        done.forgetRejection()
        let again = await done.send()
        XCTAssertEqual(again, .unchanged)
        sent = await doneWire.requests.count
        XCTAssertEqual(sent, 1)
    }

    // MARK: A5-T17 – 401 beendet die Sitzung

    func testA5T17_UnauthorizedEndsTheSessionAndLaterSendsStaySilent() async throws {
        try add("Milch")
        let (sender, account, store, wire) = make([.status(401), .status(204), .status(204)])
        let first = await sender.send()
        XCTAssertEqual(first, .stopped(.unauthorized))
        XCTAssertEqual(account.status, .signedOut)
        XCTAssertNil(store.token)
        for _ in 0..<3 {
            let later = await sender.send()
            XCTAssertEqual(later, .notSignedIn)
        }
        let sent = await wire.requests.count
        XCTAssertEqual(sent, 1)
    }

    // MARK: #333 S1–S4 – „Letzter Abgleich“ ist das generatedAt der zuletzt angenommenen Abschrift

    func test333S1_AcceptedSendRecordsTheGeneratedAtOfTheSentBody() async throws {
        try add("Milch")
        let (sender, account, _, wire) = make([.status(204)])
        XCTAssertNil(account.lastSync)
        let ending = await sender.send()
        XCTAssertEqual(ending, .done)
        let requests = await wire.requests
        let request = try XCTUnwrap(requests.first)
        XCTAssertEqual(account.lastSync, try transcript(request).generatedAt)
        XCTAssertEqual(account.lastSync, nowValue)
    }

    func test333S2_UnchangedSendKeepsTheEarlierLastSync() async throws {
        try add("Milch")
        let (sender, account, _, _) = make([.status(204)])
        let first = await sender.send()
        XCTAssertEqual(first, .done)
        let recorded = try XCTUnwrap(account.lastSync)
        nowValue += 60
        let second = await sender.send()
        XCTAssertEqual(second, .unchanged)
        XCTAssertEqual(account.lastSync, recorded)
    }

    func test333S3_FailedSendsLeaveLastSyncUntouched() async throws {
        try add("Milch")
        let failures: [(Reply, TranscriptSender.Ending)] = [
            (.status(503), .stopped(.serverError)), (.status(400), .rejected(400)), (.offline, .stopped(.unavailable)),
        ]
        for (reply, expected) in failures {
            let (sender, account, _, _) = make([reply])
            let ending = await sender.send()
            XCTAssertEqual(ending, expected, "\(reply)")
            XCTAssertNil(account.lastSync, "\(reply)")
        }
        for (reply, expected) in failures {
            let (sender, account, _, _) = make([.status(204), reply])
            let first = await sender.send()
            XCTAssertEqual(first, .done, "\(reply)")
            let recorded = try XCTUnwrap(account.lastSync, "\(reply)")
            try add("Neu vor \(reply)")
            nowValue += 60
            let second = await sender.send()
            XCTAssertEqual(second, expected, "\(reply)")
            XCTAssertEqual(account.lastSync, recorded, "\(reply)")
        }
    }

    func test333S4_SignOutDuringTheSendLeavesLastSyncNil() async throws {
        try add("Milch")
        // Die erste Antwort geht an den Abmelde-Request aus dem Haken, die zweite (204) an die Abschrift.
        let (sender, account, _, wire) = make([.status(204), .status(204)])
        await wire.onFirst { await account.signOut() }
        let ending = await sender.send()
        XCTAssertEqual(ending, .done)
        XCTAssertEqual(account.status, .signedOut)
        XCTAssertNil(account.lastSync)
        let paths = await wire.requests.map { $0.url?.path() }
        XCTAssertEqual(paths.count, 2)
    }

    // MARK: #342 F342-T1 … T5 – der Merker gilt nur für die Sitzung, mit der gesendet wurde

    /// Neue Anmeldung über den echten Weg; die nächste Antwort am Draht muss `.token(token)` sein.
    private func signInAgain(_ account: AccountState, file: StaticString = #filePath, line: UInt = #line) async throws {
        _ = try account.beginSignIn()
        await account.completeSignIn(identityToken: "id", code: "c")
        XCTAssertEqual(account.status, .signedIn, "neue Anmeldung", file: file, line: line)
    }

    /// Der Inhalt einer gesendeten Abschrift ohne `generatedAt`.
    private func content(_ request: URLRequest) throws -> Data {
        var sent = try transcript(request)
        sent.generatedAt = Date(timeIntervalSince1970: 0)
        return try ClaudeTranscript.encode(sent)
    }

    // GIVEN angenommene Abschrift, WHEN Konto löschen und neu anmelden, THEN geht dieselbe Liste unter der neuen Sitzung hinaus.
    func testF342T1_AfterDeleteAndNewSignInTheUnchangedTranscriptGoesOut() async throws {
        try add("Milch")
        let (sender, account, _, wire) = make([.status(204), .status(204), .token("T2"), .status(204)])
        let first = await sender.send()
        XCTAssertEqual(first, .done)
        await account.deleteAccount()
        XCTAssertEqual(account.status, .signedOut)
        try await signInAgain(account)
        nowValue += 60
        let second = await sender.send()
        XCTAssertEqual(second, .done, "nach Löschen und neuer Anmeldung muss die Abschrift hinausgehen")
        let puts = await wire.requests.filter { $0.url?.path() == "/app/transcript" }
        XCTAssertEqual(puts.count, 2)
        guard puts.count == 2 else { return }
        XCTAssertEqual(puts[1].value(forHTTPHeaderField: "Authorization"), "Bearer T2")
        XCTAssertEqual(try content(puts[1]), try content(puts[0]), "Liste unverändert")
        XCTAssertEqual(account.lastSync, nowValue)
    }

    // GIVEN angenommene Abschrift, WHEN ein anderer Weg 401 bekommt und neu angemeldet wird, THEN geht dieselbe Liste hinaus.
    func testF342T2_AfterUnauthorizedAndNewSignInTheUnchangedTranscriptGoesOut() async throws {
        try add("Milch")
        let (sender, account, _, wire) = make([.status(204), .status(401), .token("T2"), .status(204)])
        let first = await sender.send()
        XCTAssertEqual(first, .done)
        do {
            _ = try await account.withSession { client, token in try await client.claimOrder(sessionToken: token, device: UUID()) }
            XCTFail("401 erwartet")
        } catch {
            XCTAssertEqual(error as? ServiceError, .unauthorized)
        }
        XCTAssertEqual(account.status, .signedOut)
        try await signInAgain(account)
        let second = await sender.send()
        XCTAssertEqual(second, .done, "nach 401 und neuer Anmeldung muss die Abschrift hinausgehen")
        let puts = await wire.requests.filter { $0.url?.path() == "/app/transcript" }
        XCTAssertEqual(puts.last?.value(forHTTPHeaderField: "Authorization"), "Bearer T2")
        XCTAssertEqual(puts.count, 2)
    }

    // GIVEN eine laufende Sendung, WHEN währenddessen ab- und neu angemeldet wird, THEN hindert ihre Antwort die neue Sitzung nicht.
    func testF342T3_AnswerOfAnEarlierSessionSetsNoMarkerForTheNewOne() async throws {
        try add("Milch")
        // Haken in der ersten Abschrift: Abmelden (204) und neue Anmeldung (T2), danach die Antwort der Abschrift (204).
        let (sender, account, _, wire) = make([.status(204), .token("T2"), .status(204), .status(204)])
        await wire.onFirst {
            await account.signOut()
            try? await self.signInAgain(account)
        }
        let first = await sender.send()
        XCTAssertEqual(first, .done)
        XCTAssertEqual(account.status, .signedIn)
        let second = await sender.send()
        XCTAssertEqual(second, .done, "die Antwort der alten Sitzung darf die neue nicht blockieren")
        let puts = await wire.requests.filter { $0.url?.path() == "/app/transcript" }
        XCTAssertEqual(puts.count, 2)
        XCTAssertEqual(puts.last?.value(forHTTPHeaderField: "Authorization"), "Bearer T2")
    }

    // GIVEN eine Ablehnung, WHEN ab- und neu angemeldet wird, THEN versucht die neue Sitzung denselben Inhalt einmal.
    func testF342T4_RejectionOfAnEarlierSessionDoesNotBlockTheNewOne() async throws {
        try add("Milch")
        let (sender, account, _, wire) = make([.status(400), .status(204), .token("T2"), .status(204)])
        let first = await sender.send()
        XCTAssertEqual(first, .rejected(400))
        await account.signOut()
        try await signInAgain(account)
        let second = await sender.send()
        XCTAssertEqual(second, .done, "die Ablehnung der alten Sitzung darf die neue nicht blockieren")
        let puts = await wire.requests.filter { $0.url?.path() == "/app/transcript" }
        XCTAssertEqual(puts.count, 2)
    }

    // GIVEN angenommene Abschrift, WHEN ohne neue Anmeldung erneut gesendet wird (auch nach gescheitertem Löschen),
    // THEN bleibt es bei „unverändert“ (Gegenprobe zu T1–T4).
    func testF342T5_WithoutNewSignInUnchangedStaysUnchanged() async throws {
        try add("Milch")
        let (sender, account, _, wire) = make([.status(204), .status(500)])
        let first = await sender.send()
        XCTAssertEqual(first, .done)
        await account.deleteAccount()
        XCTAssertEqual(account.status, .signedIn, "gescheitertes Löschen lässt die Sitzung")
        nowValue += 60
        let second = await sender.send()
        XCTAssertEqual(second, .unchanged)
        let puts = await wire.requests.filter { $0.url?.path() == "/app/transcript" }
        XCTAssertEqual(puts.count, 1)
    }

    // MARK: A5-T18 – Rechendauer mit rund 1000 Artikeln (AC-15)

    func testA5T18_LoadMakeAndEncodeOfAThousandItemsStayUnderOneSecond() throws {
        let context = container.mainContext
        let stores = (0..<5).map { index -> Store in
            let store = Store(name: "Laden \(index)", emoji: "🛒", colorHex: "#000000")
            store.sortIndex = index
            context.insert(store)
            return store
        }
        for index in 0..<1000 {
            let item = ShoppingItem(name: "Artikel \(index) mit einem etwas längeren Namen", store: stores[index % 5])
            item.note = "Notiz \(index)"
            context.insert(item)
            item.store = stores[index % 5]
        }
        try context.save()

        let clock = ContinuousClock()
        var bytes = 0
        let elapsed = try clock.measure {
            let transcript = ClaudeTranscript.make(
                stores: try context.fetch(FetchDescriptor<Store>()),
                items: try context.fetch(FetchDescriptor<ShoppingItem>()),
                records: try context.fetch(FetchDescriptor<PurchaseRecord>()),
                now: nowValue, banner: .init(), calendar: utc
            )
            // Seit #311 kürzt die App auf 256 KiB; `openCount` zählt trotzdem alle Artikel.
            XCTAssertEqual(transcript.stores.map(\.openCount).reduce(0, +), 1000)
            bytes = try ClaudeTranscript.encode(transcript).count
        }
        XCTAssertLessThanOrEqual(bytes, 262_144)
        let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
        print("A5-T18 Messwert \(ISO8601DateFormatter().string(from: Date())): 1000 Artikel, "
            + "\(bytes) Byte, laden+make+encode \(String(format: "%.3f", seconds)) s")
        XCTAssertLessThan(seconds, 1)
    }
}
