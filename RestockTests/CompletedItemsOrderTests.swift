import XCTest
import SwiftData
@testable import Restock

/// Issue #411: Der Abschnitt „Erledigt“ zeigt das zuletzt Abgehakte oben.
@MainActor
final class CompletedItemsOrderTests: XCTestCase {

    private var container: ModelContainer!
    private var context: ModelContext!
    private var store: Store!
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUpWithError() throws {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        container = try ModelContainer(for: schema, configurations: config)
        context = ModelContext(container)
        store = Store(name: "UT-Erledigt", emoji: "🛒", colorHex: "#0050AA")
        context.insert(store)
    }

    override func tearDown() {
        store.removeRouteData()
        store = nil
        context = nil
        container = nil
        super.tearDown()
    }

    private func add(_ name: String, added: TimeInterval, completed: TimeInterval?, done: Bool = true) {
        let item = ShoppingItem(name: name, store: store)
        item.addedDate = t0.addingTimeInterval(added)
        item.isCompleted = done
        item.completedDate = completed.map { t0.addingTimeInterval($0) }
        context.insert(item)
    }

    func testLastCheckedItemComesFirstRegardlessOfAddOrder() {
        add("Milch", added: 0, completed: 200)
        add("Brot", added: 1, completed: 400)
        add("Apfel", added: 2, completed: 100)
        add("Gouda", added: 3, completed: 300)
        add("Offen", added: 4, completed: nil, done: false)
        XCTAssertEqual(store.completedItemsNewestFirst.map(\.name), ["Brot", "Gouda", "Milch", "Apfel"])
    }

    func testItemsWithoutCheckOffDateComeLastNewestAddedFirst() {
        add("Alt 1", added: 10, completed: nil)
        add("Milch", added: 0, completed: 100)
        add("Alt 2", added: 20, completed: nil)
        add("Brot", added: 1, completed: 200)
        XCTAssertEqual(store.completedItemsNewestFirst.map(\.name), ["Brot", "Milch", "Alt 2", "Alt 1"])
    }
}
