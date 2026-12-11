import XCTest
@testable import Restock

/// Issue #289 (Epic #279, A2), T20/AC-9: Beleg der Kette Kontozustand → HTTP → lokaler Dienst gegen
/// `server/scripts/dev-up.sh`. Kein Tor: überspringt sich ohne `TEST_RUNNER_RESTOCK_CLAUDE_LIVE_STATE` (Pfad der
/// Zustandsdatei) und `TEST_RUNNER_RESTOCK_CLAUDE_LIVE_CASE` (`logout`, `delete` oder `blocked`), also auch in der CI.
/// Je Fall ein eigener Start von `dev-up.sh`, weil jeder Start genau eine Sitzung anlegt.
/// Fall `blocked` (Issue #310, T9): nur über `scripts/run-claude-blocked-live.sh`, das das Konto vorher per Datenbank sperrt.
@MainActor final class AccountLiveServiceTests: XCTestCase {
    private struct Live {
        let url: URL
        let token: String
        let flow: String
    }

    private func live(for flows: [String]) throws -> Live {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["RESTOCK_CLAUDE_LIVE_STATE"], !path.isEmpty,
              let flow = environment["RESTOCK_CLAUDE_LIVE_CASE"], !flow.isEmpty else {
            throw XCTSkip("Lauf gegen dev-up.sh nur mit RESTOCK_CLAUDE_LIVE_STATE und RESTOCK_CLAUDE_LIVE_CASE.")
        }
        XCTAssertTrue(["logout", "delete", "blocked"].contains(flow), "RESTOCK_CLAUDE_LIVE_CASE muss logout, delete oder blocked sein")
        guard flows.contains(flow) else { throw XCTSkip("Fall \(flow) gehört einer anderen Testmethode.") }
        var values: [String: String] = [:]
        for line in try String(contentsOfFile: path, encoding: .utf8).components(separatedBy: .newlines) {
            guard let cut = line.firstIndex(of: "=") else { continue }
            values[String(line[..<cut])] = String(line[line.index(after: cut)...])
        }
        let url = try XCTUnwrap(URL(string: try XCTUnwrap(values["SERVICE_URL"], "SERVICE_URL fehlt")))
        return Live(url: url, token: try XCTUnwrap(values["SESSION_TOKEN"], "SESSION_TOKEN fehlt"), flow: flow)
    }

    /// `ServiceClient` kennt diesen Weg nicht; der Test baut den Request selbst.
    private func status(_ path: String, at base: URL, bearer: String? = nil) async throws -> Int {
        var request = URLRequest(url: base.appending(path: path), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        if let bearer { request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization") }
        return try await URLSessionTransport().send(request).1.statusCode
    }

    func testT20_AccountStateAgainstLocalService() async throws {
        let live = try live(for: ["logout", "delete"])
        // (0) Erreichbarkeit aus dem Simulator (ATS-Frage aus den offenen Grenzen der Spec).
        do {
            let health = try await status("health", at: live.url)
            XCTAssertEqual(health, 200, "health")
        } catch {
            return XCTFail("Befund: \(live.url.host() ?? "?") aus dem Simulator nicht erreichbar: \(type(of: error)) \((error as NSError).code)")
        }
        // (a) Die Testsitzung gilt.
        let before = try await status("app/ping", at: live.url, bearer: live.token)
        XCTAssertEqual(before, 204, "ping mit Testsitzung")
        // (b) Anmelden im Testmodus: der Dienst hat keine Apple-Konfiguration und antwortet 503.
        let client = ServiceClient(baseURL: live.url, transport: URLSessionTransport())
        let fresh = AccountState(client: client, store: InMemorySessionStore())
        _ = try fresh.beginSignIn()
        await fresh.completeSignIn(identityToken: "schein-token", code: "schein-code")
        XCTAssertEqual(fresh.status, .retryLater)
        // (c) Abmelden bzw. Konto löschen über die Verdrahtung des Debug-Wegs.
        let arguments = ["-claudeDebugServiceForUITests", live.url.absoluteString, "-claudeDebugSessionForUITests", live.token]
        // Eigene Suite (#347): sonst leert der Löschfall die Liste „von Claude angelegt“ in der echten App-Gruppe.
        let name = "test.347.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let account = try XCTUnwrap(ClaudeService.account(info: [:], arguments: arguments, ledger: OrderLedger(defaults: defaults)))
        XCTAssertEqual(account.status, .signedIn)
        if live.flow == "logout" { await account.signOut() } else { await account.deleteAccount() }
        XCTAssertEqual(account.status, .signedOut)
        XCTAssertNil(account.lastProblem)
        let after = try await status("app/ping", at: live.url, bearer: live.token)
        XCTAssertEqual(after, 401, "ping nach \(live.flow)")
    }

    /// Issue #310, T9/AC-9: ein gesperrtes Konto wird abgelehnt (403), die App bleibt angemeldet, „Konto löschen“ gelingt.
    func testIssue310T9_BlockedAccountStaysSignedInAndCanBeDeleted() async throws {
        let live = try live(for: ["blocked"])
        let name = "test.310.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let arguments = ["-claudeDebugServiceForUITests", live.url.absoluteString, "-claudeDebugSessionForUITests", live.token]
        let account = try XCTUnwrap(ClaudeService.account(info: [:], arguments: arguments, ledger: OrderLedger(defaults: defaults)))
        XCTAssertEqual(account.status, .signedIn)
        // Beide Anfragen der App (Aufträge abholen, Abschrift senden) über den Produktweg.
        do {
            _ = try await account.withSession { try await $0.claimOrder(sessionToken: $1, device: UUID()) }
            XCTFail("Abholen trotz Sperre angenommen")
        } catch {
            XCTAssertEqual(error as? ServiceError, .rejected(403), "Abholen")
        }
        do {
            _ = try await account.withSession { try await $0.putTranscript(Data("{}".utf8), sessionToken: $1) }
            XCTFail("Abschrift trotz Sperre angenommen")
        } catch {
            XCTAssertEqual(error as? ServiceError, .rejected(403), "Abschrift")
        }
        XCTAssertEqual(account.status, .signedIn, "Die Sperre meldet nicht ab")
        await account.deleteAccount()
        XCTAssertEqual(account.status, .signedOut)
        XCTAssertNil(account.lastProblem)
        let after = try await status("app/ping", at: live.url, bearer: live.token)
        XCTAssertEqual(after, 401, "ping nach dem Löschen")
    }
}
