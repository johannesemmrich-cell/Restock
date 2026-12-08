// Testmuster aus henemm/loose-ends (Stand df675ef, LooseEndsTests/ClaudeSyncTests.swift, Abhol-Teil), angepasst für Restock (Issue #293): XCTest, Fake-Dienst mit Antworten je Pfad samt Körper, nur die Art add_items, Zeilen-Ledger.
import Security
import SwiftData
import XCTest
@testable import Restock

/// Fake-Dienst für das Abholen: Antworten je Pfad (eine Warteschlange je Pfad, danach 204), jede Anfrage wird
/// aufgezeichnet. `onNext` läuft einmal vor der nächsten Antwort eines Pfads, während die Anfrage noch offen ist.
actor OrderWire: HTTPTransport {
    enum Reply: Sendable { case status(Int), body(Data), offline, invalid, cancel, unknown }
    /// Ein Fehler, den weder Client noch Abholer kennen.
    struct Unknown: Error {}

    static let claim = "/app/orders/claim"
    static let result = "/app/orders/result"
    static let transcript = "/app/transcript"

    private(set) var requests: [URLRequest] = []
    private var queues: [String: [Reply]]
    private var hooks: [String: @MainActor @Sendable () async -> Void] = [:]

    init(claim: [Reply] = [], result: [Reply] = [], other: [String: [Reply]] = [:]) {
        queues = other.merging([Self.claim: claim, Self.result: result]) { _, new in new }
    }

    func onNext(_ path: String, _ hook: @escaping @MainActor @Sendable () async -> Void) { hooks[path] = hook }

    func enqueue(_ path: String, _ replies: [Reply]) { queues[path, default: []] += replies }

    var paths: [String] { requests.map { $0.url?.path() ?? "" } }

    func sent(_ path: String) -> [URLRequest] { requests.filter { $0.url?.path() == path } }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        let path = request.url?.path() ?? ""
        if let hook = hooks.removeValue(forKey: path) { await hook() }
        var queue = queues[path] ?? []
        let reply = queue.isEmpty ? Reply.status(204) : queue.removeFirst()
        queues[path] = queue
        switch reply {
        case .offline: throw URLError(.notConnectedToInternet)
        case .invalid: throw ServiceError.invalidResponse
        case .cancel: throw CancellationError()
        case .unknown: throw Unknown()
        case .body(let data): return (data, Self.response(request, 200))
        case .status(let status): return (Data(), Self.response(request, status))
        }
    }

    private static func response(_ request: URLRequest, _ status: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
    }
}

/// Gemeinsame Hilfen der A6-Tests: Beispiele aus `contracts/claude/`, Aufträge bauen, Ergebnisse lesen und gegen die
/// Form von `result-v1.schema.json` prüfen, Läden und Artikel im In-Memory-Container.
@MainActor enum OrderFixtures {
    static let base = URL(string: "https://example.test")!
    /// Der Laden aus `valid/order-add_items-mit-laden.json`.
    static let exampleStoreID = UUID(uuidString: "5A0C0000-0000-4000-8000-000000000002")!

    struct Line: Equatable {
        var lineID: String
        var outcome: String
        var itemID: String?
        var storeID: String?
    }

    struct Result: Equatable {
        var orderID: String
        var outcome: String
        var reason: String?
        var lines: [Line]
    }

    struct Malformed: Error {}

    static func contract(_ path: String) throws -> Data {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try Data(contentsOf: root.appendingPathComponent("contracts/claude").appendingPathComponent(path))
    }

    static func source(_ name: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent("SmartCart/Claude/\(name)"), encoding: .utf8)
    }

    static func json(_ object: Any) -> Data {
        // swiftlint:disable:next force_try
        try! JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }

    /// Ein Auftrag `add_items` in der Form des Schemas; `extra` überschreibt oder ergänzt Schlüssel der obersten Ebene.
    static func order(
        id: UUID = UUID(), lines: [(id: UUID, text: String)], storeID: UUID? = nil, extra: [String: Any] = [:]
    ) -> Data {
        var object: [String: Any] = [
            "version": 1, "id": id.uuidString, "kind": "add_items",
            "lines": lines.map { ["id": $0.id.uuidString, "text": $0.text] },
        ]
        if let storeID { object["storeID"] = storeID.uuidString }
        return json(object.merging(extra) { _, new in new })
    }

    /// Ein Auftrag mit frischen Kennungen: Körper, Auftragskennung, Zeilenkennungen in der Reihenfolge der Texte.
    static func order(_ texts: [String], storeID: UUID? = nil) -> (data: Data, id: UUID, lines: [UUID]) {
        let id = UUID(), lines = texts.map { (id: UUID(), text: $0) }
        return (order(id: id, lines: lines, storeID: storeID), id, lines.map(\.id))
    }

    private static func isUUID(_ value: Any?) -> Bool {
        guard let text = value as? String else { return false }
        return text.range(of: "^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$", options: .regularExpression) != nil
    }

    /// Liest ein Ergebnis und prüft dabei die Form von `result-v1.schema.json` und die sortierten Schlüssel.
    static func result(_ data: Data, file: StaticString = #filePath, line: UInt = #line) throws -> Result {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            XCTFail("Ergebnis ist kein JSON-Objekt", file: file, line: line)
            throw Malformed()
        }
        func compact(_ data: Data) -> String {
            String(decoding: data, as: UTF8.self).filter { !$0.isWhitespace }
        }
        XCTAssertEqual(compact(data), compact(json(object)), "Ergebnis ist nicht mit sortierten Schlüsseln kodiert", file: file, line: line)
        XCTAssertTrue(isUUID(object["orderID"]), "orderID ist keine UUID in Großbuchstaben", file: file, line: line)
        let outcome = object["outcome"] as? String ?? ""
        var lines: [Line] = []
        switch outcome {
        case "done":
            XCTAssertTrue(Set(object.keys).isSubset(of: ["orderID", "outcome", "itemID", "lines"]), "\(object.keys.sorted())", file: file, line: line)
            let raw = object["lines"] as? [[String: Any]] ?? []
            XCTAssertEqual(raw.count, (object["lines"] as? [Any])?.count ?? 0, "lines enthält etwas anderes als Objekte", file: file, line: line)
            if object["lines"] != nil { XCTAssertTrue((1...50).contains(raw.count), "lines: \(raw.count)", file: file, line: line) }
            for entry in raw {
                XCTAssertTrue(Set(entry.keys).isSubset(of: ["lineID", "outcome", "itemID", "storeID"]), "\(entry.keys.sorted())", file: file, line: line)
                XCTAssertTrue(isUUID(entry["lineID"]), "lineID", file: file, line: line)
                let lineOutcome = entry["outcome"] as? String ?? ""
                XCTAssertTrue(["added", "duplicate", "invalid"].contains(lineOutcome), "outcome \(lineOutcome)", file: file, line: line)
                for key in ["itemID", "storeID"] where entry[key] != nil {
                    XCTAssertTrue(isUUID(entry[key]), key, file: file, line: line)
                }
                lines.append(Line(
                    lineID: entry["lineID"] as? String ?? "", outcome: lineOutcome,
                    itemID: entry["itemID"] as? String, storeID: entry["storeID"] as? String
                ))
            }
        case "rejected":
            XCTAssertTrue(Set(object.keys).isSubset(of: ["orderID", "outcome", "reason", "itemID"]), "\(object.keys.sorted())", file: file, line: line)
            XCTAssertTrue(["invalid", "missing", "stale"].contains(object["reason"] as? String ?? ""), "reason", file: file, line: line)
        default:
            XCTFail("outcome \(outcome)", file: file, line: line)
        }
        if object["itemID"] != nil { XCTAssertTrue(isUUID(object["itemID"]), "itemID", file: file, line: line) }
        return Result(orderID: object["orderID"] as? String ?? "", outcome: outcome, reason: object["reason"] as? String, lines: lines)
    }

    /// Das gemeldete Ergebnis einer Ausführung; alles andere als `.report` ist ein Testfehler.
    static func report(_ execution: OrderExecution, file: StaticString = #filePath, line: UInt = #line) throws -> Result {
        guard case .report(let data) = execution else {
            XCTFail("kein Ergebnis, sondern \(execution)", file: file, line: line)
            throw Malformed()
        }
        return try result(data, file: file, line: line)
    }

    @discardableResult
    static func store(
        _ name: String, id: UUID? = nil, categories: [String] = Category.grocery, active: Bool = true,
        in container: ModelContainer
    ) throws -> Store {
        let store = Store(name: name, emoji: "🛒", colorHex: "#000000", categories: categories)
        if let id { store.id = id }
        store.isActive = active
        container.mainContext.insert(store)
        try container.mainContext.save()
        return store
    }

    @discardableResult
    static func item(_ name: String, in store: Store?, completed: Bool = false, container: ModelContainer) throws -> ShoppingItem {
        let item = ShoppingItem(name: name, store: store)
        container.mainContext.insert(item)
        item.store = store
        item.isCompleted = completed
        try container.mainContext.save()
        return item
    }

    static func items(in container: ModelContainer) throws -> [ShoppingItem] {
        try container.mainContext.fetch(FetchDescriptor<ShoppingItem>()).sorted { ($0.name, $0.id.uuidString) < ($1.name, $1.id.uuidString) }
    }

    /// Der rohe Inhalt eines Schlüssels als Text, gleich in welcher Form er abgelegt ist; leer, wenn nichts da ist.
    static func raw(_ defaults: UserDefaults, _ key: String) -> String {
        switch defaults.object(forKey: key) {
        case let data as Data: return String(decoding: data, as: UTF8.self)
        case let text as String: return text
        case .some(let other): return String(describing: other)
        case .none: return ""
        }
    }
}

/// Issue #293 (Epic #279, A6): der Abhol-Lauf nach `docs/specs/services/claude-auftraege-abholen.md`, jede Zeile der
/// Tabelle „Fehlerverhalten des Abholens“. Der echte Dienst, die echte App-Gruppe und der echte Schlüsselbund werden
/// nie angesprochen.
@MainActor final class OrderPullerTests: XCTestCase {
    typealias Reply = OrderWire.Reply
    typealias Status = AccountState.Status
    typealias FakeKeychain = KeychainSessionStoreTests.FakeKeychain

    private var container: ModelContainer!
    private var suiteName = ""
    private var defaults: UserDefaults!
    private var triggers: [TranscriptTrigger] = []
    private let deviceID = UUID()
    /// Wie oft der Abholer die Installations-Kennung gelesen hat.
    private var deviceCalls = 0

    override func setUp() async throws {
        container = try TranscriptFixtures.container()
        suiteName = "test.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        deviceCalls = 0
    }

    override func tearDown() async throws {
        triggers.forEach { $0.stop() }
        triggers = []
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        container = nil
    }

    private var ledger: OrderLedger { OrderLedger(defaults: defaults) }

    /// Abholer am Fake-Dienst; ohne `execute` läuft die echte Ausführung auf dem Container des Tests (ohne Abgleich).
    private func make(
        _ wire: OrderWire, token: String? = "T1", execute: (@MainActor (Data) -> OrderExecution)? = nil,
        device: (() throws -> UUID)? = nil
    ) -> (OrderPuller, AccountState, InMemorySessionStore) {
        let store = InMemorySessionStore(token: token)
        let account = AccountState(client: ServiceClient(baseURL: OrderFixtures.base, transport: wire), store: store)
        let executor = OrderExecutor(container: container, ledger: ledger, push: { _ in })
        let puller = OrderPuller(
            account: account, execute: execute ?? { executor.execute($0) },
            device: device ?? { [unowned self] in
                self.deviceCalls += 1
                return self.deviceID
            }
        )
        return (puller, account, store)
    }

    private func results(_ wire: OrderWire) async throws -> [OrderFixtures.Result] {
        try await wire.sent(OrderWire.result).map { try OrderFixtures.result(try XCTUnwrap($0.httpBody)) }
    }

    private func sameDevice(_ request: URLRequest, _ id: UUID, _ label: String = "", line: UInt = #line) {
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Device")?.uppercased(), id.uuidString.uppercased(), label, line: line)
    }

    /// Wartet mit Frist auf eine Bedingung am Fake-Dienst.
    private func waitUntil(
        _ what: String, timeout: Duration = .seconds(8), line: UInt = #line, _ condition: () async -> Bool
    ) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while !(await condition()) {
            guard clock.now < deadline else { return XCTFail("Frist abgelaufen: \(what)", line: line) }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    // MARK: A6-T1 – Lieferprobe: die fünf Zeilen der beiden gültigen Beispiele (AC-1)

    func testA6T1_DeliveryProbeFiveLinesLandInTheRightStoresAndEachOrderIsReportedDone() async throws {
        let rewe = try OrderFixtures.store("Rewe", in: container)
        let drugstore = try OrderFixtures.store(
            "dm", id: OrderFixtures.exampleStoreID, categories: Category.drugstore, in: container
        )
        // Kaufdatensätze ordnen jede Zeile ohne `storeID` eindeutig zu (Stufe Kaufhistorie, unabhängig von Stichwortlisten).
        let names = ["Hackfleisch", "Tomaten", "Lasagneplatten", "Milch"]
        for name in names {
            for _ in 0..<2 { container.mainContext.insert(PurchaseRecord(itemName: name, storeName: "Rewe")) }
        }
        try container.mainContext.save()
        let records = try container.mainContext.fetch(FetchDescriptor<PurchaseRecord>())
        for name in names {
            XCTAssertEqual(
                AssignmentService.assign(itemName: name, to: [rewe, drugstore], purchaseRecords: records)?.id, rewe.id,
                "Vorbedingung: \(name) ist nicht eindeutig Rewe zugeordnet"
            )
        }

        let withStore = try OrderFixtures.contract("valid/order-add_items-mit-laden.json")
        let fourLines = try OrderFixtures.contract("valid/order-add_items.json")
        let wire = OrderWire(claim: [.body(withStore), .body(fourLines)])
        let (puller, account, _) = make(wire)

        let ending = await puller.pull()

        XCTAssertEqual(ending, .done)
        XCTAssertEqual(account.status, .signedIn)
        let paths = await wire.paths
        XCTAssertEqual(paths, [OrderWire.claim, OrderWire.result, OrderWire.claim, OrderWire.result, OrderWire.claim])

        let items = try OrderFixtures.items(in: container)
        XCTAssertEqual(items.map(\.name), ["Hackfleisch", "Lasagneplatten", "Milch", "Tomaten", "Zahnseide"])
        func item(_ name: String) throws -> ShoppingItem { try XCTUnwrap(items.first { $0.name == name }, name) }
        let expected: [(String, UUID, Double, String, String)] = [
            ("Zahnseide", drugstore.id, 1, "1", ""), ("Hackfleisch", rewe.id, 500, "500", "g"),
            ("Tomaten", rewe.id, 2, "2", "Dosen"), ("Lasagneplatten", rewe.id, 1, "1", ""), ("Milch", rewe.id, 1, "1", ""),
        ]
        for (name, storeID, amount, quantity, unit) in expected {
            let found = try item(name)
            XCTAssertEqual(found.store?.id, storeID, name)
            XCTAssertEqual(found.quantityAmount, amount, name)
            XCTAssertEqual(found.quantity, quantity, name)
            XCTAssertEqual(found.unit, unit, name)
            XCTAssertFalse(found.isCompleted, name)
        }

        let sent = await wire.sent(OrderWire.result)
        XCTAssertEqual(sent.count, 2)
        for request in sent {
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer T1")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
            sameDevice(request, deviceID)
        }
        let reported = try await results(wire)
        guard reported.count == 2 else { return }
        XCTAssertEqual(reported[0].orderID, "0D0E0000-0000-4000-8000-000000000002")
        XCTAssertEqual(reported[1].orderID, "0D0E0000-0000-4000-8000-000000000001")
        XCTAssertEqual(reported.map(\.outcome), ["done", "done"])
        let zahnseide = try item("Zahnseide")
        XCTAssertEqual(reported[0].lines, [
            OrderFixtures.Line(lineID: "11AE0000-0000-4000-8000-000000000005", outcome: "added",
                               itemID: zahnseide.id.uuidString, storeID: drugstore.id.uuidString),
        ])
        var fourLinesExpected: [OrderFixtures.Line] = []
        for (index, name) in names.enumerated() {
            fourLinesExpected.append(OrderFixtures.Line(
                lineID: "11AE0000-0000-4000-8000-00000000000\(index + 1)", outcome: "added",
                itemID: try item(name).id.uuidString, storeID: rewe.id.uuidString
            ))
        }
        XCTAssertEqual(reported[1].lines, fourLinesExpected)
        for request in await wire.sent(OrderWire.claim) { sameDevice(request, deviceID) }
    }

    // MARK: A6-T6 – Installations-Kennung (AC-8)

    func testA6T6_DeviceIdentityIsCreatedOnceUnderItsOwnServiceAndNeverReplaced() async throws {
        XCTAssertEqual(DeviceIdentity.service, "com.johannesemmrich.Restock.claude.device")
        XCTAssertNotEqual(DeviceIdentity.service, KeychainQuery.service)
        let keychain = FakeKeychain()
        let wire = OrderWire()
        let (puller, _, _) = make(wire, device: {
            try DeviceIdentity.current(store: KeychainSessionStore(operations: keychain, service: DeviceIdentity.service))
        })

        let first = await puller.pull()
        let second = await puller.pull()

        XCTAssertEqual([first, second], [.done, .done])
        XCTAssertEqual(keychain.ops.filter { $0 == .add }.count, 1, "die Kennung wurde nicht genau einmal angelegt")
        XCTAssertFalse(keychain.ops.contains(.update), "die Kennung wurde ersetzt")
        XCTAssertFalse(keychain.ops.contains(.delete), "die Kennung wurde gelöscht")
        for (op, query) in zip(keychain.ops, keychain.queries) {
            XCTAssertEqual(query[kSecAttrService as String] as? String, DeviceIdentity.service, "\(op)")
            XCTAssertNil(query[kSecAttrSynchronizable as String], "\(op)")
        }
        let add = try XCTUnwrap(zip(keychain.ops, keychain.queries).first { $0.0 == .add }?.1)
        XCTAssertEqual(add[kSecAttrAccessible as String] as? String, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
        let stored = try XCTUnwrap(UUID(uuidString: String(decoding: try XCTUnwrap(keychain.storedData), as: UTF8.self)))
        let claims = await wire.sent(OrderWire.claim)
        XCTAssertEqual(claims.count, 2)
        for claim in claims { sameDevice(claim, stored) }
    }

    func testA6T6b_UnreadableOrBrokenDeviceIdentityStopsWithoutAnyRequestAndIsNeverOverwritten() async throws {
        let broken = Data("keine-uuid".utf8)
        let cases: [(String, FakeKeychain)] = [
            ("keine UUID", FakeKeychain(stored: broken)),
            ("Lesefehler -34018", FakeKeychain(stored: broken, forced: [.copy: errSecMissingEntitlement])),
            ("Schreibfehler", FakeKeychain(forced: [.add: errSecMissingEntitlement])),
        ]
        for (label, keychain) in cases {
            let before = keychain.storedData
            let store = KeychainSessionStore(operations: keychain, service: DeviceIdentity.service)
            XCTAssertThrowsError(try DeviceIdentity.current(store: store), label)
            let wire = OrderWire(claim: [.body(OrderFixtures.order(["Milch"]).data)])
            let (puller, account, _) = make(wire, device: { try DeviceIdentity.current(store: store) })
            let ending = await puller.pull()
            XCTAssertEqual(ending, .stopped(.deviceIdentity), label)
            XCTAssertEqual(account.status, .signedIn, label)
            let sent = await wire.requests.count
            XCTAssertEqual(sent, 0, label)
            XCTAssertEqual(keychain.storedData, before, "\(label): der Eintrag wurde verändert")
            XCTAssertFalse(keychain.ops.contains(.update) || keychain.ops.contains(.delete), label)
        }
        XCTAssertEqual(try OrderFixtures.items(in: container).count, 0)
    }

    // MARK: A6-T23 – 401 beendet die Sitzung

    func testA6T23_UnauthorizedOnClaimEndsTheSessionAndLaterPullsStaySilent() async throws {
        let wire = OrderWire(claim: [.status(401), .body(OrderFixtures.order(["Milch"]).data)])
        let (puller, account, store) = make(wire)
        let first = await puller.pull()
        XCTAssertEqual(first, .stopped(.unauthorized))
        XCTAssertEqual(account.status, .signedOut)
        XCTAssertNil(store.token)
        for _ in 0..<3 {
            let later = await puller.pull()
            XCTAssertEqual(later, .notSignedIn)
        }
        let sent = await wire.requests.count
        XCTAssertEqual(sent, 1)
        XCTAssertEqual(try OrderFixtures.items(in: container).count, 0)
    }

    func testA6T23b_UnauthorizedOnResultEndsTheSessionAndKeepsTheLedger() async throws {
        let order = OrderFixtures.order(["Milch"])
        let wire = OrderWire(claim: [.body(order.data), .body(OrderFixtures.order(["Brot"]).data)], result: [.status(401)])
        let (puller, account, store) = make(wire)
        let first = await puller.pull()
        XCTAssertEqual(first, .stopped(.unauthorized))
        XCTAssertEqual(account.status, .signedOut)
        XCTAssertNil(store.token)
        let items = try OrderFixtures.items(in: container)
        XCTAssertEqual(items.map(\.name), ["Milch"], "die lokale Änderung bleibt")
        XCTAssertTrue(
            OrderFixtures.raw(defaults, OrderLedger.ledgerKey).uppercased().contains(order.lines[0].uuidString),
            "das Ledger hat die Zeile verloren"
        )
        XCTAssertEqual(ledger.addedItems(), Set(items.map(\.id)))
        let later = await puller.pull()
        XCTAssertEqual(later, .notSignedIn)
        let paths = await wire.paths
        XCTAssertEqual(paths, [OrderWire.claim, OrderWire.result])
    }

    // MARK: A6-T24 – 409 beim Melden: Ergebnis fallen lassen, weiter abholen

    func testA6T24_RefusedResultIsDroppedAndTheNextOrdersAreStillPulled() async throws {
        let orders = [OrderFixtures.order(["Milch"]), OrderFixtures.order(["Brot"]), OrderFixtures.order(["Butter"])]
        let wire = OrderWire(claim: orders.map { .body($0.data) }, result: [.status(409)])
        let (puller, account, _) = make(wire)
        let ending = await puller.pull()
        XCTAssertEqual(ending, .done)
        XCTAssertEqual(account.status, .signedIn)
        let paths = await wire.paths
        XCTAssertEqual(paths, [
            OrderWire.claim, OrderWire.result, OrderWire.claim, OrderWire.result, OrderWire.claim, OrderWire.result,
            OrderWire.claim,
        ])
        XCTAssertEqual(try OrderFixtures.items(in: container).map(\.name), ["Brot", "Butter", "Milch"])
        XCTAssertTrue(
            OrderFixtures.raw(defaults, OrderLedger.ledgerKey).uppercased().contains(orders[0].lines[0].uuidString),
            "das Ledger hat die Zeile des abgewiesenen Ergebnisses verloren"
        )
        let reported = try await results(wire)
        XCTAssertEqual(reported.map(\.orderID), orders.map(\.id.uuidString))
        XCTAssertEqual(reported.map(\.outcome), ["done", "done", "done"])
    }

    // MARK: A6-T25 – 429: Durchgang endet, keine Wiederholung

    func testA6T25_TooManyRequestsEndsThePassWithoutRetry() async throws {
        let onClaim = OrderWire(claim: [.status(429), .body(OrderFixtures.order(["Milch"]).data)])
        let (first, account, _) = make(onClaim)
        let claimEnding = await first.pull()
        XCTAssertEqual(claimEnding, .stopped(.tooManyRequests))
        XCTAssertEqual(account.status, .signedIn)
        var paths = await onClaim.paths
        XCTAssertEqual(paths, [OrderWire.claim])

        let onResult = OrderWire(
            claim: [.body(OrderFixtures.order(["Milch"]).data), .body(OrderFixtures.order(["Brot"]).data)],
            result: [.status(429)]
        )
        let (second, _, _) = make(onResult)
        let resultEnding = await second.pull()
        XCTAssertEqual(resultEnding, .stopped(.tooManyRequests))
        paths = await onResult.paths
        XCTAssertEqual(paths, [OrderWire.claim, OrderWire.result])
        try await Task.sleep(for: .milliseconds(200))
        paths = await onResult.paths
        XCTAssertEqual(paths.count, 2, "nach dem 429 ging noch etwas hinaus")
    }

    // MARK: A6-T26 – 5xx und Netz

    func testA6T26_ServerErrorAndOfflineEndThePassOnClaimAndOnResult() async throws {
        let cases: [(Reply, OrderPuller.Reason)] = [
            (.status(500), .serverError), (.status(503), .serverError), (.offline, .unavailable),
        ]
        for (reply, reason) in cases {
            let onClaim = OrderWire(claim: [reply, .body(OrderFixtures.order(["Milch"]).data)])
            let (first, account, store) = make(onClaim)
            let claimEnding = await first.pull()
            XCTAssertEqual(claimEnding, .stopped(reason), "claim \(reply)")
            XCTAssertEqual(account.status, .signedIn, "claim \(reply)")
            XCTAssertEqual(store.token, "T1", "claim \(reply)")
            var sent = await onClaim.requests.count
            XCTAssertEqual(sent, 1, "claim \(reply)")

            let onResult = OrderWire(
                claim: [.body(OrderFixtures.order(["Milch \(reason)"]).data), .body(OrderFixtures.order(["Brot"]).data)],
                result: [reply]
            )
            let (second, _, _) = make(onResult)
            let resultEnding = await second.pull()
            XCTAssertEqual(resultEnding, .stopped(reason), "result \(reply)")
            sent = await onResult.requests.count
            XCTAssertEqual(sent, 2, "result \(reply)")
        }
    }

    func testA6T26b_AfterAFailedReportTheRedeliveredOrderReportsTheSameResultFromTheLedger() async throws {
        let order = OrderFixtures.order(["Milch", "2 Dosen Tomaten"])
        let wire = OrderWire(claim: [.body(order.data), .body(order.data)], result: [.offline])
        let (puller, _, _) = make(wire)
        let first = await puller.pull()
        XCTAssertEqual(first, .stopped(.unavailable))
        XCTAssertEqual(try OrderFixtures.items(in: container).count, 2, "der Auftrag bleibt ausgeführt")

        let second = await puller.pull()
        XCTAssertEqual(second, .done)
        XCTAssertEqual(try OrderFixtures.items(in: container).count, 2, "die Wiederholung hat einen zweiten Artikel angelegt")
        let sent = await wire.sent(OrderWire.result)
        XCTAssertEqual(sent.count, 2)
        guard sent.count == 2 else { return }
        XCTAssertEqual(sent[0].httpBody, sent[1].httpBody, "die Wiederholung meldet ein anderes Ergebnis")
        let reported = try OrderFixtures.result(try XCTUnwrap(sent[1].httpBody))
        XCTAssertEqual(reported.lines.map(\.outcome), ["added", "added"])
        XCTAssertEqual(Set(reported.lines.compactMap(\.itemID)), Set(try OrderFixtures.items(in: container).map(\.id.uuidString)))
    }

    // MARK: A6-T27 – sonstige Antworten

    func testA6T27_OtherAnswersStopAsServiceErrorWithoutAnotherRequest() async throws {
        for reply in [Reply.status(409), .status(400), .status(415), .status(302), .unknown, .invalid] {
            let wire = OrderWire(claim: [reply, .body(OrderFixtures.order(["Milch"]).data)])
            let (puller, account, _) = make(wire)
            let ending = await puller.pull()
            XCTAssertEqual(ending, .stopped(.serviceError), "claim \(reply)")
            XCTAssertEqual(account.status, .signedIn, "claim \(reply)")
            let sent = await wire.requests.count
            XCTAssertEqual(sent, 1, "claim \(reply)")
        }
        let onResult = OrderWire(
            claim: [.body(OrderFixtures.order(["Milch"]).data), .body(OrderFixtures.order(["Brot"]).data)],
            result: [.status(400)]
        )
        let (puller, _, _) = make(onResult)
        let ending = await puller.pull()
        XCTAssertEqual(ending, .stopped(.serviceError))
        let paths = await onResult.paths
        XCTAssertEqual(paths, [OrderWire.claim, OrderWire.result])

        let cancelled = OrderWire(claim: [.cancel])
        let (afterCancel, _, _) = make(cancelled)
        let cancelEnding = await afterCancel.pull()
        XCTAssertEqual(cancelEnding, .stopped(.cancelled))
        let cancelSent = await cancelled.requests.count
        XCTAssertEqual(cancelSent, 1)
    }

    // MARK: A6-T28 – Kennung unlesbar: keine Anfrage; lesbar: der claim geht hinaus

    func testA6T28_UnreadableDeviceIdentitySendsNothingAndTheNextPullGoesOut() async throws {
        struct Unreadable: Error {}
        var readable = false
        let id = deviceID
        let wire = OrderWire()
        let (puller, account, _) = make(wire, device: {
            guard readable else { throw Unreadable() }
            return id
        })
        let first = await puller.pull()
        XCTAssertEqual(first, .stopped(.deviceIdentity))
        XCTAssertEqual(account.status, .signedIn)
        var sent = await wire.requests.count
        XCTAssertEqual(sent, 0, "trotz unlesbarer Kennung ging eine Anfrage hinaus")

        readable = true
        let second = await puller.pull()
        XCTAssertEqual(second, .done)
        let claims = await wire.sent(OrderWire.claim)
        sent = await wire.requests.count
        XCTAssertEqual(sent, 1)
        XCTAssertEqual(claims.count, 1)
        if let claim = claims.first { sameDevice(claim, id) }
    }

    // MARK: A6-T29 – Obergrenze 15

    func testA6T29_AtMostFifteenOrdersPerPassTheRestFollowsWithTheNextPull() async throws {
        XCTAssertEqual(OrderPuller.maxOrdersPerPass, 15)
        let wire = OrderWire(claim: (0..<20).map { .body(Data("auftrag-\($0)".utf8)) })
        var executed: [Data] = []
        let (puller, _, _) = make(wire, execute: { body in
            executed.append(body)
            return .report(Data("ergebnis-".utf8) + body)
        })

        let first = await puller.pull()
        XCTAssertEqual(first, .limitReached)
        var claims = await wire.sent(OrderWire.claim).count
        var reported = await wire.sent(OrderWire.result)
        XCTAssertEqual(claims, 15, "ein 16. claim ging hinaus")
        XCTAssertEqual(reported.count, 15)
        XCTAssertEqual(executed.count, 15)
        XCTAssertEqual(reported.map(\.httpBody), (0..<15).map { Data("ergebnis-auftrag-\($0)".utf8) })

        let second = await puller.pull()
        XCTAssertEqual(second, .done)
        claims = await wire.sent(OrderWire.claim).count
        reported = await wire.sent(OrderWire.result)
        XCTAssertEqual(claims, 15 + 6, "fünf Aufträge und ein leerer claim")
        XCTAssertEqual(reported.count, 20)
        XCTAssertEqual(executed.count, 20)
    }

    // MARK: A6-T30 – eigene Sperre

    func testA6T30_ASecondPullDuringAPassIsBusyAndTheLockFallsInEveryEnding() async throws {
        for reply in [Reply.status(204), .status(500), .body(OrderFixtures.order(["Milch"]).data)] {
            let wire = OrderWire(claim: [reply])
            let (puller, _, _) = make(wire, execute: { _ in .skip })
            await wire.onNext(OrderWire.claim) {
                let second = await puller.pull()
                XCTAssertEqual(second, .busy, "\(reply)")
                let sent = await wire.requests.count
                XCTAssertEqual(sent, 1, "\(reply): der zweite Aufruf hat eine Anfrage gesendet")
            }
            let first = await puller.pull()
            XCTAssertNotEqual(first, .busy, "\(reply)")
            let after = await puller.pull()
            XCTAssertEqual(after, .done, "\(reply): die Sperre ist nach dem Ende nicht gefallen")
        }
    }

    // MARK: A6-T31 – ohne Sitzung

    func testA6T31_WithoutASessionNothingIsSentAndTheDeviceIdentityIsNotTouched() async throws {
        func check(_ puller: OrderPuller, _ wire: OrderWire, _ label: String) async {
            let before = await wire.requests.count
            let ending = await puller.pull()
            XCTAssertEqual(ending, .notSignedIn, label)
            let after = await wire.requests.count
            XCTAssertEqual(after, before, label)
            XCTAssertEqual(deviceCalls, 0, "\(label): die Kennungs-Ablage wurde berührt")
        }

        let outWire = OrderWire()
        let (signedOut, outAccount, _) = make(outWire, token: nil)
        XCTAssertEqual(outAccount.status, .signedOut)
        await check(signedOut, outWire, "signedOut")

        let signingWire = OrderWire()
        let (signing, signingAccount, _) = make(signingWire, token: nil)
        _ = try signingAccount.beginSignIn()
        await check(signing, signingWire, "signingIn")
        XCTAssertEqual(signingAccount.status, .signingIn)

        for (code, status) in [(401, Status.notAllowed), (503, .retryLater)] {
            let wire = OrderWire(other: ["/auth/apple": [.status(code)]])
            let (puller, account, _) = make(wire, token: nil)
            _ = try account.beginSignIn()
            await account.completeSignIn(identityToken: "id", code: "c")
            XCTAssertEqual(account.status, status)
            await check(puller, wire, "\(status)")
            XCTAssertEqual(account.status, status)
        }

        let deleteWire = OrderWire()
        let (deleting, deletingAccount, _) = make(deleteWire)
        await deleteWire.onNext("/auth/delete") {
            XCTAssertEqual(deletingAccount.status, .deleting)
            let ending = await deleting.pull()
            XCTAssertEqual(ending, .notSignedIn, "deleting")
            XCTAssertEqual(self.deviceCalls, 0, "deleting")
        }
        await deletingAccount.deleteAccount()
        let deleteSent = await deleteWire.requests.count
        XCTAssertEqual(deleteSent, 1, "nur der Lösch-Request")
    }

    func testA6T31b_UnreadableSessionStoreStopsWithoutSigningOutAndAnEmptyStoreSignsOut() async throws {
        let wire = OrderWire()
        let (puller, account, store) = make(wire)
        store.failNext(load: true)
        let first = await puller.pull()
        XCTAssertEqual(first, .stopped(.sessionUnreadable))
        XCTAssertEqual(account.status, .signedIn)
        XCTAssertEqual(store.token, "T1")
        var sent = await wire.requests.count
        XCTAssertEqual(sent, 0)

        let second = await puller.pull()
        XCTAssertEqual(second, .done, "nach dem Lesefehler läuft der nächste Durchgang")

        try store.clear()
        let third = await puller.pull()
        XCTAssertEqual(third, .notSignedIn)
        XCTAssertEqual(account.status, .signedOut)
        sent = await wire.requests.count
        XCTAssertEqual(sent, 1, "nur der claim des zweiten Durchgangs")
    }

    // MARK: A6-T32 – noch nicht ausführbare Art (AC-10)

    private static let otherKinds = [
        "valid/order-check_off.json", "valid/order-uncheck.json", "valid/order-update_item.json",
        "valid/order-move_item.json", "valid/order-withdraw_item.json",
    ]

    func testA6T32_TheFiveOtherKindsAreNeitherReportedNorExecutedAndThePassGoesOn() async throws {
        let existing = try OrderFixtures.item("Bestand", in: nil, container: container)
        let modified = existing.lastModified
        let others = try Self.otherKinds.map { Reply.body(try OrderFixtures.contract($0)) }
        let order = OrderFixtures.order(["Milch"])
        let wire = OrderWire(claim: others + [.body(order.data)])
        let (puller, _, _) = make(wire)

        let ending = await puller.pull()

        XCTAssertEqual(ending, .done)
        let paths = await wire.paths
        XCTAssertEqual(paths, Array(repeating: OrderWire.claim, count: 6) + [OrderWire.result, OrderWire.claim])
        let reported = try await results(wire)
        XCTAssertEqual(reported.map(\.orderID), [order.id.uuidString], "für eine der fünf Arten wurde ein Ergebnis gesendet")
        XCTAssertEqual(reported.first?.outcome, "done")
        let items = try OrderFixtures.items(in: container)
        XCTAssertEqual(items.map(\.name), ["Bestand", "Milch"])
        XCTAssertEqual(existing.lastModified, modified)
        XCTAssertFalse(existing.isCompleted)
    }

    func testA6T32b_TheFiveOtherKindsCountTowardsTheLimit() async throws {
        let others = try Self.otherKinds.map { Reply.body(try OrderFixtures.contract($0)) }
        let wire = OrderWire(claim: others + others + others + [.body(OrderFixtures.order(["Milch"]).data)])
        let (puller, _, _) = make(wire)
        let first = await puller.pull()
        XCTAssertEqual(first, .limitReached)
        var paths = await wire.paths
        XCTAssertEqual(paths, Array(repeating: OrderWire.claim, count: 15))
        XCTAssertEqual(try OrderFixtures.items(in: container).count, 0)

        let second = await puller.pull()
        XCTAssertEqual(second, .done)
        paths = await wire.paths
        XCTAssertEqual(Array(paths.dropFirst(15)), [OrderWire.claim, OrderWire.result, OrderWire.claim])
        XCTAssertEqual(try OrderFixtures.items(in: container).map(\.name), ["Milch"])
    }

    func testA6T32c_AKindOutsideTheSixIsReportedRejectedInvalid() async throws {
        let wire = OrderWire(claim: [.body(try OrderFixtures.contract("invalid/order-create_store.json"))])
        let (puller, _, _) = make(wire)
        let ending = await puller.pull()
        XCTAssertEqual(ending, .done)
        let reported = try await results(wire)
        XCTAssertEqual(reported, [
            .init(orderID: "0D0E0000-0000-4000-8000-000000000024", outcome: "rejected", reason: "invalid", lines: []),
        ])
        XCTAssertEqual(try container.mainContext.fetch(FetchDescriptor<Store>()).count, 0)
        XCTAssertEqual(try OrderFixtures.items(in: container).count, 0)
    }

    // MARK: A6-T37 – echter Startweg: senden, abholen, melden, neue Abschrift mit addedByClaude (AC-3, AC-11)

    func testA6T37_StartForAppSendsThenPullsAndTheNextTranscriptMarksTheNewItem() async throws {
        try TranscriptFixtures.addItem("Brot", to: container)
        let order = OrderFixtures.order(["Milch"])
        let wire = OrderWire(claim: [.body(order.data)])
        let account = AccountState(
            client: ServiceClient(baseURL: OrderFixtures.base, transport: wire), store: InMemorySessionStore(token: "T1")
        )
        let id = deviceID
        // `ledger` und `device` sind die Naht des Startwegs: ohne sie schriebe der Test in die echte App-Gruppe und
        // den echten Schlüsselbund.
        let trigger = try XCTUnwrap(
            TranscriptTrigger.startForApp(container: container, account: account, ledger: ledger, device: { id })
        )
        triggers.append(trigger)

        try await waitUntil("zweite Abschrift nach dem Auftrag") { await wire.sent(OrderWire.transcript).count >= 2 }
        try await Task.sleep(for: .milliseconds(600))

        // Seit A8 (#295) meldet der Startweg nach der Anmeldung auch das Gerät, sobald der Simulator ein APNs-Token liefert;
        // das prüfen DeviceRegistrationTests und PushWakeUpTests, hier zählen nur Abschrift und Aufträge.
        let paths = await wire.paths.filter { $0 != "/app/device" }
        XCTAssertEqual(paths, [OrderWire.transcript, OrderWire.claim, OrderWire.result, OrderWire.claim, OrderWire.transcript])
        let transcripts = try await wire.sent(OrderWire.transcript).map { try ClaudeTranscript.decode(try XCTUnwrap($0.httpBody)) }
        guard transcripts.count == 2 else { return }
        XCTAssertEqual(transcripts[0].items.map(\.name), ["Brot"])
        XCTAssertEqual(transcripts[0].items.map(\.addedByClaude), [false])
        let marks = Dictionary(uniqueKeysWithValues: transcripts[1].items.map { ($0.name, $0.addedByClaude) })
        XCTAssertEqual(marks, ["Brot": false, "Milch": true])
        let reported = try await results(wire)
        XCTAssertEqual(reported.map(\.orderID), [order.id.uuidString])
        XCTAssertEqual(reported.first?.lines.map(\.outcome), ["added"])
        XCTAssertEqual(account.status, .signedIn)

        // stop() räumt auf: der nächste Start bekommt eine frische Instanz.
        trigger.stop()
        let other = AccountState(
            client: ServiceClient(baseURL: OrderFixtures.base, transport: OrderWire()), store: InMemorySessionStore()
        )
        let second = try XCTUnwrap(
            TranscriptTrigger.startForApp(container: container, account: other, ledger: ledger, device: { id })
        )
        triggers.append(second)
        XCTAssertFalse(second === trigger, "stop() hat die statische Instanz nicht freigegeben")
    }

    // MARK: A6-T38 – Quelltextprüfung (AC-14, AC-15, AC-16, AC-17)

    func testA6T38_LogLinesNameOnlyCasesAndTheNewFilesKeepTheirBoundaries() throws {
        let forbidden = try NSRegularExpression(
            pattern: #"\\\(\s*(error\b|String\(describing:\s*error\)|[^)]*(localizedDescription|token|body|data|url|request|order|line|text|\.name\b|itemName|storeName|item\b|store\b|uuid|device|identity|\bid\b))"#,
            options: [.caseInsensitive]
        )
        let executor = try OrderFixtures.source("OrderExecutor.swift"), puller = try OrderFixtures.source("OrderPuller.swift")
        var loggerLines = 0
        for (name, text) in [("OrderExecutor.swift", executor), ("OrderPuller.swift", puller)] {
            for line in text.components(separatedBy: "\n") where line.contains("logger.") {
                loggerLines += 1
                XCTAssertNil(forbidden.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)), "\(name): \(line)")
            }
            for needle in ["developerMode", "CommandLine", "launchArguments", "@Model", "ServiceClient(", "KeychainQuery.service"] {
                XCTAssertFalse(text.contains(needle), "\(name) enthält \(needle)")
            }
        }
        XCTAssertGreaterThan(loggerLines, 0, "kein Ausgang wird protokolliert")
        XCTAssertTrue(puller.contains(#"category: "claude-orders""#), "Protokoll-Kategorie fehlt")
        XCTAssertTrue(puller.contains("logger."), "der Abholer protokolliert den Ausgang nicht")

        // Die Sitzungsablage wird nicht gelesen: nur die Kennungs-Ablage mit eigenem Dienstnamen.
        for needle in ["SessionStoring", "KeychainSessionStore", ".load("] {
            XCTAssertFalse(executor.contains(needle), "OrderExecutor.swift enthält \(needle)")
        }
        for line in puller.components(separatedBy: "\n") where line.contains("KeychainSessionStore(") {
            XCTAssertTrue(line.contains("service: DeviceIdentity.service") || line.contains("service: service"), line)
        }
        XCTAssertLessThanOrEqual(puller.components(separatedBy: "SessionStoring").count - 1, 1, "mehr als die Kennungs-Ablage")
        XCTAssertLessThanOrEqual(puller.components(separatedBy: ".load(").count - 1, 1, "mehr als ein Lesen der Kennungs-Ablage")

        // AC-14: kein `await` zwischen Prüfen und Speichern, die Ausführung ist synchron.
        let code = executor.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
        XCTAssertFalse(code.contains { $0.contains("await ") }, "OrderExecutor.swift wartet zwischen Prüfen und Speichern")
        XCTAssertTrue(code.contains { $0.contains("rollback()") }, "kein rollback() bei gescheitertem Speichern")
    }
}
