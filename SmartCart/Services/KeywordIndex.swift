import Foundation

/// Issue #327: Präfixbaum über die UTF-8-Bytes aller Stichwörter der Kategorie-Erkennung
/// (`categoryMap`, `nonFoodCategoryMap` und die drei Ladentyp-Mengen). Er findet nur Kandidaten;
/// jeder Kandidat wird mit der bisherigen Prüfung `nameLower.contains(keyword)` bestätigt.
/// Aufbau einmal je Prozess über `shared`. Spec: `docs/specs/services/assignment-service-keyword-index.md`.
struct KeywordIndex: Sendable {

    /// Ergebnis eines Durchlaufs: längstes Lebensmittel- und Warenkunde-Stichwort (bei gleicher
    /// Länge der frühere Listeneintrag) und die Treffer der drei Ladentyp-Mengen.
    struct Hit {
        var food: (keyword: String, category: String)?
        var nonFood: (keyword: String, category: String, storeGroup: String?)?
        var isHardware = false
        var isVariety = false
        var isDrugstore = false
    }

    /// Was an einem Endknoten steht: das Stichwort und je Liste der früheste Eintrag.
    private struct Entry: Sendable {
        let keyword: String
        /// Länge in Zeichen (`keyword.count`), wie die lineare Suche sie vergleicht.
        let length: Int
        var food: (position: Int, category: String)?
        var nonFood: (position: Int, category: String, storeGroup: String?)?
        var isHardware = false
        var isVariety = false
        var isDrugstore = false
    }

    static let shared = KeywordIndex()

    /// Kante: (Knoten << 8 | Byte) → Folgeknoten; Knoten 0 ist die Wurzel.
    private let edges: [UInt32: UInt32]
    private let entries: [UInt32: Entry]

    private init() {
        var edges: [UInt32: UInt32] = [:]
        var entries: [UInt32: Entry] = [:]
        var nodeCount: UInt32 = 1
        func update(_ keyword: String, _ change: (inout Entry) -> Void) {
            guard !keyword.isEmpty else { return }
            var node: UInt32 = 0
            for byte in keyword.precomposedStringWithCanonicalMapping.utf8 {
                let key = node << 8 | UInt32(byte)
                if let next = edges[key] {
                    node = next
                } else {
                    edges[key] = nodeCount
                    node = nodeCount
                    nodeCount += 1
                }
            }
            change(&entries[node, default: Entry(keyword: keyword, length: keyword.count)])
        }
        var position = 0
        for entry in AssignmentService.categoryMap {
            for keyword in entry.keywords {
                update(keyword) { if $0.food == nil { $0.food = (position, entry.category) } }
                position += 1
            }
        }
        for entry in AssignmentService.nonFoodCategoryMap {
            for keyword in entry.keywords {
                update(keyword) { if $0.nonFood == nil { $0.nonFood = (position, entry.category, entry.storeGroup) } }
                position += 1
            }
        }
        for keyword in AssignmentService.hardwareStoreKeywords { update(keyword) { $0.isHardware = true } }
        for keyword in AssignmentService.varietyStoreKeywords { update(keyword) { $0.isVariety = true } }
        for keyword in AssignmentService.drugstoreKeywords { update(keyword) { $0.isDrugstore = true } }
        self.edges = edges
        self.entries = entries
    }

    /// Der Index gilt nur für Namen in NFC ohne Marken (Mn, Mc, Me), Formatzeichen (Cf) und
    /// Hangul-Jamo; alle anderen laufen durch die lineare Suche.
    static func isIndexable(_ nameLower: String) -> Bool {
        if nameLower.utf8.allSatisfy({ $0 < 0x80 }) { return true }
        let scalars = nameLower.unicodeScalars
        guard scalars.elementsEqual(nameLower.precomposedStringWithCanonicalMapping.unicodeScalars) else { return false }
        for scalar in scalars {
            switch scalar.properties.generalCategory {
            case .nonspacingMark, .spacingMark, .enclosingMark, .format: return false
            default: break
            }
            switch scalar.value {
            case 0x1100...0x11FF, 0x3130...0x318F, 0xA960...0xA97F, 0xD7B0...0xD7FF, 0xFFA0...0xFFDC: return false
            default: break
            }
        }
        return true
    }

    /// Ein Durchlauf: von jeder Byteposition durch den Baum, jeden Kandidaten mit `contains` bestätigen.
    func lookup(_ nameLower: String) -> Hit {
        var hit = Hit()
        var foodRank = (length: 0, position: Int.max)
        var nonFoodRank = (length: 0, position: Int.max)
        let bytes = Array(nameLower.utf8)
        for start in bytes.indices {
            var node: UInt32 = 0
            for byte in bytes[start...] {
                guard let next = edges[node << 8 | UInt32(byte)] else { break }
                node = next
                guard let entry = entries[node], nameLower.contains(entry.keyword) else { continue }
                if let food = entry.food, Self.beats(entry.length, food.position, foodRank) {
                    foodRank = (entry.length, food.position)
                    hit.food = (entry.keyword, food.category)
                }
                if let nonFood = entry.nonFood, Self.beats(entry.length, nonFood.position, nonFoodRank) {
                    nonFoodRank = (entry.length, nonFood.position)
                    hit.nonFood = (entry.keyword, nonFood.category, nonFood.storeGroup)
                }
                hit.isHardware = hit.isHardware || entry.isHardware
                hit.isVariety = hit.isVariety || entry.isVariety
                hit.isDrugstore = hit.isDrugstore || entry.isDrugstore
            }
        }
        return hit
    }

    /// Längeres Stichwort gewinnt, bei gleicher Länge die frühere Listenposition.
    private static func beats(_ length: Int, _ position: Int, _ rank: (length: Int, position: Int)) -> Bool {
        length > rank.length || (length == rank.length && position < rank.position)
    }
}
