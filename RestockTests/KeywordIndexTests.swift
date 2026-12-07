import XCTest
@testable import Restock

/// Issue #327: Bestand der Stichwörter und Zeitgrenze der Kategorie-Erkennung.
/// Spec: `docs/specs/services/assignment-service-keyword-index.md` (AC-2, AC-3).
final class KeywordIndexTests: XCTestCase {

    private func thousandNames() throws -> [String] {
        var seen = Set<String>()
        let names = try (KeywordReference.catalogNames() + KeywordReference.keywordPairs(count: 400, seed: 5))
            .filter { seen.insert($0).inserted }
        XCTAssertGreaterThanOrEqual(names.count, 1000)
        return Array(names.prefix(1000))
    }

    // MARK: - KI-T4: Bestand der Stichwörter

    /// Der Index verlässt sich darauf; ein von Hand in zerlegter Form getipptes „ä“ fällt hier auf.
    func testEveryKeywordIsLowercaseComposedSingleScalarAndShort() {
        var problems: [String] = []
        for keyword in KeywordReference.distinctKeywords {
            let shown = keyword.unicodeScalars.map { $0.escaped(asASCII: true) }.joined()
            if keyword.isEmpty { problems.append("leer") }
            if keyword != keyword.lowercased() { problems.append("nicht klein: \(shown)") }
            if !keyword.unicodeScalars.elementsEqual(keyword.precomposedStringWithCanonicalMapping.unicodeScalars) {
                problems.append("nicht NFC: \(shown)")
            }
            if keyword.count != keyword.unicodeScalars.count { problems.append("mehrere Skalare je Zeichen: \(shown)") }
            if keyword.count > 27 { problems.append("länger als 27 Zeichen: \(shown)") }
        }
        XCTAssertTrue(problems.isEmpty, problems.prefix(20).joined(separator: "\n"))
    }

    // MARK: - KI-T5: Zeit

    /// Feste Schwelle, kein Verhältnis: 1000 verschiedene Namen unter 1 s im Debug-Build.
    func testCategoryForThousandNamesStaysUnderOneSecond() throws {
        let names = try thousandNames()
        let start = Date()
        var checksum = 0
        for name in names { checksum += AssignmentService.category(for: name).count }
        let seconds = Date().timeIntervalSince(start)

        XCTAssertGreaterThan(checksum, 0)
        XCTAssertLessThan(seconds, 1.0,
                          String(format: "category(for:) brauchte %.3f s für 1000 Namen (%.3f ms je Name)", seconds, seconds))
    }
}
