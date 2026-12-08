// Testmuster aus henemm/loose-ends (Stand df675ef, LooseEndsTests/AccountStateTests.swift), angepasst für Restock (Issue #289): XCTest statt Swift Testing, 5xx bei der Anmeldung → retryLater, ohne withSession.
import XCTest
@testable import Restock

/// Fake-Dienst: zeichnet jeden Request auf und beantwortet ihn mit der nächsten vorbereiteten Antwort. `onFirst` läuft
/// einmal vor der ersten Antwort, damit ein Test den Zustand ansehen oder erneut aufrufen kann, während der Request läuft.
actor AccountWire: HTTPTransport {
    enum Reply: Equatable, Sendable { case status(Int), token(String), offline, invalid, cancel, unknown }
    /// Ein Fehler, den weder Client noch Kontozustand kennen (A5-T15).
    struct Unknown: Error {}
    private(set) var requests: [URLRequest] = []
    private var replies: [Reply]
    private var hook: (@MainActor @Sendable () async -> Void)?

    init(_ replies: [Reply]) { self.replies = replies }

    func onFirst(_ hook: @escaping @MainActor @Sendable () async -> Void) { self.hook = hook }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        if let hook { self.hook = nil; await hook() }
        guard !replies.isEmpty else { throw ServiceError.rejected(599) }
        switch replies.removeFirst() {
        case .offline: throw URLError(.notConnectedToInternet)
        case .invalid: throw ServiceError.invalidResponse
        case .cancel: throw CancellationError()
        case .unknown: throw Unknown()
        case .token(let token): return (Data(#"{"sessionToken":"\#(token)"}"#.utf8), Self.response(request, 200))
        case .status(let status): return (Data(), Self.response(request, status))
        }
    }

    private static func response(_ request: URLRequest, _ status: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
    }
}

/// Issue #289 (Epic #279, A2): der Kontozustand über `ServiceClient` und Sitzungsablage, jede Zeile der Übergangstabelle
/// aus `docs/specs/services/claude-kontozustand.md`.
@MainActor final class AccountStateTests: XCTestCase {
    typealias Reply = AccountWire.Reply
    typealias Status = AccountState.Status

    private static let base = URL(string: "https://example.test")!

    private func make(_ replies: [Reply], token: String? = nil) -> (AccountState, InMemorySessionStore, AccountWire) {
        let wire = AccountWire(replies), store = InMemorySessionStore(token: token)
        return (AccountState(client: ServiceClient(baseURL: Self.base, transport: wire), store: store), store, wire)
    }

    private func signIn(_ state: AccountState) async throws {
        _ = try state.beginSignIn()
        await state.completeSignIn(identityToken: "id", code: "c")
    }

    private func body(_ request: URLRequest) throws -> [String: String] {
        let data = try XCTUnwrap(request.httpBody)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: String])
    }

    private func assertNotPossible(_ state: AccountState, _ label: String = "", line: UInt = #line) {
        XCTAssertThrowsError(try state.beginSignIn(), label, line: line) {
            XCTAssertEqual($0 as? AccountError, .notPossibleNow, label, line: line)
        }
    }

    /// Ein Zustand in `signedOut`, `notAllowed` oder `retryLater`; die Anmeldung dafür verbraucht die erste Antwort.
    private func stateIn(_ start: Status, then replies: [Reply] = []) async throws
        -> (AccountState, InMemorySessionStore, AccountWire, sent: Int) {
        let first: [Reply]
        switch start {
        case .notAllowed: first = [.status(401)]
        case .retryLater: first = [.status(503)]
        default: first = []
        }
        let (state, store, wire) = make(first + replies)
        if !first.isEmpty { try await signIn(state) }
        XCTAssertEqual(state.status, start)
        return (state, store, wire, first.count)
    }

    // MARK: T3 – Start liest die Ablage einmal und sendet nichts

    func testT3_InitReadsStoreOnceAndSendsNothing() async {
        let (withToken, _, wire) = make([], token: "T1")
        let empty = AccountState(client: ServiceClient(baseURL: Self.base, transport: wire), store: InMemorySessionStore())
        let unreadableStore = InMemorySessionStore(token: "T1")
        unreadableStore.failNext(load: true)
        let unreadable = AccountState(client: ServiceClient(baseURL: Self.base, transport: wire), store: unreadableStore)
        XCTAssertEqual(withToken.status, .signedIn)
        XCTAssertNil(withToken.lastProblem)
        XCTAssertEqual(empty.status, .signedOut)
        XCTAssertEqual(unreadable.status, .signedOut)
        let sent = await wire.requests.count
        XCTAssertEqual(sent, 0)
    }

    // MARK: T4 – beginSignIn nur aus erlaubten Zuständen

    func testT4_BeginSignInFromAllowedStatesGivesHashAndSigningIn() async throws {
        for start in [Status.signedOut, .notAllowed, .retryLater] {
            let (state, _, _, _) = try await stateIn(start)
            let hashed = try state.beginSignIn()
            XCTAssertEqual(hashed.count, 64, "\(start)")
            XCTAssertTrue(hashed.allSatisfy { "0123456789abcdef".contains($0) }, "\(start)")
            XCTAssertEqual(state.status, .signingIn, "\(start)")
            XCTAssertNil(state.lastProblem, "\(start)")
        }
    }

    func testT4_BeginSignInThrowsFromSignedInSigningInAndDeleting() async throws {
        let (signedIn, _, _) = make([], token: "T1")
        assertNotPossible(signedIn, "signedIn")
        XCTAssertEqual(signedIn.status, .signedIn)

        let (signing, _, signingWire) = make([])
        _ = try signing.beginSignIn()
        assertNotPossible(signing, "signingIn")
        XCTAssertEqual(signing.status, .signingIn)
        let signingSent = await signingWire.requests.count
        XCTAssertEqual(signingSent, 0)

        let (deleting, _, deleteWire) = make([.status(204)], token: "T1")
        await deleteWire.onFirst {
            XCTAssertEqual(deleting.status, .deleting)
            self.assertNotPossible(deleting, "deleting")
            XCTAssertEqual(deleting.status, .deleting)
        }
        await deleting.deleteAccount()
        XCTAssertEqual(deleting.status, .signedOut)
    }

    // MARK: T5 – Request trägt die rohe Nonce zum Hash

    func testT5_CompleteSignInSendsRawNonceMatchingTheHash() async throws {
        let (state, _, wire) = make([.token("T1")])
        let hashed = try state.beginSignIn()
        await state.completeSignIn(identityToken: "id-token", code: "auth-code")
        let requests = await wire.requests
        XCTAssertEqual(requests.count, 1)
        let request = try XCTUnwrap(requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path(), "/auth/apple")
        let fields = try body(request)
        XCTAssertEqual(Set(fields.keys), ["identityToken", "nonce", "code"])
        XCTAssertEqual(fields["identityToken"], "id-token")
        XCTAssertEqual(fields["code"], "auth-code")
        let nonce = try XCTUnwrap(fields["nonce"])
        XCTAssertEqual(nonce.count, 43)
        XCTAssertEqual(Nonce(raw: nonce).hashed, hashed)
        let (other, _, _) = make([])
        XCTAssertNotEqual(try other.beginSignIn(), hashed)
    }

    // MARK: T6 – Erfolg speichert; scheitert die Ablage, bleibt nichts

    func testT6_SignInStoresTokenAndIsSignedIn() async throws {
        let (state, store, _) = make([.token("T1")])
        try await signIn(state)
        XCTAssertEqual(store.token, "T1")
        XCTAssertEqual(state.status, .signedIn)
        XCTAssertNil(state.lastProblem)
    }

    func testT6_SaveFailureEndsSignedOutWithEmptyStore() async throws {
        let (state, store, _) = make([.token("T1")])
        store.failNext(save: true)
        try await signIn(state)
        XCTAssertEqual(state.status, .signedOut)
        XCTAssertNil(store.token)
    }

    // MARK: T7 – Fehlerabbildung der Anmeldung

    func testT7_SignInFailureMapping() async throws {
        let cases: [(Reply, Status)] = [
            (.status(401), .notAllowed), (.status(503), .retryLater), (.status(500), .retryLater), (.offline, .retryLater),
            (.status(400), .signedOut), (.status(429), .signedOut), (.status(409), .signedOut), (.invalid, .signedOut),
            (.token(""), .signedOut), (.cancel, .signedOut),
        ]
        for (reply, expected) in cases {
            let (state, store, wire) = make([reply])
            try await signIn(state)
            XCTAssertEqual(state.status, expected, "\(reply)")
            XCTAssertNil(store.token, "\(reply)")
            XCTAssertNil(state.lastProblem, "\(reply)")
            let sent = await wire.requests.count
            XCTAssertEqual(sent, 1, "\(reply)")
        }
    }

    // MARK: T8 – ohne offene Nonce wird nichts gesendet; eine Nonce dient einem Request

    func testT8_CompleteSignInWithoutOpenNonceSendsNothing() async throws {
        for token in [nil, "T1"] as [String?] {
            let (state, _, wire) = make([.token("T2")], token: token)
            let before = state.status
            await state.completeSignIn(identityToken: "id", code: "c")
            XCTAssertEqual(state.status, before)
            let sent = await wire.requests.count
            XCTAssertEqual(sent, 0)
        }
        for reply in [Reply.token("T1"), .status(401), .cancel] {
            let (state, _, wire) = make([reply, .token("T2")])
            try await signIn(state)
            let after = state.status
            await state.completeSignIn(identityToken: "id", code: "c")
            XCTAssertEqual(state.status, after, "\(reply)")
            let sent = await wire.requests.count
            XCTAssertEqual(sent, 1, "\(reply)")
        }
    }

    // MARK: T9 – cancelSignIn

    func testT9_CancelSignInDropsOpenNonceOnly() async throws {
        let (state, _, wire) = make([.token("T1")])
        _ = try state.beginSignIn()
        state.cancelSignIn()
        XCTAssertEqual(state.status, .signedOut)
        await state.completeSignIn(identityToken: "id", code: "c")
        XCTAssertEqual(state.status, .signedOut)
        let sent = await wire.requests.count
        XCTAssertEqual(sent, 0)

        let (signedIn, _, _) = make([], token: "T1")
        signedIn.cancelSignIn()
        XCTAssertEqual(signedIn.status, .signedIn)

        let (running, store, runningWire) = make([.token("T2")])
        await runningWire.onFirst {
            running.cancelSignIn()
            XCTAssertEqual(running.status, .signingIn)
        }
        try await signIn(running)
        XCTAssertEqual(running.status, .signedIn)
        XCTAssertEqual(store.token, "T2")
    }

    // MARK: T10 – Abmelden: erst hier, dann beim Dienst

    func testT10_SignOutClearsLocallyFirstWhateverTheServiceAnswers() async throws {
        for reply in [Reply.status(204), .status(401), .status(503), .status(429), .offline, .cancel] {
            let (state, store, wire) = make([reply], token: "T1")
            await wire.onFirst {
                XCTAssertNil(store.token, "\(reply)")
                XCTAssertEqual(state.status, .signedOut, "\(reply)")
            }
            await state.signOut()
            let requests = await wire.requests
            XCTAssertEqual(requests.count, 1, "\(reply)")
            XCTAssertEqual(requests.first?.httpMethod, "POST", "\(reply)")
            XCTAssertEqual(requests.first?.url?.path(), "/auth/logout", "\(reply)")
            XCTAssertEqual(requests.first?.value(forHTTPHeaderField: "Authorization"), "Bearer T1", "\(reply)")
            XCTAssertEqual(state.status, .signedOut, "\(reply)")
            XCTAssertNil(state.lastProblem, "\(reply)")
            XCTAssertNil(store.token, "\(reply)")
        }
    }

    func testT10_SignOutFromOtherStatesWithLeftoverTokenSendsOneLogout() async throws {
        for start in [Status.signedOut, .notAllowed, .retryLater] {
            let (state, store, wire, sentBefore) = try await stateIn(start, then: [.status(204)])
            try store.save("T1")
            await state.signOut()
            let requests = await wire.requests
            XCTAssertEqual(requests.count, sentBefore + 1, "\(start)")
            XCTAssertEqual(requests.last?.url?.path(), "/auth/logout", "\(start)")
            XCTAssertEqual(requests.last?.value(forHTTPHeaderField: "Authorization"), "Bearer T1", "\(start)")
            XCTAssertEqual(state.status, .signedOut, "\(start)")
            XCTAssertNil(state.lastProblem, "\(start)")
            XCTAssertNil(store.token, "\(start)")
        }
    }

    func testT10_SignOutWithoutReadableTokenSendsNothing() async throws {
        for start in [Status.signedOut, .notAllowed, .retryLater] {
            let (state, _, wire, sentBefore) = try await stateIn(start, then: [.status(204)])
            await state.signOut()
            XCTAssertEqual(state.status, .signedOut, "\(start)")
            let sent = await wire.requests.count
            XCTAssertEqual(sent, sentBefore, "\(start)")
        }
        for unreadable in [true, false] {
            let (state, store, wire) = make([.status(204)], token: "T1")
            if unreadable { store.failNext(load: true) } else { try store.clear() }
            await state.signOut()
            XCTAssertEqual(state.status, .signedOut)
            let sent = await wire.requests.count
            XCTAssertEqual(sent, 0)
        }
    }

    func testT10_SignOutWhenClearFailsStillSignsOutAndSendsOneLogout() async throws {
        let (state, store, wire) = make([.status(204)], token: "T1")
        store.failNext(clear: true)
        await state.signOut()
        let requests = await wire.requests
        XCTAssertEqual(state.status, .signedOut)
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(requests.first?.url?.path(), "/auth/logout")
    }

    // MARK: T11 – Konto löschen: Erfolg, nur aus signedIn

    func testT11_DeleteAccountSucceedsFromSignedIn() async throws {
        let (state, store, wire) = make([.status(204)], token: "T1")
        await state.deleteAccount()
        let requests = await wire.requests
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(requests.first?.httpMethod, "POST")
        XCTAssertEqual(requests.first?.url?.path(), "/auth/delete")
        XCTAssertEqual(requests.first?.value(forHTTPHeaderField: "Authorization"), "Bearer T1")
        XCTAssertNil(store.token)
        XCTAssertEqual(state.status, .signedOut)
        XCTAssertNil(state.lastProblem)
    }

    func testT11_DeleteAccountFromOtherStatesChangesNothing() async throws {
        for start in [Status.signedOut, .notAllowed, .retryLater] {
            let (state, _, wire, sentBefore) = try await stateIn(start, then: [.status(204)])
            await state.deleteAccount()
            XCTAssertEqual(state.status, start, "\(start)")
            let sent = await wire.requests.count
            XCTAssertEqual(sent, sentBefore, "\(start)")
        }
        let (signing, _, signingWire) = make([.status(204)])
        _ = try signing.beginSignIn()
        await signing.deleteAccount()
        XCTAssertEqual(signing.status, .signingIn)
        let sent = await signingWire.requests.count
        XCTAssertEqual(sent, 0)
    }

    func testT11_DeleteAccountWithoutReadableTokenEndsSignedOutWithoutRequest() async throws {
        for unreadable in [true, false] {
            let (state, store, wire) = make([.status(204)], token: "T1")
            if unreadable { store.failNext(load: true) } else { try store.clear() }
            await state.deleteAccount()
            XCTAssertEqual(state.status, .signedOut)
            let sent = await wire.requests.count
            XCTAssertEqual(sent, 0)
        }
    }

    func testT11_DeleteAccountWhenClearFailsStillEndsSignedOut() async throws {
        for reply in [Reply.status(204), .status(401)] {
            let (state, store, wire) = make([reply], token: "T1")
            store.failNext(clear: true)
            await state.deleteAccount()
            XCTAssertEqual(state.status, .signedOut, "\(reply)")
            XCTAssertNil(state.lastProblem, "\(reply)")
            let sent = await wire.requests.count
            XCTAssertEqual(sent, 1, "\(reply)")
        }
    }

    // MARK: T12 – Fehlerabbildung beim Löschen

    func testT12_DeleteFailureMapping() async throws {
        let retry: AccountState.Problem? = .retryLater
        let cases: [(Reply, Status, String?, AccountState.Problem?)] = [
            (.status(401), .signedOut, nil, nil),
            (.status(503), .signedIn, "T1", retry), (.status(500), .signedIn, "T1", retry),
            (.status(429), .signedIn, "T1", retry), (.status(409), .signedIn, "T1", retry),
            (.status(400), .signedIn, "T1", retry), (.offline, .signedIn, "T1", retry),
            (.invalid, .signedIn, "T1", retry), (.cancel, .signedIn, "T1", nil),
        ]
        for (reply, status, token, problem) in cases {
            let (state, store, wire) = make([reply, .status(204)], token: "T1")
            await state.deleteAccount()
            XCTAssertEqual(state.status, status, "\(reply)")
            XCTAssertEqual(store.token, token, "\(reply)")
            XCTAssertEqual(state.lastProblem, problem, "\(reply)")
            guard status == .signedIn else { continue }
            await state.deleteAccount()
            XCTAssertEqual(state.status, .signedOut, "\(reply)")
            XCTAssertNil(state.lastProblem, "\(reply)")
            XCTAssertNil(store.token, "\(reply)")
            let sent = await wire.requests.count
            XCTAssertEqual(sent, 2, "\(reply)")
        }
    }

    // MARK: T13 – eine veraltete 401 löscht keine neuere Sitzung

    func testT13_StaleUnauthorizedKeepsNewerSession() async {
        let (state, store, wire) = make([.status(401)], token: "T1")
        await wire.onFirst {
            do { try store.save("T2") } catch { XCTFail("\(error)") }
        }
        await state.deleteAccount()
        XCTAssertEqual(store.token, "T2")
        XCTAssertEqual(state.status, .signedIn)
        XCTAssertNil(state.lastProblem)
    }

    // MARK: T14 – Doppelaufrufe während eines laufenden Requests

    func testT14_CallsDuringRunningSignInAreIgnored() async throws {
        let (state, store, wire) = make([.token("T1"), .token("T2"), .status(204)])
        await wire.onFirst {
            XCTAssertEqual(state.status, .signingIn)
            await state.completeSignIn(identityToken: "id", code: "c")
            await state.signOut()
            await state.deleteAccount()
            self.assertNotPossible(state, "während der Anmeldung")
            XCTAssertEqual(state.status, .signingIn)
        }
        try await signIn(state)
        let sent = await wire.requests.count
        XCTAssertEqual(sent, 1)
        XCTAssertEqual(state.status, .signedIn)
        XCTAssertEqual(store.token, "T1")
    }

    func testT14_CallsDuringRunningDeleteAreIgnored() async throws {
        let (state, store, wire) = make([.status(204), .status(204), .token("T2")], token: "T1")
        await wire.onFirst {
            XCTAssertEqual(state.status, .deleting)
            await state.deleteAccount()
            await state.signOut()
            self.assertNotPossible(state, "während des Löschens")
            await state.completeSignIn(identityToken: "id", code: "c")
            XCTAssertEqual(state.status, .deleting)
        }
        await state.deleteAccount()
        let sent = await wire.requests.count
        XCTAssertEqual(sent, 1)
        XCTAssertEqual(state.status, .signedOut)
        XCTAssertNil(store.token)
    }

    // MARK: A5-T3 bis A5-T6 – withSession (Issue #292, Spec docs/specs/services/claude-abschrift-senden.md)

    /// Was der Körper von `withSession` gesehen hat; auf dem Hauptakteur, damit auch ein Haken des Fake-Dienstes es liest.
    @MainActor final class Seen {
        var bodyCalls = 0
        var released = false
        var deletion: Task<Void, Never>?
    }

    /// Ruft `withSession` mit einem Körper auf, der nur zählt, und liefert Ergebnis oder Fehler.
    private func counted(_ state: AccountState, _ seen: Seen) async -> Result<String?, any Error> {
        do {
            return .success(try await state.withSession { _, token in
                seen.bodyCalls += 1
                return token
            })
        } catch {
            return .failure(error)
        }
    }

    func testA5T3_WithSessionHandsClientAndTokenToTheBodyOnce() async throws {
        let (state, store, wire) = make([], token: "T1")
        let seen = Seen()
        let result = try await state.withSession { client, token -> String in
            seen.bodyCalls += 1
            return "\(client.baseURL.absoluteString)|\(token)"
        }
        XCTAssertEqual(result, "https://example.test|T1")
        XCTAssertEqual(seen.bodyCalls, 1)
        XCTAssertEqual(state.status, .signedIn)
        XCTAssertEqual(store.token, "T1")
        let sent = await wire.requests.count
        XCTAssertEqual(sent, 0)
    }

    func testA5T4a_WithSessionWithoutSignedInGivesNilAndNeverCallsTheBody() async throws {
        for start in [Status.signedOut, .notAllowed, .retryLater] {
            let (state, _, wire, sentBefore) = try await stateIn(start)
            let seen = Seen()
            let result = await counted(state, seen)
            XCTAssertNil(try result.get(), "\(start)")
            XCTAssertEqual(seen.bodyCalls, 0, "\(start)")
            XCTAssertEqual(state.status, start, "\(start)")
            let sent = await wire.requests.count
            XCTAssertEqual(sent, sentBefore, "\(start)")
        }

        let (signing, _, signingWire) = make([])
        _ = try signing.beginSignIn()
        let signingSeen = Seen()
        let signingResult = await counted(signing, signingSeen)
        XCTAssertNil(try signingResult.get())
        XCTAssertEqual(signingSeen.bodyCalls, 0)
        XCTAssertEqual(signing.status, .signingIn)
        let signingSent = await signingWire.requests.count
        XCTAssertEqual(signingSent, 0)

        let (deleting, _, deleteWire) = make([.status(204)], token: "T1")
        let deletingSeen = Seen()
        await deleteWire.onFirst {
            XCTAssertEqual(deleting.status, .deleting)
            let result = await self.counted(deleting, deletingSeen)
            XCTAssertNil(try? result.get())
            if case .failure(let error) = result { XCTFail("deleting: \(error)") }
            XCTAssertEqual(deleting.status, .deleting)
        }
        await deleting.deleteAccount()
        XCTAssertEqual(deletingSeen.bodyCalls, 0)
        let deleteSent = await deleteWire.requests.count
        XCTAssertEqual(deleteSent, 1)
    }

    func testA5T4b_WithSessionWithTrulyMissingTokenEndsSignedOut() async throws {
        let (state, store, wire) = make([], token: "T1")
        try store.clear()
        let seen = Seen()
        let result = await counted(state, seen)
        XCTAssertNil(try result.get())
        XCTAssertEqual(seen.bodyCalls, 0)
        XCTAssertEqual(state.status, .signedOut)
        let sent = await wire.requests.count
        XCTAssertEqual(sent, 0)
    }

    /// Ein Lesefehler der Ablage (z. B. -34018) heißt nie „abgemeldet“.
    func testA5T4c_WithSessionOnUnreadableStoreThrowsAndStaysSignedIn() async throws {
        let (state, store, wire) = make([], token: "T1")
        store.failNext(load: true)
        let seen = Seen()
        let result = await counted(state, seen)
        guard case .failure(let error) = result else { return XCTFail("kein Fehler: \(result)") }
        XCTAssertEqual(error as? AccountError, .sessionUnreadable)
        XCTAssertEqual(seen.bodyCalls, 0)
        XCTAssertEqual(state.status, .signedIn)
        XCTAssertEqual(store.token, "T1")
        XCTAssertEqual(try store.load(), "T1")
        let sent = await wire.requests.count
        XCTAssertEqual(sent, 0)
    }

    func testA5T5_UnauthorizedInTheBodyEndsTheSession() async throws {
        let (state, store, _) = make([], token: "T1")
        do {
            _ = try await state.withSession { _, _ -> Int in throw ServiceError.unauthorized }
            XCTFail("kein Fehler")
        } catch {
            XCTAssertEqual(error as? ServiceError, .unauthorized)
        }
        XCTAssertNil(store.token)
        XCTAssertEqual(state.status, .signedOut)
    }

    func testA5T5_UnauthorizedKeepsANewerSession() async throws {
        let (state, store, _) = make([], token: "T1")
        do {
            _ = try await state.withSession { _, _ -> Int in
                try store.save("T2")
                throw ServiceError.unauthorized
            }
            XCTFail("kein Fehler")
        } catch {
            XCTAssertEqual(error as? ServiceError, .unauthorized)
        }
        XCTAssertEqual(store.token, "T2")
        XCTAssertEqual(state.status, .signedIn)
    }

    func testA5T5_UnauthorizedNeverOverwritesSigningIn() async throws {
        let (state, _, _) = make([.status(204)], token: "T1")
        do {
            _ = try await state.withSession { _, _ -> Int in
                await state.signOut()
                _ = try state.beginSignIn()
                throw ServiceError.unauthorized
            }
            XCTFail("kein Fehler")
        } catch {
            XCTAssertEqual(error as? ServiceError, .unauthorized)
        }
        XCTAssertEqual(state.status, .signingIn)
    }

    func testA5T5_UnauthorizedNeverOverwritesDeleting() async throws {
        let (state, _, wire) = make([.status(204)], token: "T1")
        let seen = Seen()
        // Der Lösch-Request bleibt offen, bis withSession zurück ist.
        await wire.onFirst {
            for _ in 0..<600 where !seen.released { try? await Task.sleep(for: .milliseconds(5)) }
        }
        do {
            _ = try await state.withSession { _, _ -> Int in
                seen.deletion = Task { @MainActor in await state.deleteAccount() }
                for _ in 0..<600 where state.status != .deleting { try await Task.sleep(for: .milliseconds(5)) }
                XCTAssertEqual(state.status, .deleting)
                throw ServiceError.unauthorized
            }
            XCTFail("kein Fehler")
        } catch {
            XCTAssertEqual(error as? ServiceError, .unauthorized)
        }
        XCTAssertEqual(state.status, .deleting)
        seen.released = true
        await seen.deletion?.value
        XCTAssertEqual(state.status, .signedOut)
    }

    func testA5T6_OtherErrorsPassThroughAndKeepTheSession() async throws {
        let errors: [any Error] = [
            ServiceError.unavailable, ServiceError.serverError(503), ServiceError.rejected(400), CancellationError(),
        ]
        for thrown in errors {
            let (state, store, wire) = make([], token: "T1")
            do {
                _ = try await state.withSession { _, _ -> Int in throw thrown }
                XCTFail("\(thrown): kein Fehler")
            } catch let error as ServiceError {
                XCTAssertEqual(error, thrown as? ServiceError)
            } catch {
                XCTAssertTrue(error is CancellationError && thrown is CancellationError, "\(thrown) → \(error)")
            }
            XCTAssertEqual(state.status, .signedIn, "\(thrown)")
            XCTAssertEqual(store.token, "T1", "\(thrown)")
            let sent = await wire.requests.count
            XCTAssertEqual(sent, 0, "\(thrown)")
        }
    }

    // MARK: A8-T25, A8-T26 – Abmelden entfernt das Gerät (Issue #295, Spec docs/specs/services/claude-geraet-weckruf.md)

    /// Liest die Gerätekennung für `signOut` und hält fest, ob die Ablage beim Lesen schon leer war.
    final class DeviceReads: @unchecked Sendable {
        struct Unreadable: Error {}
        let id = UUID(uuidString: "DE71CE00-0000-4000-8000-000000000295")!
        var fail = false
        private(set) var reads = 0
        private(set) var storeEmptyAtRead: [Bool] = []
        weak var store: InMemorySessionStore?

        func read() throws -> UUID {
            reads += 1
            storeEmptyAtRead.append(store?.token == nil)
            if fail { throw Unreadable() }
            return id
        }
    }

    private func makeWithDevice(_ replies: [Reply], _ device: DeviceReads, token: String? = "T1")
        -> (AccountState, InMemorySessionStore, AccountWire) {
        let wire = AccountWire(replies), store = InMemorySessionStore(token: token)
        device.store = store
        let state = AccountState(
            client: ServiceClient(baseURL: Self.base, transport: wire), store: store, device: { try device.read() }
        )
        return (state, store, wire)
    }

    func testA8T25_SignOutSendsLogoutWithXDeviceAfterSigningOutLocally() async throws {
        let device = DeviceReads()
        let (state, store, wire) = makeWithDevice([.status(204)], device)
        XCTAssertEqual(state.status, .signedIn)
        XCTAssertEqual(device.reads, 0, "die Kennung wurde vor dem Abmelden gelesen")
        await wire.onFirst {
            XCTAssertNil(store.token, "die Ablage war beim Request noch nicht geleert")
            XCTAssertEqual(state.status, .signedOut, "der Zustand war beim Request noch nicht signedOut")
        }
        await state.signOut()
        let requests = await wire.requests
        XCTAssertEqual(requests.count, 1)
        let request = try XCTUnwrap(requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path(), "/auth/logout")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer T1")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Device")?.uppercased(), device.id.uuidString.uppercased())
        XCTAssertEqual(device.reads, 1)
        XCTAssertEqual(device.storeEmptyAtRead, [true], "die Kennung wurde vor dem lokalen Abmelden gelesen")
        XCTAssertEqual(state.status, .signedOut)
        XCTAssertNil(store.token)
    }

    func testA8T26_SignOutWithoutReadableDeviceSendsLogoutWithoutXDevice() async throws {
        let device = DeviceReads()
        device.fail = true
        let (state, store, wire) = makeWithDevice([.status(204)], device)
        await state.signOut()
        let requests = await wire.requests
        XCTAssertEqual(requests.count, 1)
        let request = try XCTUnwrap(requests.first)
        XCTAssertEqual(request.url?.path(), "/auth/logout")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer T1")
        XCTAssertNil(request.value(forHTTPHeaderField: "X-Device"), "X-Device ohne lesbare Kennung")
        XCTAssertEqual(device.reads, 1)
        XCTAssertEqual(state.status, .signedOut)
        XCTAssertNil(state.lastProblem)
        XCTAssertNil(store.token)
    }

    func testA8T26_ServiceErrorsOrOfflineNeverChangeTheLocalSignOut() async throws {
        for fail in [false, true] {
            for reply in [Reply.status(401), .status(503), .status(429), .status(400), .offline, .cancel, .unknown] {
                let device = DeviceReads()
                device.fail = fail
                let (state, store, wire) = makeWithDevice([reply], device)
                await state.signOut()
                let sent = await wire.requests.count
                XCTAssertEqual(sent, 1, "\(reply) fail=\(fail)")
                XCTAssertEqual(state.status, .signedOut, "\(reply) fail=\(fail)")
                XCTAssertNil(state.lastProblem, "\(reply) fail=\(fail)")
                XCTAssertNil(store.token, "\(reply) fail=\(fail)")
            }
        }
    }

    func testA8T26_SignOutWithoutStoredTokenReadsNoDeviceAndSendsNothing() async throws {
        let device = DeviceReads()
        let (state, _, wire) = makeWithDevice([.status(204)], device, token: nil)
        await state.signOut()
        let sent = await wire.requests.count
        XCTAssertEqual(sent, 0)
        XCTAssertEqual(state.status, .signedOut)
        XCTAssertEqual(device.reads, 0)
    }

    // MARK: T15 – Zustand und Fehler nennen nie Token, Nonce oder Hash

    func testT15_StateAndErrorsNeverNameSecrets() async throws {
        let marker = "SECRET-TOKEN"
        let (state, store, wire) = make([.token(marker), .status(503), .status(401)])
        var seen: [String] = []
        func look() { seen += [String(describing: state.status), String(describing: state.lastProblem)] }
        let hashed = try state.beginSignIn()
        await state.completeSignIn(identityToken: marker + "-id", code: marker + "-code")
        look()
        do { _ = try state.beginSignIn() } catch { seen.append(String(describing: error)) }
        await state.deleteAccount()
        look()
        await state.deleteAccount()
        look()
        let first = await wire.requests.first
        let nonce = try XCTUnwrap(try body(try XCTUnwrap(first))["nonce"])
        XCTAssertEqual(seen.count, 7)
        XCTAssertNil(store.token)
        for text in seen {
            XCTAssertFalse(text.contains(marker), text)
            XCTAssertFalse(text.contains(nonce), text)
            XCTAssertFalse(text.contains(hashed), text)
        }
    }
}
