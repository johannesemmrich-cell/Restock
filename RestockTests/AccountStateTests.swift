// Testmuster aus henemm/loose-ends (Stand df675ef, LooseEndsTests/AccountStateTests.swift), angepasst für Restock (Issue #289): XCTest statt Swift Testing, 5xx bei der Anmeldung → retryLater, ohne withSession.
import CryptoKit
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

    func testT10_SignOutWithoutStoredTokenSendsNothing() async throws {
        for start in [Status.signedOut, .notAllowed, .retryLater] {
            let (state, _, wire, sentBefore) = try await stateIn(start, then: [.status(204)])
            await state.signOut()
            XCTAssertEqual(state.status, .signedOut, "\(start)")
            let sent = await wire.requests.count
            XCTAssertEqual(sent, sentBefore, "\(start)")
        }
        // Wirklich kein Token; die nicht lesbare Ablage prüft F388-T1 (Issue #388).
        let (state, store, wire) = make([.status(204)], token: "T1")
        try store.clear()
        await state.signOut()
        XCTAssertEqual(state.status, .signedOut)
        let sent = await wire.requests.count
        XCTAssertEqual(sent, 0)
    }

    /// Ohne Speicher für offene Abmeldungen; mit ihm prüft es F388-T3. Seit #388 zeigt die App nie „abgemeldet“, was sie nicht ist.
    func testT10_SignOutWhenClearFailsStaysSignedInAndSendsNothing() async throws {
        let (state, store, wire) = make([.status(204)], token: "T1")
        store.failNext(clear: true)
        await state.signOut()
        let sent = await wire.requests.count
        XCTAssertEqual(state.status, .signedIn)
        XCTAssertEqual(state.lastProblem, .signOutFailed)
        XCTAssertEqual(sent, 0)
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

    /// Wirklich kein Token; die nicht lesbare Ablage prüft F388-T7 (Issue #388).
    func testT11_DeleteAccountWithoutStoredTokenEndsSignedOutWithoutRequest() async throws {
        let (state, store, wire) = make([.status(204)], token: "T1")
        try store.clear()
        await state.deleteAccount()
        XCTAssertEqual(state.status, .signedOut)
        let sent = await wire.requests.count
        XCTAssertEqual(sent, 0)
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

    // MARK: F388 – Abmelden und Löschen bei unlesbarer oder nicht leerbarer Ablage (Issue #388, Spec docs/specs/services/claude-abmelden-unlesbar.md)

    private static let syncDate = Date(timeIntervalSince1970: 1_796_000_000)

    private struct Rig388 {
        let state: AccountState, store: InMemorySessionStore, pending: InMemorySessionStore, wire: AccountWire
        var entries: [PendingLogout] { (try? PendingLogouts(store: pending).entries()) ?? [] }
    }

    /// Angemeldet mit `T1`, einem Abgleich und einem Speicher für offene Abmeldungen.
    private func rig388(_ replies: [Reply]) -> Rig388 {
        let wire = AccountWire(replies), store = InMemorySessionStore(token: "T1"), pending = InMemorySessionStore()
        let device = UUID()
        let state = AccountState(client: ServiceClient(baseURL: Self.base, transport: wire), store: store,
                                 device: { device }, pending: pending)
        XCTAssertEqual(state.status, .signedIn)
        state.recordSync(at: Self.syncDate)
        return Rig388(state: state, store: store, pending: pending, wire: wire)
    }

    /// Ein neuer Kontozustand auf derselben Ablage: das sieht der Nutzer nach dem Neustart.
    private func restarted(_ store: any SessionStoring) -> Status {
        AccountState(client: ServiceClient(baseURL: Self.base, transport: AccountWire([])), store: store).status
    }

    private func assertStaysSignedIn(_ rig: Rig388, _ problem: AccountState.Problem, _ label: String,
                                     line: UInt = #line) async {
        XCTAssertEqual(rig.state.status, .signedIn, label, line: line)
        XCTAssertEqual(rig.state.lastProblem, problem, label, line: line)
        XCTAssertEqual(rig.state.lastSync, Self.syncDate, "\(label): lastSync verändert", line: line)
        XCTAssertEqual(rig.store.token, "T1", "\(label): Ablage verändert", line: line)
        let sent = await rig.wire.requests.count
        XCTAssertEqual(sent, 0, "\(label): Request trotz Fehler", line: line)
        XCTAssertEqual(restarted(rig.store), .signedIn, "\(label): Neustart passt nicht zur Anzeige", line: line)
    }

    func testF388T1_UnreadableTokenIsClearedAndSignsOutWithoutRequest() async {
        let rig = rig388([.status(204)])
        rig.store.failNext(load: true)
        await rig.state.signOut()
        XCTAssertEqual(rig.state.status, .signedOut)
        XCTAssertNil(rig.state.lastProblem)
        XCTAssertNil(rig.store.token, "Token liegt nach dem Abmelden noch in der Ablage")
        let sent = await rig.wire.requests.count
        XCTAssertEqual(sent, 0)
        XCTAssertEqual(restarted(rig.store), .signedOut, "nach dem Neustart wieder angemeldet")
    }

    func testF388T2_UnreadableAndNotClearableStaysSignedIn() async {
        let rig = rig388([.status(204)])
        rig.store.failNext(load: true, clear: true)
        await rig.state.signOut()
        await assertStaysSignedIn(rig, .signOutFailed, "Lesen und Leeren werfen")
    }

    func testF388T3_ReadableButNotClearableStaysSignedInAndLeavesNothingPending() async {
        let rig = rig388([.status(204)])
        rig.store.failNext(clear: true)
        await rig.state.signOut()
        await assertStaysSignedIn(rig, .signOutFailed, "Leeren wirft")
        XCTAssertEqual(rig.entries, [], "offener Abmelde-Eintrag zurückgeblieben")
        await rig.state.flushPendingLogouts()
        let sent = await rig.wire.requests.count
        XCTAssertEqual(sent, 0, "Nachholen beendet die Sitzung, die die App noch zeigt")
    }

    /// Hingenommene Grenze 3 der Spec: lässt sich auch der offene Eintrag nicht entfernen, holt die App den Logout nach.
    func testF388T4_PendingEntryThatCannotBeRemovedIsSentLater() async {
        let rig = rig388([.status(204)])
        rig.store.failNext(clear: true)
        rig.pending.failNext(clear: true)
        await rig.state.signOut()
        await assertStaysSignedIn(rig, .signOutFailed, "Leeren und Entfernen werfen")
        XCTAssertEqual(rig.entries.map(\.token), ["T1"])
        await rig.state.flushPendingLogouts()
        let requests = await rig.wire.requests
        XCTAssertEqual(requests.map { $0.url?.path() }, ["/auth/logout"])
        XCTAssertEqual(requests.first?.value(forHTTPHeaderField: "Authorization"), "Bearer T1")
    }

    func testF388T5_SecondSignOutWithoutFaultSucceeds() async {
        for failLoad in [true, false] {
            let rig = rig388([.status(204)]), label = "Lesefehler \(failLoad)"
            rig.store.failNext(load: failLoad, clear: true)
            await rig.state.signOut()
            XCTAssertEqual(rig.state.lastProblem, .signOutFailed, label)
            await rig.state.signOut()
            XCTAssertEqual(rig.state.status, .signedOut, label)
            XCTAssertNil(rig.state.lastProblem, label)
            XCTAssertNil(rig.state.lastSync, label)
            let sent = await rig.wire.requests.count
            XCTAssertEqual(sent, 1, "\(label): genau ein Logout")
            XCTAssertEqual(restarted(rig.store), .signedOut, label)
        }
    }

    func testF388T6_CorruptKeychainEntryIsGoneAfterSignOut() async throws {
        let service = "com.johannesemmrich.Restock.claude.session.test-\(UUID().uuidString)"
        let store = KeychainSessionStore(service: service)
        defer { try? store.clear() }
        do {
            try store.save("REAL-1")
        } catch SessionStoreError.keychain(let status) where status == errSecMissingEntitlement {
            throw XCTSkip("Echter Schlüsselbund liefert -34018 (Testhost ohne Team-Signatur); lokal nachweisen.")
        }
        let wire = AccountWire([.status(204)])
        let state = AccountState(client: ServiceClient(baseURL: Self.base, transport: wire), store: store)
        XCTAssertEqual(state.status, .signedIn)
        let broken = [kSecValueData as String: Data([0xFF, 0xFE, 0xFD])]
        XCTAssertEqual(SecItemUpdate(KeychainQuery.base(service) as CFDictionary, broken as CFDictionary), errSecSuccess)
        XCTAssertThrowsError(try store.load()) { XCTAssertEqual($0 as? SessionStoreError, .corruptData) }
        await state.signOut()
        XCTAssertEqual(state.status, .signedOut)
        let (found, _) = SystemKeychain().copyMatching(KeychainQuery.read(service))
        XCTAssertEqual(found, errSecItemNotFound, "unbrauchbarer Eintrag liegt noch im Schlüsselbund")
        XCTAssertEqual(restarted(store), .signedOut)
    }

    func testF388T7_DeleteWithUnreadableTokenStaysSignedInAndLaterDeletesOnce() async {
        let rig = rig388([.status(204)])
        rig.store.failNext(load: true)
        await rig.state.deleteAccount()
        await assertStaysSignedIn(rig, .deleteFailed, "Löschen, Lesen wirft")
        await rig.state.deleteAccount()
        XCTAssertEqual(rig.state.status, .signedOut)
        XCTAssertNil(rig.state.lastProblem)
        let requests = await rig.wire.requests
        XCTAssertEqual(requests.map { $0.url?.path() }, ["/auth/delete"])
        XCTAssertEqual(restarted(rig.store), .signedOut)
    }

    /// Wächter: vor und nach der Änderung grün. Fehlt das Token wirklich, gilt weiter „abgemeldet“.
    func testF388T8_GuardMissingTokenAndServiceAnswersBehaveAsBefore() async throws {
        for deletes in [true, false] {
            let rig = rig388([.status(204)])
            try rig.store.clear()
            if deletes { await rig.state.deleteAccount() } else { await rig.state.signOut() }
            XCTAssertEqual(rig.state.status, .signedOut, "Löschen \(deletes)")
            let sent = await rig.wire.requests.count
            XCTAssertEqual(sent, 0, "Löschen \(deletes)")
        }
        for reply in [Reply.status(204), .status(401)] {
            let rig = rig388([reply])
            rig.store.failNext(clear: true)
            await rig.state.deleteAccount()
            XCTAssertEqual(rig.state.status, .signedOut, "\(reply)")
            XCTAssertNil(rig.state.lastProblem, "\(reply)")
        }
        for reply in [Reply.status(503), .offline] {
            let rig = rig388([reply])
            await rig.state.deleteAccount()
            XCTAssertEqual(rig.state.status, .signedIn, "\(reply)")
            XCTAssertEqual(rig.state.lastProblem, .retryLater, "\(reply)")
        }
    }

    /// Nr. 1 in `signOut()` und `deleteAccount()`: ein alter Hinweis überlebt das Ende der Sitzung nicht.
    func testF388_MissingTokenClearsAnOlderProblem() async throws {
        for deletes in [true, false] {
            let rig = rig388([.status(503)])
            await rig.state.deleteAccount()
            XCTAssertEqual(rig.state.lastProblem, .retryLater)
            try rig.store.clear()
            if deletes { await rig.state.deleteAccount() } else { await rig.state.signOut() }
            XCTAssertEqual(rig.state.status, .signedOut, "Löschen \(deletes)")
            XCTAssertNil(rig.state.lastProblem, "Löschen \(deletes): alter Hinweis bleibt stehen")
        }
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

// MARK: - Issue #347: die Liste „von Claude angelegt“ gehört zu einem Konto

/// Testhilfen zu Issue #347 (Spec `docs/specs/services/claude-kontowechsel-restzustand.md`): Identitätstoken in JWT-Form ohne
/// gültige Unterschrift und der lokale Auftragszustand in einer eigenen `UserDefaults`-Suite, nie in der App-Gruppe.
enum AccountOwnerFixtures {
    static let subA = "001234.0a1b2c3d4e5f.0917", subB = "005678.f5e4d3c2b1a0.1122"
    /// Der Schlüssel des Kontomerkmals, bewusst als Text: der Test prüft den Namen, nicht eine Konstante.
    static let ownerKey = "claudeAddedItemsOwner"
    static let ledgerKeys = ["claudeOrderLineLedger", "claudeOrderResultLedger"]
    static let addedKey = "claudeAddedItemIDs"
    static var allKeys: [String] { ledgerKeys + [addedKey, ownerKey] }

    /// Kopf, Nutzlast und Unterschrift in base64url ohne Füllzeichen. `note` erzwingt die Zeichen `-` und `_` in der Nutzlast.
    static func token(_ sub: String) -> String { token(payload: ["sub": sub, "note": "ü???>>>~~~ÿÿÿ"]) }

    static func token(payload: [String: Any]) -> String {
        // swiftlint:disable:next force_try
        token(raw: try! JSONSerialization.data(withJSONObject: payload, options: .sortedKeys))
    }

    static func token(raw: Data) -> String { "\(base64url(Data(#"{"alg":"RS256"}"#.utf8))).\(base64url(raw)).c2ln" }

    static func base64url(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func hash(_ sub: String) -> String { SHA256.hash(data: Data(sub.utf8)).map { String(format: "%02x", $0) }.joined() }

    /// Füllt Kennungsliste, Zeilen-Ledger und Ergebnis-Ledger über die echten Schreibwege; liefert die Kennung des Artikels.
    @discardableResult
    static func fill(_ ledger: OrderLedger) -> UUID {
        let item = UUID(), now = Date()
        let line: [String: Any] = ["lineID": UUID().uuidString, "outcome": "added", "itemID": item.uuidString, "at": now.timeIntervalSince1970]
        ledger.record([line], added: [item], now: now)
        ledger.remember(["outcome": "done"], for: UUID(), now: now)
        return item
    }

    /// Der Rohstand der vier Schlüssel; ein fehlender Schlüssel fehlt auch hier.
    static func state(_ defaults: UserDefaults) -> NSDictionary {
        NSDictionary(dictionary: defaults.dictionaryWithValues(forKeys: allKeys).filter { !($0.value is NSNull) })
    }
}

extension AccountStateTests {
    private typealias Owner = AccountOwnerFixtures

    /// Kontozustand, Sitzungsablage und lokaler Auftragszustand eines Tests.
    private struct Rig {
        let state: AccountState
        let store: InMemorySessionStore
        let wire: AccountWire
        let ledger: OrderLedger
        var defaults: UserDefaults { ledger.defaults }
        var owner: String? { defaults.string(forKey: AccountOwnerFixtures.ownerKey) }
    }

    /// Eine Ablage, die beim Speichern der Sitzung einmal nachsehen lässt.
    private final class WatchingStore: SessionStoring, @unchecked Sendable {
        let inner = InMemorySessionStore()
        var onSave: () -> Void = {}
        func load() throws -> String? { try inner.load() }
        func save(_ token: String) throws { onSave(); try inner.save(token) }
        func clear() throws { try inner.clear() }
    }

    private func freshLedger() throws -> OrderLedger {
        let name = "test.347.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return OrderLedger(defaults: defaults)
    }

    private func rig(_ replies: [Reply], token: String? = nil, owner: String? = nil) throws -> Rig {
        let wire = AccountWire(replies), store = InMemorySessionStore(token: token), ledger = try freshLedger()
        if let owner { ledger.defaults.set(Owner.hash(owner), forKey: Owner.ownerKey) }
        let client = ServiceClient(baseURL: URL(string: "https://example.test")!, transport: wire)
        return Rig(state: AccountState(client: client, store: store, ledger: ledger), store: store, wire: wire, ledger: ledger)
    }

    private func signIn(_ state: AccountState, identityToken: String) async throws {
        _ = try state.beginSignIn()
        await state.completeSignIn(identityToken: identityToken, code: "c")
    }

    /// F347-T1 / AC-1
    func testF347T1_DeletedAccountLeavesNoListNoLedgersAndNoOwner() async throws {
        let rig = try rig([.status(204)], token: "T1", owner: Owner.subA)
        Owner.fill(rig.ledger)
        XCTAssertEqual(Owner.state(rig.defaults).count, 4, "Ausgangslage unvollständig")
        await rig.state.deleteAccount()
        XCTAssertEqual(rig.state.status, .signedOut)
        for key in Owner.allKeys { XCTAssertNil(rig.defaults.object(forKey: key), "\(key) überlebt das Löschen") }
        XCTAssertEqual(rig.ledger.addedItems(), [])
    }

    /// F347-T2 / AC-2
    func testF347T2_FailedDeleteKeepsEverything() async throws {
        for reply in [Reply.status(503), .status(500), .status(429), .offline, .invalid, .cancel, .status(401)] {
            let rig = try rig([reply, .status(204)], token: "T1", owner: Owner.subA)
            Owner.fill(rig.ledger)
            let before = Owner.state(rig.defaults)
            await rig.state.deleteAccount()
            XCTAssertEqual(Owner.state(rig.defaults), before, "\(reply)")
            guard rig.state.status == .signedIn else { continue }
            await rig.state.deleteAccount()
            XCTAssertEqual(Owner.state(rig.defaults).count, 0, "\(reply): der geglückte zweite Versuch leert nicht")
        }
    }

    /// F347-T3 / AC-3: Abmelden und eine beim Dienst unbekannte Sitzung ändern nichts, dieselbe Apple-ID auch nicht.
    func testF347T3_SameAppleAccountKeepsTheListAfterSignOutAnd401() async throws {
        for unauthorized in [false, true] {
            let rig = try rig([.token("A1"), .status(unauthorized ? 401 : 204), .token("A2")])
            try await signIn(rig.state, identityToken: Owner.token(Owner.subA))
            let item = Owner.fill(rig.ledger), before = Owner.state(rig.defaults)
            XCTAssertEqual(before.count, 4, "nach der Anmeldung fehlt das Kontomerkmal")
            if unauthorized {
                _ = try? await rig.state.withSession { client, token in try await client.deleteAccount(sessionToken: token) }
            } else {
                await rig.state.signOut()
            }
            XCTAssertEqual(rig.state.status, .signedOut)
            XCTAssertEqual(Owner.state(rig.defaults), before, "Abmelden (401: \(unauthorized)) ändert den Stand")
            // Ein neues Token desselben Nutzers: andere Nutzlast, gleiches `sub`.
            try await signIn(rig.state, identityToken: Owner.token(payload: ["sub": Owner.subA, "iat": 2]))
            XCTAssertEqual(rig.state.status, .signedIn)
            XCTAssertEqual(Owner.state(rig.defaults), before, "dieselbe Apple-ID (401: \(unauthorized)) ändert den Stand")
            XCTAssertEqual(rig.ledger.addedItems(), [item])
        }
    }

    /// F347-T4 / AC-4, AC-6: die Liste geht, die Ledger bleiben (höchstens einmal wirksam).
    func testF347T4_OtherAppleAccountEmptiesTheListAndKeepsTheLedgers() async throws {
        let rig = try rig([.token("A1"), .status(204), .token("B1")])
        try await signIn(rig.state, identityToken: Owner.token(Owner.subA))
        Owner.fill(rig.ledger)
        let before = Owner.ledgerKeys.map { rig.defaults.data(forKey: $0) }
        await rig.state.signOut()
        try await signIn(rig.state, identityToken: Owner.token(Owner.subB))
        XCTAssertEqual(rig.state.status, .signedIn)
        XCTAssertEqual(rig.ledger.addedItems(), [], "Konto B erbt die Liste von Konto A")
        XCTAssertEqual(Owner.ledgerKeys.map { rig.defaults.data(forKey: $0) }, before, "ein Ledger wurde verändert")
        XCTAssertFalse(before.contains(nil), "Ausgangslage ohne Ledger")
        XCTAssertEqual(rig.owner, Owner.hash(Owner.subB))
    }

    /// F347-T5 / AC-5: Altbestand ohne Merkmal zählt einmal als anderes Konto.
    func testF347T5_ListWithoutOwnerIsEmptiedOnce() async throws {
        let rig = try rig([.token("A1"), .status(204), .token("A2")])
        Owner.fill(rig.ledger)
        try await signIn(rig.state, identityToken: Owner.token(Owner.subA))
        XCTAssertEqual(rig.ledger.addedItems(), [], "Altbestand ohne Merkmal bleibt")
        XCTAssertEqual(rig.owner, Owner.hash(Owner.subA))
        let item = Owner.fill(rig.ledger)
        await rig.state.signOut()
        try await signIn(rig.state, identityToken: Owner.token(Owner.subA))
        XCTAssertEqual(rig.ledger.addedItems(), [item], "die zweite Anmeldung desselben Kontos leert noch einmal")
    }

    /// F347-T6 / AC-5
    func testF347T6_UnreadableIdentityEmptiesListAndOwner() async throws {
        let head = Owner.base64url(Data(#"{"alg":"RS256"}"#.utf8))
        let cases: [(String, String)] = [
            ("leer", ""), ("kein JWT", "id"), ("zwei Teile", "\(head).\(head)"), ("kein Base64", "\(head).%%%.c2ln"),
            ("kein JSON", Owner.token(raw: Data("kein json".utf8))), ("kein Objekt", Owner.token(raw: Data("[1]".utf8))),
            ("sub fehlt", Owner.token(payload: ["iss": "x"])), ("sub leer", Owner.token(payload: ["sub": ""])),
            ("sub keine Zeichenkette", Owner.token(payload: ["sub": 7])),
        ]
        for (label, token) in cases {
            let rig = try rig([.token("X1")], owner: Owner.subA)
            Owner.fill(rig.ledger)
            try await signIn(rig.state, identityToken: token)
            XCTAssertEqual(rig.state.status, .signedIn, label)
            XCTAssertEqual(rig.ledger.addedItems(), [], label)
            XCTAssertNil(rig.owner, label)
            for key in Owner.ledgerKeys { XCTAssertNotNil(rig.defaults.data(forKey: key), "\(label): \(key)") }
        }
    }

    /// F347-T7 / AC-7
    func testF347T7_FailedSignInKeepsEverything() async throws {
        for reply in [Reply.status(401), .status(503), .offline, .cancel, .status(400), .token("")] {
            let rig = try rig([reply, .token("B1")], owner: Owner.subA)
            Owner.fill(rig.ledger)
            let before = Owner.state(rig.defaults)
            try await signIn(rig.state, identityToken: Owner.token(Owner.subB))
            XCTAssertNotEqual(rig.state.status, .signedIn, "\(reply)")
            XCTAssertEqual(Owner.state(rig.defaults), before, "\(reply)")
            try await signIn(rig.state, identityToken: Owner.token(Owner.subB))
            XCTAssertEqual(rig.ledger.addedItems(), [], "\(reply): die geglückte Anmeldung danach leert nicht")
        }
    }

    /// F347-T8 / AC-4: kein Auftrag und keine Abschrift des neuen Kontos sieht die alte Liste; auch ein gescheitertes
    /// Speichern der Sitzung hinterlässt sie nicht.
    func testF347T8_ListIsEmptyBeforeTheNewSessionIsStored() async throws {
        let ledger = try freshLedger(), store = WatchingStore()
        ledger.defaults.set(Owner.hash(Owner.subA), forKey: Owner.ownerKey)
        Owner.fill(ledger)
        var seen: [Set<UUID>] = []
        store.onSave = { seen.append(ledger.addedItems()) }
        let client = ServiceClient(baseURL: URL(string: "https://example.test")!, transport: AccountWire([.token("B1")]))
        try await signIn(AccountState(client: client, store: store, ledger: ledger), identityToken: Owner.token(Owner.subB))
        XCTAssertEqual(seen, [[]], "beim Speichern der Sitzung steht die alte Liste noch da")

        let failing = try rig([.token("B1")], owner: Owner.subA)
        Owner.fill(failing.ledger)
        failing.store.failNext(save: true)
        try await signIn(failing.state, identityToken: Owner.token(Owner.subB))
        XCTAssertEqual(failing.state.status, .signedOut)
        XCTAssertEqual(failing.ledger.addedItems(), [])
    }

    /// F347-T9 / AC-8
    func testF347T9_OwnerIsTheHashAndNothingNamesTheAppleIdentifier() async throws {
        let rig = try rig([.token("A1")])
        try await signIn(rig.state, identityToken: Owner.token(Owner.subA))
        Owner.fill(rig.ledger)
        XCTAssertEqual(rig.owner, "39cf222c9f33323c8f75518865e371d82627696d42d4d82b593d5cc48e81cd8f", "SHA-256 von \(Owner.subA)")
        for (key, value) in Owner.state(rig.defaults) {
            let text = (value as? Data).map { String(decoding: $0, as: UTF8.self) } ?? "\(value)"
            XCTAssertFalse(text.contains(Owner.subA), "\(key) enthält die Apple-Kennung")
        }
    }
}

// MARK: - Issue #397: ein gescheitertes Speichern der Anmeldung trennt Liste und Konto nicht

/// Spec `docs/specs/services/claude-anmeldung-speichern.md`: das Merkmal des neuen Kontos steht erst nach dem Speichern der Sitzung.
extension AccountStateTests {
    private func app(_ store: any SessionStoring, _ ledger: OrderLedger, _ replies: [Reply]) -> AccountState {
        let client = ServiceClient(baseURL: URL(string: "https://example.test")!, transport: AccountWire(replies))
        return AccountState(client: client, store: store, ledger: ledger)
    }

    /// Ablage mit dem Token von A, beim Start unlesbar; Merkmal, Liste und Ledger gehören A. Danach scheitert die Anmeldung
    /// mit `identityToken` am Speichern.
    private func afterFailedSave(identityToken: String, then replies: [Reply] = []) async throws -> Rig {
        let store = InMemorySessionStore(token: "A1"), ledger = try freshLedger(), wire = AccountWire([.token("B1")] + replies)
        ledger.defaults.set(Owner.hash(Owner.subA), forKey: Owner.ownerKey)
        Owner.fill(ledger)
        store.failNext(load: true, save: true)
        let client = ServiceClient(baseURL: URL(string: "https://example.test")!, transport: wire)
        let rig = Rig(state: AccountState(client: client, store: store, ledger: ledger), store: store, wire: wire, ledger: ledger)
        XCTAssertEqual(rig.state.status, .signedOut, "Ausgangslage: die unlesbare Ablage zählt beim Start als abgemeldet")
        try await signIn(rig.state, identityToken: identityToken)
        XCTAssertEqual(rig.state.status, .signedOut, "Ausgangslage: das Speichern muss scheitern")
        XCTAssertEqual(try store.load(), "A1", "Ausgangslage: in der Ablage liegt noch das Token von A")
        return rig
    }

    /// F397-T1 / AC-1
    func testF397T1_FailedSaveLeavesNeitherListNorOwner() async throws {
        let rig = try await afterFailedSave(identityToken: Owner.token(Owner.subB))
        XCTAssertEqual(rig.ledger.addedItems(), [])
        XCTAssertNil(rig.owner, "das Merkmal steht auf einem Konto, dessen Sitzung nie gespeichert wurde")
    }

    /// F397-T2 / AC-1: der ganze Ablauf über den Neustart als A bis zur geglückten Anmeldung von B.
    func testF397T2_OtherAccountNeverWithdrawsItemsAddedAfterAFailedSave() async throws {
        let rig = try await afterFailedSave(identityToken: Owner.token(Owner.subB))
        let container = try TranscriptFixtures.container()
        let executor = OrderExecutor(container: container, ledger: rig.ledger, push: { _ in })

        let restarted = app(rig.store, rig.ledger, [.status(204), .token("B2")])
        XCTAssertEqual(restarted.status, .signedIn, "nach dem Neustart gilt die gespeicherte Sitzung von A")
        _ = await executor.execute(OrderFixtures.order(["Milch"]).data)
        let item = try XCTUnwrap(OrderFixtures.items(in: container).first)
        XCTAssertEqual(rig.ledger.addedItems(), [item.id], "Ausgangslage: der Auftrag von A legt genau einen Artikel an")

        await restarted.signOut()
        try await signIn(restarted, identityToken: Owner.token(Owner.subB))
        XCTAssertEqual(restarted.status, .signedIn)
        XCTAssertEqual(rig.ledger.addedItems(), [], "Konto B erbt die Liste von Konto A")
        let order = OrderFixtures.itemOrder(
            kind: "withdraw_item", itemID: item.id, expected: OrderFixtures.stamp(item.lastModified)
        )
        let result = try OrderFixtures.report(await executor.execute(order))
        XCTAssertEqual(result.outcome, "rejected", "Konto B zieht einen Artikel von Konto A zurück")
        XCTAssertEqual(result.reason, "invalid")
        XCTAssertEqual(try OrderFixtures.items(in: container).map(\.name), ["Milch"], "der Artikel von A ist weg")
    }

    /// F397-T3 / AC-2
    func testF397T3_OwnerIsSetOnlyAfterTheSessionIsStored() async throws {
        let ledger = try freshLedger(), store = WatchingStore()
        ledger.defaults.set(Owner.hash(Owner.subA), forKey: Owner.ownerKey)
        Owner.fill(ledger)
        var lists: [Set<UUID>] = [], owners: [String?] = []
        store.onSave = {
            lists.append(ledger.addedItems())
            owners.append(ledger.defaults.string(forKey: Owner.ownerKey))
        }
        let state = app(store, ledger, [.token("B1")])
        try await signIn(state, identityToken: Owner.token(Owner.subB))
        XCTAssertEqual(state.status, .signedIn)
        XCTAssertEqual(lists, [[]], "beim Speichern der Sitzung steht die alte Liste noch da")
        XCTAssertEqual(owners, [nil], "beim Speichern der Sitzung steht schon ein Merkmal")
        XCTAssertEqual(ledger.defaults.string(forKey: Owner.ownerKey), Owner.hash(Owner.subB))
    }

    /// F397-T4 / AC-3
    func testF397T4_SameAccountKeepsEverythingWhenTheSaveFails() async throws {
        let rig = try rig([.token("A2")], owner: Owner.subA)
        Owner.fill(rig.ledger)
        let before = Owner.state(rig.defaults)
        XCTAssertEqual(before.count, 4, "Ausgangslage unvollständig")
        rig.store.failNext(save: true)
        try await signIn(rig.state, identityToken: Owner.token(Owner.subA))
        XCTAssertEqual(rig.state.status, .signedOut)
        XCTAssertEqual(Owner.state(rig.defaults), before)
    }

    /// F397-T5 / AC-4
    func testF397T5_UnreadableIdentityEmptiesListAndOwnerWhenTheSaveFails() async throws {
        let rig = try await afterFailedSave(identityToken: "kein JWT")
        XCTAssertEqual(rig.ledger.addedItems(), [])
        XCTAssertNil(rig.owner)
        for key in Owner.ledgerKeys { XCTAssertNotNil(rig.defaults.data(forKey: key), key) }
    }

    /// F397-T6: hingenommene Grenze; kehrt A nach dem Fehlschlag zurück, ist die Liste leer und gehört wieder A.
    func testF397T6_FirstAccountReturnsWithAnEmptyListOfItsOwn() async throws {
        let rig = try await afterFailedSave(identityToken: Owner.token(Owner.subB), then: [.token("A2")])
        Owner.fill(rig.ledger) // Eintrag aus der Zeit ohne bekanntes Konto
        try await signIn(rig.state, identityToken: Owner.token(Owner.subA))
        XCTAssertEqual(rig.state.status, .signedIn)
        XCTAssertEqual(rig.ledger.addedItems(), [])
        XCTAssertEqual(rig.owner, Owner.hash(Owner.subA))
    }
}
