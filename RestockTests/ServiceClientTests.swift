// Testmuster aus henemm/loose-ends (Stand df675ef, LooseEndsTests/ServiceClientTests.swift), auf XCTest umgestellt;
// Statuscodes nach Spec docs/specs/services/claude-service-client.md (5xx inkl. 503 → serverError, Issue #288).
import XCTest
@testable import Restock

/// Issue #288 (Epic #279, A1): Transport, Fehlerarten und die drei Anmelde-Wege des Claude-Dienst-Clients,
/// alles gegen einen Ersatz-Transport. Der echte Dienst wird nie angesprochen.
final class ServiceClientTests: XCTestCase {
    /// Hält jeden Request fest und beantwortet jeden Aufruf mit der nächsten vorbereiteten Antwort oder dem Fehler.
    actor FakeTransport: HTTPTransport {
        enum Reply { case answer(Int, Data), fail(any Error) }
        private(set) var requests: [URLRequest] = []
        private var replies: [Reply]
        init(_ replies: [Reply] = []) { self.replies = replies }

        func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            requests.append(request)
            switch replies.removeFirst() {
            case .fail(let error): throw error
            case .answer(let status, let body):
                let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
                return (body, response)
            }
        }
    }

    enum Route: CaseIterable { case signIn, logout, delete }
    static let base = URL(string: "https://example.test")!
    static let token = "SECRET-TOKEN"

    private func call(_ route: Route, _ client: ServiceClient) async throws {
        switch route {
        case .signIn: _ = try await client.signIn(identityToken: Self.token, nonce: "n", code: "c")
        case .logout: try await client.logout(sessionToken: Self.token)
        case .delete: try await client.deleteAccount(sessionToken: Self.token)
        }
    }

    /// Ruft den Weg mit genau einer Antwort auf und liefert den geworfenen Fehler (nil = kein Fehler).
    private func error(_ route: Route, _ reply: FakeTransport.Reply) async -> (any Error)? {
        let client = ServiceClient(baseURL: Self.base, transport: FakeTransport([reply]))
        do {
            try await call(route, client)
            return nil
        } catch {
            return error
        }
    }

    // MARK: T1 – Transportfehler

    func testT1_TransportErrorsAreUnavailableCancelledIsCancellation() async {
        for route in Route.allCases {
            for code in [URLError.Code.notConnectedToInternet, .timedOut, .cannotFindHost, .networkConnectionLost] {
                let thrown = await error(route, .fail(URLError(code)))
                XCTAssertEqual(thrown as? ServiceError, .unavailable, "\(route) \(code.rawValue)")
            }
            let cancelled = await error(route, .fail(URLError(.cancelled)))
            XCTAssertTrue(cancelled is CancellationError, "\(route): \(String(describing: cancelled))")
        }
    }

    // MARK: T2 – 401, 409, 429

    func testT2_UnauthorizedRefusedTooManyRequests() async {
        let cases: [(Int, ServiceError)] = [(401, .unauthorized), (409, .refused), (429, .tooManyRequests)]
        for route in Route.allCases {
            for (status, expected) in cases {
                let thrown = await error(route, .answer(status, Data()))
                XCTAssertEqual(thrown as? ServiceError, expected, "\(route) \(status)")
            }
        }
    }

    // MARK: T3 – übrige 4xx

    func testT3_Other4xxAreRejected() async {
        for route in Route.allCases {
            for status in [400, 403, 404, 422] {
                let thrown = await error(route, .answer(status, Data()))
                XCTAssertEqual(thrown as? ServiceError, .rejected(status), "\(route) \(status)")
            }
        }
    }

    // MARK: T4 – 5xx einschließlich 503

    func testT4_5xxIncluding503AreServerErrorNeverUnavailable() async {
        for route in Route.allCases {
            for status in [500, 502, 503] {
                let thrown = await error(route, .answer(status, Data()))
                XCTAssertEqual(thrown as? ServiceError, .serverError(status), "\(route) \(status)")
                XCTAssertNotEqual(thrown as? ServiceError, .unavailable, "\(route) \(status)")
            }
        }
    }

    // MARK: T5 – signIn

    func testT5_SignInWire() async throws {
        let transport = FakeTransport([.answer(200, Data(#"{"sessionToken":"abc123"}"#.utf8))])
        let client = ServiceClient(baseURL: Self.base, transport: transport)
        let session = try await client.signIn(identityToken: "id-token", nonce: "raw-nonce", code: "auth-code")
        XCTAssertEqual(session, "abc123")
        let requests = await transport.requests
        XCTAssertEqual(requests.count, 1)
        let request = try XCTUnwrap(requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path(), "/auth/apple")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        XCTAssertEqual(request.timeoutInterval, 15)
        XCTAssertEqual(request.cachePolicy, .reloadIgnoringLocalCacheData)
        let object = try JSONSerialization.jsonObject(with: try XCTUnwrap(request.httpBody))
        XCTAssertEqual(object as? [String: String], ["identityToken": "id-token", "nonce": "raw-nonce", "code": "auth-code"])
    }

    func testT5_SignInInvalidAnswerIsInvalidResponse() async {
        let bodies = [#"{"sessionToken":""}"#, #"{"other":"x"}"#, #"{"sessionToken":42}"#, #"["abc123"]"#, #"{"sessionToken":"#, ""]
        for body in bodies {
            let thrown = await error(.signIn, .answer(200, Data(body.utf8)))
            XCTAssertEqual(thrown as? ServiceError, .invalidResponse, body)
        }
    }

    // MARK: T6 – logout, deleteAccount

    func testT6_BearerRoutesWire() async throws {
        for (route, path) in [(Route.logout, "/auth/logout"), (Route.delete, "/auth/delete")] {
            let transport = FakeTransport([.answer(204, Data())])
            try await call(route, ServiceClient(baseURL: Self.base, transport: transport))
            let requests = await transport.requests
            XCTAssertEqual(requests.count, 1, "\(route)")
            let request = try XCTUnwrap(requests.first)
            XCTAssertEqual(request.httpMethod, "POST", "\(route)")
            XCTAssertEqual(request.url?.path(), path, "\(route)")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer \(Self.token)", "\(route)")
            XCTAssertNil(request.httpBody, "\(route)")
        }
    }

    func testT6_BearerRoutesSucceedOnlyOn204() async {
        for route in [Route.logout, .delete] {
            let ok = await error(route, .answer(204, Data()))
            XCTAssertNil(ok, "\(route) 204")
            for status in [200, 201, 202] {
                let thrown = await error(route, .answer(status, Data()))
                XCTAssertNotNil(thrown, "\(route) \(status) darf kein Erfolg sein")
            }
        }
    }

    // MARK: A5-T1, A5-T2 – Abschrift ablegen (Issue #292, Spec docs/specs/services/claude-abschrift-senden.md)

    func testA5T1_PutTranscriptWire() async throws {
        let body = Data(#"{"version":1,"items":[]}"#.utf8)
        let transport = FakeTransport([.answer(204, Data())])
        let client = ServiceClient(baseURL: Self.base, transport: transport)
        try await client.putTranscript(body, sessionToken: Self.token)
        let requests = await transport.requests
        XCTAssertEqual(requests.count, 1)
        let request = try XCTUnwrap(requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path(), "/app/transcript")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer \(Self.token)")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertEqual(request.httpBody, body)
        XCTAssertEqual(request.timeoutInterval, 15)
    }

    func testA5T2_PutTranscriptStatusMapping() async {
        let cases: [(FakeTransport.Reply, ServiceError)] = [
            (.answer(200, Data()), .rejected(200)), (.answer(302, Data()), .rejected(302)),
            (.answer(401, Data()), .unauthorized), (.answer(400, Data()), .rejected(400)),
            (.answer(413, Data()), .rejected(413)), (.answer(415, Data()), .rejected(415)),
            (.answer(500, Data()), .serverError(500)), (.answer(503, Data()), .serverError(503)),
            (.answer(409, Data()), .refused), (.answer(429, Data()), .tooManyRequests),
            (.fail(URLError(.timedOut)), .unavailable),
        ]
        for (reply, expected) in cases {
            let client = ServiceClient(baseURL: Self.base, transport: FakeTransport([reply]))
            do {
                try await client.putTranscript(Data("SECRET-BODY".utf8), sessionToken: Self.token)
                XCTFail("\(expected): kein Fehler")
            } catch {
                XCTAssertEqual(error as? ServiceError, expected)
                let text = String(describing: error)
                XCTAssertFalse(text.contains(Self.token) || text.contains("SECRET-BODY"), text)
            }
        }
    }

    // MARK: A6-T2 bis A6-T5 – Aufträge abholen und Ergebnis melden (Issue #293, Spec docs/specs/services/claude-auftraege-abholen.md)

    static let device = UUID(uuidString: "DE71CE00-0000-4000-8000-000000000001")!

    private func assertDevice(_ request: URLRequest, line: UInt = #line) {
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "X-Device")?.uppercased(), Self.device.uuidString.uppercased(), line: line
        )
    }

    private func assertCarriesNothingSecret(_ error: any Error, line: UInt = #line) {
        let text = String(describing: error).uppercased()
        XCTAssertFalse(text.contains(Self.token), text, line: line)
        XCTAssertFalse(text.contains(Self.device.uuidString.uppercased()), text, line: line)
        XCTAssertFalse(text.contains("SECRET-BODY"), text, line: line)
        XCTAssertFalse(text.contains("EXAMPLE.TEST"), text, line: line)
    }

    func testA6T2_ClaimOrderWire() async throws {
        let order = Data(#"{"id":"0D0E0000-0000-4000-8000-000000000001","kind":"add_items","lines":[],"version":1}"#.utf8)
        let transport = FakeTransport([.answer(200, order), .answer(204, Data()), .answer(200, Data())])
        let client = ServiceClient(baseURL: Self.base, transport: transport)

        let claimed = try await client.claimOrder(sessionToken: Self.token, device: Self.device)
        XCTAssertEqual(claimed, order, "200 liefert den Körper unverändert")
        let nothing = try await client.claimOrder(sessionToken: Self.token, device: Self.device)
        XCTAssertNil(nothing, "204 heißt: kein Auftrag")
        let empty = try await client.claimOrder(sessionToken: Self.token, device: Self.device)
        XCTAssertNil(empty, "ein leerer Körper heißt: kein Auftrag")

        let requests = await transport.requests
        XCTAssertEqual(requests.count, 3)
        for request in requests {
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.url?.path(), "/app/orders/claim")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer \(Self.token)")
            assertDevice(request)
            XCTAssertNil(request.httpBody)
            XCTAssertEqual(request.timeoutInterval, 15)
        }
    }

    func testA6T3_ClaimOrderStatusMapping() async {
        let secret = Data("SECRET-BODY".utf8)
        let cases: [(FakeTransport.Reply, ServiceError)] = [
            (.answer(401, secret), .unauthorized), (.answer(409, secret), .refused),
            (.answer(429, secret), .tooManyRequests), (.answer(400, secret), .rejected(400)),
            (.answer(500, secret), .serverError(500)), (.answer(503, secret), .serverError(503)),
            (.fail(URLError(.timedOut)), .unavailable), (.fail(URLError(.notConnectedToInternet)), .unavailable),
        ]
        for (reply, expected) in cases {
            let client = ServiceClient(baseURL: Self.base, transport: FakeTransport([reply]))
            do {
                _ = try await client.claimOrder(sessionToken: Self.token, device: Self.device)
                XCTFail("\(expected): kein Fehler")
            } catch {
                XCTAssertEqual(error as? ServiceError, expected)
                assertCarriesNothingSecret(error)
            }
        }
    }

    func testA6T4_PutResultWire() async throws {
        let body = Data(#"{"orderID":"0D0E0000-0000-4000-8000-000000000001","outcome":"done"}"#.utf8)
        let transport = FakeTransport([.answer(204, Data())])
        let client = ServiceClient(baseURL: Self.base, transport: transport)
        try await client.putResult(body, sessionToken: Self.token, device: Self.device)
        let requests = await transport.requests
        XCTAssertEqual(requests.count, 1)
        let request = try XCTUnwrap(requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path(), "/app/orders/result")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer \(Self.token)")
        assertDevice(request)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertEqual(request.httpBody, body)
        XCTAssertEqual(request.timeoutInterval, 15)
    }

    func testA6T5_PutResultStatusMapping() async {
        let cases: [(FakeTransport.Reply, ServiceError)] = [
            (.answer(409, Data()), .refused), (.answer(401, Data()), .unauthorized),
            (.answer(429, Data()), .tooManyRequests), (.answer(400, Data()), .rejected(400)),
            (.answer(413, Data()), .rejected(413)), (.answer(415, Data()), .rejected(415)),
            (.answer(500, Data()), .serverError(500)), (.fail(URLError(.timedOut)), .unavailable),
            (.answer(200, Data()), .rejected(200)), (.answer(302, Data()), .rejected(302)),
        ]
        for (reply, expected) in cases {
            let client = ServiceClient(baseURL: Self.base, transport: FakeTransport([reply]))
            do {
                try await client.putResult(Data("SECRET-BODY".utf8), sessionToken: Self.token, device: Self.device)
                XCTFail("\(expected): kein Fehler")
            } catch {
                XCTAssertEqual(error as? ServiceError, expected)
                assertCarriesNothingSecret(error)
            }
        }
    }

    // MARK: A8-T7 – Gerät melden (Issue #295, Spec docs/specs/services/claude-geraet-weckruf.md)

    func testA8T7_PutDeviceWire() async throws {
        for (environment, raw) in [(PushEnvironment.sandbox, "sandbox"), (.production, "production")] {
            for (base, path) in [(Self.base, "/app/device"), (URL(string: "https://example.test/api")!, "/api/app/device")] {
                let transport = FakeTransport([.answer(204, Data())])
                let client = ServiceClient(baseURL: base, transport: transport)
                try await client.putDevice(token: "ab", environment: environment, sessionToken: Self.token, device: Self.device)
                let requests = await transport.requests
                XCTAssertEqual(requests.count, 1, "\(raw) \(base)")
                let request = try XCTUnwrap(requests.first)
                XCTAssertEqual(request.httpMethod, "POST")
                XCTAssertEqual(request.url?.path(), path)
                XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer \(Self.token)")
                assertDevice(request)
                XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
                XCTAssertEqual(request.timeoutInterval, 15)
                XCTAssertEqual(request.cachePolicy, .reloadIgnoringLocalCacheData)
                let body = try XCTUnwrap(request.httpBody)
                XCTAssertEqual(
                    String(decoding: body, as: UTF8.self), #"{"environment":"\#(raw)","token":"ab"}"#,
                    "Körper mit sortierten Schlüsseln"
                )
            }
        }
    }

    func testA8T7_PutDeviceSucceedsOnlyOn204AndMapsStatus() async {
        let secret = Data("SECRET-BODY".utf8)
        let cases: [(FakeTransport.Reply, ServiceError)] = [
            (.answer(200, secret), .rejected(200)), (.answer(201, secret), .rejected(201)),
            (.answer(302, secret), .rejected(302)), (.answer(401, secret), .unauthorized),
            (.answer(409, secret), .refused), (.answer(429, secret), .tooManyRequests),
            (.answer(400, secret), .rejected(400)), (.answer(413, secret), .rejected(413)),
            (.answer(500, secret), .serverError(500)), (.answer(503, secret), .serverError(503)),
            (.fail(URLError(.timedOut)), .unavailable), (.fail(URLError(.notConnectedToInternet)), .unavailable),
        ]
        for (reply, expected) in cases {
            let client = ServiceClient(baseURL: Self.base, transport: FakeTransport([reply]))
            do {
                try await client.putDevice(token: "SECRET-DEVICE-TOKEN", environment: .production,
                                           sessionToken: Self.token, device: Self.device)
                XCTFail("\(expected): kein Fehler")
            } catch {
                XCTAssertEqual(error as? ServiceError, expected)
                assertCarriesNothingSecret(error)
                XCTAssertFalse(String(reflecting: error).uppercased().contains("SECRET-DEVICE-TOKEN"))
            }
        }

        let cancelled = ServiceClient(baseURL: Self.base, transport: FakeTransport([.fail(URLError(.cancelled))]))
        do {
            try await cancelled.putDevice(token: "ab", environment: .sandbox, sessionToken: Self.token, device: Self.device)
            XCTFail("ein Abbruch galt als Erfolg")
        } catch {
            XCTAssertTrue(error is CancellationError, "Abbruch wurde \(error)")
        }
    }

    func testA8T7_LogoutCarriesXDeviceOnlyWhenGiven() async throws {
        let transport = FakeTransport([.answer(204, Data()), .answer(204, Data())])
        let client = ServiceClient(baseURL: Self.base, transport: transport)
        try await client.logout(sessionToken: Self.token, device: Self.device)
        try await client.logout(sessionToken: Self.token)
        let requests = await transport.requests
        XCTAssertEqual(requests.count, 2)
        let with = try XCTUnwrap(requests.first), without = try XCTUnwrap(requests.last)
        for request in [with, without] {
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.url?.path(), "/auth/logout")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer \(Self.token)")
            XCTAssertNil(request.httpBody)
        }
        assertDevice(with)
        XCTAssertNil(without.value(forHTTPHeaderField: "X-Device"), "ohne Kennung darf kein X-Device hinausgehen")
    }

    // MARK: Erzeugen und Fehlertext

    func testCreatingSendsNothing() async {
        let transport = FakeTransport()
        _ = ServiceClient(baseURL: Self.base, transport: transport)
        let requests = await transport.requests
        XCTAssertTrue(requests.isEmpty)
    }

    func testErrorsCarryNoTokenBodyOrURL() async {
        let secretBody = Data(#"{"detail":"SECRET-BODY"}"#.utf8)
        for route in Route.allCases {
            for status in [400, 401, 409, 429, 500, 503] {
                guard let thrown = await error(route, .answer(status, secretBody)) else {
                    XCTFail("\(route) \(status) ohne Fehler"); continue
                }
                let text = String(describing: thrown)
                XCTAssertFalse(text.contains(Self.token), text)
                XCTAssertFalse(text.contains("SECRET-BODY"), text)
                XCTAssertFalse(text.contains("example.test"), text)
            }
        }
    }
}
