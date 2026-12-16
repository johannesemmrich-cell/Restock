// Aus henemm/loose-ends (Stand df675ef, LooseEnds/Claude/OrderExecutor.swift), angepasst für Restock (Issue #293, mit #294 und #343: alle sechs Arten, async wegen des Löschvermerks): add_items wie die Schnell-Eingabe; Formprüfung mit JSONSerialization; Doppelte-Regel je Laden; Zeilen-Ledger, Ergebnis-Ledger je Auftrag und Kennungsliste in der App-Gruppe. Issue #347: Kennungsliste gehört zu einem Konto.
import CryptoKit
import Foundation
import SwiftData

/// Womit die Ausführung eines Auftrags endet: Ergebnis melden oder den Durchgang beenden.
enum OrderExecution: Equatable { case report(Data), stopped(OrderPuller.Reason) }

/// Zeilen-Ledger (Zeilenkennung → Ergebnis und Datum), Ergebnis-Ledger (Auftragskennung → gemeldetes Ergebnis und Datum, #343),
/// beide gelten 60 Tage, und Liste der von Claude angelegten Artikel samt Merkmal des Kontos, dem sie gehört (#347).
struct OrderLedger {
    static let ledgerKey = "claudeOrderLineLedger", addedKey = "claudeAddedItemIDs", keepDays = 60
    static let resultKey = "claudeOrderResultLedger", ownerKey = "claudeAddedItemsOwner"
    let defaults: UserDefaults

    init(defaults: UserDefaults = UserDefaults(suiteName: SharedModelContainer.appGroupID) ?? .standard) { self.defaults = defaults }

    func addedItems() -> Set<UUID> { Set((defaults.stringArray(forKey: Self.addedKey) ?? []).compactMap(UUID.init(uuidString:))) }

    /// Die noch gültigen Einträge: das Zeilenergebnis und sein Datum unter `at`.
    func lines(now: Date) -> [String: [String: Any]] { entries(Self.ledgerKey, now: now) }

    /// Das gemerkte Ergebnis eines Auftrags (ohne `at`), solange es nicht verfallen ist; sonst `nil`.
    func result(for id: UUID, now: Date) -> [String: Any]? { entries(Self.resultKey, now: now)[id.uuidString]?.filter { $0.key != "at" } }

    /// Merkt das Ergebnis eines entschiedenen Auftrags samt Datum; verfallene Einträge fallen dabei weg.
    func remember(_ result: [String: Any], for id: UUID, now: Date) {
        var results = entries(Self.resultKey, now: now)
        results[id.uuidString] = result.merging(["at": now.timeIntervalSince1970]) { $1 }
        defaults.set(try? JSONSerialization.data(withJSONObject: results), forKey: Self.resultKey)
    }

    /// Die noch gültigen Einträge unter einem Schlüssel (gemeinsamer Filter `keepDays`).
    private func entries(_ key: String, now: Date) -> [String: [String: Any]] {
        let stored = defaults.data(forKey: key).flatMap { try? JSONSerialization.jsonObject(with: $0) }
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

    /// Vor dem Speichern einer neuen Anmeldung (#347): Nur bei demselben Konto bleibt die Kennungsliste. Ein anderes, bisher
    /// unbekanntes oder unlesbares Konto leert sie, erst die Liste, dann das Merkmal. Die Ledger bleiben (höchstens einmal wirksam).
    func releaseItems(unlessOwnedBy identityToken: String) {
        if let owner = Self.owner(of: identityToken), owner == defaults.string(forKey: Self.ownerKey) { return }
        defaults.removeObject(forKey: Self.addedKey)
        defaults.removeObject(forKey: Self.ownerKey)
    }

    /// Erst nach geglücktem Speichern (#397): Die Liste gehört jetzt diesem Konto; ohne lesbares `sub` bleibt das Merkmal weg.
    /// Scheitert das Speichern, gilt das Konto als unbekannt, und die nächste Anmeldung leert die Liste.
    func setOwner(identityToken: String) {
        guard let owner = Self.owner(of: identityToken) else { return }
        defaults.set(owner, forKey: Self.ownerKey)
    }

    /// Nach dem bestätigten Löschen des Kontos (#347): Kennungsliste, beide Ledger und Merkmal sind weg.
    func clear() {
        for key in [Self.addedKey, Self.ledgerKey, Self.resultKey, Self.ownerKey] { defaults.removeObject(forKey: key) }
    }

    /// SHA-256 (Kleinbuchstaben-Hex) von `sub` aus der Nutzlast des Identitätstokens (JWT, base64url ohne Füllzeichen); `nil`, wenn
    /// unlesbar. Die Unterschrift prüft der Dienst. Weder `sub` noch Merkmal gehören je in ein Protokoll.
    private static func owner(of identityToken: String) -> String? {
        let parts = identityToken.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        var payload = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        guard let data = Data(base64Encoded: payload),
              let claims = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let sub = claims["sub"] as? String, !sub.isEmpty else { return nil }
        return SHA256.hash(data: Data(sub.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

/// Prüft die Form eines Auftrags ein zweites Mal („zweite Wand“) und führt ihn auf dem Hauptkontext aus: `add_items` wie die
/// Schnell-Eingabe (danach Kennungsliste, Ledger, Abgleich), die fünf Arten auf vorhandene Artikel in `OrderExecutor+Items.swift`.
@MainActor struct OrderExecutor {
    static let itemKinds: Set = ["check_off", "uncheck", "update_item", "move_item", "withdraw_item"]
    let container: ModelContainer
    var ledger = OrderLedger()
    var now: () -> Date = { Date() }
    var save: (ModelContext) throws -> Void = { try $0.save() }
    var push: @MainActor ([Store?]) -> Void = { SyncCoordinator.shared.pushInBackground($0) }
    /// Löschvermerk im geteilten Laden setzen bzw. nach gescheitertem Speichern zurücknehmen (`shareID`, Artikel).
    var tombstone: (String, UUID) async -> Void = { await SharedStoreService.shared.recordLocalDeletion(shareID: $0, itemID: $1) }
    var untombstone: (String, UUID) async -> Void = { await SharedStoreService.shared.discardLocalDeletion(shareID: $0, itemID: $1) }

    func execute(_ body: Data) async -> OrderExecution {
        guard let order = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any],
              let id = Self.uuid(order["id"]) else { return .stopped(.unreadableOrder) }
        let kind = order["kind"] as? String, wanted = order["storeID"], storeID = (wanted as? String).flatMap(UUID.init(uuidString:))
        let itemID = Self.uuid(order["itemID"]), version = order["version"] as? Int == 1 && !Self.isBool(order["version"])
        var result: [String: Any]? = ["outcome": "rejected", "reason": "invalid"]
        if version, kind == "add_items", wanted == nil || storeID != nil,
           Set(order.keys).isSubset(of: ["version", "id", "kind", "lines", "storeID"]),
           let lines = order["lines"] as? [[String: String]], (1...50).contains(lines.count),
           Set(lines.compactMap { $0["id"] }).count == lines.count, lines.allSatisfy(Self.isValid) {
            result = await decide(id) { add(lines, storeID: storeID) }
        } else if version, let kind, let itemID, Self.isWellFormed(kind, order) {
            result = await decide(id) { await change(kind, order, itemID: itemID) }
        }
        var object = result?.merging(["orderID": id.uuidString]) { $1 }
        if let itemID { object?["itemID"] = itemID.uuidString }
        let data = object.flatMap { try? JSONSerialization.data(withJSONObject: $0, options: .sortedKeys) }
        return data.map(OrderExecution.report) ?? .stopped(.executionFailed)
    }

    /// Ein formgültiger Auftrag: das gemerkte Ergebnis (ohne Prüfen, Speichern, Abgleich) oder ausführen und nach Speichern und
    /// Abgleich-Anstoß merken. `nil` (Lese- oder Speicherfehler) wird nicht gemerkt, damit der Auftrag wieder laufen kann (#343).
    private func decide(_ id: UUID, _ run: () async -> [String: Any]?) async -> [String: Any]? {
        if let known = ledger.result(for: id, now: now()) { return known }
        let result = await run()
        if let result { ledger.remember(result, for: id, now: now()) }
        return result
    }

    /// Eine UUID in Großbuchstaben, wie das Schema sie verlangt; sonst `nil`.
    static func uuid(_ value: Any?) -> UUID? {
        guard let text = value as? String, let id = UUID(uuidString: text), id.uuidString == text else { return nil }
        return id
    }

    /// Ob ein JSON-Wert ein Bool ist (`true` besteht sonst `as? Int`/`as? Double`).
    static func isBool(_ value: Any?) -> Bool { (value as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() } ?? false }

    /// Form der fünf Arten nach `order-v1.schema.json`: genau ihre Schlüssel, Kennungen, Stand `YYYY-MM-DDTHH:MM:SSZ`, Felder.
    private static func isWellFormed(_ kind: String, _ order: [String: Any]) -> Bool {
        let extra = ["move_item": "storeID", "update_item": "fields"][kind]
        let keys = Set(["version", "id", "kind", "itemID", "expectedLastModified"] + [extra].compactMap { $0 })
        guard itemKinds.contains(kind), Set(order.keys) == keys, let stamp = order["expectedLastModified"] as? String,
              let date = ISO8601DateFormatter().date(from: stamp), ISO8601DateFormatter().string(from: date) == stamp else { return false }
        if kind == "move_item" { return uuid(order["storeID"]) != nil }
        return kind != "update_item" || isWellFormed(fields: order["fields"])
    }

    /// `fields` von `update_item`: mindestens ein Schlüssel, Menge 0 < x ≤ 9999 (keine Bool), bekannte oder leere Einheit.
    private static func isWellFormed(fields value: Any?) -> Bool {
        guard let fields = value as? [String: Any], !fields.isEmpty,
              Set(fields.keys).isSubset(of: ["quantity", "unit", "note", "urgent"]) else { return false }
        if let quantity = fields["quantity"] {
            guard !isBool(quantity), let amount = quantity as? Double, amount > 0, amount <= 9999 else { return false }
        }
        if let unit = fields["unit"] {
            guard let text = unit as? String, text.count <= 20, text.isEmpty || QuickAddParser.isKnownUnit(text) else { return false }
        }
        if let note = fields["note"] {
            guard let text = note as? String, text.count <= 500 else { return false }
        }
        return fields["urgent"].map { isBool($0) } ?? true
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
