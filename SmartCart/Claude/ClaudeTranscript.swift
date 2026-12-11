// Herkunft: Loose Ends `Shared/Services/TranscriptCodec.swift` (Stand e2635519); angepasst an Restock: Läden, Gänge, Nachkauf-Banner.
import Foundation

/// Abschrift für die Claude-Verbindung (Issue #291, Vertrag `docs/vertrag/claude-verbindung.md`, Version 1):
/// was Claude von den Einkaufslisten sehen darf. Reine Berechnung, schreibt nichts.
/// Nie enthalten: Fotos, Mitgliedernamen, Preise, Bons, Kaufhistorie, Menüplan, Entwickler-Daten, Einstellungen.
struct ClaudeTranscript: Codable, Equatable {
    struct StoreEntry: Codable, Equatable {
        var id: String
        var name: String
        var emoji: String
        var shared: Bool
        var openCount: Int
    }

    struct ItemEntry: Codable, Equatable {
        var id: String
        var storeID: String?
        var name: String
        var quantity: Double
        var unit: String
        var category: String
        var urgent: Bool
        var note: String?
        var lastModified: Date
        var addedByClaude: Bool
    }

    struct CompletedEntry: Codable, Equatable {
        var id: String
        var storeID: String?
        var name: String
        var completedAt: Date
        var lastModified: Date
    }

    struct DueEntry: Codable, Equatable {
        var name: String
        var storeID: String?
        var dueSince: Date
    }

    /// Filterzustand des Banners „Bald nachkaufen“: „Hab noch“, „Nicht mehr vorschlagen“, ✕ je Kaufzyklus.
    struct BannerState {
        var snoozes: [String: ReplenishmentSnooze] = [:]
        var blocked: Set<String> = []
        var dismissed: [String: TimeInterval] = [:]

        /// Liest denselben Zustand wie `HomeView.refreshDueSoon()`.
        static func current(defaults: UserDefaults = .standard) -> BannerState {
            let data = defaults.data(forKey: ReplenishmentKeyMigration.dismissedKey) ?? Data()
            return BannerState(
                snoozes: ReplenishmentSnoozes(defaults: defaults).entries(),
                blocked: ReplenishmentBlocklist(defaults: defaults).keys,
                dismissed: (try? JSONDecoder().decode([String: TimeInterval].self, from: data)) ?? [:]
            )
        }
    }

    var version = 1
    var generatedAt: Date
    var stores: [StoreEntry]
    var items: [ItemEntry]
    var recentlyCompleted: [CompletedEntry]
    var dueSoon: [DueEntry]

    static func make(
        stores: [Store],
        items: [ShoppingItem],
        records: [PurchaseRecord],
        now: Date,
        banner: BannerState = .current(),
        addedByClaude: Set<UUID> = [],
        calendar: Calendar = .current
    ) -> ClaudeTranscript {
        var seen = Set<UUID>()
        let active = Array(stores.filter(\.isActive).sorted(by: isInFront).filter { seen.insert($0.id).inserted }.prefix(100))
        let (open, done) = selection(items, stores: active, now: now)
        // Die wahre Zahl offener Artikel je Laden, auch wenn `fitted` welche weglässt (#311).
        let entries = open.map { entry($0, claude: addedByClaude.contains($0.id)) }
        let openCounts = Dictionary(entries.compactMap { entry in entry.storeID.map { ($0, 1) } }, uniquingKeysWith: +)
        let identity = ReplenishmentItemIdentity.current
        let due = HabitService.bannerItems(
            from: HabitService.dueSoonItems(from: HabitService.patterns(allRecords: records), now: now,
                                            snoozes: banner.snoozes, blocked: banner.blocked),
            pendingKeys: pendingKeys(items, identity: identity),
            dismissed: banner.dismissed
        ).filter { !clipped($0.itemName, 200).isEmpty }.prefix(200)
        return ClaudeTranscript(
            generatedAt: seconds(now),
            stores: active.map { store in
                StoreEntry(id: store.id.uuidString, name: clipped(store.name, 200).isEmpty ? "–" : clipped(store.name, 200), emoji: clipped(store.emoji, 16),
                           shared: store.shareID != nil, openCount: openCounts[store.id.uuidString] ?? 0)
            },
            items: entries,
            recentlyCompleted: done.map { item, at in
                CompletedEntry(id: item.id.uuidString, storeID: item.store?.id.uuidString, name: clipped(item.name, 200),
                               completedAt: seconds(at), lastModified: seconds(item.lastModified))
            },
            dueSoon: due.map { pattern in
                DueEntry(name: clipped(pattern.itemName, 200),
                         storeID: AssignmentService.assign(itemName: pattern.itemName, to: active, purchaseRecords: records)?.id.uuidString,
                         dueSince: utcMidnight(of: pattern.estimatedNextPurchaseDate, in: calendar))
            }
        ).fitted(to: maxBytes)
    }

    /// Höchstgröße der kodierten Abschrift, die der Dienst annimmt (Vertrag: 256 KiB).
    private static let maxBytes = 262_144

    /// Je Kennung die eine Kopie, die zählt, für Abschrift und Auftrags-Ausführer (#311): nur Kopien in aktiven oder in keinem Laden,
    /// davon die neueste, bei Gleichstand die offene, dann die im vordersten Laden. Die Reihenfolge des Ergebnisses ist beliebig.
    static func chosen(_ items: [ShoppingItem]) -> [ShoppingItem] {
        Dictionary(grouping: items.filter { $0.store?.isActive != false }, by: \.id).values
            .compactMap { copies in copies.count == 1 ? copies.first : copies.min(by: isPreferred) }
    }

    private static func isPreferred(_ a: ShoppingItem, to b: ShoppingItem) -> Bool {
        if a.lastModified != b.lastModified { return a.lastModified > b.lastModified }
        if a.isCompleted != b.isCompleted { return b.isCompleted }
        if let first = a.store, let second = b.store {
            if isInFront(first, second) { return true }
            if isInFront(second, first) { return false }
        } else if (a.store == nil) != (b.store == nil) { return b.store == nil }
        // Alles gleich: der Inhalt entscheidet, damit die Wahl nie von der Lesereihenfolge abhängt.
        func content(_ item: ShoppingItem) -> String {
            "\([item.name, item.note, item.unit, item.category])\(item.quantityAmount)\(item.isUrgent)"
                + "\(item.addedDate.timeIntervalSince1970)|\(item.completedDate?.timeIntervalSince1970 ?? 0)"
        }
        return content(a) < content(b)
    }

    private static func isInFront(_ a: Store, _ b: Store) -> Bool {
        (a.sortIndex, a.name, a.id.uuidString) < (b.sortIndex, b.name, b.id.uuidString)
    }

    /// Offene Artikel in Listenreihenfolge (Laden, Name) und das in 7 Tagen Erledigte, jüngstes zuerst; je Kennung eine Kopie.
    private static func selection(_ items: [ShoppingItem], stores: [Store], now: Date) -> (open: [ShoppingItem], done: [(ShoppingItem, Date)]) {
        let rank = Dictionary(uniqueKeysWithValues: stores.enumerated().map { ($1.id, $0) })
        let weekAgo = now.addingTimeInterval(-7 * 86400)
        var open: [(order: Int, item: ShoppingItem)] = [], done: [(ShoppingItem, Date)] = []
        for item in chosen(items) where !clipped(item.name, 200).isEmpty {
            // Nur Läden, die in der Abschrift stehen.
            guard let order = item.store.map({ rank[$0.id] }) ?? Int.max else { continue }
            // Was ein anderes Mitglied abhakt, kommt per Abgleich ohne completedDate (#346).
            let at = item.completedDate ?? item.lastModified
            if !item.isCompleted { open.append((order, item)) } else if at >= weekAgo, at <= now { done.append((item, at)) }
        }
        open.sort { ($0.order, $0.item.name, $0.item.id.uuidString) < ($1.order, $1.item.name, $1.item.id.uuidString) }
        done.sort { ($0.1, $0.0.id.uuidString) > ($1.1, $1.0.id.uuidString) }
        return (open.map(\.item), Array(done.prefix(500)))
    }

    /// Passt die Abschrift kodiert in `limit` Byte, bleibt sie unverändert. Sonst wird nach Rang aufgefüllt (#311): Artikel ohne Laden,
    /// fällige Nachkäufe, Erledigtes, dringende, übrige Artikel. Beim ersten Eintrag, der nicht passt, endet alles Weitere, damit
    /// `openCount` die Lücke verrät. Die Reihenfolge in den Listen bleibt.
    func fitted(to limit: Int) -> ClaudeTranscript {
        let encoder = Self.encoder()
        guard let whole = try? encoder.encode(self), whole.count > limit else { return self }
        var kept = self
        (kept.items, kept.recentlyCompleted, kept.dueSoon) = ([], [], [])
        func size(_ value: some Encodable) -> Int { (try? encoder.encode(value).count) ?? limit }
        var budget = limit - size(kept)
        func fits(_ entry: some Encodable) -> Bool {
            guard budget > 0 else { return false }
            let cost = size(entry) + 1 // das Komma
            budget = cost <= budget ? budget - cost : -1
            return budget >= 0
        }
        var stays = Set<Int>()
        func fill(_ belongs: (ItemEntry) -> Bool) {
            for (index, entry) in items.enumerated() where belongs(entry) {
                guard fits(entry) else { return }
                stays.insert(index)
            }
        }
        fill { $0.storeID == nil }
        kept.dueSoon = Array(dueSoon.prefix { fits($0) })
        kept.recentlyCompleted = Array(recentlyCompleted.prefix { fits($0) })
        fill { $0.storeID != nil && $0.urgent }
        fill { $0.storeID != nil && !$0.urgent }
        kept.items = items.enumerated().filter { stays.contains($0.offset) }.map(\.element)
        return kept
    }

    private static func entry(_ item: ShoppingItem, claude: Bool) -> ItemEntry {
        let note = clipped(item.note, 500)
        return ItemEntry(
            id: item.id.uuidString, storeID: item.store?.id.uuidString, name: clipped(item.name, 200),
            quantity: item.quantityAmount > 0 ? min(item.quantityAmount, 9999) : 1,
            unit: clipped(item.unit, 20), category: clipped(category(of: item), 100), urgent: item.isUrgent,
            note: note.isEmpty ? nil : note, lastModified: seconds(item.lastModified), addedByClaude: claude
        )
    }

    /// Wie die Listenzeile (`ItemRow`, `StoreDetailView`): Gang bzw. „Sonstiges“, sonst die angezeigte Kategorie.
    static func category(of item: ShoppingItem) -> String {
        if let store = item.store, store.hasStations {
            return store.stationName(of: item).map(AssignmentService.displayCategory) ?? String(localized: "station.other")
        }
        let category = Store.displayCategory(of: item)
        return item.store?.isCustomCategory(category) == true ? category : AssignmentService.displayCategory(category)
    }

    /// Ohne U+0000 (lehnt der Dienst ab) und ohne Rand-Leerzeichen, höchstens `limit` Unicode-Zeichen (Zählweise von JSON Schema `maxLength`).
    private static func clipped(_ text: String, _ limit: Int) -> String {
        let clean = text.utf8.contains(0) ? String(text.unicodeScalars.filter { $0 != "\0" }) : text
        let trimmed = clean.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.unicodeScalars.count > limit else { return trimmed }
        var scalars = String.UnicodeScalarView()
        scalars.append(contentsOf: trimmed.unicodeScalars.prefix(limit))
        return String(scalars)
    }

    /// Der Kalendertag im Kalender der App, geschrieben als 00:00 UTC dieses Tages (Vertrag: „der Tag, ab dem …“).
    private static func utcMidnight(of date: Date, in calendar: Calendar) -> Date {
        var utc = calendar
        utc.timeZone = TimeZone(identifier: "UTC")!
        return seconds(utc.date(from: calendar.dateComponents([.era, .year, .month, .day], from: date)) ?? date)
    }

    /// Wie das Banner der Startseite: alle offenen Artikel aller aktiven Läden und ohne Laden, unabhängig von der Listengrenze.
    private static func pendingKeys(_ items: [ShoppingItem], identity: ReplenishmentItemIdentity) -> Set<String> {
        Set(items.filter { !$0.isCompleted && ($0.store?.isActive ?? true) }.map { identity.key($0.name) })
    }

    /// Ganze Sekunden, geklemmt auf 1970 bis 9999-12-31T23:59:59Z, was der Dienst als Zeitpunkt annimmt (#311).
    static func seconds(_ date: Date) -> Date {
        Date(timeIntervalSince1970: min(max(date.timeIntervalSince1970.rounded(.down), 0), 253_402_300_799))
    }

    private static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    static func encode(_ transcript: ClaudeTranscript) throws -> Data {
        try encoder().encode(transcript)
    }

    static func decode(_ data: Data) throws -> ClaudeTranscript {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(ClaudeTranscript.self, from: data)
    }
}
