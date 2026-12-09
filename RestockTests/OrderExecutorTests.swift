// Testmuster aus henemm/loose-ends (Stand df675ef, LooseEndsTests/OrderExecutorTests.swift), angepasst für Restock (Issue #293, mit #294: execute ist async, Formprüfung aller sechs Arten, kein .skip): XCTest, Ausführung add_items, Doppelte-Regel je Laden, Zeilen-Ledger und Kennungsliste in eigener UserDefaults-Suite.
import CloudKit
import SwiftData
import XCTest
@testable import Restock

/// Issue #293 (Epic #279, A6): Formprüfung, Ausführung `add_items`, Doppelte-Regel, Ledger und Kennungsliste nach
/// `docs/specs/services/claude-auftraege-abholen.md`. In-Memory-Container ohne CloudKit, eigene `UserDefaults`-Suite;
/// die echte App-Gruppe wird nie beschrieben.
@MainActor final class OrderExecutorTests: XCTestCase {
    typealias Line = OrderFixtures.Line

    /// Zeichnet jedes Schreiben der Ablage auf (Reihenfolge von Kennungsliste und Ledger, A6-T20).
    final class RecordingDefaults: UserDefaults, @unchecked Sendable {
        var onSet: ((String) -> Void)?

        override func set(_ value: Any?, forKey defaultName: String) {
            onSet?(defaultName)
            super.set(value, forKey: defaultName)
        }
    }

    /// Reihenfolge der Schritte einer Ausführung: `save`, die geschriebenen Schlüssel, `push`.
    final class Trace: @unchecked Sendable { var events: [String] = [] }

    struct SaveFailed: Error {}

    private var container: ModelContainer!
    private var suiteName = ""
    private var defaults: RecordingDefaults!
    private var nowValue = ISO8601DateFormatter().date(from: "2026-12-07T09:00:00Z")!
    private var failSave = false
    private var trace = Trace()
    /// Je Aufruf der Abgleich-Naht die Kennungen der übergebenen Läden.
    private var pushed: [[UUID]] = []
    private var sharedStoreIDs: [UUID] = []
    private var shareIDs: [String] = []
    private var originalService: SharedStoreService?
    private var originalContext: ModelContext?

    private let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    override func setUp() async throws {
        container = try TranscriptFixtures.container()
        suiteName = "test.\(UUID().uuidString)"
        defaults = try XCTUnwrap(RecordingDefaults(suiteName: suiteName))
        let trace = Trace()
        self.trace = trace
        defaults.onSet = { key in
            if [OrderLedger.ledgerKey, OrderLedger.addedKey].contains(key) { trace.events.append(key) }
        }
        failSave = false
        pushed = []
        originalService = SyncCoordinator.shared.sharedStoreService
        originalContext = SyncCoordinator.shared.modelContext
    }

    override func tearDown() async throws {
        if let originalService { SyncCoordinator.shared.sharedStoreService = originalService }
        SyncCoordinator.shared.modelContext = originalContext
        let standard = UserDefaults.standard
        for id in shareIDs {
            standard.removeObject(forKey: "lastSync_\(id)")
            standard.removeObject(forKey: "deletedTombstones_\(id)")
        }
        for id in sharedStoreIDs {
            for prefix in ["shareID_", "members_", "isSharedByMe_"] { standard.removeObject(forKey: "\(prefix)\(id.uuidString)") }
        }
        shareIDs = []
        sharedStoreIDs = []
        defaults.onSet = nil
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        container = nil
    }

    // MARK: - Hilfen

    private var ledger: OrderLedger { OrderLedger(defaults: defaults) }

    /// Die Ausführung mit Uhr, Speicher-Naht und aufzeichnender Abgleich-Naht des Tests; `realPush` nimmt die
    /// Vorgabe (`SyncCoordinator.shared.pushInBackground`).
    private func executor(realPush: Bool = false) -> OrderExecutor {
        let trace = self.trace
        let now: () -> Date = { [unowned self] in self.nowValue }
        let save: (ModelContext) throws -> Void = { [unowned self] context in
            if self.failSave { throw SaveFailed() }
            try context.save()
            trace.events.append("save")
        }
        if realPush { return OrderExecutor(container: container, ledger: ledger, now: now, save: save) }
        return OrderExecutor(container: container, ledger: ledger, now: now, save: save, push: { [unowned self] stores in
            trace.events.append("push")
            self.pushed.append(stores.compactMap { $0?.id })
        })
    }

    private func run(_ body: Data, line: UInt = #line) async throws -> OrderFixtures.Result {
        try OrderFixtures.report(await executor().execute(body), line: line)
    }

    private func store(
        _ name: String, id: UUID? = nil, categories: [String] = Category.grocery, active: Bool = true
    ) throws -> Store {
        try OrderFixtures.store(name, id: id, categories: categories, active: active, in: container)
    }

    @discardableResult
    private func item(_ name: String, in store: Store?, completed: Bool = false) throws -> ShoppingItem {
        try OrderFixtures.item(name, in: store, completed: completed, container: container)
    }

    private func items() throws -> [ShoppingItem] { try OrderFixtures.items(in: container) }

    /// Ledger und Kennungsliste, wie sie abgelegt sind: für „unverändert“.
    private func ledgerState() -> [String] {
        [
            OrderFixtures.raw(defaults, OrderLedger.ledgerKey), OrderFixtures.raw(defaults, OrderLedger.addedKey),
            ledger.addedItems().map(\.uuidString).sorted().joined(separator: ","),
        ]
    }

    /// Je Aufruf der Abgleich-Naht die Menge der Läden (ein Laden zählt je Aufruf einmal).
    private var pushedStores: [Set<UUID>] { pushed.map { Set($0) } }

    private func ledgerMentions(_ line: UUID) -> Bool {
        OrderFixtures.raw(defaults, OrderLedger.ledgerKey).uppercased().contains(line.uuidString)
    }

    private func orderID(of body: Data) throws -> String {
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        return try XCTUnwrap(object["id"] as? String)
    }

    /// Der Auftrag wird `rejected` gemeldet und lässt Container, Ledger und Kennungsliste unverändert.
    private func assertRejected(_ body: Data, _ reason: String, _ label: String, line: UInt = #line) async throws {
        let itemsBefore = try items().map(\.id), state = ledgerState()
        let storesBefore = try container.mainContext.fetch(FetchDescriptor<Store>()).count
        let result = try await run(body, line: line)
        XCTAssertEqual(result.outcome, "rejected", label, line: line)
        XCTAssertEqual(result.reason, reason, label, line: line)
        XCTAssertEqual(result.orderID, try orderID(of: body), label, line: line)
        XCTAssertEqual(result.lines, [], label, line: line)
        XCTAssertEqual(try items().map(\.id), itemsBefore, "\(label): Container verändert", line: line)
        XCTAssertEqual(try container.mainContext.fetch(FetchDescriptor<Store>()).count, storesBefore, label, line: line)
        XCTAssertFalse(container.mainContext.hasChanges, "\(label): ungespeicherte Änderung", line: line)
        XCTAssertEqual(ledgerState(), state, "\(label): Ledger oder Kennungsliste verändert", line: line)
        XCTAssertEqual(pushed.flatMap { $0 }, [], "\(label): Abgleich angestoßen", line: line)
    }

    // MARK: A6-T7 – Formprüfung („zweite Wand“, AC-5)

    func testA6T7_InvalidExamplesAreRejectedInvalidAndChangeNothing() async throws {
        let market = try store("A6-Markt")
        try item("Bestand", in: market)
        let files = [
            "order-add_items-doppelte-zeilenkennung.json", "order-add_items-leer.json", "order-add_items-leere-zeile.json",
            "order-add_items-zeile-ohne-kennung.json", "order-add_items-zu-viele-zeilen.json",
            "order-withdraw_item-version-2.json",
        ]
        for file in files {
            try await assertRejected(try OrderFixtures.contract("invalid/\(file)"), "invalid", file)
        }
    }

    func testA6T7b_FormViolationsOfAddItemsRejectTheWholeOrder() async throws {
        let market = try store("A6-Markt")
        let lineID = UUID()
        func order(_ text: Any, extra: [String: Any] = [:], lineExtra: [String: Any] = [:], lineKey: String? = nil) -> Data {
            var line: [String: Any] = ["id": lineKey ?? lineID.uuidString, "text": text]
            line.merge(lineExtra) { _, new in new }
            let object: [String: Any] = ["version": 1, "id": UUID().uuidString, "kind": "add_items", "lines": [line]]
            return OrderFixtures.json(object.merging(extra) { _, new in new })
        }
        let cases: [(String, Data)] = [
            ("Text mit 201 Zeichen", order(String(repeating: "x", count: 201))),
            ("Text nur Leerraum", order(" \t  ")),
            ("Text ist keine Zeichenkette", order(5)),
            ("Zusatzschlüssel am Auftrag", order("Milch", extra: ["force": true])),
            ("Zusatzschlüssel an der Zeile", order("Milch", lineExtra: ["menge": 2])),
            ("Zeilenkennung in Kleinbuchstaben", order("Milch", lineKey: lineID.uuidString.lowercased())),
            ("Zeilenkennung keine UUID", order("Milch", lineKey: "zeile-1")),
            ("storeID keine UUID", order("Milch", extra: ["storeID": "kein-laden"])),
            ("lines kein Feld", order("Milch", extra: ["lines": "Milch"])),
            ("version 2", order("Milch", extra: ["version": 2])),
            ("version als Text", order("Milch", extra: ["version": "1"])),
            ("Art außerhalb der sechs", order("Milch", extra: ["kind": "delete_item"])),
        ]
        for (label, body) in cases { try await assertRejected(body, "invalid", label) }

        let withoutVersion = OrderFixtures.json(["id": UUID().uuidString, "kind": "add_items", "lines": [["id": lineID.uuidString, "text": "Milch"]]])
        try await assertRejected(withoutVersion, "invalid", "version fehlt")
        let withoutKind = OrderFixtures.json(["id": UUID().uuidString, "version": 1, "lines": [["id": lineID.uuidString, "text": "Milch"]]])
        try await assertRejected(withoutKind, "invalid", "kind fehlt")
        XCTAssertFalse(ledgerMentions(lineID), "eine abgelehnte Zeile steht im Ledger")

        // Die Grenzen selbst sind gültig: 200 Zeichen, 50 Zeilen.
        let longest = try await run(OrderFixtures.order([String(repeating: "x", count: 200)], storeID: market.id).data)
        XCTAssertEqual(longest.outcome, "done")
        XCTAssertEqual(longest.lines.map(\.outcome), ["added"])
        let fifty = try await run(OrderFixtures.order((0..<50).map { "Ware\($0)" }, storeID: market.id).data)
        XCTAssertEqual(fifty.outcome, "done")
        XCTAssertEqual(fifty.lines.map(\.outcome), Array(repeating: "added", count: 50))
        XCTAssertEqual(try items().count, 51)
    }

    /// A7-T26: In A6 blieb das Beispiel `order-zusatzschluessel.json` (ein `check_off` mit Zusatzschlüssel) offen (`.skip`);
    /// seit A7 prüft die Formprüfung alle sechs Arten und meldet `rejected/invalid`.
    func testA6T7c_ExtraKeyOnAnotherKindIsRejectedInvalidSinceA7() async throws {
        try await assertRejected(try OrderFixtures.contract("invalid/order-zusatzschluessel.json"), "invalid", "order-zusatzschluessel.json")
    }

    // MARK: A6-T8 – Auftragskennung

    func testA6T8_UnreadableOrderIDStopsWithoutAResult() async throws {
        let line: [String: Any] = ["id": UUID().uuidString, "text": "Milch"]
        let bodies: [(String, Data)] = [
            ("kein JSON", Data("{{".utf8)), ("leer", Data()), ("Feld statt Objekt", Data("[1,2]".utf8)),
            ("Text statt Objekt", Data(#""Milch""#.utf8)),
            ("ohne id", OrderFixtures.json(["version": 1, "kind": "add_items", "lines": [line]])),
            ("id keine UUID", OrderFixtures.json(["version": 1, "id": "auftrag-1", "kind": "add_items", "lines": [line]])),
            ("id ist eine Zahl", OrderFixtures.json(["version": 1, "id": 7, "kind": "add_items", "lines": [line]])),
        ]
        let state = ledgerState()
        for (label, body) in bodies {
            let execution = await executor().execute(body)
            XCTAssertEqual(execution, .stopped(.unreadableOrder), label)
        }
        XCTAssertEqual(try items().count, 0)
        XCTAssertEqual(ledgerState(), state)
        XCTAssertEqual(trace.events, [], "es wurde gespeichert oder geschrieben")
    }

    func testA6T8b_ReadableOrderIDWithBrokenFormIsRejectedWithExactlyThatID() async throws {
        let id = UUID()
        let bodies: [(String, Data)] = [
            ("nur die Kennung", OrderFixtures.json(["id": id.uuidString])),
            ("Art unbekannt", OrderFixtures.json(["id": id.uuidString, "version": 1, "kind": "create_store", "name": "Aldi"])),
            ("ohne lines", OrderFixtures.json(["id": id.uuidString, "version": 1, "kind": "add_items"])),
        ]
        for (label, body) in bodies {
            try await assertRejected(body, "invalid", label)
            let reported = try await run(body)
            XCTAssertEqual(reported.orderID, id.uuidString, label)
        }
        try await assertRejected(try OrderFixtures.contract("invalid/order-create_store.json"), "invalid", "order-create_store.json")
    }

    // MARK: A6-T9 – Zeile ohne Namen

    func testA6T9_ALineWithoutANameIsInvalidAndTheOthersGoOn() async throws {
        // „5 \n“ besteht die Formprüfung (nicht nur Leerraum), `QuickAddParser.parse` lässt als Namen aber nur den Zeilenumbruch.
        XCTAssertEqual(QuickAddParser.parse("5 \n").name.trimmingCharacters(in: .whitespacesAndNewlines), "", "Vorbedingung")
        let order = OrderFixtures.order(["5 \n", "Milch"])
        let result = try await run(order.data)
        XCTAssertEqual(result.outcome, "done")
        XCTAssertEqual(result.orderID, order.id.uuidString)
        let all = try items()
        XCTAssertEqual(all.map(\.name), ["Milch"])
        XCTAssertEqual(result.lines, [
            Line(lineID: order.lines[0].uuidString, outcome: "invalid", itemID: nil, storeID: nil),
            Line(lineID: order.lines[1].uuidString, outcome: "added", itemID: all.first?.id.uuidString, storeID: nil),
        ])
        XCTAssertTrue(ledgerMentions(order.lines[0]) && ledgerMentions(order.lines[1]), "auch die Zeile invalid steht im Ledger")
        let repeated = try await run(order.data)
        XCTAssertEqual(repeated, result, "die Wiederholung liefert das gemerkte Ergebnis")
        XCTAssertEqual(try items().count, 1)
    }

    // MARK: A6-T10 – Laden

    func testA6T10_UnknownOrInactiveStoreRejectsMissingAndAnActiveStoreTakesEveryLine() async throws {
        let market = try store("A6-Markt")
        let closed = try store("A6-Zu", active: false)
        try await assertRejected(OrderFixtures.order(["Milch"], storeID: UUID()).data, "missing", "unbekannter Laden")
        try await assertRejected(OrderFixtures.order(["Milch"], storeID: closed.id).data, "missing", "deaktivierter Laden")

        let drugstore = try store("A6-Drogerie", categories: Category.drugstore)
        for name in ["Milch", "Hackfleisch"] {
            for _ in 0..<2 { container.mainContext.insert(PurchaseRecord(itemName: name, storeName: market.name)) }
        }
        try container.mainContext.save()
        let records = try container.mainContext.fetch(FetchDescriptor<PurchaseRecord>())
        XCTAssertEqual(
            AssignmentService.assign(itemName: "Milch", to: [market, drugstore], purchaseRecords: records)?.id, market.id,
            "Vorbedingung: die Automatik wählt einen anderen Laden als den des Auftrags"
        )
        let order = OrderFixtures.order(["Milch", "Hackfleisch"], storeID: drugstore.id)
        let result = try await run(order.data)
        XCTAssertEqual(result.outcome, "done")
        XCTAssertEqual(result.lines.map(\.outcome), ["added", "added"])
        XCTAssertEqual(result.lines.map(\.storeID), [drugstore.id.uuidString, drugstore.id.uuidString])
        let all = try items()
        XCTAssertEqual(all.map(\.name), ["Hackfleisch", "Milch"])
        XCTAssertEqual(all.map { $0.store?.id }, [drugstore.id, drugstore.id])
        XCTAssertEqual(pushedStores, [[drugstore.id]])
    }

    // MARK: A6-T11 – Doppelte im Laden (AC-13)

    func testA6T11_FormallyEqualNamesInTheTargetStoreAreDuplicatesNeverFuzzy() async throws {
        XCTAssertEqual(ReplenishmentItemIdentity.formalKey("  Hackfleisch! "), ReplenishmentItemIdentity.formalKey("hackfleisch"))
        let market = try store("A6-Markt")
        let existing = try item("Hackfleisch", in: market)
        try item("Tomaten", in: market)
        let order = OrderFixtures.order(["hackfleisch", "  Hackfleisch! ", "Hackfleisch"], storeID: market.id)
        let result = try await run(order.data)
        XCTAssertEqual(result.outcome, "done")
        XCTAssertEqual(result.lines, order.lines.map {
            Line(lineID: $0.uuidString, outcome: "duplicate", itemID: existing.id.uuidString, storeID: market.id.uuidString)
        })
        XCTAssertEqual(try items().count, 2, "ein Doppel hat einen Artikel angelegt")
        XCTAssertEqual(ledger.addedItems(), [], "ein Doppel auf einen Artikel des Nutzers gilt nicht als von Claude angelegt")
        XCTAssertEqual(pushed.flatMap { $0 }, [], "ohne neuen Artikel kein Abgleich")

        let near = try await run(OrderFixtures.order(["Hack", "Tomate"], storeID: market.id).data)
        XCTAssertEqual(near.lines.map(\.outcome), ["added", "added"])
        XCTAssertEqual(try items().map(\.name), ["Hack", "Hackfleisch", "Tomate", "Tomaten"])
    }

    // MARK: A6-T12 – Doppelte ohne Laden

    func testA6T12_ItemsWithoutAStoreAreTheirOwnGroup() async throws {
        // Ein aktiver Laden ohne Sortiment: die Zuordnung findet für Lebensmittel keinen Laden.
        let special = try store("A6-Sonderladen-\(UUID().uuidString.prefix(8))", categories: [])
        for name in ["Milch", "Brot"] {
            XCTAssertNil(
                AssignmentService.assign(itemName: name, to: [special], purchaseRecords: []),
                "Vorbedingung: \(name) wird ohne Laden angelegt"
            )
        }
        let loose = try item("Milch", in: nil)
        try item("Brot", in: special)
        let order = OrderFixtures.order(["milch", "Brot"])
        let result = try await run(order.data)
        let all = try items()
        let newBread = try XCTUnwrap(all.first { $0.name == "Brot" && $0.store == nil })
        XCTAssertEqual(result.lines, [
            Line(lineID: order.lines[0].uuidString, outcome: "duplicate", itemID: loose.id.uuidString, storeID: nil),
            Line(lineID: order.lines[1].uuidString, outcome: "added", itemID: newBread.id.uuidString, storeID: nil),
        ])
        XCTAssertEqual(all.map(\.name), ["Brot", "Brot", "Milch"])
    }

    // MARK: A6-T13 – Doppelte im selben Auftrag

    func testA6T13_TheSecondEqualLineOfAnOrderIsADuplicateOfTheFirst() async throws {
        let market = try store("A6-Markt")
        let order = OrderFixtures.order(["Butter", " butter "], storeID: market.id)
        let result = try await run(order.data)
        let all = try items()
        XCTAssertEqual(all.map(\.name), ["Butter"], "nur ein Artikel entsteht")
        let butter = try XCTUnwrap(all.first)
        XCTAssertEqual(result.lines, [
            Line(lineID: order.lines[0].uuidString, outcome: "added", itemID: butter.id.uuidString, storeID: market.id.uuidString),
            Line(lineID: order.lines[1].uuidString, outcome: "duplicate", itemID: butter.id.uuidString, storeID: market.id.uuidString),
        ])
        XCTAssertEqual(ledger.addedItems(), [butter.id])

        let cheese = try item("Käse", in: market)
        let again = OrderFixtures.order(["Käse", "käse"], storeID: market.id)
        let second = try await run(again.data)
        XCTAssertEqual(second.lines, again.lines.map {
            Line(lineID: $0.uuidString, outcome: "duplicate", itemID: cheese.id.uuidString, storeID: market.id.uuidString)
        })
        XCTAssertEqual(try items().count, 2)
    }

    // MARK: A6-T14 – kein Doppel

    func testA6T14_CompletedItemsAndItemsInAnotherStoreAreNoDuplicates() async throws {
        let market = try store("A6-Markt"), other = try store("A6-Zweitmarkt")
        let done = try item("Milch", in: market, completed: true)
        let elsewhere = try item("Brot", in: other)
        let order = OrderFixtures.order(["Milch", "Brot"], storeID: market.id)
        let result = try await run(order.data)
        XCTAssertEqual(result.lines.map(\.outcome), ["added", "added"])
        XCTAssertEqual(result.lines.map(\.storeID), [market.id.uuidString, market.id.uuidString])
        let all = try items()
        XCTAssertEqual(all.count, 4)
        let fresh = all.filter { $0.id != done.id && $0.id != elsewhere.id }
        XCTAssertEqual(fresh.map(\.name), ["Brot", "Milch"])
        XCTAssertEqual(fresh.map { $0.store?.id }, [market.id, market.id])
        XCTAssertEqual(Set(result.lines.compactMap(\.itemID)), Set(fresh.map(\.id.uuidString)))
        XCTAssertTrue(done.isCompleted)
        XCTAssertEqual(elsewhere.store?.id, other.id)
    }

    // MARK: A6-T15 – wie die Schnell-Eingabe (AC-15)

    func testA6T15_LinesAreExecutedLikeQuickAddWithoutSuggestionsOrRememberedCorrections() async throws {
        let market = try store("A6-Markt"), other = try store("A6-Zweitmarkt")
        _ = try store("A6-Zu", active: false)
        other.learnedPrices["mozzarella"] = 1.05
        other.learnedPriceUnits["mozzarella"] = "stk"
        other.learnedPriceDates["mozzarella"] = Date(timeIntervalSince1970: 2_000_000)
        // Kaufhistorie mit anderer Menge: die Schnell-Eingabe schlägt daraus nichts vor, der Auftrag auch nicht.
        container.mainContext.insert(PurchaseRecord(itemName: "Milch", storeName: market.name, quantityAmount: 3, unit: "l"))
        try container.mainContext.save()
        let unique = "A6Sonderartikel\(UUID().uuidString.prefix(8))"
        XCTAssertNil(StoreAssignmentOverrideService.shared.storeName(for: unique), "Vorbedingung")

        let texts = ["500 g Hackfleisch", "2 Dosen Tomaten", "Milch", "Mozzarella", unique]
        let order = OrderFixtures.order(texts, storeID: market.id)
        let result = try await run(order.data)
        XCTAssertEqual(result.lines.map(\.outcome), Array(repeating: "added", count: texts.count))

        let all = try items()
        XCTAssertEqual(all.count, texts.count)
        for (text, line) in zip(texts, result.lines) {
            let parsed = QuickAddParser.parse(text)
            let found = try XCTUnwrap(all.first { $0.id.uuidString == line.itemID }, text)
            XCTAssertEqual(found.name, parsed.name, text)
            XCTAssertEqual(found.quantity, parsed.quantity, text)
            XCTAssertEqual(found.quantityAmount, parsed.quantityAmount, text)
            XCTAssertEqual(found.unit, parsed.unit, text)
            XCTAssertEqual(found.category, AssignmentService.category(for: parsed.name), text)
            XCTAssertEqual(found.addedBy, UserIdentity.displayName, text)
            XCTAssertEqual(found.quantitySource, "user", text)
            XCTAssertEqual(found.store?.id, market.id, text)
            XCTAssertFalse(found.isCompleted || found.isUrgent, text)
            XCTAssertEqual(found.note, "", text)
        }
        func named(_ name: String) throws -> ShoppingItem { try XCTUnwrap(all.first { $0.name == name }, name) }
        XCTAssertEqual(try named("Hackfleisch").quantityAmount, 500)
        XCTAssertEqual(try named("Hackfleisch").unit, "g")
        XCTAssertEqual(try named("Tomaten").quantityAmount, 2)
        XCTAssertEqual(try named("Tomaten").unit, "Dosen")
        XCTAssertEqual(try named("Milch").quantity, "1", "Mengenvorschlag aus der Kaufhistorie übernommen")
        XCTAssertEqual(try named("Milch").unit, "")
        XCTAssertEqual(try named("Mozzarella").priceSource, "otherStore:\(other.name)", "otherStores sind nicht die aktiven Läden")
        XCTAssertNil(StoreAssignmentOverrideService.shared.storeName(for: unique), "eine Korrektur wurde gemerkt")
    }

    // MARK: A6-T16 – höchstens einmal (AC-2)

    func testA6T16_TheSameOrderExecutedTwiceCreatesEachItemOnceAndReportsTheSameResult() async throws {
        let market = try store("A6-Markt")
        let order = OrderFixtures.order(["Milch", "2 Dosen Tomaten", "Brot"], storeID: market.id)
        let first = await executor().execute(order.data)
        let ids = try items().map(\.id)
        let second = await executor().execute(order.data)
        XCTAssertEqual(first, second, "das zweite Ergebnis ist nicht gleich dem ersten")
        let result = try OrderFixtures.report(second)
        XCTAssertEqual(result.lines.map(\.outcome), ["added", "added", "added"])
        XCTAssertEqual(Set(result.lines.compactMap(\.itemID)), Set(ids.map(\.uuidString)))
        XCTAssertEqual(try items().map(\.id), ids, "die Wiederholung hat etwas angelegt")
        XCTAssertEqual(trace.events.filter { $0 == "save" }.count, 1, "die Wiederholung hat gespeichert")
        XCTAssertEqual(pushedStores, [[market.id]], "die Wiederholung hat einen Abgleich angestoßen")
    }

    // MARK: A6-T17 – Zeilenkennung wiederverwendet

    func testA6T17_AKnownLineIDReportsItsRememberedResultAlsoInAnotherOrder() async throws {
        let market = try store("A6-Markt")
        let first = OrderFixtures.order(["Milch"], storeID: market.id)
        let rememberedLines = try await run(first.data).lines
        let remembered = try XCTUnwrap(rememberedLines.first)
        XCTAssertEqual(remembered.outcome, "added")

        // Andere Auftragskennung, dieselbe Zeilenkennung (und ein anderer Text): nichts wird angelegt.
        let reusedID = UUID()
        let reused = OrderFixtures.order(id: reusedID, lines: [(id: first.lines[0], text: "Brot")], storeID: market.id)
        let second = try await run(reused)
        XCTAssertEqual(second.orderID, reusedID.uuidString)
        XCTAssertEqual(second.lines, [remembered])
        XCTAssertEqual(try items().map(\.name), ["Milch"])

        // Nur eine von zwei Zeilen bekannt: die neue wird ausgeführt, die bekannte meldet ihr gemerktes Ergebnis.
        let newLine = UUID()
        let mixed = OrderFixtures.order(lines: [(id: first.lines[0], text: "Milch"), (id: newLine, text: "Butter")], storeID: market.id)
        let third = try await run(mixed)
        let butter = try XCTUnwrap(try items().first { $0.name == "Butter" })
        XCTAssertEqual(third.lines, [
            remembered,
            Line(lineID: newLine.uuidString, outcome: "added", itemID: butter.id.uuidString, storeID: market.id.uuidString),
        ])
        XCTAssertEqual(try items().map(\.name), ["Butter", "Milch"])
    }

    // MARK: A6-T18 – Ledger: Ort und Frist (AC-12)

    func testA6T18_LedgerLivesInTheAppGroupUnderItsTwoKeys() async throws {
        XCTAssertEqual(OrderLedger.ledgerKey, "claudeOrderLineLedger")
        XCTAssertEqual(OrderLedger.addedKey, "claudeAddedItemIDs")
        XCTAssertEqual(OrderLedger.keepDays, 60)
        XCTAssertEqual(SharedModelContainer.appGroupID, "group.com.johannesemmrich.SmartCart")
        XCTAssertFalse(OrderLedger().defaults === UserDefaults.standard, "die Vorgabe ist nicht die App-Gruppe")
        XCTAssertTrue(
            try OrderFixtures.source("OrderExecutor.swift").contains("UserDefaults(suiteName: SharedModelContainer.appGroupID)"),
            "die Vorgabe der Ablage ist nicht die App-Gruppe"
        )
        XCTAssertTrue(OrderLedger(defaults: defaults).defaults === defaults)
        XCTAssertEqual(ledger.addedItems(), [])
    }

    func testA6T18b_LedgerEntriesAreValidForSixtyDaysAndOlderOnesAreDroppedOnTheNextWrite() async throws {
        let market = try store("A6-Markt")
        let start = nowValue
        let old = OrderFixtures.order(["Milch"], storeID: market.id), never = OrderFixtures.order(["Brot"], storeID: market.id)
        let oldLines = try await run(old.data).lines
        let oldLine = try XCTUnwrap(oldLines.first)
        _ = try await run(never.data)
        nowValue = start.addingTimeInterval(2 * 86400)
        let young = OrderFixtures.order(["Butter"], storeID: market.id)
        let youngLines = try await run(young.data).lines
        let youngLine = try XCTUnwrap(youngLines.first)
        let added = ledger.addedItems()
        XCTAssertEqual(added.count, 3)

        // 61 Tage nach dem ersten, 59 Tage nach dem dritten Auftrag.
        nowValue = start.addingTimeInterval(61 * 86400)
        let stillYoung = try await run(young.data).lines
        XCTAssertEqual(stillYoung, [youngLine], "ein Eintrag von vor 59 Tagen gilt nicht mehr")
        XCTAssertEqual(try items().count, 3)

        let milk = try XCTUnwrap(try items().first { $0.name == "Milch" })
        container.mainContext.delete(milk)
        try container.mainContext.save()
        let againLines = try await run(old.data).lines
        let again = try XCTUnwrap(againLines.first)
        XCTAssertEqual(again.outcome, "added", "ein Eintrag von vor 61 Tagen wurde noch geliefert")
        XCTAssertNotEqual(again.itemID, oldLine.itemID, "die Zeile wurde nicht neu ausgeführt")
        XCTAssertEqual(try items().map(\.name), ["Brot", "Butter", "Milch"])

        XCTAssertFalse(ledgerMentions(never.lines[0]), "der abgelaufene Eintrag wurde beim Schreiben nicht entfernt")
        XCTAssertTrue(ledgerMentions(young.lines[0]), "ein gültiger Eintrag wurde entfernt")
        XCTAssertTrue(ledgerMentions(old.lines[0]))
        XCTAssertTrue(added.isSubset(of: ledger.addedItems()), "die Kennungsliste hat Einträge verloren")
        XCTAssertEqual(ledger.addedItems().count, 4)
        // Die Zeile mit dem entfernten Eintrag wird neu ausgeführt: der Artikel steht noch da, also ein Doppel.
        let neverAgain = try await run(never.data).lines
        XCTAssertEqual(neverAgain.map(\.outcome), ["duplicate"])
    }

    // MARK: A6-T19 – Speichern scheitert (AC-14)

    func testA6T19_AFailingSaveRollsBackReportsNothingAndTheRetryAddsTheLines() async throws {
        let market = try store("A6-Markt")
        let order = OrderFixtures.order(["Milch", "Brot"], storeID: market.id)
        let state = ledgerState()
        failSave = true
        let execution = await executor().execute(order.data)
        XCTAssertEqual(execution, .stopped(.executionFailed))
        XCTAssertEqual(try items().count, 0, "nach dem Zurückrollen steht ein Artikel im Container")
        XCTAssertFalse(container.mainContext.hasChanges, "kein rollback()")
        XCTAssertEqual(ledgerState(), state, "Ledger oder Kennungsliste trotz gescheitertem Speichern geschrieben")
        XCTAssertEqual(trace.events, [])
        XCTAssertEqual(pushed, [])

        failSave = false
        let retry = try await run(order.data)
        XCTAssertEqual(retry.outcome, "done")
        XCTAssertEqual(retry.lines.map(\.outcome), ["added", "added"])
        XCTAssertEqual(try items().map(\.name), ["Brot", "Milch"])
        XCTAssertEqual(trace.events.filter { $0 == "save" }.count, 1, "nicht genau ein Speichern")
    }

    // MARK: A6-T20 – Schreibreihenfolge und Absturzfenster (AC-2, AC-12)

    /// Fasst aufeinanderfolgende gleiche Einträge zusammen.
    private func steps() -> [String] {
        trace.events.reduce(into: [String]()) { if $0.last != $1 { $0.append($1) } }
    }

    func testA6T20_WritesHappenInTheOrderSaveAddedListLedgerPush() async throws {
        let market = try store("A6-Markt")
        let order = OrderFixtures.order(["Milch", "Brot"], storeID: market.id)
        _ = try await run(order.data)
        XCTAssertEqual(steps(), ["save", OrderLedger.addedKey, OrderLedger.ledgerKey, "push"])
        XCTAssertEqual(pushedStores, [[market.id]])
        XCTAssertEqual(ledger.addedItems(), Set(try items().map(\.id)))
    }

    func testA6T20b_RepeatingAfterACrashNeverCreatesASecondItem() async throws {
        let market = try store("A6-Markt")
        func duplicates(_ order: (data: Data, id: UUID, lines: [UUID]), _ own: [ShoppingItem]) -> [Line] {
            zip(order.lines, own).map {
                Line(lineID: $0.uuidString, outcome: "duplicate", itemID: $1.id.uuidString, storeID: market.id.uuidString)
            }
        }

        // Absturz zwischen Speichern und Kennungsliste: Artikel da, Liste und Ledger leer.
        let first = OrderFixtures.order(["Milch", "Brot"], storeID: market.id)
        _ = try await run(first.data)
        let firstItems = try ["Milch", "Brot"].map { name in try XCTUnwrap(try items().first { $0.name == name }) }
        defaults.removeObject(forKey: OrderLedger.addedKey)
        defaults.removeObject(forKey: OrderLedger.ledgerKey)
        defaults.removeObject(forKey: Self.resultKey) // #343: auch das Ergebnis-Ledger ist noch nicht geschrieben
        let firstAgain = try await run(first.data).lines
        XCTAssertEqual(firstAgain, duplicates(first, firstItems))
        XCTAssertEqual(try items().count, 2)
        XCTAssertEqual(ledger.addedItems(), [], "addedByClaude fehlt für diese Artikel dauerhaft (hingenommen)")

        // Absturz zwischen Kennungsliste und Ledger: Liste da, Ledger leer.
        let second = OrderFixtures.order(["Butter", "Käse"], storeID: market.id)
        _ = try await run(second.data)
        let secondItems = try ["Butter", "Käse"].map { name in try XCTUnwrap(try items().first { $0.name == name }) }
        defaults.removeObject(forKey: OrderLedger.ledgerKey)
        defaults.removeObject(forKey: Self.resultKey) // #343: das Ergebnis-Ledger kommt nach dem Zeilen-Ledger
        let secondAgain = try await run(second.data).lines
        XCTAssertEqual(secondAgain, duplicates(second, secondItems))
        XCTAssertEqual(try items().count, 4)
        XCTAssertEqual(ledger.addedItems(), Set(secondItems.map(\.id)), "addedByClaude stimmt")

        // Absturz zwischen Ledger und Melden: die Wiederholung liefert das gemerkte `added`.
        let third = OrderFixtures.order(["Eier"], storeID: market.id)
        let reported = try await run(third.data)
        XCTAssertEqual(reported.lines.map(\.outcome), ["added"])
        let thirdAgain = try await run(third.data)
        XCTAssertEqual(thirdAgain, reported)
        XCTAssertEqual(try items().count, 5)
    }

    // MARK: #343-T12 – add_items mit zwei Ledgern

    /// Schlüssel des Ergebnis-Ledgers je Auftrag (#343), als Text: der Test prüft den Namen.
    static let resultKey = "claudeOrderResultLedger"

    private func resultEntry(_ id: UUID) -> [String: Any]? {
        let stored = defaults.data(forKey: Self.resultKey).flatMap { try? JSONSerialization.jsonObject(with: $0) }
        return (stored as? [String: [String: Any]])?[id.uuidString]
    }

    func test343T12_AddItemsAnswersFromTheResultLedgerAndStillKeepsTheLineLedger() async throws {
        let market = try store("343-Markt")

        // Leeres Zeilen-Ledger, gefülltes Ergebnis-Ledger: das gemerkte Ergebnis, nichts wird angelegt.
        let first = OrderFixtures.order(["Milch", "Brot"], storeID: market.id)
        let reported = await executor().execute(first.data)
        XCTAssertNotNil(resultEntry(first.id), "das Ergebnis von add_items ist nicht gemerkt")
        defaults.removeObject(forKey: OrderLedger.ledgerKey)
        trace.events.removeAll()
        let again = await executor().execute(first.data)
        XCTAssertEqual(again, reported, "die Wiederholung liefert nicht das gemerkte Ergebnis")
        XCTAssertEqual(try items().count, 2, "die Wiederholung hat etwas angelegt")
        XCTAssertEqual(trace.events, [], "die Wiederholung hat gespeichert oder ein Ledger geschrieben")

        // Gefülltes Zeilen-Ledger, leeres Ergebnis-Ledger: wie A6, danach steht der Auftrag im Ergebnis-Ledger.
        let second = OrderFixtures.order(["Butter"], storeID: market.id)
        let secondReported = await executor().execute(second.data)
        defaults.removeObject(forKey: Self.resultKey)
        let secondAgain = await executor().execute(second.data)
        XCTAssertEqual(secondAgain, secondReported, "das Zeilen-Ledger liefert nicht dasselbe Ergebnis")
        XCTAssertEqual(try items().count, 3)
        XCTAssertNotNil(resultEntry(second.id), "nach der Wiederholung steht der Auftrag nicht im Ergebnis-Ledger")
    }

    // MARK: A6-T21 – addedByClaude in der Abschrift (AC-3)

    func testA6T21_TranscriptMarksOnlyItemsCreatedByClaude() async throws {
        let market = try store("A6-Markt")
        try item("Brot", in: market)
        try item("Butter", in: market)
        let result = try await run(OrderFixtures.order(["Milch", "butter"], storeID: market.id).data)
        XCTAssertEqual(result.lines.map(\.outcome), ["added", "duplicate"])

        let (account, _, wire) = TranscriptFixtures.account([.status(204)])
        let ledger = self.ledger
        let sender = TranscriptSender(
            account: account, container: container, now: { [unowned self] in self.nowValue }, calendar: utc,
            addedByClaude: { ledger.addedItems() }
        )
        let ending = await sender.send()
        XCTAssertEqual(ending, .done)
        let sent = await wire.requests
        let request = try XCTUnwrap(sent.first)
        let transcript = try ClaudeTranscript.decode(try XCTUnwrap(request.httpBody))
        let marks = Dictionary(uniqueKeysWithValues: transcript.items.map { ($0.name, $0.addedByClaude) })
        XCTAssertEqual(marks, ["Brot": false, "Butter": false, "Milch": true])
    }

    func testA6T21b_AChangeOfTheAddedListAloneLeadsToASend() async throws {
        let bread = try item("Brot", in: nil)
        var claude: Set<UUID> = []
        let (account, _, wire) = TranscriptFixtures.account([.status(204), .status(204)])
        let sender = TranscriptSender(
            account: account, container: container, now: { [unowned self] in self.nowValue }, calendar: utc,
            addedByClaude: { claude }
        )
        let first = await sender.send()
        nowValue += 60
        let second = await sender.send()
        XCTAssertEqual([first, second], [.done, .unchanged])
        claude = [bread.id]
        let third = await sender.send()
        XCTAssertEqual(third, .done, "die geänderte Kennungsliste hat keine Sendung ausgelöst")
        let requests = await wire.requests
        XCTAssertEqual(requests.count, 2)
        let last = try ClaudeTranscript.decode(try XCTUnwrap(try XCTUnwrap(requests.last).httpBody))
        XCTAssertEqual(last.items.map(\.addedByClaude), [true])
    }

    // MARK: A6-T22 – geteilter Laden (AC-4)

    func testA6T22_ItemsInASharedStoreTravelWithExactlyOneSync() async throws {
        let market = try store("A6-Geteilt")
        let shareID = "A6-\(UUID().uuidString)"
        sharedStoreIDs.append(market.id)
        shareIDs.append(shareID)
        market.shareID = shareID
        let fake = FakeSharedStoreDatabase(allowedFields: nil)
        SyncCoordinator.shared.sharedStoreService = SharedStoreService(database: fake)
        SyncCoordinator.shared.modelContext = container.mainContext

        let order = OrderFixtures.order(["Milch", "Brot"], storeID: market.id)
        let execution = await executor(realPush: true).execute(order.data)
        let result = try OrderFixtures.report(execution)
        XCTAssertEqual(result.lines.map(\.outcome), ["added", "added"])

        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(5)
        while fake.lastSaved == nil, clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(400))
        let saved = try XCTUnwrap(fake.lastSaved, "der Abgleich wurde nicht angestoßen")
        let itemsJSON = saved["itemsJSON"] as? String ?? ""
        XCTAssertTrue(itemsJSON.contains("Milch") && itemsJSON.contains("Brot"), "die Artikel stehen nicht in der Fake-Datenbank")
        XCTAssertEqual(saved.recordID.recordName, shareID)
        XCTAssertEqual(fake.saveAttempts, 1, "nicht genau ein Abgleich für diesen Laden")

        // Ein Auftrag, der nur `duplicate` meldet, stößt keinen Abgleich an.
        let duplicateRun = await executor(realPush: true).execute(OrderFixtures.order(["milch"], storeID: market.id).data)
        let duplicate = try OrderFixtures.report(duplicateRun)
        XCTAssertEqual(duplicate.lines.map(\.outcome), ["duplicate"])
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(fake.saveAttempts, 1, "ein Auftrag ohne neuen Artikel hat einen Abgleich angestoßen")
        XCTAssertEqual(try items().count, 2)
    }
}
