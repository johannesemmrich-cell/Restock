// Testmuster aus henemm/loose-ends (Stand df675ef, LooseEndsTests/OrderExecutorTests.swift), angepasst für Restock (Issue #294): XCTest, die fünf Arten check_off, uncheck, update_item, move_item, withdraw_item gegen Artikel im In-Memory-Container, Löschvermerk-Nähte und Quelltextprüfung statt der Revisions-Logik von Loose Ends.
import CloudKit
import SwiftData
import XCTest
@testable import Restock

/// Issue #294 (Epic #279, A7): Ausführung von `check_off`, `uncheck`, `update_item`, `move_item` und `withdraw_item` nach
/// `docs/specs/services/claude-auftraege-ausfuehren.md`, Tests A7-T1 bis A7-T31. In-Memory-Container ohne CloudKit, eigene
/// `UserDefaults`-Suite für Ledger und Kennungsliste; die echte App-Gruppe wird nie beschrieben. „Nichts ändert sich“ heißt
/// in jedem Test: Artikel und Läden gleich, `hasChanges == false`, Ledger und Kennungsliste gleich, kein Abgleich, kein Löschvermerk.
@MainActor final class OrderExecutorItemsTests: XCTestCase {
    typealias Result = OrderFixtures.Result

    /// Schritte einer Ausführung in ihrer Reihenfolge: `tombstone`, `save`, `push`, `untombstone` und jedes Schreiben von
    /// Ledger oder Kennungsliste; dazu, ob der Kontext beim Löschvermerk und beim Speichern ungespeicherte Änderungen trug.
    final class Trace: @unchecked Sendable {
        var events: [String] = []
        var changesAt: [String: [Bool]] = [:]
        var tombstones: [String] = []
    }

    static let kinds = ["check_off", "uncheck", "update_item", "move_item", "withdraw_item"]
    /// Schlüssel des Ergebnis-Ledgers je Auftrag (#343), bewusst als Text: der Test prüft den Namen, nicht eine Konstante.
    static let resultKey = "claudeOrderResultLedger"
    private static let id01 = OrderFixtures.exampleItemID
    private static let id02 = UUID(uuidString: "1E7E0000-0000-4000-8000-000000000002")!
    private static let id05 = UUID(uuidString: "1E7E0000-0000-4000-8000-000000000005")!
    private static let id06 = UUID(uuidString: "1E7E0000-0000-4000-8000-000000000006")!

    /// Fünf Artikel (je Art einer), ein Ziel-Laden und die fertigen Aufträge.
    struct Scene {
        var market: Store
        var target: Store
        var items: [String: ShoppingItem]
        var orders: [String: Data]
    }

    private var container: ModelContainer!
    private var suiteName = ""
    private var defaults: OrderExecutorTests.RecordingDefaults!
    private var nowValue = ISO8601DateFormatter().date(from: "2026-12-08T10:00:00Z")!
    private var failSave = false
    private var trace = Trace()
    private var pushed: [[UUID]] = []
    private var sharedStoreIDs: [UUID] = []
    private var shareIDs: [String] = []
    private var originalService: SharedStoreService?
    private var originalContext: ModelContext?

    override func setUp() async throws {
        container = try TranscriptFixtures.container()
        suiteName = "test.\(UUID().uuidString)"
        defaults = try XCTUnwrap(OrderExecutorTests.RecordingDefaults(suiteName: suiteName))
        let trace = Trace()
        self.trace = trace
        defaults.onSet = { key in
            if [OrderLedger.ledgerKey, OrderLedger.addedKey, Self.resultKey].contains(key) { trace.events.append(key) }
        }
        failSave = false
        pushed = []
        nowValue = OrderFixtures.date("2026-12-08T10:00:00Z")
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

    /// Die Ausführung mit Uhr, Speicher-Naht und aufzeichnenden Nähten des Tests. `service` bekommt zusätzlich die echten
    /// Löschvermerke; `realPush` nimmt die Vorgabe (`SyncCoordinator.shared.pushInBackground`).
    private func executor(realPush: Bool = false, service: SharedStoreService? = nil) -> OrderExecutor {
        let trace = self.trace
        let context = container.mainContext
        var executor = OrderExecutor(
            container: container, ledger: ledger, now: { [unowned self] in self.nowValue },
            save: { [unowned self] context in
                if self.failSave { throw OrderExecutorTests.SaveFailed() }
                trace.changesAt["save", default: []].append(context.hasChanges)
                try context.save()
                trace.events.append("save")
            }
        )
        if !realPush {
            executor.push = { [unowned self] stores in
                trace.events.append("push")
                self.pushed.append(stores.compactMap { $0?.id })
            }
        }
        executor.tombstone = { shareID, itemID in
            trace.changesAt["tombstone", default: []].append(context.hasChanges)
            trace.events.append("tombstone")
            trace.tombstones.append("\(shareID)|\(itemID.uuidString)")
            if let service { await service.recordLocalDeletion(shareID: shareID, itemID: itemID) }
        }
        executor.untombstone = { shareID, itemID in
            trace.events.append("untombstone")
            if let service { await service.discardLocalDeletion(shareID: shareID, itemID: itemID) }
        }
        return executor
    }

    private func run(_ body: Data, service: SharedStoreService? = nil, line: UInt = #line) async throws -> Result {
        try OrderFixtures.report(await executor(service: service).execute(body), line: line)
    }

    /// Das gemeldete Ergebnis als Wörterbuch, für den Vergleich mit den Beispielen aus `contracts/claude/`.
    private func raw(_ body: Data) async throws -> NSDictionary {
        guard case .report(let data) = await executor().execute(body) else {
            XCTFail("kein Ergebnis")
            return [:]
        }
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? NSDictionary)
    }

    private func contractDictionary(_ path: String) throws -> NSDictionary {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: try OrderFixtures.contract(path)) as? NSDictionary)
    }

    @discardableResult
    private func store(_ name: String, categories: [String] = Category.grocery, active: Bool = true, id: UUID? = nil) throws -> Store {
        try OrderFixtures.store(name, id: id, categories: categories, active: active, in: container)
    }

    @discardableResult
    private func seed(
        _ name: String = "Milch", id: UUID = OrderFixtures.exampleItemID, stamp: String = OrderFixtures.exampleStamp, in store: Store?,
        completed: Bool = false
    ) throws -> ShoppingItem {
        try OrderFixtures.seed(name, id: id, stamp: stamp, in: store, completed: completed, container: container)
    }

    /// Macht die Artikel zu „von Claude angelegt“ (Kennungsliste), ohne dass das als Schreiben des Auftrags zählt.
    private func markAddedByClaude(_ items: [ShoppingItem]) {
        ledger.record([], added: items.map(\.id), now: nowValue)
        trace.events.removeAll()
    }

    @discardableResult
    private func share(_ store: Store) -> String {
        let shareID = "A7-\(UUID().uuidString)"
        store.shareID = shareID
        sharedStoreIDs.append(store.id)
        shareIDs.append(shareID)
        return shareID
    }

    private func items() throws -> [ShoppingItem] { try OrderFixtures.items(in: container) }

    private func fields(_ item: ShoppingItem) -> [String: String] {
        [
            "name": item.name, "category": item.category, "quantity": item.quantity, "amount": "\(item.quantityAmount)",
            "source": item.quantitySource, "unit": item.unit, "note": item.note, "urgent": "\(item.isUrgent)",
            "completed": "\(item.isCompleted)", "store": item.store?.id.uuidString ?? "", "assignedTo": item.assignedTo,
            "modified": "\(item.lastModified.timeIntervalSince1970)", "price": item.estimatedPrice.map { "\($0)" } ?? "",
        ]
    }

    /// Alle Artikel samt Feldern und Kaufdatensätzen: für „unverändert“.
    private func snapshot() throws -> [String] {
        let records = try container.mainContext.fetchCount(FetchDescriptor<PurchaseRecord>())
        return try items().map { "\($0.id)|\(fields($0).sorted { $0.key < $1.key })" } + ["records \(records)"]
    }

    private func ledgerState() -> [String] {
        [
            OrderFixtures.raw(defaults, OrderLedger.ledgerKey), OrderFixtures.raw(defaults, OrderLedger.addedKey),
            ledger.addedItems().map(\.uuidString).sorted().joined(separator: ","),
        ]
    }

    private var pushedStores: [Set<UUID>] { pushed.map { Set($0) } }

    private func dictionary(_ body: Data) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
    }

    private func order(_ kind: String, _ item: ShoppingItem, storeID: UUID? = nil, fields: [String: Any]? = nil) -> Data {
        OrderFixtures.itemOrder(kind: kind, itemID: item.id, expected: OrderFixtures.stamp(item.lastModified), storeID: storeID, fields: fields)
    }

    /// Fünf Artikel eines Ladens (je Art einer, `uncheck` abgehakt, `withdraw_item` von Claude angelegt) und die Aufträge dazu.
    private func makeScene(shared: Bool = false) throws -> Scene {
        let market = try store("A7-Markt"), target = try store("A7-Ziel", categories: Category.drugstore)
        if shared { share(market) }
        var items: [String: ShoppingItem] = [:], orders: [String: Data] = [:]
        for kind in Self.kinds {
            let item = try seed("Artikel-\(kind)", id: UUID(), in: market, completed: kind == "uncheck")
            items[kind] = item
            orders[kind] = OrderFixtures.itemOrder(
                kind: kind, itemID: item.id, storeID: kind == "move_item" ? target.id : nil,
                fields: kind == "update_item" ? ["quantity": 3, "note": "neu"] : nil
            )
        }
        if let withdraw = items["withdraw_item"] { markAddedByClaude([withdraw]) }
        return Scene(market: market, target: target, items: items, orders: orders)
    }

    /// Der Auftrag wird `rejected` gemeldet und lässt Container, Ledger, Kennungsliste, Abgleich und Löschvermerke unverändert.
    private func assertRejected(
        _ body: Data, _ reason: String, _ label: String, itemID: UUID? = nil, checkItemID: Bool = true, line: UInt = #line
    ) async throws {
        let before = try snapshot(), state = ledgerState()
        let storeCount = try container.mainContext.fetchCount(FetchDescriptor<Store>())
        let result = try await run(body, line: line)
        XCTAssertEqual(result.outcome, "rejected", label, line: line)
        XCTAssertEqual(result.reason, reason, label, line: line)
        XCTAssertEqual(result.orderID, try dictionary(body)["id"] as? String, label, line: line)
        XCTAssertEqual(result.lines, [], label, line: line)
        if checkItemID { XCTAssertEqual(result.itemID, itemID?.uuidString, "\(label): itemID", line: line) }
        XCTAssertEqual(try snapshot(), before, "\(label): Container verändert", line: line)
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<Store>()), storeCount, label, line: line)
        XCTAssertFalse(container.mainContext.hasChanges, "\(label): ungespeicherte Änderung", line: line)
        XCTAssertEqual(ledgerState(), state, "\(label): Ledger oder Kennungsliste verändert", line: line)
        // Seit #343 merkt sich die App Ablehnungen aus der Zustandsprüfung im Ergebnis-Ledger; sonst wird nichts geschrieben.
        let written = trace.events.filter { $0 != Self.resultKey }
        XCTAssertEqual(written, [], "\(label): Speichern, Abgleich, Löschvermerk oder Ledger", line: line)
        XCTAssertEqual(pushed.flatMap { $0 }, [], "\(label): Abgleich angestoßen", line: line)
        XCTAssertEqual(trace.tombstones, [], "\(label): Löschvermerk gesetzt", line: line)
    }

    private func assertDone(_ result: Result, _ itemID: UUID, _ label: String, line: UInt = #line) {
        XCTAssertEqual(result.outcome, "done", label, line: line)
        XCTAssertNil(result.reason, label, line: line)
        XCTAssertEqual(result.itemID, itemID.uuidString, "\(label): itemID", line: line)
        XCTAssertEqual(result.lines, [], "\(label): lines nur bei add_items", line: line)
    }

    // MARK: A7-T1 – check_off (Beispiel, erster roter Test)

    func testA7T1_CheckOffExampleChecksTheItemOffLikeATapOnTheRow() async throws {
        let market = try store("A7-Markt")
        let item = try seed(in: market)
        let seeded = item.lastModified
        let body = try OrderFixtures.contract("valid/order-check_off.json")

        let result = try await run(body)

        assertDone(result, Self.id01, "check_off")
        XCTAssertEqual(result.orderID, "0D0E0000-0000-4000-8000-000000000003")
        XCTAssertTrue(item.isCompleted)
        XCTAssertGreaterThan(item.lastModified, seeded, "lastModified wurde nicht weitergesetzt")
        XCTAssertEqual((item.purchaseRecords ?? []).count, 1, "kein Kaufdatensatz wie beim Tipp (markCompleted)")
        XCTAssertEqual(pushedStores, [[market.id]], "genau ein Abgleich für den Laden")
        XCTAssertEqual(trace.events, ["save", "push", Self.resultKey])
    }

    // MARK: A7-T2 – kein Einkaufsweg

    func testA7T2_OrdersNeverTeachTheShoppingRouteAndTheSourceNeverCallsIt() async throws {
        let market = try store("A7-Markt")
        let item = try seed(in: market)
        let (trip, model) = (market.currentTrip, market.routeModel)

        let checked = try await run(try OrderFixtures.contract("valid/order-check_off.json"))
        assertDone(checked, Self.id01, "check_off")
        XCTAssertTrue(item.isCompleted)
        XCTAssertEqual(market.currentTrip, trip, "check_off hat den Einkaufsweg gelernt")
        XCTAssertEqual(market.routeModel, model)

        let unchecked = try await run(order("uncheck", item))
        assertDone(unchecked, Self.id01, "uncheck")
        XCTAssertFalse(item.isCompleted)
        XCTAssertEqual(market.currentTrip, trip, "uncheck hat den Einkaufsweg verändert")
        XCTAssertEqual(market.routeModel, model)

        let source = try OrderFixtures.source("OrderExecutor+Items.swift")
        for needle in ["recordCheckOff", "recordUncheck", "StoreAssignmentOverrideService"] {
            XCTAssertFalse(source.contains(needle), "OrderExecutor+Items.swift enthält \(needle)")
        }
    }

    // MARK: A7-T3 – uncheck (Beispiel)

    func testA7T3_UncheckExampleReopensTheCompletedItem() async throws {
        let market = try store("A7-Markt")
        let item = try seed("Brot", id: Self.id06, stamp: "2026-12-05T17:40:00Z", in: market, completed: true)
        let seeded = item.lastModified
        let trip = market.currentTrip

        let result = try await run(try OrderFixtures.contract("valid/order-uncheck.json"))

        assertDone(result, Self.id06, "uncheck")
        XCTAssertEqual(result.orderID, "0D0E0000-0000-4000-8000-000000000004")
        XCTAssertFalse(item.isCompleted)
        XCTAssertGreaterThan(item.lastModified, seeded)
        XCTAssertEqual(market.currentTrip, trip)
        XCTAssertEqual(pushedStores, [[market.id]])
    }

    // MARK: #346 – uncheck eines per Abgleich abgehakten Artikels

    /// #346 / AC-6, ganze Kette: fremdes Abhaken per Abgleich → Abschrift → Claudes Auftrag mit Kennung und Stand aus der Abschrift.
    func testClaudeReopensRemoteCheckOff() async throws {
        let market = try store("A7-Markt")
        let item = try seed("Milch", in: market)
        SyncCoordinator.shared.modelContext = container.mainContext
        await SyncCoordinator.shared.apply(
            items: [SharedItemData(
                id: item.id, name: "Milch", category: "", categoryManuallySet: false, quantity: "1", quantityAmount: 1, unit: "",
                isCompleted: true, isUrgent: false, note: "", assignedTo: "", addedBy: "", completedBy: "Ben",
                lastModified: nowValue.addingTimeInterval(-3600), hasPhoto: false
            )],
            members: [], modifiedAt: nil, to: market
        )
        XCTAssertTrue(item.isCompleted)
        let made = ClaudeTranscript.make(stores: [market], items: try items(), records: [], now: nowValue, banner: .init())
        let entry = try XCTUnwrap(made.recentlyCompleted.first, "fremd abgehakter Artikel fehlt in der Abschrift")

        let result = try await run(OrderFixtures.itemOrder(
            kind: "uncheck", itemID: try XCTUnwrap(UUID(uuidString: entry.id)), expected: OrderFixtures.stamp(entry.lastModified)
        ))

        assertDone(result, item.id, "uncheck")
        XCTAssertFalse(item.isCompleted)
    }

    // MARK: A7-T4 / A7-T5 / A7-T6 – update_item

    func testA7T4_UpdateItemExampleChangesQuantityUnitNoteAndUrgent() async throws {
        let market = try store("A7-Markt")
        let item = try seed("Milch", in: market)
        item.category = "Milchprodukte"
        item.unit = "ml"
        item.note = "Bio"
        item.quantitySource = "history"
        try container.mainContext.save()
        let before = fields(item)

        let result = try await run(try OrderFixtures.contract("valid/order-update_item.json"))

        assertDone(result, Self.id01, "update_item")
        XCTAssertEqual(item.quantityAmount, 3)
        XCTAssertEqual(item.quantity, "3", "Anzeige ohne „.0“")
        XCTAssertEqual(item.quantitySource, "user")
        XCTAssertEqual(item.unit, "l")
        XCTAssertEqual(item.note, "", "note \"\" entfernt die Notiz")
        XCTAssertTrue(item.isUrgent)
        XCTAssertEqual(item.lastModified, nowValue)
        for key in ["name", "category", "store", "completed"] { XCTAssertEqual(fields(item)[key], before[key], key) }
        XCTAssertEqual(pushedStores, [[market.id]])
    }

    private func update(_ item: ShoppingItem, _ changes: [String: Any]) async throws -> Set<String> {
        let before = fields(item)
        nowValue += 5
        let result = try await run(order("update_item", item, fields: changes))
        XCTAssertEqual(result.outcome, "done", "\(changes)")
        XCTAssertEqual(item.lastModified, nowValue, "\(changes)")
        let after = fields(item)
        return Set(before.keys.filter { before[$0] != after[$0] }).subtracting(["modified"])
    }

    func testA7T5_SingleFieldsChangeOnlyThatFieldAndQuantityIsShownLikeQuickAdd() async throws {
        let item = try seed(in: try store("A7-Markt"))
        item.unit = "kg"
        item.note = "Bio"
        item.quantitySource = "history"
        item.estimatedPriceIsAutoDerived = false
        try container.mainContext.save()

        let first = try await update(item, ["quantity": 1.5])
        XCTAssertEqual(first, ["quantity", "amount", "source"])
        XCTAssertEqual([item.quantity, item.quantitySource, item.unit, item.note], ["1,5", "user", "kg", "Bio"], "1,5 statt „1.5“")
        let second = try await update(item, ["quantity": 2])
        XCTAssertEqual(second, ["quantity", "amount"])
        XCTAssertEqual(item.quantity, "2")
        let third = try await update(item, ["unit": ""])
        XCTAssertEqual(third, ["unit"], "leere Einheit entfernt sie")
        XCTAssertEqual(item.unit, "")
        let fourth = try await update(item, ["note": "kalt"])
        XCTAssertEqual(fourth, ["note"])
        XCTAssertEqual(item.note, "kalt")
        let fifth = try await update(item, ["urgent": true])
        XCTAssertEqual(fifth, ["urgent"])
        XCTAssertTrue(item.isUrgent)
        XCTAssertEqual(item.quantityAmount, 2, "nicht genannte Felder bleiben")
    }

    func testA7T5b_AUnitChangeRecomputesAnAutomaticPriceThroughApplyPriceEditButNeverAManualOne() async throws {
        let market = try store("A7-Markt")
        let category = AssignmentService.category(for: "Hackfleisch")
        let auto = try seed("Hackfleisch", id: UUID(), in: market)
        auto.category = category
        let manual = try seed("Hackfleisch", id: UUID(), in: market)
        manual.category = category
        manual.estimatedPrice = 1.49
        manual.estimatedPriceIsAutoDerived = false
        manual.priceSource = "manual"
        try container.mainContext.save()
        // Die Vorgabe für den automatischen Preis ist die der Bearbeiten-Ansicht.
        let twin = ShoppingItem(name: "Hackfleisch", category: category)
        let priceBefore = twin.estimatedPrice
        twin.unit = "g"
        EditItemView.applyPriceEdit(priceText: "", initialPriceText: "", oldUnit: "", priceCategory: category, to: twin)
        XCTAssertNotEqual(twin.estimatedPrice, priceBefore, "Vorbedingung: die Einheit ändert den geschätzten Preis")

        _ = try await update(auto, ["unit": "g"])
        _ = try await update(manual, ["unit": "g"])

        XCTAssertEqual(auto.estimatedPrice, twin.estimatedPrice, "automatischer Preis nicht über applyPriceEdit neu berechnet")
        XCTAssertEqual(auto.priceSource, twin.priceSource)
        XCTAssertEqual(manual.estimatedPrice, 1.49, "ein eigener Preis bleibt")
        XCTAssertEqual(manual.priceSource, "manual")
        XCTAssertFalse(manual.estimatedPriceIsAutoDerived)
    }

    // MARK: Adversary-Befunde F001–F005 (Prüfung 2026-12-08)

    func testA7F001_ALowercaseOrderIDStopsUnreadableForEveryKindIncludingAddItems() async throws {
        let scene = try makeScene()
        var bodies: [(String, Data)] = try Self.kinds.map { kind -> (String, Data) in
            var object = try dictionary(try XCTUnwrap(scene.orders[kind]))
            object["id"] = (object["id"] as? String ?? "").lowercased()
            return (kind, OrderFixtures.json(object))
        }
        let add: [String: Any] = [
            "version": 1, "id": UUID().uuidString.lowercased(), "kind": "add_items",
            "lines": [["id": UUID().uuidString, "text": "Milch"]],
        ]
        bodies.append(("add_items", OrderFixtures.json(add)))
        let before = try snapshot(), state = ledgerState()
        for (label, body) in bodies {
            let execution = await executor().execute(body)
            XCTAssertEqual(execution, .stopped(.unreadableOrder), "\(label): Kennung in Kleinbuchstaben")
        }
        XCTAssertEqual(try snapshot(), before)
        XCTAssertEqual(ledgerState(), state)
        XCTAssertEqual(trace.events, [])
    }

    func testA7F004_VersionTrueIsRejectedInvalidForEveryKindIncludingAddItems() async throws {
        let scene = try makeScene()
        for kind in Self.kinds {
            var object = try dictionary(try XCTUnwrap(scene.orders[kind]))
            object["version"] = true
            try await assertRejected(OrderFixtures.json(object), "invalid", "\(kind): version true", itemID: scene.items[kind]?.id)
        }
        let add: [String: Any] = [
            "version": true, "id": UUID().uuidString, "kind": "add_items", "lines": [["id": UUID().uuidString, "text": "Milch"]],
        ]
        try await assertRejected(OrderFixtures.json(add), "invalid", "add_items: version true")
        XCTAssertEqual(try items().filter { $0.name == "Milch" }.count, 0, "add_items mit version true hat angelegt")
    }

    func testA7F002_TheUnitIsStoredInTheQuickAddSpellingAndComparedInIt() async throws {
        let item = try seed(in: try store("A7-Markt"))
        _ = try await update(item, ["unit": "G"])
        XCTAssertEqual(item.unit, "g", "die Zeile vergleicht exakt „g“")
        _ = try await update(item, ["unit": "KG"])
        XCTAssertEqual(item.unit, "kg")
        trace.events.removeAll()
        pushed.removeAll()
        try await assertRejected(order("update_item", item, fields: ["unit": "Kg"]), "invalid", "gleiche Einheit, andere Schreibung", itemID: item.id)
    }

    /// Issue #345, AC-1 und AC-3: dieselbe Einheit in anderer Schreibweise ist keine Änderung; mit neuer Menge bleibt sie, wie sie ist.
    func testA7E345_TheSameUnitInAnotherSpellingIsNoChange() async throws {
        let item = try seed(in: try store("A7-Markt"))
        item.unit = QuickAddParser.parse("3 EL Olivenöl").unit
        XCTAssertEqual(item.unit, "EL")
        try container.mainContext.save()
        for spelling in ["EL", "el", "El"] {
            try await assertRejected(order("update_item", item, fields: ["unit": spelling]), "invalid", spelling, itemID: item.id)
            XCTAssertEqual(item.unit, "EL", spelling)
        }
        let changed = try await update(item, ["unit": "el", "quantity": 7])
        XCTAssertTrue(changed.isSuperset(of: ["quantity", "amount"]), "\(changed)")
        XCTAssertFalse(changed.contains("unit"), "\(changed)")
        XCTAssertEqual(item.unit, "EL")
    }

    /// Issue #345, AC-2 und AC-4: eine andere Einheit steht am Artikel wie nach der Schnell-Eingabe, nur Maßkürzel immer klein.
    func testA7E345_ANewUnitKeepsTheQuickAddSpelling() async throws {
        let item = try seed(in: try store("A7-Markt"))
        for (text, unit) in [("3 EL Olivenöl", "EL"), ("2 Dosen Tomaten", "Dosen"), ("500 Gramm Mehl", "Gramm")] {
            XCTAssertEqual(QuickAddParser.parse(text).unit, unit, text)
            _ = try await update(item, ["unit": unit])
            XCTAssertEqual(item.unit, unit)
        }
        for (sent, stored) in [("G", "g"), ("KG", "kg"), ("Mg", "mg"), ("L", "l"), ("ML", "ml"), ("cL", "cl"), ("DL", "dl")] {
            _ = try await update(item, ["unit": sent])
            XCTAssertEqual(item.unit, stored, sent)
        }
    }

    func testA7F003_APriceRecomputeInACustomCategoryUsesTheAutomaticOneLikeTheEditView() async throws {
        let market = try store("A7-Markt")
        let custom = try XCTUnwrap(market.addCustomCategory("A7-Theke", emoji: "🥩"))
        func price(_ name: String, _ category: String) -> Double? {
            let twin = ShoppingItem(name: name, category: category)
            twin.unit = "g"
            EditItemView.applyPriceEdit(priceText: "", initialPriceText: "", oldUnit: "", priceCategory: category, to: twin)
            return twin.estimatedPrice
        }
        // Ein Name ohne Katalogeintrag, dessen automatische Kategorie einen Preis hat (sonst entscheidet die Kategorie nichts).
        let candidates = ["Lammkeule", "Entenbrust", "Kalbsbraten", "Rinderroulade", "Ziegenkäse", "Rinderhack", "Hackfleisch", "Putenbrust", "Lachsfilet", "Gouda", "Feldsalat", "Bratwurst"]
        let name = try XCTUnwrap(
            candidates.first { price($0, AssignmentService.category(for: $0)) != price($0, custom) },
            "Vorbedingung: eigene und automatische Kategorie ergeben verschiedene Preise"
        )
        let item = try seed(name, id: UUID(), in: market)
        item.category = custom
        item.estimatedPriceIsAutoDerived = true
        try container.mainContext.save()

        _ = try await update(item, ["unit": "g"])

        XCTAssertEqual(item.category, custom, "die Kategorie bleibt")
        XCTAssertEqual(item.estimatedPrice, price(name, AssignmentService.category(for: name)), "Preis nicht über die automatische Kategorie")
    }

    func testA7F005_AnItemWhoseOwnStoreIsInactiveIsMissingForEveryKind() async throws {
        let scene = try makeScene()
        scene.market.isActive = false
        try container.mainContext.save()
        for kind in Self.kinds {
            let body = try XCTUnwrap(scene.orders[kind])
            try await assertRejected(body, "missing", "\(kind): Laden des Artikels deaktiviert", itemID: scene.items[kind]?.id)
        }
        let loose = try seed("Brot", id: UUID(), in: nil)
        assertDone(try await run(order("check_off", loose)), loose.id, "Artikel ohne Laden gilt als vorhanden")
    }

    // MARK: Issue #311 – der Ausführer trifft dieselbe Kopie wie die Abschrift

    /// Der Stand, den die Abschrift für `id` nennt, so wie Claude ihn als `expectedLastModified` mitgibt.
    private func transcriptStamp(_ id: UUID) throws -> String {
        let made = ClaudeTranscript.make(
            stores: try container.mainContext.fetch(FetchDescriptor<Store>()), items: try items(), records: [], now: nowValue, banner: .init()
        )
        return OrderFixtures.stamp(try XCTUnwrap(made.items.first { $0.id == id.uuidString }, "nicht in der Abschrift").lastModified)
    }

    /// #311-T8 / AC-9: zwei Kopien einer Kennung; die in der Abschrift wird abgehakt, gleich welche zuerst angelegt wurde.
    func test311T8_CheckOffHitsTheSameCopyAsTheTranscript() async throws {
        for twinActive in [false, true] {
            for twinFirst in [true, false] {
                let market = try store("Markt \(twinActive) \(twinFirst)"), other = try store("Kopie", active: twinActive)
                let id = UUID()
                // In einem aktiven Laden ist die andere Kopie älter, in einem deaktivierten neuer und zählt trotzdem nicht.
                let twinStamp = twinActive ? "2026-12-04T08:00:00Z" : "2026-12-06T08:00:00Z"
                var twin: ShoppingItem?
                if twinFirst { twin = try seed("Kopie", id: id, stamp: twinStamp, in: other) }
                let chosen = try seed("Milch", id: id, in: market)
                if !twinFirst { twin = try seed("Kopie", id: id, stamp: twinStamp, in: other) }
                let label = "aktiv \(twinActive), Kopie zuerst \(twinFirst)"
                let result = try await run(OrderFixtures.itemOrder(kind: "check_off", itemID: id, expected: try transcriptStamp(id)))
                assertDone(result, id, label)
                XCTAssertTrue(chosen.isCompleted, label)
                XCTAssertEqual(twin?.isCompleted, false, label)
            }
        }
    }

    /// #311-T8 / AC-9: Ein Artikel mit `.distantPast` (geteilter Record ohne Stand) ist mit dem Stand der Abschrift änderbar.
    func test311T8b_AnItemWithDistantPastCanBeCheckedOff() async throws {
        let item = try seed("Milch", id: UUID(), in: try store("Markt"))
        item.lastModified = .distantPast
        try container.mainContext.save()
        let stamp = try transcriptStamp(item.id)
        XCTAssertEqual(stamp, "1970-01-01T00:00:00Z")
        assertDone(try await run(OrderFixtures.itemOrder(kind: "check_off", itemID: item.id, expected: stamp)), item.id, "distantPast")
        XCTAssertTrue(item.isCompleted)
    }

    /// #311-T8: Liegt keine Kopie in einem aktiven oder in keinem Laden, meldet der Ausführer `missing`.
    func test311T8c_OnlyCopiesInInactiveStoresAreMissing() async throws {
        let id = UUID()
        for name in ["Alt A", "Alt B"] { try seed("Milch", id: id, in: try store(name, active: false)) }
        try await assertRejected(OrderFixtures.itemOrder(kind: "check_off", itemID: id), "missing", "nur deaktivierte Läden", itemID: id)
    }

    func testA7T6_UpdateWithoutAnyRealChangeIsRejectedInvalid() async throws {
        let market = try store("A7-Markt")
        let item = try seed(in: market)
        item.quantity = "3"
        item.quantityAmount = 3
        item.unit = "l"
        item.note = ""
        item.isUrgent = true
        try container.mainContext.save()

        try await assertRejected(
            try OrderFixtures.contract("valid/order-update_item.json"), "invalid", "update_item ohne Änderung", itemID: Self.id01
        )
        XCTAssertEqual(item.lastModified, OrderFixtures.date(OrderFixtures.exampleStamp), "lastModified wurde trotz Ablehnung gesetzt")
    }

    // MARK: A7-T7 / A7-T8 – move_item

    func testA7T7_MoveItemExampleMovesTheItemAdoptsTheCategoryAndRemembersNothing() async throws {
        let market = try store("A7-Markt"), drugstore = try store("dm", categories: Category.drugstore, id: OrderFixtures.exampleStoreID)
        market.customCategoryEmojis["Meine Kategorie"] = "🍎"
        let item = try seed("Zahnseide", id: Self.id05, stamp: "2026-12-06T07:45:00Z", in: market)
        item.category = "Meine Kategorie"
        try container.mainContext.save()
        let twin = ShoppingItem(name: "Zahnseide")
        twin.category = "Meine Kategorie"
        drugstore.adoptCategory(of: twin, from: market)
        XCTAssertNotEqual(twin.category, "Meine Kategorie", "Vorbedingung: die Kategorie wird beim Laden-Wechsel übernommen")
        XCTAssertNil(StoreAssignmentOverrideService.shared.storeName(for: "Zahnseide"), "Vorbedingung")

        let result = try await run(try OrderFixtures.contract("valid/order-move_item.json"))

        assertDone(result, Self.id05, "move_item")
        XCTAssertEqual(item.store?.id, drugstore.id)
        XCTAssertEqual(item.category, twin.category, "Kategorie nicht wie bei adoptCategory übernommen")
        XCTAssertEqual(item.categoryManuallySet, twin.categoryManuallySet)
        XCTAssertEqual(item.lastModified, nowValue)
        XCTAssertNil(StoreAssignmentOverrideService.shared.storeName(for: "Zahnseide"), "eine Korrektur wurde gemerkt")
        XCTAssertEqual(pushedStores, [Set([market.id, drugstore.id])])
    }

    func testA7T7b_AssignedMemberStaysOnlyIfTheTargetIsSharedAndKnowsTheMember() async throws {
        let market = try store("A7-Markt"), plain = try store("A7-Privat"), sharedWithout = try store("A7-OhneAnna")
        let sharedWith = try store("A7-MitAnna")
        for shared in [sharedWith, sharedWithout] { share(shared) }
        sharedWith.addMember("Anna")
        sharedWithout.addMember("Bernd")
        let cases: [(Store, String)] = [(plain, ""), (sharedWithout, ""), (sharedWith, "Anna")]
        for (target, expected) in cases {
            let item = try seed("Milch", id: UUID(), in: market)
            item.assignedTo = "Anna"
            try container.mainContext.save()
            let result = try await run(order("move_item", item, storeID: target.id))
            XCTAssertEqual(result.outcome, "done", target.name)
            XCTAssertEqual(item.assignedTo, expected, target.name)
            XCTAssertEqual(item.store?.id, target.id)
        }
    }

    func testA7T8_MoveTargetMustExistBeActiveAndDifferFromTheCurrentStore() async throws {
        let market = try store("A7-Markt"), other = try store("A7-Zweit"), closed = try store("A7-Zu", active: false)
        let item = try seed(in: market)
        let stamp = OrderFixtures.exampleStamp
        let missing = OrderFixtures.itemOrder(kind: "move_item", itemID: item.id, expected: stamp, storeID: UUID())
        try await assertRejected(missing, "missing", "unbekannter Laden", itemID: item.id)
        let inactive = OrderFixtures.itemOrder(kind: "move_item", itemID: item.id, expected: stamp, storeID: closed.id)
        try await assertRejected(inactive, "missing", "deaktivierter Laden", itemID: item.id)
        let same = OrderFixtures.itemOrder(kind: "move_item", itemID: item.id, expected: stamp, storeID: market.id)
        try await assertRejected(same, "invalid", "derselbe Laden", itemID: item.id)

        let loose = try seed("Brot", id: UUID(), in: nil)
        let result = try await run(order("move_item", loose, storeID: other.id))
        assertDone(result, loose.id, "Artikel ohne Laden")
        XCTAssertEqual(loose.store?.id, other.id)
    }

    // MARK: A7-T9 / A7-T10 – withdraw_item

    func testA7T9_WithdrawItemExampleDeletesTheItemClaudeAdded() async throws {
        let market = try store("A7-Markt")
        let item = try seed("Käse", id: Self.id02, stamp: "2026-12-06T08:55:02Z", in: market)
        markAddedByClaude([item])

        let result = try await run(try OrderFixtures.contract("valid/order-withdraw_item.json"))

        assertDone(result, Self.id02, "withdraw_item")
        XCTAssertEqual(result.orderID, "0D0E0000-0000-4000-8000-000000000007")
        XCTAssertEqual(try items().count, 0, "der Artikel wurde nicht gelöscht")
        XCTAssertEqual(pushedStores, [[market.id]])
        XCTAssertEqual(trace.tombstones, [], "nicht geteilter Laden: kein Löschvermerk")
    }

    func testA7T10_WithdrawOnlyRemovesOpenItemsClaudeAdded() async throws {
        let market = try store("A7-Markt")
        let own = try seed("Eigener", id: UUID(), in: market)
        let completed = try seed("Abgehakt", id: UUID(), in: market, completed: true)
        let foreign = try seed("Fremder", id: UUID(), in: market)
        foreign.addedBy = "Anna"
        try container.mainContext.save()
        markAddedByClaude([completed])
        for (item, label) in [(own, "Artikel des Nutzers"), (completed, "abgehakter Artikel von Claude"), (foreign, "Artikel eines Mitglieds")] {
            try await assertRejected(order("withdraw_item", item), "invalid", label, itemID: item.id)
        }
        XCTAssertEqual(try items().count, 3, "ein Artikel wurde gelöscht")
    }

    // MARK: F347-T10 (Issue #347) – nur das Konto, über das der Artikel kam, zieht ihn zurück

    func testF347T10_OnlyTheAccountThatAddedTheItemCanWithdrawIt() async throws {
        typealias Owner = AccountOwnerFixtures
        let market = try store("F347-Markt")
        for (next, allowed) in [(Owner.subB, false), (Owner.subA, true)] {
            let wire = AccountWire([.token("A1"), .status(204), .token("N1")])
            let account = AccountState(
                client: ServiceClient(baseURL: OrderFixtures.base, transport: wire), store: InMemorySessionStore(), ledger: ledger
            )
            _ = try account.beginSignIn()
            await account.completeSignIn(identityToken: Owner.token(Owner.subA), code: "c")
            let item = try seed("Käse \(allowed)", id: UUID(), in: market), id = item.id
            markAddedByClaude([item])
            await account.signOut()
            _ = try account.beginSignIn()
            await account.completeSignIn(identityToken: Owner.token(next), code: "c")
            XCTAssertEqual(account.status, .signedIn)
            trace.events.removeAll()
            if allowed {
                assertDone(try await run(order("withdraw_item", item)), id, "dasselbe Konto")
                XCTAssertFalse(try items().contains { $0.id == id }, "der Artikel wurde nicht zurückgezogen")
            } else {
                try await assertRejected(order("withdraw_item", item), "invalid", "anderes Konto", itemID: id)
                XCTAssertTrue(try items().contains { $0.id == id }, "Konto B hat den Artikel von Konto A gelöscht")
            }
        }
    }

    // MARK: A7-T11 / A7-T12 – Formprüfung

    func testA7T11_InvalidExamplesOfTheFiveKindsAreRejectedInvalidAndChangeNothing() async throws {
        let market = try store("A7-Markt")
        try seed(in: market)
        try seed("Käse", id: Self.id02, stamp: "2026-12-06T08:55:02Z", in: market)
        try seed("Zahnseide", id: Self.id05, stamp: "2026-12-06T07:45:00Z", in: market)
        try seed("Brot", id: Self.id06, stamp: "2026-12-05T17:40:00Z", in: market, completed: true)
        markAddedByClaude(try items())
        let cases: [(String, UUID?, Bool)] = [
            ("order-check_off-ohne-stand", Self.id01, true), ("order-move_item-ohne-laden", Self.id05, true),
            ("order-uncheck-kleine-kennung", nil, true), ("order-update_item-leere-felder", Self.id01, true),
            ("order-update_item-menge-null", Self.id01, true), ("order-update_item-name", Self.id01, true),
            ("order-update_item-preis", Self.id01, true), ("order-withdraw_item-version-2", Self.id02, true),
            ("order-zusatzschluessel", Self.id01, true), ("order-delete_item", nil, false), ("order-create_store", nil, false),
        ]
        for (file, itemID, check) in cases {
            try await assertRejected(
                try OrderFixtures.contract("invalid/\(file).json"), "invalid", file, itemID: itemID, checkItemID: check
            )
        }
    }

    /// Formverletzungen je Art, jeweils an einem Artikel im passenden Zustand (sonst wäre es ein Zustandsfehler).
    private func formViolations(_ kind: String, _ valid: [String: Any]) -> [(String, [String: Any])] {
        func with(_ changes: [String: Any]) -> [String: Any] { valid.merging(changes) { _, new in new } }
        var cases: [(String, [String: Any])] = [("Zusatzschlüssel", with(["force": true]))]
        for key in valid.keys where key != "id" { cases.append(("\(key) fehlt", valid.filter { $0.key != key })) }
        let stamps: [Any] = ["2026-12-05T18:12:40.123Z", 5, "2026-12-05T18:12:40", "2026-02-30T10:00:00Z", "2026-12-05 18:12:40Z"]
        for stamp in stamps { cases.append(("expectedLastModified \(stamp)", with(["expectedLastModified": stamp]))) }
        cases.append(("itemID klein", with(["itemID": (valid["itemID"] as? String ?? "").lowercased()])))
        cases.append(("version 2", with(["version": 2])))
        if kind == "move_item" {
            cases.append(("storeID klein", with(["storeID": (valid["storeID"] as? String ?? "").lowercased()])))
            cases.append(("storeID keine UUID", with(["storeID": "laden"])))
        }
        return cases
    }

    private func fieldViolations(_ valid: [String: Any]) -> [(String, [String: Any])] {
        func with(_ fields: Any) -> [String: Any] { valid.merging(["fields": fields]) { _, new in new } }
        let bad: [(String, Any)] = [
            ("fields als Liste", [["quantity": 3]]), ("fields leer", [String: Any]()), ("Zusatzfeld", ["quantity": 3, "name": "X"]),
            ("quantity als Text", ["quantity": "3"]), ("quantity als Bool", ["quantity": true]), ("quantity 0", ["quantity": 0]),
            ("quantity negativ", ["quantity": -1]), ("quantity 10000", ["quantity": 10000]),
            ("unit 21 Zeichen", ["unit": String(repeating: "l", count: 21)]), ("unit unbekannt", ["unit": "parsec"]),
            ("unit Zahl", ["unit": 5]), ("note 501 Zeichen", ["note": String(repeating: "x", count: 501)]),
            ("note Zahl", ["note": 5]), ("urgent als Zahl", ["urgent": 1]), ("urgent als Text", ["urgent": "true"]),
        ]
        return bad.map { ($0.0, with($0.1)) }
    }

    func testA7T12_FormViolationsOfEveryKindAreRejectedInvalidAndChangeNothing() async throws {
        let scene = try makeScene()
        for kind in Self.kinds {
            let valid = try dictionary(try XCTUnwrap(scene.orders[kind]))
            let itemID = try XCTUnwrap(scene.items[kind]?.id)
            var cases = formViolations(kind, valid)
            if kind == "update_item" { cases += fieldViolations(valid) }
            for (label, object) in cases {
                let readable = (object["itemID"] as? String) == itemID.uuidString
                try await assertRejected(
                    OrderFixtures.json(object), "invalid", "\(kind): \(label)", itemID: readable ? itemID : nil
                )
            }
        }
    }

    func testA7T12b_EmptyUnitEmptyNoteAndTheLimitsThemselvesAreValid() async throws {
        let item = try seed(in: try store("A7-Markt"))
        item.unit = "kg"
        item.note = "Bio"
        item.estimatedPriceIsAutoDerived = false
        try container.mainContext.save()
        let valid: [[String: Any]] = [
            ["unit": ""], ["note": ""], ["quantity": 9999], ["note": String(repeating: "x", count: 500)],
            ["unit": "Dose"],
        ]
        for changes in valid {
            let changed = try await update(item, changes)
            XCTAssertFalse(changed.isEmpty, "\(changes) hat nichts geändert")
        }
        XCTAssertEqual(item.quantityAmount, 9999)
        XCTAssertEqual(item.unit, "Dose", "Schreibweise der Schnell-Eingabe (Issue #345)")
    }

    // MARK: A7-T13 – Prüfreihenfolge

    func testA7T13_CheckOrderIsFormThenMissingThenStaleThenState() async throws {
        let market = try store("A7-Markt")
        let completed = try seed("Brot", id: UUID(), in: market, completed: true)
        let pending = try seed("Milch", id: UUID(), in: market)
        let unknown = UUID()
        let wrongStamp = "2000-01-01T00:00:00Z"

        let formAndMissing = OrderFixtures.itemOrder(kind: "check_off", itemID: unknown, extra: ["force": true])
        try await assertRejected(formAndMissing, "invalid", "a) Form vor vorhanden", itemID: unknown)
        let missingAndStale = OrderFixtures.itemOrder(kind: "check_off", itemID: unknown, expected: wrongStamp)
        try await assertRejected(missingAndStale, "missing", "b) unbekannter Artikel vor Stand", itemID: unknown)
        let storeAndStale = OrderFixtures.itemOrder(kind: "move_item", itemID: pending.id, expected: wrongStamp, storeID: UUID())
        try await assertRejected(storeAndStale, "missing", "c) unbekannter Ziel-Laden vor Stand", itemID: pending.id)
        let staleAndState = OrderFixtures.itemOrder(kind: "check_off", itemID: completed.id, expected: wrongStamp)
        try await assertRejected(staleAndState, "stale", "d) Stand vor Zustand", itemID: completed.id)
        try await assertRejected(order("check_off", completed), "invalid", "e) richtiger Stand, falscher Zustand", itemID: completed.id)
    }

    // MARK: A7-T14 / A7-T15 – erwarteter Stand

    func testA7T14_AnItemChangedAfterTheExpectedStampIsStaleForEveryKind() async throws {
        let scene = try makeScene()
        for item in scene.items.values { item.lastModified = OrderFixtures.date("2026-12-05T18:12:45Z") }
        try container.mainContext.save()
        for kind in Self.kinds {
            let item = try XCTUnwrap(scene.items[kind])
            try await assertRejected(try XCTUnwrap(scene.orders[kind]), "stale", kind, itemID: item.id)
        }
        let example = try seed("Milch", id: Self.id01, stamp: "2026-12-05T18:12:45Z", in: scene.market)
        let result = try await raw(try OrderFixtures.contract("valid/order-check_off.json"))
        XCTAssertEqual(result, try contractDictionary("valid/result-stale.json"))
        XCTAssertFalse(example.isCompleted)
    }

    func testA7T15_OnlyWholeSecondsDecideAndAFractionNeverFalsifiesTheComparison() async throws {
        let market = try store("A7-Markt")
        let base = OrderFixtures.date("2026-12-05T18:12:40Z")
        let cases: [(TimeInterval, String, String)] = [(0.7, "done", "40.700"), (1.2, "stale", "41.200"), (-0.001, "stale", "39.999")]
        for (offset, outcome, label) in cases {
            let item = try seed("Milch", id: UUID(), in: market)
            item.lastModified = base.addingTimeInterval(offset)
            try container.mainContext.save()
            let result = try await run(OrderFixtures.itemOrder(kind: "check_off", itemID: item.id))
            XCTAssertEqual(result.outcome == "done" ? "done" : result.reason ?? "", outcome, label)
            XCTAssertEqual(item.isCompleted, outcome == "done", label)
        }
    }

    // MARK: A7-T16 – Zustand

    func testA7T16_StateMustFitTheKindForEveryKind() async throws {
        let market = try store("A7-Markt"), target = try store("A7-Ziel")
        let wrongState: [(String, Bool)] = [
            ("check_off", true), ("uncheck", false), ("update_item", true), ("move_item", true), ("withdraw_item", true),
        ]
        for (kind, completed) in wrongState {
            let item = try seed("Artikel-\(kind)", id: UUID(), in: market, completed: completed)
            markAddedByClaude([item])
            let body = order(kind, item, storeID: kind == "move_item" ? target.id : nil, fields: kind == "update_item" ? ["quantity": 3] : nil)
            try await assertRejected(body, "invalid", kind, itemID: item.id)
        }
    }

    // MARK: A7-T17 – Ergebnisform

    func testA7T17_ResultsCarryOrderIDAndItemIDLikeTheContractExamples() async throws {
        let market = try store("A7-Markt")
        try seed(in: market)
        let done = try await raw(try OrderFixtures.contract("valid/order-check_off.json"))
        XCTAssertEqual(done, try contractDictionary("valid/result-check_off.json"))

        let missing = try await raw(try OrderFixtures.contract("valid/order-move_item.json"))
        XCTAssertEqual(missing, try contractDictionary("valid/result-missing.json"))

        try seed("Käse", id: Self.id02, stamp: "2026-12-06T08:55:02Z", in: market)
        let invalid = try await raw(try OrderFixtures.contract("valid/order-withdraw_item.json"))
        XCTAssertEqual(invalid, try contractDictionary("valid/result-invalid.json"))

        let scene = try makeScene()
        for kind in Self.kinds {
            let dictionary = try await raw(try XCTUnwrap(scene.orders[kind]))
            XCTAssertEqual(Set(dictionary.allKeys.compactMap { $0 as? String }), ["itemID", "orderID", "outcome"], "\(kind): kein lines")
            XCTAssertEqual(dictionary["itemID"] as? String, scene.items[kind]?.id.uuidString, kind)
        }
    }

    // MARK: A7-T18 – nichts ändert sich bei Ablehnung (geteilter Laden)

    func testA7T18_RejectionsInASharedStoreChangeNothingAndSetNoTombstone() async throws {
        let scene = try makeScene(shared: true)
        let own = try seed("Eigener", id: UUID(), in: scene.market)
        let withdraw = order("withdraw_item", own)
        try await assertRejected(withdraw, "invalid", "Artikel des Nutzers", itemID: own.id)
        let staleOrder = OrderFixtures.itemOrder(kind: "update_item", itemID: own.id, expected: "2000-01-01T00:00:00Z", fields: ["quantity": 4])
        try await assertRejected(staleOrder, "stale", "veralteter Stand", itemID: own.id)
        let move = OrderFixtures.itemOrder(kind: "move_item", itemID: own.id, expected: OrderFixtures.stamp(own.lastModified), storeID: UUID())
        try await assertRejected(move, "missing", "unbekannter Ziel-Laden", itemID: own.id)
        let same = order("move_item", own, storeID: scene.market.id)
        try await assertRejected(same, "invalid", "derselbe Laden", itemID: own.id)
        XCTAssertEqual(try items().count, 6, "ein Artikel wurde gelöscht")
        // #343: das Ergebnis-Ledger enthält danach genau die vier abgelehnten Aufträge.
        let rejected = try [withdraw, staleOrder, move, same].map { try XCTUnwrap(try dictionary($0)["id"] as? String) }
        XCTAssertEqual(Set(resultLedger().keys), Set(rejected), "#343: die Ablehnungen sind nicht gemerkt")
    }

    // MARK: A7-T19 – geteilter Laden, withdraw_item

    func testA7T19_WithdrawInASharedStoreSetsTheTombstoneBeforeDeletingThenSavesThenSyncs() async throws {
        let scene = try makeScene(shared: true)
        let shareID = try XCTUnwrap(scene.market.shareID)
        let item = try XCTUnwrap(scene.items["withdraw_item"])
        let id = item.id

        let result = try await run(try XCTUnwrap(scene.orders["withdraw_item"]))

        assertDone(result, id, "withdraw_item")
        XCTAssertEqual(trace.events, ["tombstone", "save", "push", Self.resultKey], "Reihenfolge: Löschvermerk, Löschen, Speichern, Abgleich")
        XCTAssertEqual(trace.tombstones, ["\(shareID)|\(id.uuidString)"])
        XCTAssertEqual(trace.changesAt["tombstone"], [false], "der Artikel wurde schon vor dem Löschvermerk geändert")
        XCTAssertEqual(trace.changesAt["save"], [true], "beim Speichern stand keine Änderung an")
        XCTAssertEqual(pushedStores, [[scene.market.id]], "genau ein Abgleich für diesen Laden")
        XCTAssertFalse(try items().contains { $0.id == id })
    }

    func testA7T19b_TheDeletedItemDoesNotComeBackThroughTheRealSync() async throws {
        let scene = try makeScene(shared: true)
        let shareID = try XCTUnwrap(scene.market.shareID)
        let item = try XCTUnwrap(scene.items["withdraw_item"])
        let (id, name) = (item.id, item.name)
        let fake = FakeSharedStoreDatabase(allowedFields: nil)
        let service = SharedStoreService(database: fake)
        SyncCoordinator.shared.sharedStoreService = service
        SyncCoordinator.shared.modelContext = container.mainContext

        let execution = await executor(realPush: true, service: service).execute(try XCTUnwrap(scene.orders["withdraw_item"]))
        _ = try OrderFixtures.report(execution)

        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(5)
        while fake.lastSaved == nil, clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(400))
        let saved = try XCTUnwrap(fake.lastSaved, "der Abgleich wurde nicht angestoßen")
        XCTAssertEqual(saved.recordID.recordName, shareID)
        XCTAssertFalse((saved["itemsJSON"] as? String ?? "").contains(name), "der Artikel steht noch im geteilten Laden")
        XCTAssertTrue((saved["deletedJSON"] as? String ?? "").uppercased().contains(id.uuidString), "der Löschvermerk wurde nicht mitgesendet")
        XCTAssertEqual(fake.saveAttempts, 1)
    }

    // MARK: A7-T20 – geteilter Laden, move_item

    func testA7T20_MovingOutOfASharedStoreSetsTheTombstoneThenSyncsBothStores() async throws {
        let scene = try makeScene(shared: true)
        let shareID = try XCTUnwrap(scene.market.shareID)
        let item = try XCTUnwrap(scene.items["move_item"])

        let result = try await run(try XCTUnwrap(scene.orders["move_item"]))

        assertDone(result, item.id, "move_item")
        XCTAssertEqual(trace.events, ["tombstone", "save", "push", Self.resultKey])
        XCTAssertEqual(trace.tombstones, ["\(shareID)|\(item.id.uuidString)"], "Löschvermerk im alten Laden")
        XCTAssertEqual(trace.changesAt["tombstone"], [false])
        XCTAssertEqual(trace.changesAt["save"], [true])
        XCTAssertEqual(pushedStores, [Set([scene.market.id, scene.target.id])], "ein Aufruf mit beiden Läden")
        XCTAssertEqual(item.store?.id, scene.target.id)
    }

    func testA7T20b_MovingOutOfAnUnsharedStoreSetsNoTombstone() async throws {
        let scene = try makeScene(shared: false)
        share(scene.target)
        let item = try XCTUnwrap(scene.items["move_item"])

        let result = try await run(try XCTUnwrap(scene.orders["move_item"]))

        assertDone(result, item.id, "move_item")
        XCTAssertEqual(trace.tombstones, [], "nicht geteilter Laden: kein Löschvermerk")
        XCTAssertEqual(trace.events, ["save", "push", Self.resultKey])
        XCTAssertEqual(pushedStores.count, 1)
        XCTAssertTrue(pushedStores.first?.contains(scene.target.id) == true, "der geteilte Ziel-Laden wurde nicht abgeglichen")
    }

    // MARK: A7-T21 – geteilter Laden, Rest

    func testA7T21_CheckOffUncheckAndUpdateSyncTheStoreOnceWithoutATombstone() async throws {
        let scene = try makeScene(shared: true)
        for kind in ["check_off", "uncheck", "update_item"] {
            trace.events.removeAll()
            pushed = []
            let item = try XCTUnwrap(scene.items[kind])
            let result = try await run(try XCTUnwrap(scene.orders[kind]))
            assertDone(result, item.id, kind)
            XCTAssertEqual(pushedStores, [[scene.market.id]], "\(kind): genau ein Abgleich des Ladens")
            XCTAssertEqual(trace.events, ["save", "push", Self.resultKey], kind)
        }
        XCTAssertEqual(trace.tombstones, [])
    }

    func testA7T21b_InAnUnsharedStoreTheSyncChangesNothing() async throws {
        let scene = try makeScene(shared: false)
        let fake = FakeSharedStoreDatabase(allowedFields: nil)
        SyncCoordinator.shared.sharedStoreService = SharedStoreService(database: fake)
        SyncCoordinator.shared.modelContext = container.mainContext
        let item = try XCTUnwrap(scene.items["check_off"])

        let execution = await executor(realPush: true).execute(try XCTUnwrap(scene.orders["check_off"]))
        assertDone(try OrderFixtures.report(execution), item.id, "check_off")

        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(fake.saveAttempts, 0, "ein nicht geteilter Laden wurde abgeglichen")
        XCTAssertTrue(item.isCompleted)
    }

    // MARK: A7-T22 – Speichern scheitert

    func testA7T22_AFailingSaveRollsBackEveryKindTakesTheTombstoneBackAndTheRetryIsDone() async throws {
        let scene = try makeScene(shared: true)
        let shareID = try XCTUnwrap(scene.market.shareID)
        let service = SharedStoreService(database: FakeSharedStoreDatabase(allowedFields: nil))
        for kind in Self.kinds {
            let body = try XCTUnwrap(scene.orders[kind])
            let (before, state) = (try snapshot(), ledgerState())
            // Vermerke früherer, erfolgreicher Wiederholungen (move_item) bleiben zu Recht stehen.
            let pendingBefore = await service.pendingDeletions(shareID: shareID)
            trace.events.removeAll()
            pushed = []
            failSave = true

            let execution = await executor(service: service).execute(body)

            XCTAssertEqual(execution, .stopped(.executionFailed), kind)
            XCTAssertEqual(try snapshot(), before, "\(kind): Artikel nicht wie vorher")
            XCTAssertFalse(container.mainContext.hasChanges, "\(kind): kein rollback()")
            XCTAssertEqual(ledgerState(), state, "\(kind): Ledger oder Kennungsliste geschrieben")
            XCTAssertEqual(pushed, [], "\(kind): Abgleich angestoßen")
            let pending = await service.pendingDeletions(shareID: shareID)
            XCTAssertEqual(pending, pendingBefore, "\(kind): der Löschvermerk steht noch")
            let sharedOut = ["move_item", "withdraw_item"].contains(kind)
            XCTAssertEqual(trace.events, sharedOut ? ["tombstone", "untombstone"] : [], kind)
            let id = try XCTUnwrap(try dictionary(body)["id"] as? String)
            XCTAssertNil(resultLedger()[id], "\(kind): #343 ein Speicherfehler wurde im Ergebnis-Ledger gemerkt")

            failSave = false
            let retry = try await run(body, service: service)
            XCTAssertEqual(retry.outcome, "done", "\(kind): Wiederholung")
            XCTAssertNotNil(resultLedger()[id], "\(kind): #343 das done der Wiederholung ist nicht gemerkt")
        }
    }

    // MARK: A7-T23 – Wiederholung nach done (seit #343: dasselbe Ergebnis aus dem Ergebnis-Ledger)

    func testA7T23_RepeatingADoneOrderReportsTheSameResultAndHasNoEffect() async throws {
        let scene = try makeScene()
        for kind in Self.kinds {
            let body = try XCTUnwrap(scene.orders[kind])
            let first = try await reported(body)
            XCTAssertEqual(try OrderFixtures.result(first).outcome, "done", kind)
            try await assertRepeatIsRemembered(body, first: first, "Wiederholung \(kind)")
        }
        XCTAssertEqual(try items().count, 4, "nur der zurückgezogene Artikel ist weg")
    }

    // MARK: A7-T24 – Schreibreihenfolge

    func testA7T24_WriteOrderIsTombstoneChangeSaveSyncAndNeverLedgerOrAddedList() async throws {
        let scene = try makeScene(shared: true)
        for kind in Self.kinds {
            trace.events.removeAll()
            trace.changesAt = [:]
            let result = try await run(try XCTUnwrap(scene.orders[kind]))
            XCTAssertEqual(result.outcome, "done", kind)
            if ["move_item", "withdraw_item"].contains(kind) {
                XCTAssertEqual(trace.events, ["tombstone", "save", "push", Self.resultKey], kind)
                XCTAssertEqual(trace.changesAt["tombstone"], [false], "\(kind): Vermerk vor der Änderung")
                XCTAssertEqual(trace.changesAt["save"], [true], "\(kind): Änderung vor dem Speichern")
            } else {
                XCTAssertEqual(trace.events, ["save", "push", Self.resultKey], kind)
            }
        }
        XCTAssertFalse(trace.events.contains(OrderLedger.ledgerKey) || trace.events.contains(OrderLedger.addedKey))
    }

    // MARK: A7-T25 – Ledger unberührt

    func testA7T25_TheFiveKindsNeverWriteLedgerOrAddedList() async throws {
        let scene = try makeScene()
        let line: [String: Any] = ["lineID": UUID().uuidString, "outcome": "added", "itemID": UUID().uuidString, "at": nowValue.timeIntervalSince1970]
        ledger.record([line], added: [UUID()], now: nowValue)
        trace.events.removeAll()
        let state = ledgerState()
        let withdrawn = try XCTUnwrap(scene.items["withdraw_item"]).id
        let own = try seed("Eigener", id: UUID(), in: scene.market)

        try await assertRejected(order("withdraw_item", own), "invalid", "abgelehnt", itemID: own.id)
        for kind in Self.kinds {
            let result = try await run(try XCTUnwrap(scene.orders[kind]))
            XCTAssertEqual(result.outcome, "done", kind)
        }

        XCTAssertEqual(ledgerState(), state, "Ledger oder Kennungsliste verändert")
        XCTAssertTrue(ledger.addedItems().contains(withdrawn), "die Kennung des zurückgezogenen Artikels bleibt in der Liste")
        XCTAssertEqual(resultLedger().count, 6, "#343: das Ergebnis-Ledger wächst um die Ablehnung und die fünf done")
    }

    // MARK: A7-T26 / A7-T27 – kein .skip, Quelltext

    func testA7T26_TheExtraKeyExampleIsRejectedInvalidAndTheSkipIsGone() async throws {
        let market = try store("A7-Markt")
        try seed(in: market)
        try await assertRejected(
            try OrderFixtures.contract("invalid/order-zusatzschluessel.json"), "invalid", "order-zusatzschluessel.json", itemID: Self.id01
        )
        let source = try OrderFixtures.source("OrderExecutor.swift")
        for needle in ["case skip", ".skip", "otherKinds"] { XCTAssertFalse(source.contains(needle), "OrderExecutor.swift enthält \(needle)") }
    }

    func testA7T27_SourceLogsOnlyCaseNamesAndKeepsItsBoundaries() throws {
        let forbidden = try NSRegularExpression(
            pattern: #"\\\(\s*(error\b|String\(describing:\s*error\)|[^)]*(localizedDescription|token|body|data|url|request|order|line|text|\.name\b|itemName|storeName|item\b|store\b|uuid|device|identity|note|\bid\b))"#,
            options: [.caseInsensitive]
        )
        for name in ["OrderExecutor.swift", "OrderExecutor+Items.swift", "ShoppingItem+Move.swift"] {
            let text = try OrderFixtures.source(name)
            for line in text.components(separatedBy: "\n") where line.contains("logger.") {
                XCTAssertNil(forbidden.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)), "\(name): \(line)")
            }
            for needle in ["developerMode", "CommandLine", "launchArguments", "@Model", "import SwiftUI", "Task {", "recordCheckOff"] {
                XCTAssertFalse(text.contains(needle), "\(name) enthält \(needle)")
            }
        }
        let executor = try OrderFixtures.source("OrderExecutor.swift")
        XCTAssertTrue(executor.contains("func execute(_ body: Data) async -> OrderExecution"), "execute ist nicht async")
    }

    // MARK: A7-T28 – Fassade move(to:)

    func testA7T28_MoveToSetsTheStoreAdoptsTheCategoryClearsUnknownMembersAndSetsLastModified() throws {
        let old = try store("Alt"), target = try store("Neu", categories: Category.drugstore)
        old.customCategoryEmojis["Meine Kategorie"] = "🍎"
        let inStore = try seed("Zahnseide", id: UUID(), in: old)
        inStore.category = "Meine Kategorie"
        inStore.assignedTo = "Anna"
        let twin = ShoppingItem(name: "Zahnseide")
        twin.category = "Meine Kategorie"
        target.adoptCategory(of: twin, from: old)
        XCTAssertNotEqual(twin.category, "Meine Kategorie", "Vorbedingung")
        let moment = Date(timeIntervalSince1970: 1_800_000_000)

        let returned = inStore.move(to: target, now: moment)

        XCTAssertEqual(returned?.id, old.id, "gibt den alten Laden zurück")
        XCTAssertEqual(inStore.store?.id, target.id)
        XCTAssertEqual(inStore.category, twin.category)
        XCTAssertEqual(inStore.categoryManuallySet, twin.categoryManuallySet)
        XCTAssertEqual(inStore.assignedTo, "", "unbekanntes Mitglied bleibt nicht zugewiesen")
        XCTAssertEqual(inStore.lastModified, moment)

        let loose = try seed("Brot", id: UUID(), in: nil)
        loose.assignedTo = "Anna"
        XCTAssertNil(loose.move(to: target, now: moment), "ohne alten Laden gibt es nichts zurückzugeben")
        XCTAssertEqual(loose.store?.id, target.id)
        XCTAssertEqual(loose.assignedTo, "")
        XCTAssertEqual(loose.lastModified, moment)
    }

    // MARK: A7-T29 – Verdrahtung der zwei Schnell-Eingabe-Wege

    /// Der Rumpf einer Funktion: von der Signatur bis zur passenden schließenden Klammer.
    private func body(of signature: String, in source: String) throws -> String {
        let start = try XCTUnwrap(source.range(of: signature), "\(signature) fehlt")
        var depth = 0, seenOpening = false
        var end = start.upperBound
        for index in source[start.upperBound...].indices {
            end = index
            if source[index] == "{" { depth += 1; seenOpening = true }
            if source[index] == "}" { depth -= 1 }
            if seenOpening, depth == 0 { break }
        }
        return String(source[start.lowerBound...end])
    }

    func testA7T29_BothQuickAddWaysMoveThroughTheFacade() throws {
        let views = try OrderFixtures.appSource("Views/Home/QuickAddTargetViews.swift")
        let home = try OrderFixtures.appSource("Views/Home/HomeView.swift")
        let assign = try body(of: "func assign(_ item: ShoppingItem, to store: Store, remember: Bool)", in: views)
        let correct = try body(of: "func correctQuickAddStore(to newStore: Store)", in: home)
        for (name, text) in [("assign", assign), ("correctQuickAddStore", correct)] {
            XCTAssertTrue(text.contains("move(to:"), "\(name) schreibt nicht über move(to:)")
            XCTAssertFalse(text.contains("item.store ="), "\(name) weist item.store noch selbst zu")
        }
        XCTAssertTrue(assign.contains("remember"), "das Merken bleibt in der Ansicht")
        XCTAssertTrue(correct.contains("StoreAssignmentOverrideService.shared.remember"), "die gemerkte Korrektur bleibt in der Ansicht")
    }
}

// MARK: - #343 Ergebnis-Ledger je Auftrag

/// Issue #343 (Epic #279): Geht die Rückmeldung eines ausgeführten Auftrags verloren, gibt der Dienst ihn erneut aus; die App
/// meldet dann Byte für Byte das gemerkte Ergebnis, ohne zu prüfen, zu speichern oder abzugleichen
/// (`docs/specs/services/claude-auftraege-ergebnis-ledger.md`, Tests #343-T1 bis #343-T11, #343-T13, #343-T16).
extension OrderExecutorItemsTests {
    /// Das Ergebnis-Ledger, wie es in der Test-Suite liegt: Auftragskennung → gemerktes Ergebnis samt `at`.
    func resultLedger() -> [String: [String: Any]] {
        defaults.data(forKey: Self.resultKey).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: [String: Any]] } ?? [:]
    }

    /// Führt aus und liefert die gemeldeten Bytes.
    func reported(_ body: Data, line: UInt = #line) async throws -> Data {
        guard case .report(let data) = await executor().execute(body) else {
            XCTFail("kein Ergebnis", line: line)
            return Data()
        }
        return data
    }

    /// Die erneute Ausgabe liefert dieselben Bytes wie `first` und ändert nichts: Container, Zeilen-Ledger, Kennungsliste,
    /// kein Speichern, kein Abgleich, kein Löschvermerk, kein Schreiben eines Ledgers.
    func assertRepeatIsRemembered(_ body: Data, first: Data, _ label: String, line: UInt = #line) async throws {
        let before = try snapshot(), state = ledgerState(), stored = OrderFixtures.raw(defaults, Self.resultKey)
        trace.events.removeAll()
        trace.tombstones = []
        pushed = []
        let again = try await reported(body, line: line)
        XCTAssertEqual(
            String(decoding: again, as: UTF8.self), String(decoding: first, as: UTF8.self), "\(label): anderes Ergebnis", line: line
        )
        XCTAssertEqual(try snapshot(), before, "\(label): Container verändert", line: line)
        XCTAssertFalse(container.mainContext.hasChanges, "\(label): ungespeicherte Änderung", line: line)
        XCTAssertEqual(ledgerState(), state, "\(label): Zeilen-Ledger oder Kennungsliste verändert", line: line)
        XCTAssertEqual(OrderFixtures.raw(defaults, Self.resultKey), stored, "\(label): Ergebnis-Ledger neu geschrieben", line: line)
        XCTAssertEqual(trace.events, [], "\(label): Speichern, Abgleich, Löschvermerk oder Ledger", line: line)
        XCTAssertEqual(pushed.flatMap { $0 }, [], "\(label): Abgleich angestoßen", line: line)
        XCTAssertEqual(trace.tombstones, [], "\(label): Löschvermerk gesetzt", line: line)
    }

    /// Erste Ausführung (Rückmeldung als verloren gedacht), Prüfung des gemerkten Eintrags, dann die erneute Ausgabe.
    @discardableResult
    func firstThenRepeat(_ body: Data, _ label: String, outcome: String = "done", line: UInt = #line) async throws -> Data {
        let first = try await reported(body, line: line)
        XCTAssertEqual(try OrderFixtures.result(first).outcome, outcome, "\(label): erste Ausführung", line: line)
        let id = try XCTUnwrap(try dictionary(body)["id"] as? String)
        let entry = resultLedger()[id]
        XCTAssertNotNil(entry, "\(label): das Ergebnis steht nicht im Ergebnis-Ledger", line: line)
        try await assertRepeatIsRemembered(body, first: first, label, line: line)
        return first
    }

    // MARK: #343-T1 bis #343-T6 – Rückmeldung verloren, erneut ausgegeben, dasselbe Ergebnis

    func test343T1_ARedeliveredCheckOffReportsTheSameDoneInsteadOfStale() async throws {
        let item = try seed(in: try store("343-Markt"))
        try await firstThenRepeat(try OrderFixtures.contract("valid/order-check_off.json"), "check_off")
        XCTAssertTrue(item.isCompleted, "der Artikel ist nicht mehr abgehakt")
    }

    func test343T2_ARedeliveredUncheckReportsTheSameDone() async throws {
        let item = try seed("Brot", id: Self.id06, stamp: "2026-12-05T17:40:00Z", in: try store("343-Markt"), completed: true)
        try await firstThenRepeat(try OrderFixtures.contract("valid/order-uncheck.json"), "uncheck")
        XCTAssertFalse(item.isCompleted, "der Artikel ist nicht mehr offen")
    }

    func test343T3_ARedeliveredUpdateItemReportsTheSameDoneAndKeepsTheFields() async throws {
        let item = try seed(in: try store("343-Markt"))
        let body = try OrderFixtures.contract("valid/order-update_item.json")
        let first = try await reported(body)
        XCTAssertEqual(try OrderFixtures.result(first).outcome, "done")
        let (changed, modified) = (fields(item), item.lastModified)
        nowValue = nowValue.addingTimeInterval(60)
        try await assertRepeatIsRemembered(body, first: first, "update_item")
        XCTAssertEqual(fields(item), changed, "die Felder der ersten Ausführung haben sich geändert")
        XCTAssertEqual(item.lastModified, modified, "lastModified wurde ein zweites Mal gesetzt")
    }

    func test343T4_ARedeliveredMoveItemReportsTheSameDoneAndTheItemStaysInTheTarget() async throws {
        let market = try store("343-Markt"), drugstore = try store("dm", categories: Category.drugstore, id: OrderFixtures.exampleStoreID)
        let item = try seed("Zahnseide", id: Self.id05, stamp: "2026-12-06T07:45:00Z", in: market)
        try await firstThenRepeat(try OrderFixtures.contract("valid/order-move_item.json"), "move_item")
        XCTAssertEqual(item.store?.id, drugstore.id, "der Artikel steht nicht mehr im Ziel-Laden")
    }

    func test343T5_ARedeliveredWithdrawItemReportsTheSameDoneInsteadOfMissing() async throws {
        let item = try seed("Käse", id: Self.id02, stamp: "2026-12-06T08:55:02Z", in: try store("343-Markt"))
        markAddedByClaude([item])
        try await firstThenRepeat(try OrderFixtures.contract("valid/order-withdraw_item.json"), "withdraw_item")
        XCTAssertEqual(try items().count, 0)
    }

    func test343T6_ARedeliveredAddItemsReportsTheSameLinesFromTheResultLedger() async throws {
        let market = try store("343-Markt")
        let order = OrderFixtures.order(["Milch", "Brot"], storeID: market.id)
        let first = try await firstThenRepeat(order.data, "add_items")
        XCTAssertEqual(try OrderFixtures.result(first).lines.map(\.outcome), ["added", "added"])
        XCTAssertEqual(try items().count, 2, "die Wiederholung hat einen zweiten Artikel angelegt")
        let entry = try XCTUnwrap(resultLedger()[order.id.uuidString])
        XCTAssertEqual((entry["lines"] as? [[String: Any]])?.count, 2, "die Zeilen gehören zum gemerkten Ergebnis")
    }

    // MARK: #343-T7 – Ablehnungen aus der Zustandsprüfung werden gemerkt

    func test343T7_ARememberedRejectionStaysEvenIfTheOrderWouldNowBeDone() async throws {
        let market = try store("343-Markt")
        let old = "2000-01-01T00:00:00Z"

        // stale: danach den Stand angleichen.
        let staleItem = try seed("Alt", id: UUID(), in: market)
        let stale = OrderFixtures.itemOrder(kind: "check_off", itemID: staleItem.id, expected: old)
        let staleFirst = try await reported(stale)
        XCTAssertEqual(try OrderFixtures.result(staleFirst).reason, "stale")
        staleItem.lastModified = OrderFixtures.date(old)
        try container.mainContext.save()
        try await assertRepeatIsRemembered(stale, first: staleFirst, "stale")
        XCTAssertFalse(staleItem.isCompleted)

        // missing: danach den Artikel anlegen.
        let unknown = UUID()
        let missing = OrderFixtures.itemOrder(kind: "check_off", itemID: unknown)
        let missingFirst = try await reported(missing)
        XCTAssertEqual(try OrderFixtures.result(missingFirst).reason, "missing")
        let late = try seed("Spät", id: unknown, in: market)
        try await assertRepeatIsRemembered(missing, first: missingFirst, "missing")
        XCTAssertFalse(late.isCompleted)

        // invalid aus `fits`: danach den Zustand passend machen, Stand gleich.
        let done = try seed("Fertig", id: UUID(), in: market, completed: true)
        let wrongState = order("check_off", done)
        let invalidFirst = try await reported(wrongState)
        XCTAssertEqual(try OrderFixtures.result(invalidFirst).reason, "invalid")
        let stamp = done.lastModified
        done.isCompleted = false
        done.lastModified = stamp
        try container.mainContext.save()
        try await assertRepeatIsRemembered(wrongState, first: invalidFirst, "invalid aus fits")
        XCTAssertFalse(done.isCompleted)

        // add_items auf einen unbekannten Laden: danach den Laden anlegen.
        let storeID = UUID()
        let add = OrderFixtures.order(["Milch"], storeID: storeID)
        let addFirst = try await reported(add.data)
        XCTAssertEqual(try OrderFixtures.result(addFirst).reason, "missing")
        try store("343-Neu", id: storeID)
        try await assertRepeatIsRemembered(add.data, first: addFirst, "add_items missing")
        XCTAssertEqual(try items().filter { $0.name == "Milch" }.count, 0)
    }

    // MARK: #343-T8 – Form-invalid ist nie ein Treffer und wird nie gemerkt

    func test343T8_AKnownOrderIDWithABrokenFormIsRejectedInvalidAndNeverRemembered() async throws {
        let item = try seed(in: try store("343-Markt"))
        let id = UUID()
        _ = try await reported(OrderFixtures.itemOrder(kind: "check_off", itemID: item.id, id: id))
        trace.events.removeAll()
        pushed = []
        let stored = OrderFixtures.raw(defaults, Self.resultKey)
        XCTAssertNotNil(resultLedger()[id.uuidString], "Vorbedingung: das done ist gemerkt")

        var withoutStamp = try dictionary(OrderFixtures.itemOrder(kind: "check_off", itemID: item.id, id: id))
        withoutStamp["expectedLastModified"] = nil
        let broken: [(Data, String)] = [
            (OrderFixtures.itemOrder(kind: "check_off", itemID: item.id, id: id, extra: ["force": true]), "Zusatzschlüssel"),
            (OrderFixtures.json(withoutStamp), "fehlender Pflichtschlüssel"),
            (OrderFixtures.itemOrder(kind: "check_off", itemID: item.id, id: id, extra: ["version": 2]), "version 2"),
        ]
        for (body, label) in broken {
            try await assertRejected(body, "invalid", label, itemID: item.id)
            XCTAssertEqual(OrderFixtures.raw(defaults, Self.resultKey), stored, "\(label): Ergebnis-Ledger verändert")
        }
        let fresh = UUID()
        try await assertRejected(OrderFixtures.itemOrder(kind: "check_off", itemID: item.id, id: fresh, extra: ["force": true]),
                                 "invalid", "neue Kennung", itemID: item.id)
        XCTAssertNil(resultLedger()[fresh.uuidString], "ein formverletzter Auftrag wurde gemerkt")
    }

    // MARK: #343-T9 – Speicherfehler wird nicht gemerkt

    /// Ein Lesefehler endet im selben `nil`-Weg wie der Speicherfehler (`stopped(.executionFailed)`); eine Naht zum Erzwingen
    /// eines Lesefehlers gibt es nicht, deshalb deckt der Speicherfehler den gemeinsamen Weg ab.
    func test343T9_AFailingSaveIsNeverRememberedAndTheRetryIs() async throws {
        let scene = try makeScene()
        var bodies = Self.kinds.map { (scene.orders[$0]!, $0) }
        bodies.append((OrderFixtures.order(["Milch"], storeID: scene.market.id).data, "add_items"))
        for (body, kind) in bodies {
            let id = try XCTUnwrap(try dictionary(body)["id"] as? String)
            failSave = true
            let execution = await executor().execute(body)
            XCTAssertEqual(execution, .stopped(.executionFailed), kind)
            XCTAssertNil(resultLedger()[id], "\(kind): ein Speicherfehler wurde gemerkt")
            failSave = false
            let retry = try await run(body)
            XCTAssertEqual(retry.outcome, "done", "\(kind): Wiederholung")
            XCTAssertNotNil(resultLedger()[id], "\(kind): das done der Wiederholung ist nicht gemerkt")
        }
    }

    // MARK: #343-T10 – Frist 60 Tage

    func test343T10_EntriesHoldSixtyDaysAndOlderOnesAreDroppedOnTheNextWrite() async throws {
        let market = try store("343-Markt")
        let a = try seed("A", id: UUID(), in: market), b = try seed("B", id: UUID(), in: market), c = try seed("C", id: UUID(), in: market)
        markAddedByClaude([a])
        let start = nowValue
        let orderA = order("check_off", a), orderC = order("check_off", c)
        _ = try await reported(orderA)
        _ = try await reported(orderC)
        nowValue = start.addingTimeInterval(2 * 86400)
        let orderB = order("check_off", b)
        let firstB = try await reported(orderB)

        nowValue = start.addingTimeInterval(61 * 86400)
        try await assertRepeatIsRemembered(orderB, first: firstB, "Eintrag von vor 59 Tagen")
        let againA = try await run(orderA)
        XCTAssertEqual(againA.reason, "stale", "ein Eintrag von vor 61 Tagen wurde noch geliefert")
        let cID = try XCTUnwrap(try dictionary(orderC)["id"] as? String), bID = try XCTUnwrap(try dictionary(orderB)["id"] as? String)
        XCTAssertNil(resultLedger()[cID], "der abgelaufene Eintrag wurde beim Schreiben nicht entfernt")
        XCTAssertNotNil(resultLedger()[bID], "ein gültiger Eintrag wurde entfernt")
        XCTAssertTrue(ledger.addedItems().contains(a.id), "die Kennungsliste hat Einträge verloren")
    }

    // MARK: #343-T11 – anderes Gerät (leeres Ergebnis-Ledger)

    func test343T11_WithoutTheResultLedgerTheRepeatIsStaleOrMissingAsBefore() async throws {
        let scene = try makeScene()
        for kind in Self.kinds {
            let body = try XCTUnwrap(scene.orders[kind]), id = try XCTUnwrap(scene.items[kind]).id
            let first = try await run(body)
            XCTAssertEqual(first.outcome, "done", kind)
            defaults.removeObject(forKey: Self.resultKey)
            trace.events.removeAll()
            pushed = []
            try await assertRejected(body, kind == "withdraw_item" ? "missing" : "stale", "anderes Gerät \(kind)", itemID: id)
        }
    }

    // MARK: #343-T13 – Ort, Schreibzeit, Abmeldung, Inhalt

    func test343T13_TheResultLedgerIsWrittenAfterSaveAndSyncHoldsNoIDsAndNobodyDeletesIt() async throws {
        let scene = try makeScene(shared: true)
        for kind in Self.kinds {
            trace.events.removeAll()
            let body = try XCTUnwrap(scene.orders[kind])
            _ = try await reported(body)
            XCTAssertEqual(trace.events.last, Self.resultKey, "\(kind): das Ergebnis-Ledger ist nicht der letzte Schritt vor dem Melden")
            XCTAssertEqual(trace.events.filter { $0 == Self.resultKey }.count, 1, kind)
            let id = try XCTUnwrap(try dictionary(body)["id"] as? String)
            let entry = try XCTUnwrap(resultLedger()[id], kind)
            XCTAssertTrue(Set(entry.keys).isSubset(of: ["outcome", "reason", "lines", "at"]), "\(kind): \(entry.keys.sorted())")
            XCTAssertEqual(entry["at"] as? Double, nowValue.timeIntervalSince1970, kind)
        }
        let source = try OrderFixtures.source("OrderExecutor.swift")
        XCTAssertTrue(source.contains("\"\(Self.resultKey)\""), "der Schlüssel heißt nicht claudeOrderResultLedger")
        XCTAssertTrue(source.contains("UserDefaults(suiteName: SharedModelContainer.appGroupID)"), "die Ablage ist nicht die App-Gruppe")
        // Abmeldung (und jeder andere Weg) löscht das Ergebnis-Ledger nicht: der Schlüssel kommt nur in OrderExecutor.swift vor.
        for name in ["AccountState.swift", "AccountWiring.swift", "OrderPuller.swift", "TranscriptSender.swift", "TranscriptTrigger.swift"] {
            XCTAssertFalse(try OrderFixtures.source(name).contains(Self.resultKey), name)
        }
    }

    // MARK: #343-T16 – Quelltext

    func test343T16_FirstLineNamesTheIssueAndTheSourceKeepsItsBoundaries() throws {
        let source = try OrderFixtures.source("OrderExecutor.swift")
        XCTAssertTrue(source.components(separatedBy: "\n").first?.contains("#343") == true, "Zeile 1 nennt #343 nicht")
        for forbidden in ["developerMode", "CommandLine", "import SwiftUI"] {
            XCTAssertFalse(source.contains(forbidden), forbidden)
        }
    }
}
