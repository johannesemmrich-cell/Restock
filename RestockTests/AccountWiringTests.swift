import XCTest
@testable import Restock

/// Issue #289 (Epic #279, A2): die Verdrahtung `ClaudeService.debugService` und `ClaudeService.account`. Ohne Schalter
/// und ohne Debug-Argumente gibt es keinen Kontozustand; der Debug-Weg legt nie eine Ablage außerhalb des Speichers an.
@MainActor final class AccountWiringTests: XCTestCase {
    private static let serviceArgument = "-claudeDebugServiceForUITests"
    private static let sessionArgument = "-claudeDebugSessionForUITests"
    private static let on: [String: Any] = ["RSClaudeEnabled": true, "RSServiceURL": "https://dienst.example"]

    /// Zählt, wie oft die echte Ablage angefordert wird; liefert einen Speicher, damit kein Test den Schlüsselbund anlegt.
    @MainActor final class StoreSpy {
        private(set) var requested = 0
        func make() -> any SessionStoring {
            requested += 1
            return InMemorySessionStore()
        }
    }

    private func arguments(_ url: String, _ token: String) -> [String] {
        ["Restock", "-hasCompletedOnboarding", "YES", Self.serviceArgument, url, Self.sessionArgument, token]
    }

    // MARK: T16 – Debug-Argumente

    func testT16_ValidDebugArgumentsGiveAddressAndToken() throws {
        for url in ["http://127.0.0.1:8080", "http://localhost:8080", "http://127.0.0.1:8080/"] {
            let debug = try XCTUnwrap(ClaudeService.debugService(arguments: arguments(url, "TESTTOKEN"), allowsLocalHTTP: true), url)
            XCTAssertEqual(debug.url, URL(string: url), url)
            XCTAssertEqual(debug.token, "TESTTOKEN", url)
        }
    }

    func testT16_InvalidDebugArgumentsGiveNil() {
        let urls = [
            ("fremder Host", "http://fremd.example:8080"), ("https", "https://127.0.0.1:8080"),
            ("ohne Port", "http://127.0.0.1"), ("mit Benutzer", "http://user@127.0.0.1:8080"),
            ("mit Benutzer und Passwort", "http://user:pw@127.0.0.1:8080"), ("mit Pfad", "http://127.0.0.1:8080/x"),
            ("mit Query", "http://127.0.0.1:8080?a=1"), ("mit Fragment", "http://127.0.0.1:8080#f"),
            ("leer", ""), ("keine URL", "nicht eine url"),
        ]
        for (label, url) in urls {
            XCTAssertNil(ClaudeService.debugService(arguments: arguments(url, "TESTTOKEN"), allowsLocalHTTP: true), label)
        }
        for (label, token) in [("leeres Token", ""), ("nur Leerraum", "  \t ")] {
            XCTAssertNil(
                ClaudeService.debugService(arguments: arguments("http://127.0.0.1:8080", token), allowsLocalHTTP: true), label
            )
        }
        let incomplete: [(String, [String])] = [
            ("keine Argumente", []),
            ("nur Adresse", [Self.serviceArgument, "http://127.0.0.1:8080"]),
            ("nur Token", [Self.sessionArgument, "TESTTOKEN"]),
            ("Wert fehlt am Ende", [Self.serviceArgument, "http://127.0.0.1:8080", Self.sessionArgument]),
            ("Adresswert fehlt am Ende", [Self.sessionArgument, "TESTTOKEN", Self.serviceArgument]),
        ]
        for (label, list) in incomplete {
            XCTAssertNil(ClaudeService.debugService(arguments: list, allowsLocalHTTP: true), label)
        }
    }

    func testT16_ReleaseBehaviourIgnoresValidDebugArguments() {
        XCTAssertNil(
            ClaudeService.debugService(arguments: arguments("http://127.0.0.1:8080", "TESTTOKEN"), allowsLocalHTTP: false)
        )
    }

    // MARK: T17 – ohne Schalter kein Kontozustand, mit Schalter die echte Ablage

    func testT17_WithoutSwitchOrAddressThereIsNoAccountAndNoTraffic() async {
        let transport = ClaudeServiceTests.CountingTransport()
        let spy = StoreSpy()
        let infos: [(String, [String: Any])] = [
            ("leer", [:]), ("Schalter aus", ["RSClaudeEnabled": false]),
            ("Schalter aus, Adresse ungültig", ["RSClaudeEnabled": false, "RSServiceURL": "nicht eine url"]),
            ("Schalter aus, Adresse gültig", ["RSClaudeEnabled": false, "RSServiceURL": "https://dienst.example"]),
            ("Schalter an, Adresse fehlt", ["RSClaudeEnabled": true]),
            ("Schalter an, Adresse ungültig", ["RSClaudeEnabled": true, "RSServiceURL": "ftp://dienst.example"]),
        ]
        for (label, info) in infos {
            XCTAssertNil(
                ClaudeService.account(info: info, arguments: [], transport: transport, persistentStore: spy.make()), label
            )
        }
        XCTAssertEqual(spy.requested, 0)
        let calls = await transport.calls
        XCTAssertEqual(calls, 0)
    }

    func testT17_SwitchOnWithAddressUsesThePersistentStoreOnceAndSendsNothing() async throws {
        let transport = ClaudeServiceTests.CountingTransport()
        let spy = StoreSpy()
        let account = try XCTUnwrap(
            ClaudeService.account(info: Self.on, arguments: [], transport: transport, persistentStore: spy.make())
        )
        XCTAssertEqual(account.status, .signedOut)
        XCTAssertEqual(spy.requested, 1)
        let calls = await transport.calls
        XCTAssertEqual(calls, 0)
    }

    // MARK: T18 – Debug-Weg: Testsitzung nur im Speicher

    func testT18_DebugPathKeepsTheTestSessionInMemoryOnly() async throws {
        let keychain = SystemKeychain()
        let (statusBefore, dataBefore) = keychain.copyMatching(KeychainQuery.read(KeychainQuery.service))
        let token = "DEBUG-TESTTOKEN"
        for info in [[:], ["RSClaudeEnabled": false], Self.on] as [[String: Any]] {
            let wire = AccountWire([.status(204)])
            let spy = StoreSpy()
            let account = try XCTUnwrap(ClaudeService.account(
                info: info, arguments: arguments("http://127.0.0.1:8080", token), transport: wire, persistentStore: spy.make()
            ))
            XCTAssertEqual(account.status, .signedIn)
            let sentAtStart = await wire.requests.count
            XCTAssertEqual(sentAtStart, 0)
            await account.signOut()
            let requests = await wire.requests
            XCTAssertEqual(requests.count, 1)
            XCTAssertEqual(requests.first?.url?.absoluteString, "http://127.0.0.1:8080/auth/logout")
            // Die Ablage hielt das Testtoken (Bearer im logout) und ist danach leer (zweites Abmelden sendet nichts).
            XCTAssertEqual(requests.first?.value(forHTTPHeaderField: "Authorization"), "Bearer \(token)")
            XCTAssertEqual(account.status, .signedOut)
            await account.signOut()
            let sentAtEnd = await wire.requests.count
            XCTAssertEqual(sentAtEnd, 1)
            XCTAssertEqual(spy.requested, 0, "Debug-Weg hat die echte Ablage angefordert")
        }
        let (statusAfter, dataAfter) = keychain.copyMatching(KeychainQuery.read(KeychainQuery.service))
        if statusBefore == -34018 || statusAfter == -34018 {
            throw XCTSkip("Echter Schlüsselbund liefert -34018 (Testhost ohne Team-Signatur); Schlüsselbund-Vergleich lokal nachweisen.")
        }
        XCTAssertEqual(statusAfter, statusBefore)
        XCTAssertEqual(dataAfter, dataBefore)
    }

    // MARK: F347-T11 (Issue #347) – beide Wege wirken auf das eingesetzte Ledger

    func testF347T11_DebugAndNormalPathUseTheInjectedLedger() async throws {
        typealias Owner = AccountOwnerFixtures
        for debug in [true, false] {
            let name = "test.347.\(UUID().uuidString)"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
            defer { defaults.removePersistentDomain(forName: name) }
            let ledger = OrderLedger(defaults: defaults), wire = AccountWire([.status(204), .token("B1")])
            let account = try XCTUnwrap(ClaudeService.account(
                info: debug ? [:] : Self.on, arguments: debug ? arguments("http://127.0.0.1:8080", "TESTTOKEN") : [],
                transport: wire, ledger: ledger, persistentStore: InMemorySessionStore(token: "T1")
            ))
            Owner.fill(ledger)
            await account.deleteAccount()
            XCTAssertEqual(account.status, .signedOut, "debug \(debug)")
            XCTAssertEqual(Owner.state(defaults).count, 0, "debug \(debug): Löschen wirkt nicht auf das Ledger")
            Owner.fill(ledger)
            _ = try account.beginSignIn()
            await account.completeSignIn(identityToken: Owner.token(Owner.subB), code: "c")
            XCTAssertEqual(account.status, .signedIn, "debug \(debug)")
            XCTAssertEqual(ledger.addedItems(), [], "debug \(debug): Anmelden wirkt nicht auf das Ledger")
            XCTAssertEqual(defaults.string(forKey: Owner.ownerKey), Owner.hash(Owner.subB), "debug \(debug)")
        }
    }

    // MARK: F388-T11 (Issue #388) – Speicherfehler für den UI-Test, dauerhaft und nur im Debug-Weg

    private func debugAccount(storeError: String?, _ wire: AccountWire) throws -> AccountState {
        let extra = storeError.map { ["-claudeDebugStoreErrorForUITests", $0] } ?? []
        return try XCTUnwrap(ClaudeService.account(
            info: [:], arguments: arguments("http://127.0.0.1:8080", "TESTTOKEN") + extra, transport: wire,
            persistentStore: InMemorySessionStore()
        ))
    }

    func testF388T11_LoadFaultLetsTheStartReadAndThenAlwaysThrows() async throws {
        let wire = AccountWire([])
        let account = try debugAccount(storeError: "load", wire)
        XCTAssertEqual(account.status, .signedIn, "der erste Lesezugriff muss gelingen")
        for attempt in 1...3 {
            do {
                _ = try await account.withSession { _, token in token }
                XCTFail("Lesen \(attempt) hat nicht geworfen")
            } catch { XCTAssertEqual(error as? AccountError, .sessionUnreadable, "Lesen \(attempt)") }
        }
        await account.signOut()
        XCTAssertEqual(account.status, .signedOut, "Leeren muss gelingen")
        XCTAssertNil(account.lastProblem)
        let sent = await wire.requests.count
        XCTAssertEqual(sent, 0)
    }

    func testF388T11_ClearFaultReadsFineAndNeverClears() async throws {
        let wire = AccountWire([])
        let account = try debugAccount(storeError: "clear", wire)
        for attempt in 1...3 {
            let token = try await account.withSession { _, token in token }
            XCTAssertEqual(token, "TESTTOKEN", "Lesen \(attempt)")
            await account.signOut()
            XCTAssertEqual(account.status, .signedIn, "Leeren \(attempt) hat nicht geworfen")
            XCTAssertEqual(account.lastProblem, .signOutFailed, "Leeren \(attempt)")
        }
        let sent = await wire.requests.count
        XCTAssertEqual(sent, 0)
    }

    func testF388T11_UnknownOrMissingValueInjectsNothing() async throws {
        for value in [nil, "", "save", "LOAD"] as [String?] {
            let wire = AccountWire([.status(204)]), label = String(describing: value)
            let account = try debugAccount(storeError: value, wire)
            let token = try await account.withSession { _, token in token }
            XCTAssertEqual(token, "TESTTOKEN", label)
            await account.signOut()
            XCTAssertEqual(account.status, .signedOut, label)
            let sent = await wire.requests.count
            XCTAssertEqual(sent, 1, label)
        }
    }

    /// Ohne die beiden Debug-Argumente gilt der echte Weg; das Argument allein ändert dort nichts.
    func testF388T11_RealPathIgnoresTheArgument() async throws {
        for value in ["load", "clear"] {
            let store = InMemorySessionStore(token: "T1")
            let account = try XCTUnwrap(ClaudeService.account(
                info: Self.on, arguments: ["Restock", "-claudeDebugStoreErrorForUITests", value],
                transport: AccountWire([.status(204)]), persistentStore: store, pendingStore: InMemorySessionStore()
            ))
            let token = try await account.withSession { _, token in token }
            XCTAssertEqual(token, "T1", value)
            await account.signOut()
            XCTAssertEqual(account.status, .signedOut, value)
            XCTAssertNil(store.token, value)
        }
    }

    // MARK: T19 – Argumentnamen nur unter DEBUG, ein Besitzer

    func testT19_DebugArgumentNamesOnlyInsideDebugBlocksAndOneOwner() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let wiring = try String(contentsOf: root.appending(path: "SmartCart/Claude/AccountWiring.swift"), encoding: .utf8)
        var blocks: [Bool] = []  // je offenem #if: liegt die Zeile im DEBUG-Zweig?
        var hits = 0
        for line in wiring.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("#if") {
                blocks.append(trimmed == "#if DEBUG")
            } else if trimmed.hasPrefix("#else") || trimmed.hasPrefix("#elseif") {
                if !blocks.isEmpty { blocks[blocks.count - 1] = false }
            } else if trimmed.hasPrefix("#endif") {
                _ = blocks.popLast()
            } else if line.contains("claudeDebugServiceForUITests") || line.contains("claudeDebugSessionForUITests")
                        || line.contains("claudeDebugStoreErrorForUITests") {
                hits += 1
                XCTAssertTrue(blocks.contains(true), "Argumentname außerhalb von #if DEBUG: \(trimmed)")
            }
        }
        XCTAssertGreaterThanOrEqual(hits, 3, "alle drei Argumentnamen müssen in AccountWiring.swift stehen")
        XCTAssertTrue(wiring.contains("claudeDebugStoreErrorForUITests"), "Argument für Speicherfehler fehlt (#388)")
        XCTAssertTrue(wiring.contains(Self.serviceArgument) && wiring.contains(Self.sessionArgument))
        let app = try String(contentsOf: root.appending(path: "SmartCart/SmartCartApp.swift"), encoding: .utf8)
        XCTAssertEqual(app.components(separatedBy: "ClaudeService.account(").count - 1, 1)
    }
}
