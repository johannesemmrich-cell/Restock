import XCTest
import SwiftData
@testable import Restock

/// Issue #291 (Epic #279, A4): Abschrift für die Claude-Verbindung nach `docs/vertrag/claude-verbindung.md`.
/// Beispiele und Schema liegen unter `contracts/claude/` und werden aus dem Repo gelesen.
final class ClaudeTranscriptTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!
    private var sharedStores: [Store] = []

    private let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    private let now = ISO8601DateFormatter().date(from: "2026-12-06T09:00:00Z")!

    override func setUpWithError() throws {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        container = try ModelContainer(for: schema, configurations: config)
        context = ModelContext(container)
    }

    override func tearDown() {
        sharedStores.forEach { $0.shareID = nil }
        sharedStores = []
        context = nil
        container = nil
        super.tearDown()
    }

    // MARK: - Hilfen

    private var contracts: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("contracts/claude")
    }

    private func contractData(_ path: String) throws -> Data {
        try Data(contentsOf: contracts.appendingPathComponent(path))
    }

    private func json(_ data: Data) throws -> NSDictionary {
        try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? NSDictionary)
    }

    private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

    private func store(_ name: String, emoji: String = "🛒", sortIndex: Int = 0) -> Store {
        let store = Store(name: name, emoji: emoji, colorHex: "#000000")
        store.sortIndex = sortIndex
        context.insert(store)
        return store
    }

    @discardableResult
    private func item(_ name: String, in store: Store?, category: String? = nil) -> ShoppingItem {
        let item = ShoppingItem(name: name, store: store)
        if let category {
            item.category = category
            item.categoryManuallySet = true
        }
        context.insert(item)
        item.store = store
        return item
    }

    private func records(_ name: String, store: String, daysAgo: [Int]) -> [PurchaseRecord] {
        daysAgo.map { days in
            let record = PurchaseRecord(itemName: name, storeName: store)
            record.date = now.addingTimeInterval(-Double(days) * 86400)
            context.insert(record)
            return record
        }
    }

    private func make(
        stores: [Store], items: [ShoppingItem], records: [PurchaseRecord] = [],
        banner: ClaudeTranscript.BannerState = .init(), addedByClaude: Set<UUID> = []
    ) -> ClaudeTranscript {
        ClaudeTranscript.make(stores: stores, items: items, records: records, now: now,
                              banner: banner, addedByClaude: addedByClaude, calendar: utc)
    }

    private func encoded(_ transcript: ClaudeTranscript) throws -> String {
        String(decoding: try ClaudeTranscript.encode(transcript), as: UTF8.self)
    }

    /// Lidl mit Gängen „Kühlregal“ (Milchprodukte) und „Fleisch & Wurst“, dm geteilt ohne Gänge, Daten aus
    /// `contracts/claude/valid/transcript.json`.
    private func exampleData() -> (stores: [Store], items: [ShoppingItem], claude: Set<UUID>) {
        let lidl = store("Lidl", emoji: "🛒", sortIndex: 0)
        lidl.id = UUID(uuidString: "5A0C0000-0000-4000-8000-000000000001")!
        lidl.stationConfig = StationConfig(stations: [
            Station(name: "Kühlregal", emoji: "🧊", builtIns: ["Milchprodukte"], keywords: []),
            Station(name: "Fleisch & Wurst", emoji: "🥩", builtIns: ["Fleisch & Wurst"], keywords: []),
        ], hidden: [], date: now)
        let dm = store("dm", emoji: "🧴", sortIndex: 1)
        dm.id = UUID(uuidString: "5A0C0000-0000-4000-8000-000000000002")!
        dm.shareID = "UT-291-\(UUID().uuidString)"
        sharedStores.append(dm)

        func entry(_ id: Int, _ name: String, _ store: Store?, _ modified: String,
                   quantity: Double = 1, unit: String = "", category: String? = nil) -> ShoppingItem {
            let made = item(name, in: store, category: category)
            made.id = UUID(uuidString: String(format: "1E7E0000-0000-4000-8000-%012d", id))!
            made.quantityAmount = quantity
            made.unit = unit
            made.lastModified = date(modified)
            return made
        }
        let milk = entry(1, "Milch", lidl, "2026-12-05T18:12:40Z", quantity: 2, unit: "l")
        let mince = entry(2, "Hackfleisch", lidl, "2026-12-06T08:55:02Z", quantity: 500, unit: "g")
        mince.isUrgent = true
        mince.note = "für Lasagne"
        let bananas = entry(3, "Bananen", lidl, "2026-12-04T07:30:00Z")
        let paste = entry(4, "Zahnpasta", dm, "2026-12-03T20:01:15Z")
        let paper = entry(5, "Geschenkpapier", nil, "2026-12-06T07:45:00Z", category: "Lebensmittel")
        let butter = entry(6, "Butter", lidl, "2026-12-05T17:40:00Z")
        butter.isCompleted = true
        butter.completedDate = date("2026-12-05T17:40:00Z")
        return ([lidl, dm], [milk, mince, bananas, paste, paper, butter], [mince.id])
    }

    /// Prüft einen JSON-Wert gegen das Schema (Teilmenge von JSON Schema, die der Vertrag nutzt).
    private func violations(_ value: Any, _ schema: [String: Any], defs: [String: Any], path: String) -> [String] {
        var node = schema
        if let ref = node["$ref"] as? String, let def = defs[ref.replacingOccurrences(of: "#/$defs/", with: "")] as? [String: Any] {
            node = def
        }
        var found: [String] = []
        if let constant = node["const"] as? NSNumber, (value as? NSNumber) != constant { found.append("\(path): nicht \(constant)") }
        switch node["type"] as? String {
        case "object":
            guard let object = value as? [String: Any] else { return ["\(path): kein Objekt"] }
            let properties = node["properties"] as? [String: Any] ?? [:]
            for key in node["required"] as? [String] ?? [] where object[key] == nil { found.append("\(path).\(key) fehlt") }
            for (key, child) in object {
                guard let sub = properties[key] as? [String: Any] else { found.append("\(path).\(key) unbekannt"); continue }
                found += violations(child, sub, defs: defs, path: "\(path).\(key)")
            }
        case "array":
            guard let array = value as? [Any] else { return ["\(path): keine Liste"] }
            for (index, child) in array.enumerated() {
                found += violations(child, node["items"] as? [String: Any] ?? [:], defs: defs, path: "\(path)[\(index)]")
            }
        case "string":
            guard let text = value as? String else { return ["\(path): kein Text"] }
            let length = text.unicodeScalars.count
            if let max = node["maxLength"] as? Int, length > max { found.append("\(path): länger als \(max)") }
            if let min = node["minLength"] as? Int, length < min { found.append("\(path): kürzer als \(min)") }
            if let pattern = node["pattern"] as? String, text.range(of: pattern, options: .regularExpression) == nil {
                found.append("\(path): passt nicht auf \(pattern)")
            }
        case "number", "integer":
            guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return ["\(path): keine Zahl"] }
            if let max = node["maximum"] as? Double, number.doubleValue > max { found.append("\(path): über \(max)") }
            if let min = node["exclusiveMinimum"] as? Double, number.doubleValue <= min { found.append("\(path): nicht über \(min)") }
            if let min = node["minimum"] as? Double, number.doubleValue < min { found.append("\(path): unter \(min)") }
        case "boolean":
            if let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() {} else { found.append("\(path): kein Wahrheitswert") }
        default: break
        }
        return found
    }

    private func schemaViolations(_ data: Data) throws -> [String] {
        let schema = try XCTUnwrap(JSONSerialization.jsonObject(with: contractData("schema/transcript-v1.schema.json")) as? [String: Any])
        let value = try JSONSerialization.jsonObject(with: data)
        return violations(value, schema, defs: schema["$defs"] as? [String: Any] ?? [:], path: "$")
    }

    // MARK: - AC-2: Beispiele lesen, schreiben, aus App-Daten erzeugen

    func testValidExamplesRoundTrip() throws {
        for name in ["valid/transcript.json", "valid/transcript-leer.json"] {
            let data = try contractData(name)
            let written = try ClaudeTranscript.encode(ClaudeTranscript.decode(data))
            XCTAssertEqual(try json(written), try json(data), name)
        }
    }

    func testExampleIsRebuiltFromAppData() throws {
        let data = exampleData()
        let made = make(stores: data.stores, items: data.items, addedByClaude: data.claude)
        var expected = try ClaudeTranscript.decode(contractData("valid/transcript.json"))
        expected.dueSoon = []
        // Die Reihenfolge der Artikel legt der Vertrag nicht fest; verglichen wird nach Kennung.
        var actual = made
        actual.items.sort { $0.id < $1.id }
        expected.items.sort { $0.id < $1.id }
        XCTAssertEqual(actual.stores, expected.stores)
        XCTAssertEqual(actual.items, expected.items)
        XCTAssertEqual(actual.recentlyCompleted, expected.recentlyCompleted)
        XCTAssertEqual(actual.generatedAt, expected.generatedAt)
        XCTAssertEqual(actual.version, 1)
    }

    func testEmptyAppGivesEmptyExample() throws {
        let made = try ClaudeTranscript.encode(make(stores: [], items: []))
        XCTAssertEqual(try json(made), try json(contractData("valid/transcript-leer.json")))
    }

    // MARK: - AC-1: Schema-Treue

    func testSchemaCheckerRejectsInvalidExamplesAndAcceptsValidOnes() throws {
        XCTAssertEqual(try schemaViolations(contractData("valid/transcript.json")), [])
        for name in ["transcript-preis", "transcript-foto", "transcript-mitglieder", "transcript-hinzugefuegt-von",
                     "transcript-kaufhistorie", "transcript-millisekunden", "transcript-leere-notiz",
                     "transcript-ohne-faellige", "transcript-version-2"] {
            XCTAssertFalse(try schemaViolations(contractData("invalid/\(name).json")).isEmpty, name)
        }
    }

    func testGeneratedTranscriptMatchesSchema() throws {
        let data = exampleData()
        let records = records("Kaffee", store: "Lidl", daysAgo: [15, 10, 5])
        let made = make(stores: data.stores, items: data.items, records: records, addedByClaude: data.claude)
        XCTAssertFalse(made.dueSoon.isEmpty, "Szenario braucht einen fälligen Nachkauf")
        let encodedData = try ClaudeTranscript.encode(made)
        XCTAssertEqual(try schemaViolations(encodedData), [])
        let text = String(decoding: encodedData, as: UTF8.self)
        XCTAssertTrue(text.hasPrefix("{\"dueSoon\":"), "Schlüssel sortiert")
    }

    // MARK: - AC-4: ausgeschlossene Felder

    func testPhotoIsNotInTranscript() throws {
        let lidl = store("Lidl")
        let milk = item("Milch", in: lidl)
        milk.photoData = Data("FOTO-BYTES-291".utf8)
        let text = try encoded(make(stores: [lidl], items: [milk]))
        XCTAssertTrue(text.contains("Milch"))
        XCTAssertFalse(text.contains(milk.photoData!.base64EncodedString()))
        XCTAssertFalse(text.lowercased().contains("photo"))
        XCTAssertFalse(text.lowercased().contains("foto"))
    }

    /// Mitgliedernamen geteilter Läden, je Feld ein Test (AC-4). `field` setzt den Namen am Artikel.
    private func assertMemberNameAbsent(key: String, completed: Bool, set field: (ShoppingItem, String) -> Void) throws {
        let dm = store("dm")
        dm.shareID = "UT-291-\(UUID().uuidString)"
        sharedStores.append(dm)
        let made = item("Zahnpasta", in: dm)
        if completed {
            made.isCompleted = true
            made.completedDate = now.addingTimeInterval(-3600)
        }
        field(made, "Anna Mitglied")
        let text = try encoded(make(stores: [dm], items: [made]))
        XCTAssertTrue(text.contains("Zahnpasta"))
        XCTAssertFalse(text.contains("Mitglied"), key)
        // Schlüssel in Anführungszeichen: `addedByClaude` ist erlaubt, `addedBy` nicht.
        XCTAssertFalse(text.contains("\"\(key)\""), key)
        XCTAssertFalse(text.contains("\"members\""))
    }

    func testAddedByIsNotInTranscript() throws {
        try assertMemberNameAbsent(key: "addedBy", completed: false) { $0.addedBy = $1 }
    }

    func testAssignedToIsNotInTranscript() throws {
        try assertMemberNameAbsent(key: "assignedTo", completed: false) { $0.assignedTo = $1 }
    }

    func testCompletedByIsNotInTranscript() throws {
        try assertMemberNameAbsent(key: "completedBy", completed: true) { $0.completedBy = $1 }
    }

    func testReceiptPricesAreNotInTranscript() throws {
        let lidl = store("Lidl")
        let butter = item("Butter", in: lidl)
        butter.estimatedPrice = 3.47
        butter.priceSource = "receipt"
        butter.priceSourceDate = now
        let records = records("Butter", store: "Lidl", daysAgo: [15, 10, 5])
        records.forEach { $0.actualPrice = 2.19 }
        let text = try encoded(make(stores: [lidl], items: [butter], records: records))
        XCTAssertTrue(text.contains("Butter"))
        for forbidden in ["3.47", "2.19", "price", "Price", "receipt"] {
            XCTAssertFalse(text.contains(forbidden), forbidden)
        }
    }

    // MARK: - AC-3: fällige Nachkäufe wie das Banner

    func testDueSoonUsesBannerFilters() throws {
        let lidl = store("Lidl")
        var all: [PurchaseRecord] = []
        for name in ["Kaffee", "Tee", "Saft", "Reis", "Mehl"] {
            all += records(name, store: "Lidl", daysAgo: [15, 10, 5])
        }
        let patterns = HabitService.patterns(allRecords: all)
        let byName = Dictionary(uniqueKeysWithValues: patterns.map { ($0.itemName, $0) })
        let juice = try XCTUnwrap(byName["Saft"])
        let flour = try XCTUnwrap(byName["Mehl"])
        let banner = ClaudeTranscript.BannerState(
            snoozes: [juice.itemKey: ReplenishmentSnooze(itemName: "Saft", purchaseKey: juice.purchaseKey,
                                                         snoozedUntil: now.addingTimeInterval(20 * 86400).timeIntervalSince1970)],
            blocked: [ReplenishmentItemIdentity.formalKey("Tee")],
            dismissed: [flour.itemKey: flour.purchaseKey]
        )
        let rice = item("Reis", in: lidl)
        let made = make(stores: [lidl], items: [rice], records: all, banner: banner)
        XCTAssertEqual(made.dueSoon.map(\.name), ["Kaffee"])
        let coffee = try XCTUnwrap(byName["Kaffee"])
        XCTAssertEqual(made.dueSoon.first?.dueSince, utc.startOfDay(for: coffee.estimatedNextPurchaseDate))
        XCTAssertEqual(made.dueSoon.first?.storeID,
                       AssignmentService.assign(itemName: "Kaffee", to: [lidl], purchaseRecords: all)?.id.uuidString)
    }

    func testBannerItemsDropsPendingAndDismissedOfSameCycleOnly() throws {
        var all: [PurchaseRecord] = []
        for name in ["Kaffee", "Reis", "Mehl"] { all += records(name, store: "Lidl", daysAgo: [15, 10, 5]) }
        let due = HabitService.dueSoonItems(from: HabitService.patterns(allRecords: all), now: now)
        XCTAssertEqual(Set(due.map(\.itemName)), ["Kaffee", "Reis", "Mehl"])
        let flour = try XCTUnwrap(due.first { $0.itemName == "Mehl" })
        let pending: Set<String> = [ReplenishmentItemIdentity.current.key("Reis")]
        XCTAssertEqual(HabitService.bannerItems(from: due, pendingKeys: pending, dismissed: [flour.itemKey: flour.purchaseKey])
            .map(\.itemName).sorted(), ["Kaffee"])
        // ✕ aus einem früheren Kaufzyklus filtert nicht.
        XCTAssertEqual(HabitService.bannerItems(from: due, pendingKeys: pending, dismissed: [flour.itemKey: flour.purchaseKey - 86400])
            .map(\.itemName).sorted(), ["Kaffee", "Mehl"])
    }

    // MARK: - AC-5: Gang und Kategorie wie in der Liste

    func testCategoryFollowsStationsAndDisplayedCategory() throws {
        let data = exampleData()
        let lidl = data.stores[0], dm = data.stores[1]
        let custom = item("Asia-Nudeln", in: dm, category: "Asia-Regal")
        dm.customCategoryEmojis = ["Asia-Regal": "🥢"]
        let manual = item("Käse", in: dm, category: "Snacks")
        let auto = item("Joghurt", in: dm)
        let made = make(stores: [lidl, dm], items: data.items + [custom, manual, auto])
        let category = Dictionary(uniqueKeysWithValues: made.items.map { ($0.name, $0.category) })
        XCTAssertEqual(category["Milch"], "Kühlregal")
        XCTAssertEqual(category["Hackfleisch"], "Fleisch & Wurst")
        XCTAssertEqual(category["Bananen"], String(localized: "station.other"))
        XCTAssertEqual(category["Bananen"], "Sonstiges")
        XCTAssertEqual(category["Zahnpasta"], "Zahnpflege")
        XCTAssertEqual(category["Asia-Nudeln"], "Asia-Regal")
        XCTAssertEqual(category["Käse"], "Snacks")
        XCTAssertEqual(category["Joghurt"], AssignmentService.displayCategory(AssignmentService.category(for: "Joghurt")))
        XCTAssertEqual(category["Geschenkpapier"], "Lebensmittel")
    }

    // MARK: - AC-6: deaktivierte Läden, 7-Tage-Fenster

    func testInactiveStoreIsLeftOutWithItsItems() throws {
        let lidl = store("Lidl", sortIndex: 1)
        let old = store("Altladen", sortIndex: 0)
        old.isActive = false
        let kept = item("Milch", in: lidl)
        let hidden = item("Brot", in: old)
        let hiddenDone = item("Wurst", in: old)
        hiddenDone.isCompleted = true
        hiddenDone.completedDate = now.addingTimeInterval(-3600)
        let loose = item("Kerzen", in: nil)
        let made = make(stores: [old, lidl], items: [kept, hidden, hiddenDone, loose])
        XCTAssertEqual(made.stores.map(\.name), ["Lidl"])
        XCTAssertEqual(made.stores.first?.openCount, 1)
        XCTAssertEqual(Set(made.items.map(\.name)), ["Milch", "Kerzen"])
        XCTAssertNil(made.items.first { $0.name == "Kerzen" }?.storeID)
        XCTAssertEqual(made.recentlyCompleted, [])
    }

    func testStoresFollowHomeOrder() throws {
        let a = store("Zeta", sortIndex: 0)
        let b = store("Alpha", sortIndex: 2)
        let c = store("Beta", sortIndex: 0)
        XCTAssertEqual(make(stores: [b, a, c], items: []).stores.map(\.name), ["Beta", "Zeta", "Alpha"])
    }

    func testRecentlyCompletedKeepsSevenDaysNewestFirst() throws {
        let lidl = store("Lidl")
        func done(_ name: String, hoursAgo: Double) -> ShoppingItem {
            let made = item(name, in: lidl)
            made.isCompleted = true
            made.completedDate = now.addingTimeInterval(-hoursAgo * 3600)
            return made
        }
        let items = [done("Alt", hoursAgo: 8 * 24), done("Gestern", hoursAgo: 24), done("Eben", hoursAgo: 1),
                     done("Grenze", hoursAgo: 7 * 24 - 1)]
        let made = make(stores: [lidl], items: items)
        XCTAssertEqual(made.recentlyCompleted.map(\.name), ["Eben", "Gestern", "Grenze"])
        XCTAssertEqual(made.stores.first?.openCount, 0)
    }

    /// #346 / AC-2, AC-3: Ohne eigenes Datum (per Abgleich abgehakt) zählt `lastModified`; ein eigenes Datum hat Vorrang.
    func testRecentlyCompletedWithoutDateUsesLastModified() throws {
        let lidl = store("Lidl")
        func done(_ name: String, completed: Double?, modified: Double) -> ShoppingItem {
            let made = item(name, in: lidl)
            made.isCompleted = true
            made.completedDate = completed.map { now.addingTimeInterval(-$0 * 3600) }
            made.lastModified = now.addingTimeInterval(-modified * 3600)
            return made
        }
        let made = make(stores: [lidl], items: [
            done("Fremd alt", completed: nil, modified: 7 * 24 + 1), done("Fremd", completed: nil, modified: 2),
            done("Eigen", completed: 5, modified: 1), done("Eigen alt", completed: 8 * 24, modified: 1),
        ])
        XCTAssertEqual(made.recentlyCompleted.map(\.name), ["Fremd", "Eigen"])
        XCTAssertEqual(made.recentlyCompleted.map(\.completedAt), [now.addingTimeInterval(-2 * 3600), now.addingTimeInterval(-5 * 3600)])
    }

    /// F001 (Gegenprüfung): Der fällige Tag ist der Kalendertag der App, geschrieben als 00:00 UTC.
    func testDueSinceIsLocalDayAsUTCMidnight() throws {
        let lidl = store("Lidl")
        let all = records("Kaffee", store: "Lidl", daysAgo: [15, 10, 5])
        var berlin = Calendar(identifier: .gregorian)
        berlin.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let made = ClaudeTranscript.make(stores: [lidl], items: [], records: all, now: now,
                                         banner: .init(), calendar: berlin)
        let coffee = try XCTUnwrap(HabitService.patterns(allRecords: all).first { $0.itemName == "Kaffee" })
        let day = berlin.dateComponents([.year, .month, .day], from: coffee.estimatedNextPurchaseDate)
        let expected = String(format: "%04d-%02d-%02dT00:00:00Z", day.year!, day.month!, day.day!)
        XCTAssertEqual(made.dueSoon.first?.dueSince, date(expected))
        XCTAssertTrue(try encoded(made).contains("\"dueSince\":\"\(expected)\""))
        // F008: gleiches Ergebnis bei nicht-gregorianischem Gerätekalender.
        for identifier in [Calendar.Identifier.buddhist, .japanese] {
            var other = Calendar(identifier: identifier)
            other.timeZone = TimeZone(identifier: "Europe/Berlin")!
            let madeOther = ClaudeTranscript.make(stores: [lidl], items: [], records: all, now: now,
                                                  banner: .init(), calendar: other)
            XCTAssertEqual(madeOther.dueSoon.first?.dueSince, date(expected), "\(identifier)")
        }
    }

    /// F009 (Gegenprüfung): Das Banner zählt offene Artikel aller aktiven Läden, auch jenseits der 100er-Grenze.
    func testPendingItemBeyondStoreLimitSuppressesDueSuggestion() {
        let many = (0..<101).map { store("Laden \($0)", sortIndex: $0) }
        let coffee = item("Kaffee", in: many[100])
        let made = make(stores: many, items: [coffee], records: records("Kaffee", store: "Laden 100", daysAgo: [15, 10, 5]))
        XCTAssertEqual(made.stores.count, 100)
        XCTAssertFalse(made.dueSoon.contains { $0.name == "Kaffee" })
    }

    /// F002 (Gegenprüfung): Listen halten `maxItems` des Schemas; die jüngsten Haken bleiben.
    func testListsKeepSchemaMaxItems() throws {
        let lidl = store("Lidl")
        let done = (0..<505).map { index -> ShoppingItem in
            let made = item("Haken \(index)", in: lidl)
            made.isCompleted = true
            made.completedDate = now.addingTimeInterval(-Double(index) * 60)
            return made
        }
        let made = make(stores: [lidl], items: done)
        XCTAssertEqual(made.recentlyCompleted.count, 500)
        XCTAssertEqual(made.recentlyCompleted.first?.name, "Haken 0")
        XCTAssertEqual(made.recentlyCompleted.last?.name, "Haken 499")
        let many = (0..<105).map { store("Laden \($0)", sortIndex: $0) }
        XCTAssertEqual(make(stores: many, items: []).stores.count, 100)
    }

    /// F003 (Gegenprüfung): Ein Laden ohne Namen bleibt sichtbar, verletzt aber nicht `minLength`.
    func testStoreWithoutNameKeepsSchema() throws {
        let nameless = store("  ")
        let milk = item("Milch", in: nameless)
        let made = make(stores: [nameless], items: [milk])
        XCTAssertEqual(made.stores.first?.name, "–")
        XCTAssertEqual(made.items.first?.storeID, nameless.id.uuidString)
        XCTAssertEqual(try schemaViolations(ClaudeTranscript.encode(made)), [])
    }

    // MARK: - Grenzen des Schemas

    func testSchemaLimitsAreKept() throws {
        let lidl = store(String(repeating: "L", count: 250), emoji: String(repeating: "🛒", count: 20))
        let blank = item("   ", in: lidl)
        let long = item(String(repeating: "N", count: 300), in: lidl)
        long.unit = String(repeating: "u", count: 30)
        long.note = String(repeating: "n", count: 600)
        long.quantityAmount = 20000
        long.lastModified = date("2026-12-06T08:00:00Z").addingTimeInterval(0.789)
        let zero = item("Null", in: lidl)
        zero.quantityAmount = 0
        zero.note = "   "
        let made = make(stores: [lidl], items: [blank, long, zero])
        XCTAssertEqual(made.items.count, 2)
        let longEntry = try XCTUnwrap(made.items.first { $0.name.hasPrefix("N") })
        XCTAssertEqual(longEntry.name.count, 200)
        XCTAssertEqual(longEntry.unit.count, 20)
        XCTAssertEqual(longEntry.note?.count, 500)
        XCTAssertEqual(longEntry.quantity, 9999)
        XCTAssertEqual(longEntry.lastModified, date("2026-12-06T08:00:00Z"))
        let zeroEntry = try XCTUnwrap(made.items.first { $0.name == "Null" })
        XCTAssertEqual(zeroEntry.quantity, 1)
        XCTAssertNil(zeroEntry.note)
        XCTAssertEqual(made.stores.first?.openCount, 2)
        XCTAssertEqual(try schemaViolations(ClaudeTranscript.encode(made)), [])
    }

    // MARK: - Issue #311: eindeutige Kennungen, Größe, Kürzung (Spec claude-abschrift-grenzen.md)

    private static let maxBytes = 262_144

    /// Eine Kopie eines Artikels mit fester Kennung und festem Stand.
    @discardableResult
    private func copy(_ name: String, id: UUID, in store: Store?, modified: String, completed: String? = nil) -> ShoppingItem {
        let made = item(name, in: store)
        made.id = id
        made.lastModified = date(modified)
        if let completed {
            made.isCompleted = true
            made.completedDate = date(completed)
        }
        return made
    }

    /// `count` offene Artikel mit festem Stand; `decorate` setzt Text, Menge oder Dringlichkeit.
    private func bulk(_ prefix: String, _ count: Int, in store: Store?, _ decorate: (ShoppingItem) -> Void = { _ in }) -> [ShoppingItem] {
        (0..<count).map { index in
            let made = item("\(prefix) \(String(format: "%04d", index))", in: store, category: "Snacks")
            made.lastModified = date("2026-12-06T08:00:00Z")
            decorate(made)
            return made
        }
    }

    /// #311-T1 / AC-1: je Kennung genau eine Kopie über `items` und `recentlyCompleted`, gleich in welcher Reihenfolge geliefert.
    func test311T1_EveryItemIDAppearsOnceAndTheNewestCopyWins() throws {
        let front = store("Edeka", sortIndex: 0), back = store("Edeka (geteilt)", sortIndex: 1)
        let ids = (0..<6).map { _ in UUID() }
        let copies = [
            // 0: offen und offen, hinten neuer
            copy("alt vorn", id: ids[0], in: front, modified: "2026-12-05T08:00:00Z"),
            copy("neu hinten", id: ids[0], in: back, modified: "2026-12-05T09:00:00Z"),
            // 1: offen älter, erledigt neuer
            copy("offen alt", id: ids[1], in: front, modified: "2026-12-05T08:00:00Z"),
            copy("erledigt neu", id: ids[1], in: back, modified: "2026-12-05T09:00:00Z", completed: "2026-12-05T09:00:00Z"),
            // 2: erledigt älter, offen neuer
            copy("offen neu", id: ids[2], in: back, modified: "2026-12-05T09:00:00Z"),
            copy("erledigt alt", id: ids[2], in: front, modified: "2026-12-05T08:00:00Z", completed: "2026-12-05T08:00:00Z"),
            // 3: Gleichstand, die offene zählt, auch wenn sie hinten liegt
            copy("gleich offen", id: ids[3], in: back, modified: "2026-12-05T08:00:00Z"),
            copy("gleich erledigt", id: ids[3], in: front, modified: "2026-12-05T08:00:00Z", completed: "2026-12-05T08:00:00Z"),
            // 4: Gleichstand und beide offen, der vorderste Laden zählt
            copy("gleich hinten", id: ids[4], in: back, modified: "2026-12-05T08:00:00Z"),
            copy("gleich vorn", id: ids[4], in: front, modified: "2026-12-05T08:00:00Z"),
            // 5: die neuere Kopie ist vor mehr als 7 Tagen erledigt, dann erscheint auch die ältere offene nicht
            copy("ganz alt offen", id: ids[5], in: front, modified: "2026-11-01T08:00:00Z"),
            copy("lange erledigt", id: ids[5], in: back, modified: "2026-11-20T08:00:00Z", completed: "2026-11-20T08:00:00Z"),
        ]
        for items in [copies, Array(copies.reversed())] {
            let made = make(stores: [front, back], items: items)
            let all = made.items.map(\.id) + made.recentlyCompleted.map(\.id)
            XCTAssertEqual(all.count, Set(all).count, "doppelte Kennung")
            XCTAssertEqual(made.items.map(\.name).sorted(), ["gleich offen", "gleich vorn", "neu hinten", "offen neu"])
            XCTAssertEqual(made.recentlyCompleted.map(\.name), ["erledigt neu"])
            XCTAssertEqual(made.stores.map(\.openCount), [1, 3], "openCount zählt eindeutige Artikel")
        }
    }

    /// #311-T1: Eine Kopie in einem deaktivierten Laden zählt nicht mit, auch wenn sie neuer ist.
    func test311T1b_ACopyInAnInactiveStoreNeverWins() {
        let active = store("Edeka", sortIndex: 1), off = store("Alt", sortIndex: 0)
        off.isActive = false
        let id = UUID()
        let copies = [copy("aktiv", id: id, in: active, modified: "2026-12-05T08:00:00Z"),
                      copy("deaktiviert", id: id, in: off, modified: "2026-12-05T09:00:00Z")]
        for items in [copies, Array(copies.reversed())] {
            XCTAssertEqual(make(stores: [off, active], items: items).items.map(\.name), ["aktiv"])
        }
    }

    /// #311-T2 / AC-2: zwei aktive Läden mit derselben Kennung, der vorderste steht einmal da.
    func test311T2_EveryStoreIDAppearsOnce() throws {
        let front = store("Vorn", sortIndex: 0), twin = store("Zwilling", sortIndex: 1), other = store("dm", sortIndex: 2)
        twin.id = front.id
        let milk = item("Milch", in: front)
        for stores in [[front, twin, other], [other, twin, front]] {
            let made = make(stores: stores, items: [milk])
            XCTAssertEqual(made.stores.map(\.name), ["Vorn", "dm"])
            XCTAssertEqual(made.stores.first?.openCount, 1)
        }
    }

    /// #311-T3 / AC-3 (Wächter): weit unter der Grenze und ohne Doppelte Byte für Byte wie vor #311.
    /// Die Vergleichsdatei stammt aus dem Code vor der Änderung (Stand a61102f) und wird nie nachgezogen.
    func test311T3_AnOrdinaryTranscriptIsByteForByteUnchanged() throws {
        let data = exampleData()
        let records = records("Kaffee", store: "Lidl", daysAgo: [15, 10, 5])
        let made = make(stores: data.stores, items: data.items, records: records, addedByClaude: data.claude)
        let text = try encoded(made)
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/abschrift-vor-311.json")
        let before = try String(contentsOf: file, encoding: .utf8).trimmingCharacters(in: .newlines)
        XCTAssertEqual(text, before)
        for store in made.stores {
            XCTAssertEqual(store.openCount, made.items.filter { $0.storeID == store.id }.count, store.name)
        }
    }

    /// #311-T4 / AC-4: 3000 offene Artikel, gewöhnlich und mit Texten an den Längengrenzen samt Emoji.
    func test311T4_ThreeThousandItemsStayWithinTheSizeLimitAndTheSchema() throws {
        let plain = store("Lidl")
        let heavy = store("dm", sortIndex: 1)
        let ordinary = bulk("Artikel", 3000, in: plain)
        let long = bulk("Lang", 3000, in: heavy) { made in
            made.name += String(repeating: "👩‍👩‍👧", count: 60)
            made.note = String(repeating: "\"🥖\\\n", count: 130)
        }
        for (stores, items) in [([plain], ordinary), ([heavy], long), ([plain, heavy], ordinary + long)] {
            let data = try ClaudeTranscript.encode(make(stores: stores, items: items))
            XCTAssertLessThanOrEqual(data.count, Self.maxBytes)
            XCTAssertGreaterThan(data.count, Self.maxBytes - 8192, "es fehlt mehr als nötig")
            XCTAssertEqual(try schemaViolations(data), [])
        }
    }

    /// #311-T5 / AC-5: Rangfolge ohne Laden, fällige Nachkäufe, Erledigtes, dringende, übrige; die Listenreihenfolge bleibt.
    func test311T5_OrdinaryItemsOfTheLastStoresGoFirst() throws {
        let lidl = store("Lidl", sortIndex: 0), dm = store("dm", sortIndex: 1)
        let loose = bulk("Lose", 100, in: nil)
        let urgent = bulk("Dringend", 100, in: dm) { $0.isUrgent = true }
        let rest = bulk("Übrig", 1500, in: lidl) + bulk("Übrig", 1500, in: dm)
        let done = bulk("Haken", 200, in: dm) { $0.isCompleted = true; $0.completedDate = self.now.addingTimeInterval(-60) }
        let records = records("Kaffee", store: "Lidl", daysAgo: [15, 10, 5])
        let made = make(stores: [lidl, dm], items: rest + done + urgent + loose, records: records)

        XCTAssertEqual(made.items.filter { $0.storeID == nil }.count, 100)
        XCTAssertEqual(made.dueSoon.map(\.name), ["Kaffee"])
        XCTAssertEqual(made.recentlyCompleted.count, 200)
        XCTAssertEqual(made.items.filter(\.urgent).count, 100)
        let kept = made.items.filter { !$0.urgent && $0.storeID != nil }.map { "\($0.storeID ?? "")|\($0.name)" }
        let all = rest.map { "\($0.store?.id.uuidString ?? "")|\($0.name)" }
        XCTAssertTrue((500..<3000).contains(kept.count), "\(kept.count) übrige Artikel")
        XCTAssertEqual(kept, Array(all.prefix(kept.count)), "es fehlen die letzten der Listenreihenfolge")
        // Listenreihenfolge: Lidl, dm nach Namen, dann ohne Laden.
        let order = made.items.map { entry in
            (entry.storeID == lidl.id.uuidString ? 0 : entry.storeID == dm.id.uuidString ? 1 : 2, entry.name)
        }
        XCTAssertTrue(zip(order, order.dropFirst()).allSatisfy { $0 < $1 }, "Reihenfolge der Liste geändert")
    }

    /// #311-T5: Beim ersten Eintrag, der nicht passt, endet alles Weitere, auch spätere Ränge und kleinere Einträge.
    func test311T5b_AfterTheFirstEntryThatDoesNotFitNothingFollows() throws {
        let lidl = store("Lidl")
        let small = bulk("Klein", 5, in: lidl), urgent = bulk("Dringend", 5, in: lidl) { $0.isUrgent = true }
        let records = records("Kaffee", store: "Lidl", daysAgo: [15, 10, 5])
        let done = (0..<500).map { index -> ShoppingItem in
            let made = item("\(index) " + String(repeating: "🥖", count: 190), in: lidl)
            made.isCompleted = true
            made.completedDate = now.addingTimeInterval(-Double(index) * 60)
            return made
        }
        let cutDone = make(stores: [lidl], items: small + urgent + done, records: records)
        XCTAssertEqual(cutDone.dueSoon.map(\.name), ["Kaffee"])
        XCTAssertTrue((100..<500).contains(cutDone.recentlyCompleted.count), "\(cutDone.recentlyCompleted.count) Haken")
        XCTAssertTrue(zip(cutDone.recentlyCompleted, 0...).allSatisfy { $0.name.hasPrefix("\($1) ") }, "die jüngsten Haken bleiben")
        XCTAssertEqual(cutDone.items, [], "dringende und übrige Artikel passen einzeln, folgen aber nicht mehr")
        XCTAssertEqual(cutDone.stores.first?.openCount, 10)

        let loose = bulk("Lose", 600, in: nil) { $0.note = String(repeating: "n", count: 500) }
        let cutLoose = make(stores: [lidl], items: small + urgent + done + loose, records: records)
        XCTAssertTrue((200..<600).contains(cutLoose.items.count), "\(cutLoose.items.count) lose Artikel")
        XCTAssertTrue(cutLoose.items.allSatisfy { $0.storeID == nil })
        XCTAssertEqual(cutLoose.dueSoon, [])
        XCTAssertEqual(cutLoose.recentlyCompleted, [])
        XCTAssertEqual(cutLoose.stores.first?.openCount, 10)
    }

    /// #311-T6 / AC-6: `openCount` ist die wahre Zahl offener, eindeutiger Artikel, auch der weggelassenen.
    func test311T6_OpenCountNamesTheTrueNumberEvenWhenItemsAreLeftOut() throws {
        let lidl = store("Lidl", sortIndex: 0), dm = store("dm", sortIndex: 1)
        let first = bulk("Artikel", 1600, in: lidl), second = bulk("Artikel", 900, in: dm)
        let twin = copy("Doppelt", id: second[0].id, in: lidl, modified: "2026-12-01T08:00:00Z")
        let made = make(stores: [lidl, dm], items: first + second + [twin])
        XCTAssertEqual(made.stores.map(\.openCount), [1600, 900])
        XCTAssertLessThan(made.items.count, 2500)
        XCTAssertLessThan(made.items.filter { $0.storeID == dm.id.uuidString }.count, 900)
    }

    /// #311-T7 / AC-9: Zeitfelder liegen in 1970 bis 9999, kein Text trägt U+0000.
    func test311T7_DatesAreClampedAndNullCharactersRemoved() throws {
        let shop = store("Li\u{0}dl", emoji: "\u{0}🛒")
        let early = item("Mi\u{0}lch", in: shop, category: "Eigene\u{0}Kategorie")
        shop.customCategoryEmojis = ["Eigene\u{0}Kategorie": "🥢"]
        early.lastModified = .distantPast
        early.note = "\u{0}Bio\u{0}"
        early.unit = "\u{0}l"
        let late = item("Brot", in: shop)
        late.lastModified = Date(timeIntervalSince1970: 400_000_000_000)
        let onlyNull = item("\u{0}", in: shop)
        let done = item("But\u{0}ter", in: shop)
        done.isCompleted = true
        done.completedDate = now.addingTimeInterval(-3600)
        done.lastModified = .distantPast
        let made = make(stores: [shop], items: [early, late, onlyNull, done])
        let data = try ClaudeTranscript.encode(made)
        XCTAssertEqual(try schemaViolations(data), [])
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("\\u0000"))
        let milk = try XCTUnwrap(made.items.first { $0.name == "Milch" })
        XCTAssertEqual(milk.lastModified, date("1970-01-01T00:00:00Z"))
        XCTAssertEqual([milk.note, milk.unit, milk.category], ["Bio", "l", "EigeneKategorie"])
        XCTAssertEqual(made.items.first { $0.name == "Brot" }?.lastModified, date("9999-12-31T23:59:59Z"))
        XCTAssertEqual(made.items.count, 2, "ein Name nur aus U+0000 ist leer")
        XCTAssertEqual(made.stores.first?.name, "Lidl")
        XCTAssertEqual(made.stores.first?.emoji, "🛒")
        XCTAssertEqual(made.recentlyCompleted.map(\.name), ["Butter"])
        XCTAssertEqual(made.recentlyCompleted.first?.lastModified, date("1970-01-01T00:00:00Z"))
        // Auch die Uhr des Geräts selbst und der fällige Tag.
        for clock in [Date.distantPast, Date(timeIntervalSince1970: 400_000_000_000)] {
            let odd = ClaudeTranscript.make(stores: [shop], items: [], records: [], now: clock, banner: .init(), calendar: utc)
            XCTAssertEqual(try schemaViolations(ClaudeTranscript.encode(odd)), [], "\(clock)")
            XCTAssertTrue((0...253_402_300_799).contains(odd.generatedAt.timeIntervalSince1970), "\(clock)")
        }
    }

    /// #311-T13 / AC-10: Auch eine gekürzte Abschrift hat die alte Form, kein neuer Schlüssel.
    func test311T13_ATrimmedTranscriptHasNoNewKeys() throws {
        let lidl = store("Lidl")
        let data = try ClaudeTranscript.encode(make(stores: [lidl], items: bulk("Artikel", 3000, in: lidl)))
        XCTAssertEqual(try schemaViolations(data), [])
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(Set(object.keys), ["version", "generatedAt", "stores", "items", "recentlyCompleted", "dueSoon"])
        let shop = try XCTUnwrap((object["stores"] as? [[String: Any]])?.first)
        XCTAssertEqual(Set(shop.keys), ["id", "name", "emoji", "shared", "openCount"])
        XCTAssertEqual(shop["openCount"] as? Int, 3000)
    }
}
