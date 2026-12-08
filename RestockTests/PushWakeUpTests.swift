// Testmuster aus henemm/loose-ends (Stand df675ef, LooseEndsTests/PushWakeUpTests.swift), angepasst für Restock (Issue #295): Schlüssel `restock`, Frist am Vorgabewert geprüft, Abmelden und erneutes Anmelden, ohne forApp/silent, dazu der Weg über den AppDelegate.
import CloudKit
import UIKit
import XCTest
@testable import Restock

/// Issue #295 (Epic #279, A8): die App-Seite des stillen Weckrufs nach `docs/specs/services/claude-geraet-weckruf.md`:
/// welche Mitteilung unsere ist, `wake()` gegen die Frist, genau einmal beendet, das Token nur mit Sitzung, eine
/// Token-Anforderung je Anmeldung und die Weiche im AppDelegate. Nichts erreicht Netz oder APNs.
@MainActor final class PushWakeUpTests: XCTestCase {
    typealias Wire = DeviceRegistrationTests.Wire

    /// Ein `wake`, das bis `release()` hängt; zählt Aufrufe und Rückkehr.
    @MainActor final class HangingWake {
        private var waiters: [CheckedContinuation<Void, Never>] = []
        private(set) var calls = 0
        private(set) var returned = 0

        func wake() async {
            calls += 1
            await withCheckedContinuation { waiters.append($0) }
            returned += 1
        }

        func release() {
            let open = waiters
            waiters = []
            open.forEach { $0.resume() }
        }
    }

    /// Zählt auf dem Hauptakteur (Weckrufe, Token-Anforderungen, Rückrufe).
    @MainActor final class Counter {
        var count = 0
    }

    /// Die Rückrufe des AppDelegate in Reihenfolge; gesperrt, weil der Rückruf auf jedem Faden kommen darf.
    final class Completions: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: [UIBackgroundFetchResult] = []
        var results: [UIBackgroundFetchResult] { lock.withLock { stored } }
        func append(_ result: UIBackgroundFetchResult) { lock.withLock { stored.append(result) } }
    }

    static let tokenBytes = DeviceRegistrationTests.tokenBytes
    static let tokenHex = DeviceRegistrationTests.tokenHex
    static let device = UUID(uuidString: "6F1C2A3B-4D5E-4F60-8A7B-9C0D1E2F3A4B")!

    /// Die Nutzlast des Dienstes (Spec, Abschnitt Weckruf).
    static let wakePayload: [AnyHashable: Any] = ["aps": ["content-available": 1], "restock": ["v": 1]]

    /// Eine CloudKit-Abfragemitteilung mit Datensatzkennung (`ck.qry.rid`), wie sie geteilte Läden auslösen.
    static let cloudKitPayload: [AnyHashable: Any] = [
        "aps": ["content-available": 1],
        "ck": [
            "ce": 2, "cid": "iCloud.com.example.restock-tests", "nid": "8C1A0F6E-1111-4222-8333-944455556666",
            "qry": [
                "dbs": 1, "fo": 2, "rid": "UNKNOWN-SHARE-\(UUID().uuidString)", "sid": "test-subscription",
                "zid": "_defaultZone", "zoid": "_defaultOwner",
            ] as [String: Any],
        ] as [String: Any],
    ]

    override func tearDown() async throws {
        PushWakeUp.current = nil
    }

    private func account(_ wire: Wire, token: String? = "session-token") -> AccountState {
        AccountState(client: ServiceClient(baseURL: URL(string: "https://example.test")!, transport: wire),
                     store: InMemorySessionStore(token: token), device: { Self.device })
    }

    private func node(account: AccountState,
                      wake: @escaping @MainActor () async -> Void = {},
                      remote: Counter? = nil,
                      deadline: Duration = .seconds(20)) -> PushWakeUp {
        let remote = remote ?? Counter()
        let registration = DeviceRegistration(account: account, device: { Self.device }, environment: .sandbox)
        return PushWakeUp(account: account, registration: registration, wake: wake,
                          registerForRemote: { remote.count += 1 }, deadline: deadline)
    }

    /// Wartet mit Frist auf eine Bedingung, nie mit fester langer Pause.
    private func waitUntil(_ what: String, timeout: Duration = .seconds(3), line: UInt = #line,
                           _ condition: @MainActor () async -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while !(await condition()) {
            guard clock.now < deadline else { return XCTFail("Frist abgelaufen: \(what)", line: line) }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    /// Lang genug, dass ein noch ausstehender Aufruf gekommen wäre.
    private func settle(_ duration: Duration = .milliseconds(200)) async throws {
        try await Task.sleep(for: duration)
    }

    // MARK: A8-T14 – Anmelden fordert ein Token an

    func testA8T14_SignedInAtStartRequestsATokenOnceAndObservingTwiceObservesOnce() async throws {
        let remote = Counter()
        let push = node(account: account(Wire()), remote: remote)
        push.observeSignIn()
        push.observeSignIn()
        try await waitUntil("Anforderung beim Start") { remote.count == 1 }
        try await settle()
        XCTAssertEqual(remote.count, 1, "angemeldet mehr als einmal angefordert oder zweimal beobachtet")
    }

    func testA8T14_LaterSignInRequestsOnceAndSignOutThenSignInAgainRequestsOnceMore() async throws {
        let remote = Counter()
        let wire = Wire([.status(200, #"{"sessionToken":"fresh"}"#), .status(204), .status(200, #"{"sessionToken":"again"}"#)])
        let state = account(wire, token: nil)
        let push = node(account: state, remote: remote)
        push.observeSignIn()
        try await settle()
        XCTAssertEqual(remote.count, 0, "ohne Konto angefordert")

        _ = try state.beginSignIn()
        try await settle(.milliseconds(50))
        XCTAssertEqual(remote.count, 0, "schon während des Anmeldens angefordert")
        await state.completeSignIn(identityToken: "id", code: "c")
        XCTAssertEqual(state.status, .signedIn)
        try await waitUntil("Anforderung nach späterem Anmelden") { remote.count == 1 }
        try await settle()
        XCTAssertEqual(remote.count, 1)

        await state.signOut()
        XCTAssertEqual(state.status, .signedOut)
        try await settle()
        XCTAssertEqual(remote.count, 1, "Abmelden hat angefordert")

        _ = try state.beginSignIn()
        await state.completeSignIn(identityToken: "id", code: "c")
        XCTAssertEqual(state.status, .signedIn)
        try await waitUntil("Anforderung nach erneutem Anmelden") { remote.count == 2 }
        try await settle()
        XCTAssertEqual(remote.count, 2)
    }

    func testA8T14_TokenIsForwardedOnlyWithSession() async throws {
        let wire = Wire([.status(204)])
        let outcome = await node(account: account(wire)).didReceive(token: Self.tokenBytes)
        XCTAssertEqual(outcome, .registered)
        let requests = await wire.requests
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(requests.first?.url?.path(), "/app/device")
        let body = try XCTUnwrap(requests.first?.httpBody)
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: body) as? [String: String])
        XCTAssertEqual(json["token"], Self.tokenHex)

        let silentWire = Wire([.status(204)])
        let none = await node(account: account(silentWire, token: nil)).didReceive(token: Self.tokenBytes)
        XCTAssertEqual(none, .notSignedIn)
        let nothing = await silentWire.requests
        XCTAssertTrue(nothing.isEmpty, "ein Token ging ohne Sitzung hinaus")
    }

    /// Adversary F001: Abmelden löscht die Gerätezeile beim Dienst; nach erneutem Anmelden im selben Prozess muss dasselbe
    /// Token wieder gemeldet werden, sonst fehlt die Zeile bis zum Neustart und der Weckruf ist tot.
    func testA8T14_SameTokenIsSentAgainAfterSignOutAndSignInInTheSameProcess() async throws {
        let wire = Wire([.status(204), .status(204), .status(200, #"{"sessionToken":"fresh"}"#), .status(204)])
        let state = account(wire)
        let push = node(account: state)
        push.observeSignIn()
        let first = await push.didReceive(token: Self.tokenBytes)
        XCTAssertEqual(first, .registered)
        await state.signOut()
        try await settle()
        _ = try state.beginSignIn()
        await state.completeSignIn(identityToken: "id", code: "c")
        XCTAssertEqual(state.status, .signedIn)
        try await settle()
        let second = await push.didReceive(token: Self.tokenBytes)
        XCTAssertEqual(second, .registered, "nach erneutem Anmelden galt das Token als schon gemeldet")
        let devices = await wire.requests.filter { $0.url?.path() == "/app/device" }
        XCTAssertEqual(devices.count, 2, "die Gerätezeile wurde nach erneutem Anmelden nicht wieder gemeldet")
        XCTAssertEqual(devices.last?.value(forHTTPHeaderField: "Authorization"), "Bearer fresh")
    }

    // MARK: A8-T15 – Weckruf erkennen

    func testA8T15_OnlyTheRestockKeyIsAWake() {
        XCTAssertTrue(PushWakeUp.isWake(Self.wakePayload))
        XCTAssertTrue(PushWakeUp.isWake(["restock": ["v": 2]]))
        XCTAssertFalse(PushWakeUp.isWake(Self.cloudKitPayload))
        XCTAssertFalse(PushWakeUp.isWake(["aps": ["content-available": 1]]))
        XCTAssertFalse(PushWakeUp.isWake([:]))
        XCTAssertFalse(PushWakeUp.isWake(["looseends": ["v": 1]]))
        XCTAssertFalse(PushWakeUp.isWake(["Restock": ["v": 1]]))
    }

    // MARK: A8-T16 – Weckruf ruft wake

    func testA8T16_WakeRunsOnceAndEndsAsWoken() async throws {
        let woken = Counter()
        let push = node(account: account(Wire()), wake: {
            try? await Task.sleep(for: .milliseconds(20))
            woken.count += 1
        })
        let result = await push.handle(isWake: true)
        XCTAssertEqual(result, .woken)
        XCTAssertEqual(result.fetchResult, .newData)
        XCTAssertEqual(woken.count, 1)
        XCTAssertEqual(push.completions, 1)
    }

    // MARK: A8-T17 – Frist, erstes Ende gewinnt

    func testA8T17_DeadlineWinsWhenWakeHangs() async throws {
        let hanging = HangingWake()
        let push = node(account: account(Wire()), wake: { await hanging.wake() }, deadline: .milliseconds(100))
        let clock = ContinuousClock()
        let started = clock.now
        let result = await push.handle(isWake: true)
        XCTAssertEqual(result, .deadline)
        XCTAssertEqual(result.fetchResult, .noData)
        XCTAssertLessThan(clock.now - started, .seconds(2), "die Frist hat das Warten nicht beendet")
        XCTAssertEqual(hanging.calls, 1)
        XCTAssertEqual(push.completions, 1)
        hanging.release()
    }

    func testA8T17_ALateWakeFinishesNothingASecondTime() async throws {
        let hanging = HangingWake()
        let push = node(account: account(Wire()), wake: { await hanging.wake() }, deadline: .milliseconds(50))
        let result = await push.handle(isWake: true)
        XCTAssertEqual(result, .deadline)
        XCTAssertEqual(push.completions, 1)
        hanging.release()
        try await waitUntil("spätes wake kehrte zurück") { hanging.returned == 1 }
        try await settle(.milliseconds(100))
        XCTAssertEqual(push.completions, 1, "das späte wake hat ein zweites Mal beendet")
    }

    func testA8T17_WakeBeforeTheDeadlineWinsAndTheTimerEndsNothing() async throws {
        let push = node(account: account(Wire()), wake: {}, deadline: .milliseconds(150))
        let result = await push.handle(isWake: true)
        XCTAssertEqual(result, .woken)
        try await settle(.milliseconds(300))
        XCTAssertEqual(push.completions, 1, "der Zeitgeber hat nach dem Ende noch einmal beendet")
    }

    func testA8T17_TheDefaultDeadlineIsTwentySeconds() {
        XCTAssertEqual(PushWakeUp.defaultDeadline, .seconds(20))
    }

    // MARK: A8-T18 – nie .failed

    func testA8T18_NoResultIsEverFailed() {
        XCTAssertEqual(PushWakeUp.Result.woken.fetchResult, .newData)
        XCTAssertEqual(PushWakeUp.Result.deadline.fetchResult, .noData)
        XCTAssertEqual(PushWakeUp.Result.notOurs.fetchResult, .noData)
        for each in [PushWakeUp.Result.woken, .deadline, .notOurs] {
            XCTAssertNotEqual(each.fetchResult, .failed, "\(each) würde spätere Weckrufe drosseln")
        }
    }

    // MARK: A8-T19 – fremde Nutzlast

    func testA8T19_AForeignNotificationReturnsAtOnceWithoutWake() async throws {
        let woken = Counter()
        let push = node(account: account(Wire()), wake: { woken.count += 1 }, deadline: .seconds(20))
        let clock = ContinuousClock()
        let started = clock.now
        let result = await push.handle(isWake: false)
        XCTAssertEqual(result, .notOurs)
        XCTAssertEqual(result.fetchResult, .noData)
        XCTAssertLessThan(clock.now - started, .milliseconds(500))
        XCTAssertEqual(woken.count, 0)
    }

    // MARK: A8-T22 bis A8-T24 – die Weiche im AppDelegate

    /// Ruft den echten Weg des AppDelegate und wartet mit Frist auf den ersten Rückruf; danach kurz auf einen zweiten.
    private func deliver(_ payload: [AnyHashable: Any], line: UInt = #line) async throws -> [UIBackgroundFetchResult] {
        let completions = Completions()
        AppDelegate().application(UIApplication.shared, didReceiveRemoteNotification: payload) { result in
            completions.append(result)
        }
        try await waitUntil("Rückruf des AppDelegate", timeout: .seconds(10), line: line) { !completions.results.isEmpty }
        try await settle(.milliseconds(300))
        return completions.results
    }

    func testA8T22_TheWakePayloadRunsWakeOnceAndCompletesOnceWithNewData() async throws {
        let woken = Counter()
        PushWakeUp.current = node(account: account(Wire()), wake: { woken.count += 1 })
        let results = try await deliver(Self.wakePayload)
        XCTAssertEqual(results, [.newData], "der Rückruf kam nicht genau einmal mit .newData")
        XCTAssertEqual(woken.count, 1)
        XCTAssertEqual(PushWakeUp.current?.completions, 1)
    }

    /// Trägt die Nutzlast zugleich `restock` und `ck`, gewinnt der Weckruf; der CloudKit-Zweig läuft nicht mit
    /// (sonst käme ein zweiter Rückruf).
    func testA8T22_TheWakeKeyWinsOverACloudKitFormAndTheCloudKitBranchDoesNotRun() async throws {
        let woken = Counter()
        PushWakeUp.current = node(account: account(Wire()), wake: { woken.count += 1 })
        var both = Self.cloudKitPayload
        both["restock"] = ["v": 1]
        let results = try await deliver(both)
        XCTAssertEqual(results, [.newData])
        XCTAssertEqual(woken.count, 1)
    }

    func testA8T23_ACloudKitPayloadTakesTheExistingBranchAndNeverTheNode() async throws {
        let parsed = CKNotification(fromRemoteNotificationDictionary: Self.cloudKitPayload) as? CKQueryNotification
        XCTAssertNotNil(parsed?.recordID, "die Test-Nutzlast ist keine CloudKit-Abfragemitteilung mit Datensatzkennung")
        let woken = Counter()
        PushWakeUp.current = node(account: account(Wire()), wake: { woken.count += 1 })
        let results = try await deliver(Self.cloudKitPayload)
        XCTAssertEqual(results, [.newData], "der bisherige Weg endet nach pullStore mit .newData")
        XCTAssertEqual(woken.count, 0, "der Knoten wurde für eine CloudKit-Mitteilung gerufen")
        XCTAssertEqual(PushWakeUp.current?.completions, 0)
    }

    func testA8T24_AForeignPayloadEndsWithNoDataAndCallsNothing() async throws {
        let woken = Counter()
        PushWakeUp.current = node(account: account(Wire()), wake: { woken.count += 1 })
        let results = try await deliver(["aps": ["content-available": 1], "other": ["v": 1]])
        XCTAssertEqual(results, [.noData])
        XCTAssertEqual(woken.count, 0)
        XCTAssertEqual(PushWakeUp.current?.completions, 0)
    }

    func testA8T24_WithoutANodeTheWakePayloadTakesTheExistingBranch() async throws {
        PushWakeUp.current = nil
        let results = try await deliver(Self.wakePayload)
        XCTAssertEqual(results, [.noData])
    }
}
