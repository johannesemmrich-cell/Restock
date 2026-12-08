// Testmuster aus henemm/loose-ends (Stand df675ef, LooseEndsTests/DeviceRegistrationTests.swift), angepasst für Restock (Issue #295): XCTest-Namen nach Testplan A8, 5xx → serviceError, Lesefehler der Sitzungsablage nie „abgemeldet“.
import XCTest
@testable import Restock

/// Issue #295 (Epic #279, A8): das Gerät beim Dienst melden, nach `docs/specs/services/claude-geraet-weckruf.md`.
/// Token und Umgebung gehen einmal je Paar und Prozess über `AccountState.withSession` hinaus. Der Transport ist ein
/// Ersatz; nichts erreicht das Netz.
@MainActor final class DeviceRegistrationTests: XCTestCase {
    /// Beantwortet die Anfragen in der gegebenen Reihenfolge und hält jede fest; eine Antwort kann um `delay` warten.
    actor Wire: HTTPTransport {
        enum Reply: Sendable {
            case status(Int, String = "")
            case failure(URLError.Code)
        }

        private(set) var requests: [URLRequest] = []
        private var replies: [Reply]
        private let delay: Duration

        init(_ replies: [Reply] = [], delay: Duration = .zero) {
            self.replies = replies
            self.delay = delay
        }

        func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            requests.append(request)
            if delay > .zero { try await Task.sleep(for: delay) }
            let reply = replies.isEmpty ? .status(599) : replies.removeFirst()
            switch reply {
            case .status(let status, let body):
                let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
                return (Data(body.utf8), response)
            case .failure(let code):
                throw URLError(code)
            }
        }
    }

    /// Zählt, wie oft die Gerätekennung gelesen wurde; `fail` lässt das Lesen werfen.
    @MainActor final class DeviceProbe {
        struct Unreadable: Error {}
        let id = UUID(uuidString: "6F1C2A3B-4D5E-4F60-8A7B-9C0D1E2F3A4B")!
        var reads = 0
        var fail = false

        func read() throws -> UUID {
            reads += 1
            if fail { throw Unreadable() }
            return id
        }
    }

    static let base = URL(string: "https://example.test")!
    static let session = "SECRET-SESSION"
    static let tokenBytes = Data((0..<32).map { UInt8($0) })
    static let tokenHex = "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f"
    /// Die Kennung, die `AccountState` beim Abmelden liest (nie der Schlüsselbund im Test).
    static let device = UUID(uuidString: "ABCDEF01-2345-4678-9ABC-DEF012345678")!

    private func account(_ wire: Wire, token: String? = DeviceRegistrationTests.session,
                         store: InMemorySessionStore? = nil) -> AccountState {
        AccountState(client: ServiceClient(baseURL: Self.base, transport: wire),
                     store: store ?? InMemorySessionStore(token: token), device: { Self.device })
    }

    private func registration(_ account: AccountState, _ probe: DeviceProbe,
                              environment: PushEnvironment = .sandbox) -> DeviceRegistration {
        DeviceRegistration(account: account, device: { try probe.read() }, environment: environment)
    }

    private func body(_ request: URLRequest) throws -> [String: String] {
        let data = try XCTUnwrap(request.httpBody)
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: String])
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

    // MARK: A8-T8 – Registrieren nach Anmelden

    func testA8T8_RegisterSendsOneDeviceRequestWithLowercaseHexAndTheEnvironment() async throws {
        for environment in [PushEnvironment.sandbox, .production] {
            let wire = Wire([.status(204)])
            let probe = DeviceProbe()
            let outcome = await registration(account(wire), probe, environment: environment).register(token: Self.tokenBytes)
            XCTAssertEqual(outcome, .registered, "\(environment)")
            let requests = await wire.requests
            XCTAssertEqual(requests.count, 1, "\(environment)")
            let request = try XCTUnwrap(requests.first)
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.url?.path(), "/app/device")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer \(Self.session)")
            XCTAssertEqual(request.value(forHTTPHeaderField: "X-Device")?.uppercased(), probe.id.uuidString.uppercased())
            XCTAssertEqual(try body(request), ["token": Self.tokenHex, "environment": environment.rawValue])
            XCTAssertEqual(probe.reads, 1)
        }
    }

    func testA8T8_HexIsLowercaseTwoDigitsPerByte() {
        XCTAssertEqual(DeviceRegistration.hex(Data([0x00, 0x0f, 0xa0, 0xff])), "000fa0ff")
        let hex = DeviceRegistration.hex(Self.tokenBytes)
        XCTAssertEqual(hex, Self.tokenHex)
        XCTAssertEqual(hex.count, 64)
        XCTAssertEqual(hex, hex.lowercased())
        XCTAssertEqual(DeviceRegistration.hex(Data()), "")
    }

    // MARK: A8-T9 – einmal je Paar und Prozess

    func testA8T9_SamePairIsSentOnlyOnceOtherTokenOrEnvironmentAgain() async throws {
        let wire = Wire([.status(204), .status(204), .status(204)])
        let probe = DeviceProbe()
        let account = account(wire)
        let sandbox = registration(account, probe)
        let first = await sandbox.register(token: Self.tokenBytes)
        XCTAssertEqual(first, .registered)
        let second = await sandbox.register(token: Self.tokenBytes)
        XCTAssertEqual(second, .unchanged)
        var count = await wire.requests.count
        XCTAssertEqual(count, 1, "dasselbe Paar ging zweimal hinaus")

        let other = await sandbox.register(token: Data([0xff, 0xee, 0xdd, 0xcc]))
        XCTAssertEqual(other, .registered)
        count = await wire.requests.count
        XCTAssertEqual(count, 2)
        let requests = await wire.requests
        XCTAssertEqual(try body(try XCTUnwrap(requests.last))["token"], "ffeeddcc")

        let production = await registration(account, probe, environment: .production).register(token: Self.tokenBytes)
        XCTAssertEqual(production, .registered)
        let all = await wire.requests
        XCTAssertEqual(all.count, 3)
        XCTAssertEqual(try body(try XCTUnwrap(all.last))["environment"], "production")
    }

    // MARK: A8-T10 – Fehlschlag wird nicht gemerkt, laufende Meldung sperrt

    func testA8T10_AFailureIsNotRememberedAndTheSamePairIsSentAgain() async throws {
        let wire = Wire([.status(503), .status(204)])
        let registration = registration(account(wire), DeviceProbe())
        let failed = await registration.register(token: Self.tokenBytes)
        XCTAssertEqual(failed, .failed(.serviceError), "5xx ist in Restock serviceError, nie unavailable")
        let retried = await registration.register(token: Self.tokenBytes)
        XCTAssertEqual(retried, .registered)
        let count = await wire.requests.count
        XCTAssertEqual(count, 2)
    }

    func testA8T10_ASecondCallWhileOneRunsIsBusyWithoutRequest() async throws {
        let wire = Wire([.status(204), .status(204)], delay: .milliseconds(300))
        let registration = registration(account(wire), DeviceProbe())
        let first = Task { await registration.register(token: Self.tokenBytes) }
        try await waitUntil("erste Meldung unterwegs") { await wire.requests.count == 1 }
        let second = await registration.register(token: Data([0x01, 0x02]))
        XCTAssertEqual(second, .busy)
        let firstOutcome = await first.value
        XCTAssertEqual(firstOutcome, .registered)
        let count = await wire.requests.count
        XCTAssertEqual(count, 1)
    }

    // MARK: A8-T11 – nur über withSession

    func testA8T11_WithoutSessionNothingIsSentAndTheDeviceIsNotRead() async throws {
        let wire = Wire([.status(204)])
        let probe = DeviceProbe()
        let account = account(wire, token: nil)
        XCTAssertEqual(account.status, .signedOut)
        let outcome = await registration(account, probe).register(token: Self.tokenBytes)
        XCTAssertEqual(outcome, .notSignedIn)
        let count = await wire.requests.count
        XCTAssertEqual(count, 0)
        XCTAssertEqual(probe.reads, 0, "die Gerätekennung wurde ohne Sitzung gelesen")
    }

    /// Ein Lesefehler der Sitzungsablage (z. B. -34018) heißt nie „abgemeldet“.
    func testA8T11_UnreadableSessionStoreFailsAndStaysSignedIn() async throws {
        let wire = Wire([.status(204)])
        let probe = DeviceProbe()
        let store = InMemorySessionStore(token: Self.session)
        let account = account(wire, store: store)
        XCTAssertEqual(account.status, .signedIn)
        store.failNext(load: true)
        let outcome = await registration(account, probe).register(token: Self.tokenBytes)
        XCTAssertEqual(outcome, .failed(.serviceError))
        XCTAssertEqual(account.status, .signedIn, "ein Lesefehler der Ablage hat abgemeldet")
        XCTAssertEqual(store.token, Self.session)
        let count = await wire.requests.count
        XCTAssertEqual(count, 0)
        XCTAssertEqual(probe.reads, 0)

        let retried = await registration(account, probe).register(token: Self.tokenBytes)
        XCTAssertEqual(retried, .registered, "der nächste Anlass versucht es neu")
    }

    func testA8T11_UnauthorizedEndsTheSession() async throws {
        let store = InMemorySessionStore(token: Self.session)
        let account = account(Wire([.status(401)]), store: store)
        let outcome = await registration(account, DeviceProbe()).register(token: Self.tokenBytes)
        XCTAssertEqual(outcome, .failed(.unauthorized))
        XCTAssertEqual(account.status, .signedOut)
        XCTAssertNil(store.token)
    }

    // MARK: A8-T12 – Fehler nur als Fallname

    func testA8T12_FailuresMapToCaseNamesOnly() async throws {
        let cases: [(Wire.Reply, DeviceRegistration.Failure)] = [
            (.status(429), .tooManyRequests), (.status(500), .serviceError), (.status(503), .serviceError),
            (.status(409), .serviceError), (.status(400), .serviceError), (.status(200), .serviceError),
            (.failure(.notConnectedToInternet), .unavailable), (.failure(.timedOut), .unavailable),
            (.failure(.cancelled), .cancelled), (.status(401, "SECRET-BODY"), .unauthorized),
        ]
        for (reply, failure) in cases {
            let outcome = await registration(account(Wire([reply])), DeviceProbe()).register(token: Self.tokenBytes)
            XCTAssertEqual(outcome, .failed(failure), "\(reply)")
            let text = String(describing: outcome) + String(reflecting: outcome)
            for secret in [Self.tokenHex, Self.session, DeviceProbe().id.uuidString, "SECRET-BODY", "example.test"] {
                XCTAssertFalse(text.lowercased().contains(secret.lowercased()), "\(reply) nennt \(secret)")
            }
        }
        XCTAssertEqual(DeviceRegistration.Failure.unauthorized.rawValue, "unauthorized")
        XCTAssertEqual(DeviceRegistration.Failure.tooManyRequests.rawValue, "tooManyRequests")
        XCTAssertEqual(DeviceRegistration.Failure.unavailable.rawValue, "unavailable")
        XCTAssertEqual(DeviceRegistration.Failure.serviceError.rawValue, "serviceError")
        XCTAssertEqual(DeviceRegistration.Failure.cancelled.rawValue, "cancelled")
        XCTAssertEqual(DeviceRegistration.Failure.deviceIdentity.rawValue, "deviceIdentity")
    }

    func testA8T12_UnreadableDeviceSendsNothing() async throws {
        let wire = Wire([.status(204)])
        let probe = DeviceProbe()
        probe.fail = true
        let account = account(wire)
        let outcome = await registration(account, probe).register(token: Self.tokenBytes)
        XCTAssertEqual(outcome, .failed(.deviceIdentity))
        XCTAssertEqual(probe.reads, 1)
        XCTAssertEqual(account.status, .signedIn)
        let sent = await wire.requests.count
        XCTAssertEqual(sent, 0, "eine Anfrage ging ohne Gerätekennung hinaus")
        XCTAssertFalse(String(describing: outcome).contains("Unreadable"), "der Fehlertext steckt im Ergebnis")
    }

    // MARK: A8-T13 – Umgebung

    func testA8T13_OnlyExactlyProductionIsProduction() {
        XCTAssertEqual(PushEnvironment(infoValue: "production"), .production)
        let sandboxValues: [Any?] = ["sandbox", "Production", "PRODUCTION", "", " production", nil, 42, true, ["production"]]
        for value in sandboxValues {
            XCTAssertEqual(PushEnvironment(infoValue: value), .sandbox, "\(String(describing: value))")
        }
        XCTAssertEqual(PushEnvironment.sandbox.rawValue, "sandbox")
        XCTAssertEqual(PushEnvironment.production.rawValue, "production")
        XCTAssertEqual(PushEnvironment.current, .sandbox, "der Debug-Build trägt RSApsEnvironment = sandbox")
    }
}
