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
                snoozes: ReplenishmentSnoozes().entries(),
                blocked: ReplenishmentBlocklist().keys,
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
        ClaudeTranscript(generatedAt: now, stores: [], items: [], recentlyCompleted: [], dueSoon: [])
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
