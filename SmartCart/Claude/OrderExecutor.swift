// Aus henemm/loose-ends (Stand df675ef, LooseEnds/Claude/OrderExecutor.swift), angepasst für Restock (Issue #293): nur die Art add_items wie die Schnell-Eingabe; Formprüfung mit JSONSerialization; Doppelte-Regel je Laden; Zeilen-Ledger und Kennungsliste in der App-Gruppe.
import Foundation
import SwiftData

/// Womit die Ausführung eines Auftrags endet: Ergebnis melden, offen lassen (Art aus A7) oder den Durchgang beenden.
enum OrderExecution: Equatable { case report(Data), skip, stopped(OrderPuller.Reason) }

/// Zeilen-Ledger (Zeilenkennung → Ergebnis und Datum, gilt 60 Tage) und Liste der von Claude angelegten Artikel.
struct OrderLedger {
    static let ledgerKey = "claudeOrderLineLedger", addedKey = "claudeAddedItemIDs", keepDays = 60
    let defaults: UserDefaults

    init(defaults: UserDefaults = UserDefaults(suiteName: SharedModelContainer.appGroupID) ?? .standard) { self.defaults = defaults }

    func addedItems() -> Set<UUID> { Set((defaults.stringArray(forKey: Self.addedKey) ?? []).compactMap(UUID.init(uuidString:))) }

    /// Die noch gültigen Einträge: das Zeilenergebnis und sein Datum unter `at`.
    func lines(now: Date) -> [String: [String: Any]] {
        let stored = defaults.data(forKey: Self.ledgerKey).flatMap { try? JSONSerialization.jsonObject(with: $0) }
        let limit = now.timeIntervalSince1970 - Double(Self.keepDays) * 86400
        return (stored as? [String: [String: Any]] ?? [:]).filter { $0.value["at"] as? Double ?? 0 >= limit }
    }

    /// Nach dem Speichern: erst die Kennungsliste, dann das Ledger. Ein Absturz davor lässt `addedByClaude` dauerhaft fehlen (so gewollt).
    func record(_ results: [[String: Any]], added: [UUID], now: Date) {
        if !added.isEmpty { defaults.set(addedItems().union(added).map(\.uuidString), forKey: Self.addedKey) }
        var lines = self.lines(now: now)
        for result in results { lines[result["lineID"] as? String ?? ""] = result }
        defaults.set(try? JSONSerialization.data(withJSONObject: lines), forKey: Self.ledgerKey)
    }
}

/// Prüft die Form eines Auftrags ein zweites Mal („zweite Wand“) und führt `add_items` aus wie die Schnell-Eingabe:
/// synchron auf dem Hauptkontext, genau ein Speichern, danach Kennungsliste, Ledger und Abgleich.
@MainActor struct OrderExecutor {
    private static let otherKinds: Set = ["check_off", "uncheck", "update_item", "move_item", "withdraw_item"]
    let container: ModelContainer
    var ledger = OrderLedger()
    var now: () -> Date = { Date() }
    var save: (ModelContext) throws -> Void = { try $0.save() }
    var push: @MainActor ([Store?]) -> Void = { SyncCoordinator.shared.pushInBackground($0) }

    func execute(_ body: Data) -> OrderExecution {
        guard let order = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any],
              let id = (order["id"] as? String).flatMap(UUID.init(uuidString:)) else { return .stopped(.unreadableOrder) }
        let kind = order["kind"] as? String, wanted = order["storeID"], storeID = (wanted as? String).flatMap(UUID.init(uuidString:))
        if order["version"] as? Int == 1, Self.otherKinds.contains(kind ?? "") { return .skip }
        var result: [String: Any]? = ["outcome": "rejected", "reason": "invalid"]
        if order["version"] as? Int == 1, kind == "add_items", wanted == nil || storeID != nil,
           Set(order.keys).isSubset(of: ["version", "id", "kind", "lines", "storeID"]),
           let lines = order["lines"] as? [[String: String]], (1...50).contains(lines.count),
           Set(lines.compactMap { $0["id"] }).count == lines.count, lines.allSatisfy(Self.isValid) {
            result = add(lines, storeID: storeID)
        }
        let object = result?.merging(["orderID": id.uuidString]) { $1 }
        let data = object.flatMap { try? JSONSerialization.data(withJSONObject: $0, options: .sortedKeys) }
        return data.map(OrderExecution.report) ?? .stopped(.executionFailed)
    }

    /// Eine Zeile nach `order-v1.schema.json`: genau `id` (UUID in Großbuchstaben) und `text` (bis 200 Zeichen, nicht nur Leerraum).
    private static func isValid(_ line: [String: String]) -> Bool {
        guard line.count == 2, let id = line["id"], UUID(uuidString: id)?.uuidString == id, let text = line["text"] else { return false }
        return text.unicodeScalars.count <= 200 && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Das Ergebnis eines formgültigen `add_items`; `nil`, wenn Lesen oder Speichern scheitert (dann ist nichts geschrieben).
    private func add(_ lines: [[String: String]], storeID: UUID?) -> [String: Any]? {
        let now = self.now(), known = ledger.lines(now: now), context = container.mainContext
        guard let stores = try? context.fetch(FetchDescriptor<Store>()).filter(\.isActive),
              let open = try? context.fetch(FetchDescriptor<ShoppingItem>()).filter({ !$0.isCompleted }),
              let records = try? context.fetch(FetchDescriptor<PurchaseRecord>()) else { return nil }
        // Sind alle Zeilen bekannt, wird der Laden nicht geprüft: die Wiederholung liefert das gemerkte Ergebnis.
        let target = stores.first { $0.id == storeID }, isNew = lines.contains { known[$0["id"] ?? ""] == nil }
        if storeID != nil, target == nil, isNew { return ["outcome": "rejected", "reason": "missing"] }
        func key(_ name: String, _ store: Store?) -> String { "\(store?.id.uuidString ?? "")|\(ReplenishmentItemIdentity.formalKey(name))" }
        var seen = Dictionary(open.map { (key($0.name, $0.store), $0) }) { first, _ in first }
        var results: [[String: Any]] = [], added: [ShoppingItem] = []
        for line in lines {
            let id = line["id"] ?? "", parsed = QuickAddParser.parse(line["text"] ?? "")
            var result = known[id] ?? ["lineID": id, "outcome": "invalid", "at": now.timeIntervalSince1970]
            if known[id] == nil, !parsed.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let store = target ?? AssignmentService.assign(itemName: parsed.name, to: stores, purchaseRecords: records)
                let double = seen[key(parsed.name, store)]
                let item = double ?? ShoppingItem(
                    name: parsed.name, category: AssignmentService.category(for: parsed.name), quantity: parsed.quantity,
                    quantityAmount: parsed.quantityAmount, unit: parsed.unit, store: store, otherStores: stores
                )
                if double == nil { added.append(item) }
                seen[key(parsed.name, store)] = item
                result["outcome"] = double == nil ? "added" : "duplicate"
                result["itemID"] = item.id.uuidString
                result["storeID"] = item.store?.id.uuidString
            }
            results.append(result)
        }
        added.forEach(context.insert)
        do { if !added.isEmpty { try save(context) } } catch {
            context.rollback()
            return nil
        }
        ledger.record(results, added: added.map(\.id), now: now)
        if !added.isEmpty { push(added.map(\.store)) }
        return ["outcome": "done", "lines": results.map { $0.filter { $0.key != "at" } }]
    }
}
