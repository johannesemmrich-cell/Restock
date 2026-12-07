import Foundation
@testable import Restock

/// Issue #327: Die Stichwort-Suche, wie sie vor dem Index war (jedes Stichwort einzeln mit
/// `String.contains`), als unabhängige Kopie im Testziel. Die Gleichheitstests vergleichen die
/// App gegen diese Fassung, nicht gegen den Rückfallweg der App.
/// Spec: `docs/specs/services/assignment-service-keyword-index.md`.
///
/// Die Stichwortlisten liest die Referenz aus `AssignmentService` (sie bleiben unverändert); die
/// kleinen `detect…Category`-Listen sind dort privat und stehen hier deshalb als Kopie.
enum KeywordReference {

    struct Flags: Equatable {
        var hardware = false
        var variety = false
        var drugstore = false
    }

    /// Alles, was ein Aufrufer von der Suche sehen kann.
    struct Outcome: Equatable, CustomStringConvertible {
        var foodKeyword: String?
        var foodCategory: String?
        var nonFoodKeyword: String?
        var nonFoodCategory: String?
        var nonFoodStoreGroup: String?
        var category = ""
        /// Ladentyp, wie `assignDetailed` ihn bildet ("hardware", "variety", "drugstore", "grocery").
        var storeGroup = ""

        var description: String {
            "food=\(foodKeyword ?? "–")/\(foodCategory ?? "–") nonFood=\(nonFoodKeyword ?? "–")/"
                + "\(nonFoodCategory ?? "–")/\(nonFoodStoreGroup ?? "–") category=\(category) group=\(storeGroup)"
        }
    }

    // MARK: - Alte Suche

    static func foodMatch(_ nameLower: String) -> (keyword: String, category: String)? {
        var best: (keyword: String, category: String)?
        for entry in AssignmentService.categoryMap {
            for keyword in entry.keywords where nameLower.contains(keyword) {
                if best == nil || keyword.count > best!.keyword.count {
                    best = (keyword, entry.category)
                }
            }
        }
        return best
    }

    static func nonFoodMatch(_ nameLower: String) -> (keyword: String, category: String, storeGroup: String?)? {
        var best: (keyword: String, category: String, storeGroup: String?)?
        for entry in AssignmentService.nonFoodCategoryMap {
            for keyword in entry.keywords where nameLower.contains(keyword) {
                if best == nil || keyword.count > best!.keyword.count {
                    best = (keyword, entry.category, entry.storeGroup)
                }
            }
        }
        return best
    }

    static func flags(_ nameLower: String) -> Flags {
        Flags(
            hardware: AssignmentService.hardwareStoreKeywords.contains(where: { nameLower.contains($0) }),
            variety: AssignmentService.varietyStoreKeywords.contains(where: { nameLower.contains($0) }),
            drugstore: AssignmentService.drugstoreKeywords.contains(where: { nameLower.contains($0) }))
    }

    static func outcome(for itemName: String) -> Outcome {
        let nameLower = itemName.lowercased()
        let food = foodMatch(nameLower)
        let nonFood = nonFoodMatch(nameLower)
        let flags = flags(nameLower)
        let compound = AssignmentService.nonFoodCompoundEndings.contains(where: { nameLower.hasSuffix($0) })
        var result = Outcome(
            foodKeyword: food?.keyword, foodCategory: food?.category,
            nonFoodKeyword: nonFood?.keyword, nonFoodCategory: nonFood?.category,
            nonFoodStoreGroup: nonFood?.storeGroup)
        result.category = category(nameLower, food: food, nonFood: nonFood, flags: flags, compound: compound)
        result.storeGroup = storeGroup(food: food, nonFood: nonFood, flags: flags, compound: compound)
        return result
    }

    // MARK: - Stufen von `category(for:)`

    private static func category(
        _ nameLower: String, food: (keyword: String, category: String)?,
        nonFood: (keyword: String, category: String, storeGroup: String?)?, flags: Flags, compound: Bool
    ) -> String {
        if let nonFood {
            if let food, food.keyword.count > nonFood.keyword.count { return food.category }
            return nonFood.category
        }
        if flags.hardware { return detectHardwareCategory(nameLower) }
        if flags.variety || compound { return detectVarietyCategory(nameLower) }
        if flags.drugstore { return detectDrugstoreCategory(nameLower) }
        if let food { return food.category }
        if let byEnding = AssignmentService.nonFoodCategoryByEnding(forLowercased: nameLower) { return byEnding }
        return "Lebensmittel"
    }

    /// Ladentyp wie in `assignDetailed` (Warenkunde vor den drei Mengen).
    private static func storeGroup(
        food: (keyword: String, category: String)?,
        nonFood: (keyword: String, category: String, storeGroup: String?)?, flags: Flags, compound: Bool
    ) -> String {
        var mapped: String?
        if let nonFood, !(food.map { $0.keyword.count > nonFood.keyword.count } ?? false) {
            mapped = nonFood.storeGroup ?? "grocery"
        }
        let isHardware = mapped == "hardware" || (mapped == nil && flags.hardware)
        let isVariety = mapped == "variety" || (mapped == nil && (flags.variety || compound))
        let isDrugstore = mapped == "drugstore" || (mapped == nil && flags.drugstore)
        return isHardware ? "hardware" : isVariety ? "variety" : isDrugstore ? "drugstore" : "grocery"
    }

    // MARK: - Kopie der privaten `detect…Category`-Listen (Stand vor #327)

    private static func any(_ words: [String], in nameLower: String) -> Bool {
        words.contains(where: { nameLower.contains($0) })
    }

    private static func detectHardwareCategory(_ n: String) -> String {
        if any(["bohrmaschine", "schrauber", "akkuschrauber", "säge", "schleifer",
                "hammer", "zange", "schraubenzieher", "cutter", "feile"], in: n) { return "Werkzeug" }
        if any(["schaufel", "spaten", "harke", "rechen", "hacke", "rasenmäher",
                "heckenschere", "gartenschlauch", "bewässer", "gartenpumpe",
                "komposttonne", "regentonne"], in: n) { return "Garten" }
        if any(["farbe", "lack", "lasur", "tapete", "malerrolle", "pinsel",
                "malerband", "spachtel", "grundierung", "klarlack"], in: n) { return "Farbe & Lack" }
        if any(["rohr", "siphon", "abfluss", "dichtung", "fitting",
                "ventil", "armatur", "lichtschalter", "kabelkanal"], in: n) { return "Sanitär" }
        if any(["schrauben", "schraube", "dübel", "nagel", "bolzen",
                "fliese", "zement", "gips", "mörtel", "laminat",
                "parkett", "dämmung", "isolierung", "silikon"], in: n) { return "Baumaterial" }
        return "Werkzeug"
    }

    private static func detectVarietyCategory(_ n: String) -> String {
        if any(["ventilator", "lüfter", "heizlüfter", "lampe", "glühbirne", "led", "steckdose",
                "verlängerungskabel", "batterien", "batterie", "akku", "ladekabel", "ladegerät",
                "kopfhörer", "lautsprecher", "fan", "heater", "lamp", "bulb", "batteries"], in: n) { return "Elektronik" }
        if any(["kerze", "teelicht", "lichterkette", "deko", "dekoration", "girlande",
                "weihnacht", "advent", "halloween", "ballon", "candle", "decoration"], in: n) { return "Dekoration" }
        if any(["schraubenzieher", "hammer", "zange", "bohrer", "schrauben", "dübel",
                "kleber", "screwdriver", "drill"], in: n) { return "Werkzeug" }
        if any(["notizbuch", "ordner", "kugelschreiber", "stift", "bleistift", "klebeband",
                "schere", "notebook", "pen", "pencil", "scissors", "tape"], in: n) { return "Schreibwaren" }
        if any(["spielzeug", "puzzle", "brettspiel", "spielkarten", "toy", "board game"], in: n) { return "Spielzeug" }
        if any(["tischdecke", "kissen", "kissenbezug", "bettwäsche", "handtuch", "geschirrtuch"], in: n) { return "Textilien" }
        if any(["topf", "pfanne", "kochtopf", "schüssel", "schneidebrett", "pot", "pan", "bowl"], in: n) {
            return "Küchenausstattung"
        }
        return "Haushaltswaren"
    }

    private static func detectDrugstoreCategory(_ n: String) -> String {
        if any(["shampoo", "conditioner", "duschgel", "seife", "deo", "haarspray", "shower", "soap", "hair"], in: n) {
            return "Körperpflege"
        }
        if any(["waschmittel", "spülmittel", "reiniger", "detergent", "cleaning", "handschuh", "gloves"], in: n) {
            return "Reinigung"
        }
        if any(["pflaster", "paracetamol", "ibuprofen", "vitamin", "medikament", "medicine", "plaster"], in: n) {
            return "Medikamente"
        }
        if any(["windeln", "babynahrung", "baby", "diapers"], in: n) { return "Babybedarf" }
        return "Körperpflege"
    }

    // MARK: - Stichwörter

    /// Alle Stichwörter der fünf Listen, in Listenreihenfolge (mit Dopplungen).
    static var allKeywords: [String] {
        AssignmentService.categoryMap.flatMap(\.keywords)
            + AssignmentService.nonFoodCategoryMap.flatMap(\.keywords)
            + AssignmentService.hardwareStoreKeywords.sorted()
            + AssignmentService.varietyStoreKeywords.sorted()
            + AssignmentService.drugstoreKeywords.sorted()
    }

    static var distinctKeywords: [String] {
        var seen = Set<String>()
        return allKeywords.filter { seen.insert($0).inserted }
    }

    // MARK: - Namensbestand

    /// Fester Zufall (Lehmer), damit der Bestand in jedem Lauf derselbe ist.
    struct Dice {
        private var state: UInt64
        init(seed: UInt64) { state = seed }
        mutating func next(_ bound: Int) -> Int {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Int((state >> 33) % UInt64(bound))
        }
    }

    static var repoRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    }

    /// Namen aus dem Preiskatalog (`groups[].entries[].names`).
    static func catalogNames() throws -> [String] {
        struct Catalog: Decodable {
            struct Group: Decodable { let entries: [Entry] }
            struct Entry: Decodable { let names: [String] }
            let groups: [Group]
        }
        let url = repoRoot.appendingPathComponent("data/price-catalog/catalog.json")
        let catalog = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: url))
        return catalog.groups.flatMap { $0.entries.flatMap(\.names) }
    }

    /// Stichwort-Paare mit Füllseln, Vorsilben und Mengen.
    static func keywordPairs(count: Int, seed: UInt64 = 327) -> [String] {
        let keywords = distinctKeywords
        let joints = [" ", "", "-", " und ", " 500 g ", "/", " bio ", ", ", " (", "s"]
        let prefixes = ["", "Bio-", "2x ", "frische ", "XXL ", "mini", "", ""]
        let suffixes = ["", " 1 kg", "chen", "n", " 6er", " (Dose)", "", ""]
        var dice = Dice(seed: seed)
        return (0..<count).map { _ in
            prefixes[dice.next(prefixes.count)] + keywords[dice.next(keywords.count)]
                + joints[dice.next(joints.count)] + keywords[dice.next(keywords.count)]
                + suffixes[dice.next(suffixes.count)]
        }
    }

    /// Zeichen, an denen eine Suche auf Bytes anders treffen könnte als die Zeichen-Suche.
    static let specialScalars: [String] = [
        "\u{0308}", "\u{0301}", "\u{00AD}", "\u{200B}", "\u{200C}", "\u{200D}", "\u{FE0F}", "\u{FEFF}",
        "\u{2060}", "\u{034F}", "\u{3164}", "\u{0340}", "\u{0341}", "\u{0344}", "\u{212A}", "\u{212B}",
        "\u{2126}", "🍎", "👩‍🍳", "🇩🇪", "İ", "ß", "ẞ", "ﬁ", "ſ", "ı", "ǅ", "ｍｉｌｃｈ", "Ｋ", "\u{1100}",
        "\u{0903}", "\u{20DD}",
    ]

    /// Stichwörter mit einem eingestreuten Sonderzeichen: davor, danach, mittendrin, dazwischen.
    static func specialNames(count: Int, seed: UInt64 = 2027) -> [String] {
        let keywords = distinctKeywords
        var dice = Dice(seed: seed)
        return (0..<count).map { _ in
            let keyword = keywords[dice.next(keywords.count)]
            let special = specialScalars[dice.next(specialScalars.count)]
            let characters = Array(keyword)
            switch dice.next(5) {
            case 0: return special + keyword
            case 1: return keyword + special
            case 2:
                let cut = dice.next(characters.count + 1)
                return String(characters[..<cut]) + special + String(characters[cut...])
            case 3: return keyword + special + keywords[dice.next(keywords.count)]
            default: return keyword + " " + special + " " + keywords[dice.next(keywords.count)]
            }
        }
    }

    /// Zeichenketten aus den Quelltexten der bestehenden Kategorie-Tests (jede ist ein möglicher Name).
    static func namesFromExistingTests() throws -> [String] {
        let files = ["AssignmentServiceTests", "NonFoodCategoryTests", "PriceCatalogTests",
                     "PriceCatalogExpansionTests", "StoreCategoriesTests", "StoreStationsTests",
                     "ClaudeTranscriptTests"]
        let literal = try NSRegularExpression(pattern: "\"((?:[^\"\\\\\\n]|\\\\.)*)\"")
        var seen = Set<String>()
        var names: [String] = []
        for file in files {
            let url = repoRoot.appendingPathComponent("RestockTests/\(file).swift")
            let source = try String(contentsOf: url, encoding: .utf8)
            let range = NSRange(source.startIndex..., in: source)
            for match in literal.matches(in: source, range: range) {
                guard let inner = Range(match.range(at: 1), in: source) else { continue }
                let text = String(source[inner])
                if text.isEmpty || text.contains("\\") || text.count > 80 { continue }
                if seen.insert(text).inserted { names.append(text) }
            }
        }
        return names
    }
}
