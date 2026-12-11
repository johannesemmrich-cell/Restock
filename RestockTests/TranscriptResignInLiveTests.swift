import SwiftData
import XCTest
@testable import Restock

/// Reicht jeden Request an den echten Transport weiter. Nur `POST /auth/apple` beantwortet die Hülle selbst mit der zweiten,
/// vom Lauf-Skript angelegten Sitzung: Apple meldet im Simulator nicht an, und der Testmodus antwortet dort mit 503.
private actor ResignInTransport: HTTPTransport {
    private let real = URLSessionTransport()
    private let second: String
    /// Die Körper aller `POST /app/transcript`, in der Reihenfolge des Sendens.
    private(set) var transcripts: [Data] = []

    init(second: String) { self.second = second }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let url = try XCTUnwrap(request.url)
        if url.path() == "/auth/apple" {
            let response = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
            return (Data(#"{"sessionToken":"\#(second)"}"#.utf8), response)
        }
        if url.path() == "/app/transcript", let body = request.httpBody { transcripts.append(body) }
        return try await real.send(request)
    }
}

/// Issue #342 (Epic #279), F342-T6 / AC-6: Pflicht-Durchlauf gegen `server/scripts/dev-up.sh` über
/// `scripts/run-claude-resignin-live.sh`. Echter Kontozustand (Debug-Weg), echter Sender, echtes HTTP; ersetzt ist nur der
/// Apple-Schritt. Überspringt sich ohne `TEST_RUNNER_RESTOCK_CLAUDE_RESIGNIN_STATE`, also auch in der CI.
@MainActor final class TranscriptResignInLiveTests: XCTestCase {
    private struct Live {
        let url: URL
        let token: String
        let second: String
        let flow: String
    }

    private func live() throws -> Live {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["RESTOCK_CLAUDE_RESIGNIN_STATE"], !path.isEmpty,
              let flow = environment["RESTOCK_CLAUDE_RESIGNIN_CASE"], !flow.isEmpty else {
            throw XCTSkip("Lauf gegen dev-up.sh nur mit RESTOCK_CLAUDE_RESIGNIN_STATE und RESTOCK_CLAUDE_RESIGNIN_CASE.")
        }
        XCTAssertTrue(["delete", "unauthorized"].contains(flow), "RESTOCK_CLAUDE_RESIGNIN_CASE muss delete oder unauthorized sein")
        var values: [String: String] = [:]
        for line in try String(contentsOfFile: path, encoding: .utf8).components(separatedBy: .newlines) {
            guard let cut = line.firstIndex(of: "=") else { continue }
            values[String(line[..<cut])] = String(line[line.index(after: cut)...])
        }
        return Live(
            url: try XCTUnwrap(URL(string: try XCTUnwrap(values["SERVICE_URL"], "SERVICE_URL fehlt"))),
            token: try XCTUnwrap(values["SESSION_TOKEN"], "SESSION_TOKEN fehlt"),
            second: try XCTUnwrap(values["SECOND_SESSION_TOKEN"], "SECOND_SESSION_TOKEN fehlt"),
            flow: flow
        )
    }

    /// Der Inhalt einer gesendeten Abschrift ohne `generatedAt`.
    private func content(_ body: Data) throws -> Data {
        var sent = try ClaudeTranscript.decode(body)
        sent.generatedAt = Date(timeIntervalSince1970: 0)
        return try ClaudeTranscript.encode(sent)
    }

    func testF342T6_NewSignInSendsTheUnchangedTranscriptToTheLocalService() async throws {
        let live = try live()
        let transport = ResignInTransport(second: live.second)
        let arguments = ["-claudeDebugServiceForUITests", live.url.absoluteString, "-claudeDebugSessionForUITests", live.token]
        let account = try XCTUnwrap(ClaudeService.account(info: [:], arguments: arguments, transport: transport))
        XCTAssertEqual(account.status, .signedIn)
        let container = try TranscriptFixtures.container()
        try TranscriptFixtures.addItem("Milch", to: container)
        try TranscriptFixtures.addItem("Brot", to: container)
        let sender = TranscriptSender(account: account, container: container, now: { Date() }, calendar: .current,
                                      addedByClaude: { [] })

        let first = await sender.send()
        XCTAssertEqual(first, .done, "erste Abschrift")

        // #347 (F347-T14): ein Artikel gilt als von Claude über das erste Konto angelegt, im echten Ledger der App-Gruppe
        // (Wegwerf-Simulator), das `ClaudeService.account` ohne Angabe einsetzt.
        let ledger = OrderLedger()
        for key in AccountOwnerFixtures.allKeys { ledger.defaults.removeObject(forKey: key) }
        ledger.defaults.set(AccountOwnerFixtures.hash(AccountOwnerFixtures.subA), forKey: AccountOwnerFixtures.ownerKey)
        AccountOwnerFixtures.fill(ledger)
        let filled = AccountOwnerFixtures.state(ledger.defaults)
        XCTAssertEqual(filled.count, 4, "Ausgangslage unvollständig")

        if live.flow == "delete" {
            await account.deleteAccount()
        } else {
            // Die Sitzung endet am Dienst; die App merkt es erst am 401 des nächsten Wegs (hier: Abholen).
            try await ServiceClient(baseURL: live.url).logout(sessionToken: live.token)
            do {
                _ = try await account.withSession { client, token in
                    try await client.claimOrder(sessionToken: token, device: UUID())
                }
                XCTFail("401 beim Abholen erwartet")
            } catch {
                XCTAssertEqual(error as? ServiceError, .unauthorized)
            }
        }
        XCTAssertEqual(account.status, .signedOut, live.flow)
        let left = AccountOwnerFixtures.state(ledger.defaults)
        print("F347-T14 \(live.flow) vor neuer Anmeldung: \(left.count) von 4 Schlüsseln, Liste \(ledger.addedItems().count)")
        XCTAssertEqual(left, live.flow == "delete" ? [:] : filled, "lokaler Auftragszustand nach \(live.flow)")

        _ = try account.beginSignIn()
        await account.completeSignIn(
            identityToken: AccountOwnerFixtures.token(AccountOwnerFixtures.subB), code: "ersatz-fuer-apple"
        )
        XCTAssertEqual(account.status, .signedIn, "neue Anmeldung")
        print("F347-T14 \(live.flow) nach neuer Anmeldung: Liste \(ledger.addedItems().count)")
        XCTAssertEqual(ledger.addedItems(), [], "das zweite Konto erbt die Liste des ersten")
        XCTAssertEqual(
            ledger.defaults.string(forKey: AccountOwnerFixtures.ownerKey), AccountOwnerFixtures.hash(AccountOwnerFixtures.subB)
        )

        let second = await sender.send()
        XCTAssertEqual(second, .done, "nach \(live.flow) und neuer Anmeldung muss die Abschrift hinausgehen")
        let bodies = await transport.transcripts
        XCTAssertEqual(bodies.count, 2, "zwei Abschriften gesendet")
        guard bodies.count == 2 else { return }
        XCTAssertEqual(try content(bodies[1]), try content(bodies[0]), "Liste unverändert")
    }
}
