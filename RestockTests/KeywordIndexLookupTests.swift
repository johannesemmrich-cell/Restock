import XCTest
@testable import Restock

/// Issue #327: Rückfallweg, Suche und einmaliger Aufbau des Index (`KeywordIndex`).
/// Spec: `docs/specs/services/assignment-service-keyword-index.md` (AC-1, AC-4, AC-8).
final class KeywordIndexLookupTests: XCTestCase {

    private func thousandNames() throws -> [String] {
        var seen = Set<String>()
        let names = try (KeywordReference.catalogNames() + KeywordReference.keywordPairs(count: 400, seed: 5))
            .filter { seen.insert($0).inserted }
        XCTAssertGreaterThanOrEqual(names.count, 1000)
        return Array(names.prefix(1000))
    }

    // MARK: - KI-T6: Rückfallweg

    func testNamesWithMarksFormatCharactersJamoOrDecomposedAreNotIndexable() {
        let notIndexable = [
            "milch\u{0301}", "ka\u{0308}se", "milch\u{FE0F}", "milch\u{034F}reis", "a\u{0340}", "a\u{0341}", "a\u{0344}",
            "क\u{0903}", "milch\u{20DD}",
            "milch\u{200B}reis", "zahn\u{00AD}pasta", "\u{FEFF}milch", "milch\u{2060}", "nudeln \u{200D}", "milch\u{200C}",
            "\u{1100}milch", "milch\u{3164}", "\u{A960}", "\u{D7B0}", "\u{FFA0}",
            "\u{212A}äse", "\u{212B}pfel", "\u{2126}", "müsli".decomposedStringWithCanonicalMapping,
            "👩‍🍳 nudeln",
        ]
        for name in notIndexable {
            let shown = name.unicodeScalars.map { $0.escaped(asASCII: true) }.joined()
            XCTAssertFalse(KeywordIndex.isIndexable(name), "„\(shown)“ muss linear laufen")
        }
    }

    func testPlainComposedNamesAreIndexable() {
        for name in ["", "milch", "käse", "weißbier", "straße", "müsli 500 g", "🍎 apfel", "crème fraîche",
                     "ıslak mendil", "ǆem", "ｍｉｌｃｈ", "한국 김치", "молоко"] {
            XCTAssertTrue(KeywordIndex.isIndexable(name), "„\(name)“ darf über den Index laufen")
        }
    }

    /// Nicht indexierbare Namen liefern, was die alte Suche liefert (zerlegte Umlaute treffen weiter).
    func testNotIndexableNamesGiveTheReferenceResult() {
        let names = ["Ka\u{308}se", "Mu\u{308}sli Schoko", "Zahn\u{00AD}pasta", "Milch\u{200B}reis", "milch\u{301}",
                     "Sa\u{308}ge", "Du\u{308}bel 8 mm", "Spu\u{308}lmittel", "Shampoo\u{FE0F}",
                     "\u{3164}Nudeln", "Bohrmaschine\u{200D}"]
        for name in names {
            let nameLower = name.lowercased()
            let shown = name.unicodeScalars.map { $0.escaped(asASCII: true) }.joined()
            XCTAssertFalse(KeywordIndex.isIndexable(nameLower), "„\(shown)“ muss linear laufen")
            let expected = KeywordReference.outcome(for: name)
            let food = AssignmentService.bestFoodMatch(forLowercased: nameLower)
            let nonFood = AssignmentService.nonFoodMatch(forLowercased: nameLower)
            XCTAssertEqual(food?.keyword, expected.foodKeyword, shown)
            XCTAssertEqual(food?.category, expected.foodCategory, shown)
            XCTAssertEqual(nonFood?.keyword, expected.nonFoodKeyword, shown)
            XCTAssertEqual(nonFood?.category, expected.nonFoodCategory, shown)
            XCTAssertEqual(AssignmentService.category(for: name), expected.category, shown)
        }
        XCTAssertEqual(AssignmentService.category(for: "Ka\u{308}se"), AssignmentService.category(for: "Käse"))
        XCTAssertNotEqual(AssignmentService.category(for: "Ka\u{308}se"), "Lebensmittel")
    }

    /// Das Kelvin-Zeichen (U+212A) ist nur in der ungekleinerten Form nicht indexierbar: `lowercased()`
    /// macht daraus ein gewöhnliches „k“. Der kleingeschriebene Name ist also „käse“, läuft über den
    /// Index und muss dort dasselbe liefern wie die alte Suche.
    func testKelvinSignLowercasesToPlainKAndGivesTheReferenceResult() {
        let name = "\u{212A}äse"
        let nameLower = name.lowercased()
        XCTAssertFalse(KeywordIndex.isIndexable(name))
        XCTAssertEqual(nameLower, "käse")
        XCTAssertTrue(nameLower.unicodeScalars.elementsEqual("käse".unicodeScalars))
        XCTAssertTrue(KeywordIndex.isIndexable(nameLower))
        let expected = KeywordReference.outcome(for: name)
        let food = AssignmentService.bestFoodMatch(forLowercased: nameLower)
        let nonFood = AssignmentService.nonFoodMatch(forLowercased: nameLower)
        XCTAssertEqual(food?.keyword, expected.foodKeyword)
        XCTAssertEqual(food?.category, expected.foodCategory)
        XCTAssertEqual(nonFood?.keyword, expected.nonFoodKeyword)
        XCTAssertEqual(nonFood?.category, expected.nonFoodCategory)
        XCTAssertEqual(AssignmentService.category(for: name), expected.category)
    }

    // MARK: - KI-T1 (Teil): Die Suche selbst liefert Treffer und Mengen-Merker der Referenz

    func testLookupGivesReferenceMatchesAndStoreTypeFlags() throws {
        var candidates: [String] = try KeywordReference.catalogNames()
        candidates += KeywordReference.distinctKeywords
        candidates += KeywordReference.keywordPairs(count: 800, seed: 21)
        candidates += KeywordReference.specialNames(count: 600, seed: 22)
        let names: [String] = candidates.map { $0.lowercased() }.filter { KeywordIndex.isIndexable($0) }
        XCTAssertGreaterThan(names.count, 7000, "zu wenige indexierbare Namen")
        var differences: [String] = []
        for nameLower in names {
            let hit = KeywordIndex.shared.lookup(nameLower)
            let food = KeywordReference.foodMatch(nameLower)
            let nonFood = KeywordReference.nonFoodMatch(nameLower)
            let flags = KeywordReference.flags(nameLower)
            let sameFood: Bool = hit.food?.keyword == food?.keyword && hit.food?.category == food?.category
            let sameNonFood: Bool = hit.nonFood?.keyword == nonFood?.keyword
                && hit.nonFood?.category == nonFood?.category && hit.nonFood?.storeGroup == nonFood?.storeGroup
            let found = KeywordReference.Flags(hardware: hit.isHardware, variety: hit.isVariety, drugstore: hit.isDrugstore)
            let same = sameFood && sameNonFood && found == flags
            if !same { differences.append(nameLower) }
        }
        XCTAssertTrue(differences.isEmpty, "\(differences.count) Abweichungen: \(differences.prefix(15))")
    }

    // MARK: - KI-T7: Aufbau einmal je Prozess

    /// Ein Aufbau je Aufruf (rund 56 ms) läge bei rund 56 s.
    func testIndexIsBuiltOnceSoThousandLookupsStayUnderOneSecond() throws {
        let names = try thousandNames().map { $0.lowercased() }
        _ = KeywordIndex.shared.lookup("milch")
        let start = Date()
        var hits = 0
        for nameLower in names where KeywordIndex.shared.lookup(nameLower).food != nil { hits += 1 }
        let seconds = Date().timeIntervalSince(start)

        XCTAssertGreaterThan(hits, 0)
        XCTAssertLessThan(seconds, 1.0, String(format: "1000 Suchen über den Index brauchten %.3f s", seconds))
    }
}
