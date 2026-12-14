import Synchronization
import XCTest
@testable import Restock

/// Issue #353 (Epic #279): Abmelden beim Dienst wird nachgeholt, wenn der eine Logout-Request scheitert.
/// Spec `docs/specs/services/claude-abmelden-nachholen.md`, Tests F353-T1 bis F353-T13.
///
/// Auslegung zu AC-3 (Kennung beim Abmelden nicht lesbar): Ein Logout ohne `X-Device` beendet beim Dienst die Sitzung und
/// überspringt die Gerätezeile; ein späteres Nachholen mit `X-Device` fände die Sitzung dann nicht mehr. Damit AC-3 gilt,
/// darf für einen Eintrag mit `withDevice` vor dem Request mit `X-Device` kein erfolgreicher Request ohne `X-Device` laufen.
@MainActor final class PendingLogoutTests: XCTestCase {
    typealias Reply = AccountWire.Reply
    typealias DeviceReads = AccountStateTests.DeviceReads

    private static let base = URL(string: "https://example.test")!
    private static let day: TimeInterval = 24 * 60 * 60

    private struct Rig {
        let state: AccountState
        let store: InMemorySessionStore
        let pending: InMemorySessionStore
        let wire: AccountWire
        var entries: [PendingLogout] { (try? PendingLogouts(store: pending).entries()) ?? [] }
    }

    private func rig(
        _ replies: [Reply], device: DeviceReads = DeviceReads(), token: String? = "T1",
        store: (any SessionStoring)? = nil, pending: InMemorySessionStore = InMemorySessionStore()
    ) -> Rig {
        let wire = AccountWire(replies), session = InMemorySessionStore(token: token)
        device.store = session
        let state = AccountState(
            client: ServiceClient(baseURL: Self.base, transport: wire), store: store ?? session,
            device: { try device.read() }, pending: pending
        )
        return Rig(state: state, store: session, pending: pending, wire: wire)
    }

    private func signIn(_ state: AccountState) async throws {
        _ = try state.beginSignIn()
        await state.completeSignIn(identityToken: "id", code: "c")
    }

    private func logouts(_ wire: AccountWire) async -> [URLRequest] {
        await wire.requests.filter { $0.url?.path() == "/auth/logout" }
    }

    private func xDevice(_ request: URLRequest?) -> String? {
        request?.value(forHTTPHeaderField: "X-Device")?.uppercased()
    }

    // MARK: F353-T1 – 503 oder offline: Eintrag bleibt, Nachholen sendet mit X-Device und räumt auf (AC-1)

    func testF353T1_FailedSignOutKeepsEntryAndFlushSendsItWithDevice() async throws {
        for reply in [Reply.status(503), .offline] {
            let device = DeviceReads()
            let rig = rig([reply, .status(204)], device: device)
            await rig.state.signOut()
            XCTAssertEqual(rig.state.status, .signedOut, "\(reply)")
            XCTAssertNil(rig.store.token, "\(reply)")
            XCTAssertEqual(rig.entries.map(\.token), ["T1"], "\(reply): Eintrag fehlt nach gescheitertem Abmelden")
            XCTAssertEqual(rig.entries.first?.withDevice, true, "\(reply)")

            await rig.state.flushPendingLogouts()
            let sent = await logouts(rig.wire)
            XCTAssertEqual(sent.count, 2, "\(reply): Nachholen hat nicht gesendet")
            XCTAssertEqual(sent.last?.value(forHTTPHeaderField: "Authorization"), "Bearer T1", "\(reply)")
            XCTAssertEqual(xDevice(sent.last), device.id.uuidString.uppercased(), "\(reply)")
            XCTAssertEqual(rig.entries, [], "\(reply): Eintrag nach 204 nicht entfernt")
            XCTAssertNil(rig.pending.token, "\(reply): leerer Speicher nicht gelöscht")
        }
    }

    func testF353T1_SuccessfulSignOutLeavesNothingPendingAndFlushSendsNothing() async throws {
        let rig = rig([.status(204)])
        await rig.state.signOut()
        XCTAssertEqual(rig.entries, [])
        await rig.state.flushPendingLogouts()
        let sent = await logouts(rig.wire)
        XCTAssertEqual(sent.count, 1)
    }

    // MARK: F353-T2 – 429, 5xx, Abbruch: Eintrag bleibt (AC-1)

    func testF353T2_RetryableFailuresKeepTheEntry() async throws {
        for reply in [Reply.status(429), .status(500), .status(502), .status(503), .offline, .cancel] {
            let rig = rig([reply])
            await rig.state.signOut()
            XCTAssertEqual(rig.entries.map(\.token), ["T1"], "\(reply)")
            XCTAssertEqual(rig.state.status, .signedOut, "\(reply)")
            XCTAssertNil(rig.state.lastProblem, "\(reply)")
        }
    }

    func testF353T2_RetryableFailureDuringFlushKeepsTheEntryForTheNextTrigger() async throws {
        let rig = rig([.offline, .status(503), .status(204)])
        await rig.state.signOut()
        await rig.state.flushPendingLogouts()
        XCTAssertEqual(rig.entries.map(\.token), ["T1"], "503 beim Nachholen hat den Eintrag entfernt")
        await rig.state.flushPendingLogouts()
        XCTAssertEqual(rig.entries, [])
        let sent = await logouts(rig.wire)
        XCTAssertEqual(sent.count, 3)
    }

    // MARK: F353-T3 – 401, anderes 4xx, ungültige Antwort: Eintrag weg, kein weiterer Request (AC-2)

    func testF353T3_FinalAnswersRemoveTheEntryAndNothingIsResent() async throws {
        for reply in [Reply.status(401), .status(400), .status(404), .status(409), .invalid] {
            let rig = rig([.offline, reply])
            await rig.state.signOut()
            XCTAssertEqual(rig.entries.count, 1, "\(reply)")
            await rig.state.flushPendingLogouts()
            XCTAssertEqual(rig.entries, [], "\(reply): Eintrag nach endgültiger Antwort nicht entfernt")
            await rig.state.flushPendingLogouts()
            let sent = await logouts(rig.wire)
            XCTAssertEqual(sent.count, 2, "\(reply): nach endgültiger Antwort erneut gesendet")
        }
    }

    func testF353T3_FinalAnswerAtSignOutLeavesNothingPending() async throws {
        for reply in [Reply.status(401), .status(400), .invalid] {
            let rig = rig([reply])
            await rig.state.signOut()
            XCTAssertEqual(rig.entries, [], "\(reply)")
        }
    }

    // MARK: F353-T4 – Kennung beim Abmelden unlesbar, beim Nachholen lesbar (AC-3)

    func testF353T4_UnreadableDeviceAtSignOutIsSentWithDeviceOnceReadable() async throws {
        let device = DeviceReads()
        device.fail = true
        let rig = rig([.status(204), .status(204), .status(204)], device: device)
        await rig.state.signOut()
        XCTAssertEqual(rig.state.status, .signedOut)
        XCTAssertNil(rig.store.token)
        XCTAssertEqual(rig.entries.map(\.token), ["T1"], "Eintrag ohne zugestellte Kennung entfernt")

        await rig.state.flushPendingLogouts()
        XCTAssertEqual(rig.entries.map(\.token), ["T1"], "Kennung wieder unlesbar: Eintrag muss bleiben")

        device.fail = false
        await rig.state.flushPendingLogouts()
        let sent = await logouts(rig.wire)
        let withDevice = sent.firstIndex { xDevice($0) == device.id.uuidString.uppercased() }
        let index = try XCTUnwrap(withDevice, "kein Nachhol-Request mit X-Device")
        XCTAssertEqual(sent[index].value(forHTTPHeaderField: "Authorization"), "Bearer T1")
        XCTAssertFalse(
            sent[..<index].contains { xDevice($0) == nil },
            "ein Logout ohne X-Device lief vorher und hätte die Sitzung beim Dienst beendet"
        )
        XCTAssertEqual(rig.entries, [])
    }

    // MARK: F353-T5 – Neuanmeldung: Nachholen ohne X-Device; gescheiterte Anmeldung ändert nichts (AC-4)

    func testF353T5_NewSignInMakesTheLateLogoutGoWithoutDevice() async throws {
        let rig = rig([.offline, .token("T2"), .status(204)])
        await rig.state.signOut()
        try await signIn(rig.state)
        XCTAssertEqual(rig.state.status, .signedIn)
        XCTAssertEqual(rig.entries.map(\.withDevice), [false], "Neuanmeldung hat withDevice nicht zurückgesetzt")
        await rig.state.flushPendingLogouts()
        let sent = await logouts(rig.wire)
        XCTAssertEqual(sent.count, 2)
        XCTAssertEqual(sent.last?.value(forHTTPHeaderField: "Authorization"), "Bearer T1")
        XCTAssertNil(xDevice(sent.last), "Nachholen nach Neuanmeldung trug X-Device")
        XCTAssertEqual(rig.store.token, "T2", "die neue Sitzung wurde berührt")
        XCTAssertEqual(rig.state.status, .signedIn)
        XCTAssertEqual(rig.entries, [])
    }

    func testF353T5_FailedSignInKeepsWithDevice() async throws {
        for reply in [Reply.status(401), .status(503), .offline] {
            let device = DeviceReads()
            let rig = rig([.offline, reply, .status(204)], device: device)
            await rig.state.signOut()
            try await signIn(rig.state)
            XCTAssertEqual(rig.entries.map(\.withDevice), [true], "\(reply)")
            await rig.state.flushPendingLogouts()
            let sent = await logouts(rig.wire)
            XCTAssertEqual(xDevice(sent.last), device.id.uuidString.uppercased(), "\(reply)")
        }
    }

    // MARK: F353-T6 – höchstens 10 Einträge, der älteste fällt (AC-5)

    func testF353T6_EleventhEntryDropsTheOldest() throws {
        let store = InMemorySessionStore()
        let start = Date()
        for index in 0..<11 {
            let at = start.addingTimeInterval(TimeInterval(index))
            try PendingLogouts(store: store, now: { at }).append(token: "T\(index)")
        }
        let entries = try PendingLogouts(store: store, now: { start.addingTimeInterval(20) }).entries()
        XCTAssertEqual(PendingLogouts.limit, 10)
        XCTAssertEqual(entries.map(\.token), (1...10).map { "T\($0)" })
        XCTAssertTrue(entries.allSatisfy(\.withDevice))
    }

    func testF353T6_ElevenFailedSignOutsKeepTheLastTen() async throws {
        let pending = InMemorySessionStore()
        for index in 0..<11 {
            let rig = rig([.offline], token: "T\(index)", pending: pending)
            await rig.state.signOut()
        }
        let entries = try PendingLogouts(store: pending).entries()
        XCTAssertEqual(entries.map(\.token), (1...10).map { "T\($0)" })
    }

    // MARK: F353-T7 – älter als 90 Tage wird verworfen und nie gesendet (AC-6)

    func testF353T7_EntriesOlderThanNinetyDaysAreDropped() throws {
        let store = InMemorySessionStore()
        let now = Date()
        try PendingLogouts(store: store, now: { now.addingTimeInterval(-91 * Self.day) }).append(token: "ALT")
        try PendingLogouts(store: store, now: { now.addingTimeInterval(-89 * Self.day) }).append(token: "JUNG")
        let entries = try PendingLogouts(store: store, now: { now }).entries()
        XCTAssertEqual(PendingLogouts.maxAge, 90 * Self.day)
        XCTAssertEqual(entries.map(\.token), ["JUNG"])
    }

    func testF353T7_FlushNeverSendsAnEntryOlderThanNinetyDays() async throws {
        let pending = InMemorySessionStore()
        try PendingLogouts(store: pending, now: { Date().addingTimeInterval(-91 * Self.day) }).append(token: "ALT")
        let rig = rig([.status(204)], token: nil, pending: pending)
        await rig.state.flushPendingLogouts()
        let sent = await logouts(rig.wire)
        XCTAssertEqual(sent.count, 0, "abgelaufener Eintrag wurde gesendet")
        XCTAssertEqual(rig.entries, [])
    }

    // MARK: F353-T8 – zweiter Nachholauf während des ersten sendet nicht doppelt (AC-7)

    func testF353T8_ConcurrentFlushSendsEachEntryOnce() async throws {
        let rig = rig([.offline, .status(204), .status(204)])
        await rig.state.signOut()
        let state = rig.state
        await rig.wire.onFirst { await state.flushPendingLogouts() }
        await rig.state.flushPendingLogouts()
        await rig.state.flushPendingLogouts()
        let sent = await logouts(rig.wire)
        XCTAssertEqual(sent.count, 2, "derselbe Eintrag wurde doppelt gesendet")
        XCTAssertEqual(rig.entries, [])
    }

    // MARK: F353-T9 – Eintrag steht vor dem Request und vor dem Leeren der Ablage (AC-8)

    /// Die Sitzungsablage, die beim Leeren festhält, ob der Speicher offener Abmeldungen das Token schon enthielt.
    final class ClearProbe: SessionStoring, @unchecked Sendable {
        let inner: InMemorySessionStore
        let pending: InMemorySessionStore
        private let seen = Mutex<[Bool]>([])
        init(_ inner: InMemorySessionStore, pending: InMemorySessionStore) { self.inner = inner; self.pending = pending }
        var pendingHadEntryAtClear: [Bool] { seen.withLock { $0 } }
        func load() throws -> String? { try inner.load() }
        func save(_ token: String) throws { try inner.save(token) }
        func clear() throws {
            let had = (try? PendingLogouts(store: pending).entries().contains { $0.token == "T1" }) ?? false
            seen.withLock { $0.append(had) }
            try inner.clear()
        }
    }

    func testF353T9_EntryIsStoredBeforeTheSessionIsClearedAndBeforeTheRequest() async throws {
        let pending = InMemorySessionStore(), session = InMemorySessionStore(token: "T1")
        let probe = ClearProbe(session, pending: pending)
        let wire = AccountWire([.status(204)])
        let state = AccountState(
            client: ServiceClient(baseURL: Self.base, transport: wire), store: probe,
            device: { UUID() }, pending: pending
        )
        await wire.onFirst {
            let entries = (try? PendingLogouts(store: pending).entries()) ?? []
            XCTAssertEqual(entries.map(\.token), ["T1"], "Eintrag fehlte, als der Request lief")
            XCTAssertNil(session.token, "Ablage beim Request noch nicht leer")
        }
        await state.signOut()
        XCTAssertEqual(probe.pendingHadEntryAtClear, [true], "Ablage wurde vor dem Eintrag geleert")
        let sent = await wire.requests.count
        XCTAssertEqual(sent, 1)
    }

    // MARK: F353-T10 – mit Speicher weiter genau ein Request je signOut (AC-9)

    func testF353T10_SignOutWithPendingStoreSendsExactlyOneRequest() async throws {
        for reply in [Reply.status(204), .status(401), .status(503), .status(429), .status(400), .offline, .cancel, .unknown] {
            let rig = rig([reply, .status(204)])
            await rig.state.signOut()
            let sent = await logouts(rig.wire)
            XCTAssertEqual(sent.count, 1, "\(reply)")
            XCTAssertEqual(rig.state.status, .signedOut, "\(reply)")
            XCTAssertNil(rig.store.token, "\(reply)")
        }
    }

    // MARK: F353-T11 – das Token steht nur im Speicher hinter SessionStoring (AC-10)

    func testF353T11_TokenNeverLandsInUserDefaults() async throws {
        let secret = "GEHEIM-353-SITZUNG"
        let rig = rig([.offline], token: secret)
        await rig.state.signOut()
        XCTAssertTrue(try XCTUnwrap(rig.pending.token).contains(secret), "Eintrag liegt nicht im Speicher")
        var domains: [UserDefaults] = [.standard]
        if let group = UserDefaults(suiteName: "group.com.johannesemmrich.SmartCart") { domains.append(group) }
        for defaults in domains {
            for (key, value) in defaults.dictionaryRepresentation() {
                let text = (value as? Data).map { String(decoding: $0, as: UTF8.self) } ?? "\(value)"
                XCTAssertFalse(text.contains(secret), "UserDefaults-Schlüssel \(key) enthält das Token")
            }
        }
        XCTAssertFalse("\(rig.state.status)".contains(secret))
    }

    // MARK: F353-T12 – Verdrahtung: Schlüsselbund nur im echten Weg (AC-9)

    func testF353T12_RealPathRequestsThePendingStoreOnceAndDebugPathNever() async throws {
        let on: [String: Any] = ["RSClaudeEnabled": true, "RSServiceURL": "https://dienst.example"]
        let realSpy = AccountWiringTests.StoreSpy(), realPending = AccountWiringTests.StoreSpy()
        _ = try XCTUnwrap(ClaudeService.account(
            info: on, arguments: [], transport: AccountWire([]),
            persistentStore: realSpy.make(), pendingStore: realPending.make()
        ))
        XCTAssertEqual(realPending.requested, 1, "echter Weg ohne Speicher für offene Abmeldungen")

        let debugSpy = AccountWiringTests.StoreSpy(), debugPending = AccountWiringTests.StoreSpy()
        let wire = AccountWire([.offline, .status(204)])
        let arguments = [
            "Restock", "-claudeDebugServiceForUITests", "http://127.0.0.1:8080",
            "-claudeDebugSessionForUITests", "DEBUG-353",
        ]
        let account = try XCTUnwrap(ClaudeService.account(
            info: on, arguments: arguments, transport: wire,
            persistentStore: debugSpy.make(), pendingStore: debugPending.make()
        ))
        await account.signOut()
        await account.flushPendingLogouts()
        let sent = await logouts(wire)
        XCTAssertEqual(sent.count, 2, "Debug-Weg holt das Abmelden nicht im Arbeitsspeicher nach")
        XCTAssertEqual(sent.last?.value(forHTTPHeaderField: "Authorization"), "Bearer DEBUG-353")
        XCTAssertEqual(debugPending.requested, 0, "Debug-Weg hat den Schlüsselbund angefordert")
        XCTAssertEqual(debugSpy.requested, 0)
    }

    // MARK: F353-T13 – unlesbarer oder nicht schreibbarer Speicher blockiert das Abmelden nie (AC-8)

    func testF353T13_BrokenPendingStoreNeverBlocksTheLocalSignOut() async throws {
        for (label, failLoad, failSave) in [("save", false, true), ("load", true, false), ("beides", true, true)] {
            let pending = InMemorySessionStore()
            pending.failNext(load: failLoad, save: failSave)
            let rig = rig([.offline], pending: pending)
            await rig.state.signOut()
            XCTAssertEqual(rig.state.status, .signedOut, label)
            XCTAssertNil(rig.store.token, label)
            XCTAssertNil(rig.state.lastProblem, label)
            let sent = await logouts(rig.wire)
            XCTAssertEqual(sent.count, 1, "\(label): Abmelden hat nicht gesendet")
        }
    }

    // MARK: F353-T15 – Neuanmeldung während eines Nachholens: übrige Einträge gehen ohne X-Device (AC-4, Gegenprüfung F002)

    func testF353T15_SignInDuringFlushMakesTheRemainingEntriesGoWithoutDevice() async throws {
        let pending = InMemorySessionStore()
        try PendingLogouts(store: pending).append(token: "T1")
        try PendingLogouts(store: pending).append(token: "T2")
        let rig = rig([.token("T3"), .status(204), .status(204)], token: nil, pending: pending)
        let state = rig.state
        await rig.wire.onFirst {
            _ = try? state.beginSignIn()
            await state.completeSignIn(identityToken: "id", code: "c")
        }
        await rig.state.flushPendingLogouts()
        XCTAssertEqual(rig.state.status, .signedIn)
        let sent = await logouts(rig.wire)
        XCTAssertEqual(sent.map { $0.value(forHTTPHeaderField: "Authorization") }, ["Bearer T1", "Bearer T2"])
        XCTAssertNotNil(xDevice(sent.first), "T1 lief vor der Neuanmeldung")
        XCTAssertNil(xDevice(sent.last), "T2 trug nach der Neuanmeldung noch X-Device")
        XCTAssertEqual(rig.entries, [])
    }

    // MARK: F353-T16 – Nachholen, während signOut noch wartet, sendet dasselbe Token nicht noch einmal (AC-7, F003)

    func testF353T16_FlushDuringSignOutDoesNotResendTheSameToken() async throws {
        let rig = rig([.status(204), .status(204)])
        let state = rig.state
        await rig.wire.onFirst { await state.flushPendingLogouts() }
        await rig.state.signOut()
        let sent = await logouts(rig.wire)
        XCTAssertEqual(sent.count, 1, "das Token ging während des Abmeldens ein zweites Mal hinaus")
        XCTAssertEqual(rig.entries, [])
    }

    // MARK: F353-T17 – kaputter Speicherinhalt sperrt das Nachholen nicht für immer (F004)

    func testF353T17_CorruptPendingStoreIsReplacedOnAppend() async throws {
        let pending = InMemorySessionStore(token: "kein JSON")
        let rig = rig([.offline, .status(204)], pending: pending)
        await rig.state.signOut()
        XCTAssertEqual(rig.entries.map(\.token), ["T1"], "kaputter Inhalt verhinderte den neuen Eintrag")
        await rig.state.flushPendingLogouts()
        XCTAssertEqual(rig.entries, [])
        let sent = await logouts(rig.wire)
        XCTAssertEqual(sent.count, 2)
    }

    // MARK: F353-T18 – offline beim Nachholen bricht den Lauf ab (F005)

    func testF353T18_OfflineStopsTheFlushForTheRemainingEntries() async throws {
        let pending = InMemorySessionStore()
        for token in ["T1", "T2", "T3"] { try PendingLogouts(store: pending).append(token: token) }
        let rig = rig([.offline, .status(204), .status(204)], token: nil, pending: pending)
        await rig.state.flushPendingLogouts()
        let sent = await logouts(rig.wire)
        XCTAssertEqual(sent.count, 1, "nach offline wurden weitere Einträge versucht")
        XCTAssertEqual(rig.entries.map(\.token), ["T1", "T2", "T3"])
    }
}
