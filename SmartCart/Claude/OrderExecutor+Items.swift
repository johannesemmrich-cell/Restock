// Aus henemm/loose-ends (Stand df675ef, Shared/Services/OrderExecutor.swift), angepasst für Restock (Issue #294): die fünf Arten check_off, uncheck, update_item, move_item, withdraw_item auf Artikeln; Stand in ganzen Sekunden wie same(), alle Prüfungen vor dem ersten Schreiben, Löschvermerk in geteilten Läden, Rollback samt Rücknahme; keine Revisions-Logik.
import Foundation
import SwiftData

extension OrderExecutor {
    /// Ein formgültiger Auftrag auf einen vorhandenen Artikel. Reihenfolge nach Vertrag: vorhanden und aktiv, auch sein Laden (`missing`),
    /// erwarteter Stand in ganzen Sekunden (`stale`), Zustand passt zur Art (`invalid`), dann genau ein Schreiben.
    /// `nil`, wenn Lesen oder Speichern scheitert (dann ist nichts geschrieben und kein Löschvermerk bleibt stehen).
    func change(_ kind: String, _ order: [String: Any], itemID: UUID) async -> [String: Any]? {
        let context = container.mainContext
        guard let items = try? context.fetch(FetchDescriptor<ShoppingItem>()),
              let stores = try? context.fetch(FetchDescriptor<Store>()) else { return nil }
        let target = stores.first { $0.isActive && $0.id == Self.uuid(order["storeID"]) }
        // Dieselbe Kopie und derselbe geklemmte Zeitpunkt wie in der Abschrift (#311).
        guard let item = ClaudeTranscript.chosen(items.filter { $0.id == itemID }).first,
              kind != "move_item" || target != nil else { return refuse("missing") }
        guard ClaudeTranscript.seconds(item.lastModified).ISO8601Format() == order["expectedLastModified"] as? String else { return refuse("stale") }
        let fields = order["fields"] as? [String: Any] ?? [:]
        guard fits(kind, item, target: target, fields: fields) else { return refuse("invalid") }
        let old = item.store, shareID = ["move_item", "withdraw_item"].contains(kind) ? old?.shareID : nil
        if let shareID { await tombstone(shareID, itemID) }
        switch kind {
        case "check_off": item.markCompleted()
        case "uncheck": item.markPending()
        case "update_item": Self.update(item, fields, at: now())
        case "move_item": if let target { item.move(to: target, now: now()) }
        default: context.delete(item)
        }
        do { try save(context) } catch {
            context.rollback()
            if let shareID { await untombstone(shareID, itemID) }
            return nil
        }
        push(kind == "move_item" ? [old, target] : [old])
        return ["outcome": "done"]
    }

    private func refuse(_ reason: String) -> [String: Any] { ["outcome": "rejected", "reason": reason] }

    /// Abhaken, ändern, verschieben und zurückziehen nur an offenen Artikeln, wieder öffnen nur an abgehakten; verschieben nie in
    /// denselben Laden, zurückziehen nur, was Claude angelegt hat, ändern nur, wenn sich wirklich etwas ändert.
    private func fits(_ kind: String, _ item: ShoppingItem, target: Store?, fields: [String: Any]) -> Bool {
        switch kind {
        case "uncheck": return item.isCompleted
        case "move_item": return !item.isCompleted && item.store?.id != target?.id
        case "withdraw_item": return !item.isCompleted && ledger.addedItems().contains(item.id)
        case "update_item": return !item.isCompleted && Self.update(item, fields)
        default: return !item.isCompleted
        }
    }

    /// Ob `fields` den Artikel ändert; mit `at` wird geschrieben wie in der Bearbeiten-Ansicht (Menge als Anzeige ohne „.0“,
    /// Quelle „user“, Preis bei Einheitwechsel über `applyPriceEdit`, `lastModified`).
    @discardableResult
    private static func update(_ item: ShoppingItem, _ fields: [String: Any], at now: Date? = nil) -> Bool {
        // Einheit wie genannt („EL“, wie die Schnell-Eingabe), Maßkürzel klein: die Zeile vergleicht exakt („g“).
        // Dieselbe Einheit in anderer Groß-/Kleinschreibung ist keine Änderung (Issue #345).
        let measures: Set<String> = ["kg", "g", "mg", "l", "ml", "cl", "dl"]
        let unit = (fields["unit"] as? String).flatMap { named -> String? in
            let lower = named.lowercased()
            return lower == item.unit.lowercased() ? nil : measures.contains(lower) ? lower : named
        }
        let amount = fields["quantity"] as? Double
        let note = fields["note"] as? String, urgent = fields["urgent"] as? Bool
        let changes = (amount.map { $0 != item.quantityAmount } ?? false) || unit != nil
            || (note.map { $0 != item.note } ?? false) || (urgent.map { $0 != item.isUrgent } ?? false)
        guard changes, let now else { return changes }
        let oldUnit = item.unit
        if let amount {
            item.quantityAmount = amount
            item.quantity = amount == amount.rounded() ? "\(Int(amount))" : "\(amount)".replacingOccurrences(of: ".", with: ",")
            item.quantitySource = "user"
        }
        if let unit { item.unit = unit }
        if let note { item.note = note }
        if let urgent { item.isUrgent = urgent }
        // Wie EditItemView.save: eine eigene Kategorie hat keinen Katalogpreis, für die Schätzung zählt die automatische.
        let category = item.store?.isCustomCategory(item.category) == true ? AssignmentService.category(for: item.name) : item.category
        EditItemView.applyPriceEdit(priceText: "", initialPriceText: "", oldUnit: oldUnit, priceCategory: category, to: item)
        item.lastModified = now
        return true
    }
}
