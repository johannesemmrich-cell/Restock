import XCTest
@testable import Restock

/// Issue #327: Die Kategorie-Erkennung liefert für jeden Namen dasselbe wie die alte, lineare Suche
/// (`KeywordReference`). Läuft im Simulator, weil Foundation dort in Randfällen anders vergleichen
/// kann als auf dem Mac. Spec: `docs/specs/services/assignment-service-keyword-index.md` (AC-1).
final class KeywordIndexEqualityTests: XCTestCase {

    // MARK: - Vergleich

    /// Ein Laden ohne Kategorien: `assignDetailed` findet nie einen Laden und nennt im Grund den
    /// Ladentyp, den es aus dem Namen gebildet hat.
    private static let probeStoreName = "KI-327-Laden-ohne-Kategorie"

    /// Was die App für einen Namen liefert, über dieselben Einstiege wie die Aufrufer.
    private func appOutcomes(_ names: [String]) -> [KeywordReference.Outcome] {
        var outcomes = concurrentMap(names) { name -> KeywordReference.Outcome in
            let nameLower = name.lowercased()
            let food = AssignmentService.bestFoodMatch(forLowercased: nameLower)
            let nonFood = AssignmentService.nonFoodMatch(forLowercased: nameLower)
            var outcome = KeywordReference.Outcome(
                foodKeyword: food?.keyword, foodCategory: food?.category,
                nonFoodKeyword: nonFood?.keyword, nonFoodCategory: nonFood?.category,
                nonFoodStoreGroup: nonFood?.storeGroup)
            outcome.category = AssignmentService.category(for: name)
            return outcome
        }
        let probe = Store(name: Self.probeStoreName, emoji: "🧪", colorHex: "#808080", categories: [])
        for (index, name) in names.enumerated() {
            let result = AssignmentService.assignDetailed(itemName: name, to: [probe])
            if case .noStore(let group) = result.reason {
                outcomes[index].storeGroup = group
            } else {
                outcomes[index].storeGroup = "unerwartet: \(result.reason)"
            }
        }
        return outcomes
    }

    private func concurrentMap<T>(_ names: [String], _ transform: (String) -> T) -> [T] {
        let results = UnsafeMutablePointer<T?>.allocate(capacity: names.count)
        results.initialize(repeating: nil, count: names.count)
        defer {
            results.deinitialize(count: names.count)
            results.deallocate()
        }
        DispatchQueue.concurrentPerform(iterations: names.count) { index in
            results[index] = transform(names[index])
        }
        return (0..<names.count).map { results[$0]! }
    }

    private func assertSameAsReference(_ names: [String], _ label: String,
                                       file: StaticString = #filePath, line: UInt = #line) {
        let expected = concurrentMap(names) { KeywordReference.outcome(for: $0) }
        let actual = appOutcomes(names)
        var differences: [String] = []
        for index in names.indices where expected[index] != actual[index] {
            differences.append("„\(names[index].unicodeScalars.map { $0.escaped(asASCII: true) }.joined())“\n"
                + "    alt: \(expected[index])\n    neu: \(actual[index])")
        }
        XCTAssertTrue(differences.isEmpty,
                      "\(label): \(differences.count) von \(names.count) Namen weichen ab\n"
                        + differences.prefix(15).joined(separator: "\n"), file: file, line: line)
    }

    // MARK: - KI-T1: Katalog, Stichwörter, Endungen, Paare

    func testCatalogKeywordsEndingsAndPairsMatchReference() throws {
        let catalog = try KeywordReference.catalogNames()
        XCTAssertGreaterThan(catalog.count, 1500, "Preiskatalog nicht gelesen")
        let keywords = KeywordReference.distinctKeywords
        XCTAssertGreaterThan(keywords.count, 5000, "Stichwortbestand unvollständig")
        let endings = AssignmentService.nonFoodCategoryEndings.map(\.ending) + AssignmentService.nonFoodCompoundEndings
        let withEndings = endings.flatMap { ["garten" + $0, "xy" + $0, $0, "alte " + $0] }
        let pairs = KeywordReference.keywordPairs(count: 1500)

        assertSameAsReference(catalog + keywords + withEndings + pairs, "KI-T1")
    }

    // MARK: - KI-T2: Sonderzeichen, NFD, Großschreibung, leerer Name

    func testSpecialCharactersDecomposedAndUppercaseMatchReference() {
        let keywords = KeywordReference.distinctKeywords
        let nonASCII = keywords.filter { !$0.utf8.allSatisfy { $0 < 0x80 } }
        XCTAssertGreaterThan(nonASCII.count, 900, "Stichwörter mit Umlauten fehlen im Bestand")
        let decomposed = nonASCII.map(\.decomposedStringWithCanonicalMapping)
        let special = KeywordReference.specialNames(count: 1500)
        let uppercase = KeywordReference.keywordPairs(count: 400, seed: 11).map { $0.uppercased() }
        let pairsDecomposed = KeywordReference.keywordPairs(count: 400, seed: 12).map(\.decomposedStringWithCanonicalMapping)
        let fixed = ["", " ", "ß", "ẞ", "Weißbier", "WEISSBIER", "Straße", "STRAẞE", "İstanbul Käse", "ıslak mendil",
                     "Ka\u{308}se", "KA\u{308}SE", "Mu\u{308}sli", "milch\u{301}", "milch\u{FE0F}", "a\u{308}",
                     "Milch\u{200B}reis", "Zahn\u{00AD}pasta", "ﬁsch", "ǅem", "ｍｉｌｃｈ", "\u{212A}äse", "\u{212B}pfel",
                     "🍎 Apfel", "Apfel🍎", "👩‍🍳 Nudeln", "Crème fraîche", "Cre\u{300}me frai\u{302}che"]

        assertSameAsReference(decomposed + special + uppercase + pairsDecomposed + fixed, "KI-T2")
    }

    // MARK: - KI-T3: Namen der bestehenden Kategorie-Tests

    func testNamesFromExistingCategoryTestsMatchReference() throws {
        let names = try KeywordReference.namesFromExistingTests()
        XCTAssertGreaterThan(names.count, 300, "Zeichenketten der Bestandstests nicht gelesen")

        assertSameAsReference(names, "KI-T3")
    }

    // MARK: - KI-T8: Gleichstand

    /// Doppelt geführte Stichwörter und gleich lange Stichwörter aus verschiedenen Kategorien:
    /// der frühere Listeneintrag gewinnt.
    func testTiesGoToTheEarlierListEntry() {
        var firstFood: [String: String] = [:]
        var duplicates: [String] = []
        for entry in AssignmentService.categoryMap {
            for keyword in entry.keywords {
                if let first = firstFood[keyword] {
                    if first != entry.category { duplicates.append(keyword) }
                } else {
                    firstFood[keyword] = entry.category
                }
            }
        }
        var firstNonFood: [String: String] = [:]
        for entry in AssignmentService.nonFoodCategoryMap {
            for keyword in entry.keywords {
                if let first = firstNonFood[keyword] {
                    if first != entry.category { duplicates.append(keyword) }
                } else {
                    firstNonFood[keyword] = entry.category
                }
            }
        }
        // Unabhängig von der Referenz: trifft genau dieses Stichwort, dann mit der Kategorie des ersten Eintrags.
        for keyword in duplicates {
            if let food = AssignmentService.bestFoodMatch(forLowercased: keyword), food.keyword == keyword {
                XCTAssertEqual(food.category, firstFood[keyword], "Lebensmittel-Stichwort „\(keyword)“")
            }
            if let nonFood = AssignmentService.nonFoodMatch(forLowercased: keyword), nonFood.keyword == keyword {
                XCTAssertEqual(nonFood.category, firstNonFood[keyword], "Warenkunde-Stichwort „\(keyword)“")
            }
        }

        // Gleich lange Stichwörter in beiden Reihenfolgen nebeneinander.
        let byLength = Dictionary(grouping: KeywordReference.distinctKeywords, by: \.count)
        var dice = KeywordReference.Dice(seed: 8)
        var pairs: [String] = []
        for (_, group) in byLength.sorted(by: { $0.key < $1.key }) where group.count > 1 {
            for _ in 0..<40 {
                let first = group[dice.next(group.count)]
                let second = group[dice.next(group.count)]
                pairs.append("\(first) \(second)")
                pairs.append("\(second) \(first)")
            }
        }
        XCTAssertGreaterThan(pairs.count, 500, "zu wenige gleich lange Paare")

        assertSameAsReference(duplicates + pairs, "KI-T8")
    }
}
