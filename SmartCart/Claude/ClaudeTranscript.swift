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
        let active = Array(stores.filter(\.isActive).sorted { ($0.sortIndex, $0.name) < ($1.sortIndex, $1.name) }
            .prefix(100))
        let rank = Dictionary(active.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        func visible(_ item: ShoppingItem) -> Bool {
            !clipped(item.name, 200).isEmpty && (item.store.map { rank[$0.id] != nil } ?? true)
        }
        func order(_ item: ShoppingItem) -> Int { item.store.flatMap { rank[$0.id] } ?? Int.max }
        let allOpen = items.filter { !$0.isCompleted && visible($0) }.sorted {
            (order($0), $0.name, $0.id.uuidString) < (order($1), $1.name, $1.id.uuidString)
        }
        let open = Array(allOpen.prefix(2000))
        let weekAgo = now.addingTimeInterval(-7 * 86400)
        let done = items.compactMap { item -> (ShoppingItem, Date)? in
            // Was ein anderes Mitglied abhakt, kommt per Abgleich ohne completedDate (#346).
            let at = item.completedDate ?? item.lastModified
            guard item.isCompleted, visible(item), at >= weekAgo, at <= now else { return nil }
            return (item, at)
        }.sorted { ($0.1, $0.0.id.uuidString) > ($1.1, $1.0.id.uuidString) }.prefix(500)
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
                           shared: store.shareID != nil, openCount: open.filter { $0.store?.id == store.id }.count)
            },
            items: open.map { entry($0, claude: addedByClaude.contains($0.id)) },
            recentlyCompleted: done.map { item, at in
                CompletedEntry(id: item.id.uuidString, storeID: item.store?.id.uuidString, name: clipped(item.name, 200),
                               completedAt: seconds(at), lastModified: seconds(item.lastModified))
            },
            dueSoon: due.map { pattern in
                DueEntry(name: clipped(pattern.itemName, 200),
                         storeID: AssignmentService.assign(itemName: pattern.itemName, to: active, purchaseRecords: records)?.id.uuidString,
                         dueSince: utcMidnight(of: pattern.estimatedNextPurchaseDate, in: calendar))
            }
        )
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

    /// Ohne Rand-Leerzeichen, höchstens `limit` Unicode-Zeichen (Zählweise von JSON Schema `maxLength`).
    private static func clipped(_ text: String, _ limit: Int) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.unicodeScalars.count > limit else { return trimmed }
        var scalars = String.UnicodeScalarView()
        scalars.append(contentsOf: trimmed.unicodeScalars.prefix(limit))
        return String(scalars)
    }

    /// Der Kalendertag im Kalender der App, geschrieben als 00:00 UTC dieses Tages (Vertrag: „der Tag, ab dem …“).
    private static func utcMidnight(of date: Date, in calendar: Calendar) -> Date {
        var utc = calendar
        utc.timeZone = TimeZone(identifier: "UTC")!
        return utc.date(from: calendar.dateComponents([.era, .year, .month, .day], from: date)) ?? seconds(date)
    }

    /// Wie das Banner der Startseite: alle offenen Artikel aller aktiven Läden und ohne Laden, unabhängig von der Listengrenze.
    private static func pendingKeys(_ items: [ShoppingItem], identity: ReplenishmentItemIdentity) -> Set<String> {
        Set(items.filter { !$0.isCompleted && ($0.store?.isActive ?? true) }.map { identity.key($0.name) })
    }

    private static func seconds(_ date: Date) -> Date {
        Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded(.down))
    }

    static func encode(_ transcript: ClaudeTranscript) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(transcript)
    }

    static func decode(_ data: Data) throws -> ClaudeTranscript {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(ClaudeTranscript.self, from: data)
    }
}
