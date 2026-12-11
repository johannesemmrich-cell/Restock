import SwiftData
import XCTest
@testable import Restock

/// Issue #311 (Epic #279), #311-T15 / AC-11: Pflicht-Durchlauf gegen `server/scripts/dev-up.sh` über
/// `scripts/run-claude-limits-live.sh`. Echter Kontozustand (Debug-Weg), echter Sender, echtes HTTP, echter Dienst. Was danach in
/// der Datenbank liegt und was Claude über `/mcp` liest, prüft das Skript. Überspringt sich ohne
/// `TEST_RUNNER_RESTOCK_CLAUDE_LIMITS_STATE`, also auch in der CI.
@MainActor final class TranscriptLimitsLiveTests: XCTestCase {
    func test311T15_TheLocalServiceAcceptsTheTranscript() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["RESTOCK_CLAUDE_LIMITS_STATE"], !path.isEmpty,
              let flow = environment["RESTOCK_CLAUDE_LIMITS_CASE"], !flow.isEmpty else {
            throw XCTSkip("Lauf gegen dev-up.sh nur mit RESTOCK_CLAUDE_LIMITS_STATE und RESTOCK_CLAUDE_LIMITS_CASE.")
        }
        var values: [String: String] = [:]
        for line in try String(contentsOfFile: path, encoding: .utf8).components(separatedBy: .newlines) {
            guard let cut = line.firstIndex(of: "=") else { continue }
            values[String(line[..<cut])] = String(line[line.index(after: cut)...])
        }
        let url = try XCTUnwrap(values["SERVICE_URL"], "SERVICE_URL fehlt")
        let token = try XCTUnwrap(values["SESSION_TOKEN"], "SESSION_TOKEN fehlt")
        let arguments = ["-claudeDebugServiceForUITests", url, "-claudeDebugSessionForUITests", token]
        let account = try XCTUnwrap(ClaudeService.account(info: [:], arguments: arguments, transport: URLSessionTransport()))
        XCTAssertEqual(account.status, .signedIn)

        let container = try TranscriptFixtures.container()
        switch flow {
        case "kopien": try seedCopies(container.mainContext)
        case "gross": try seedMany(container.mainContext)
        default: XCTFail("RESTOCK_CLAUDE_LIMITS_CASE muss kopien oder gross sein")
        }
        let sender = TranscriptSender(account: account, container: container, now: { Date() }, calendar: .current,
                                      addedByClaude: { [] })
        let ending = await sender.send()
        print("311-T15 \(flow): \(ending)")
        XCTAssertEqual(ending, .done, flow)
    }

    /// Zwei lokale Kopien eines geteilten Ladens mit denselben drei Artikelkennungen, dazu ein Artikel mit `.distantPast`:
    /// vier verschiedene Artikel.
    private func seedCopies(_ context: ModelContext) throws {
        let ids = (0..<3).map { _ in UUID() }
        for index in 0..<2 {
            let store = Store(name: "Edeka \(index + 1)", emoji: "🛒", colorHex: "#000000")
            store.sortIndex = index
            context.insert(store)
            for (number, id) in ids.enumerated() {
                let item = ShoppingItem(name: "Artikel \(number)", store: store)
                context.insert(item)
                item.id = id
                item.store = store
            }
        }
        let old = ShoppingItem(name: "Ohne Stand")
        context.insert(old)
        old.lastModified = .distantPast
        try context.save()
    }

    /// 3000 offene Artikel in einem Laden.
    private func seedMany(_ context: ModelContext) throws {
        let store = Store(name: "Grossmarkt", emoji: "🛒", colorHex: "#000000")
        context.insert(store)
        for number in 0..<3000 {
            let item = ShoppingItem(name: "Artikel \(number)", store: store)
            context.insert(item)
            item.store = store
        }
        try context.save()
    }
}
