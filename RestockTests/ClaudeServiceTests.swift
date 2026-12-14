import XCTest
@testable import Restock

/// Issue #288 (Epic #279, A1): Schalter `RSClaudeEnabled`/`RSServiceURL` und die Fabrik `ClaudeService.client`.
/// Ist der Schalter nicht echt an oder die Adresse unbrauchbar, entsteht kein Client und kein Netzverkehr.
final class ClaudeServiceTests: XCTestCase {
    /// Zählt jeden Sendeversuch; antwortet nie erfolgreich, damit ein unerwarteter Aufruf auffällt.
    actor CountingTransport: HTTPTransport {
        private(set) var calls = 0
        func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            calls += 1
            throw URLError(.notConnectedToInternet)
        }
    }

    private static let on: [String: Any] = ["RSClaudeEnabled": true, "RSServiceURL": "https://dienst.example"]

    private func info(_ enabled: Any?, _ url: Any?) -> [String: Any] {
        var info: [String: Any] = [:]
        if let enabled { info["RSClaudeEnabled"] = enabled }
        if let url { info["RSServiceURL"] = url }
        return info
    }

    // MARK: T11 – Schalter nicht echt an

    func testT11_SwitchNotTrulyOnGivesNoClientAndNoTraffic() async {
        let transport = CountingTransport()
        let switches: [(String, Any?)] = [
            ("fehlend", nil), ("false", false), ("String true", "true"), ("Zahl 1", 1), ("NSNumber 1", NSNumber(value: 1)),
        ]
        for (label, value) in switches {
            XCTAssertNil(ClaudeService.client(info: info(value, "https://dienst.example"), transport: transport), label)
        }
        let calls = await transport.calls
        XCTAssertEqual(calls, 0)
    }

    // MARK: T12 – Adresse und URL-Regel

    func testT12_BadServiceURLGivesNoClientAndNoTraffic() async {
        let transport = CountingTransport()
        let urls: [(String, Any?)] = [
            ("fehlend", nil), ("kein String", 42), ("leer", ""), ("ungültig", "nicht eine url"),
            ("ohne Schema", "dienst.example"), ("http fremd", "http://fremd.example"), ("leerer Host", "https://"),
            ("ftp", "ftp://dienst.example"), ("http fremd mit localhost im Pfad", "http://fremd.example/localhost"),
        ]
        for (label, value) in urls {
            XCTAssertNil(ClaudeService.client(info: info(true, value), transport: transport), label)
        }
        let calls = await transport.calls
        XCTAssertEqual(calls, 0)
    }

    func testT12_HTTPSWithHostGivesClientAndCreatingSendsNothing() async throws {
        let transport = CountingTransport()
        let client = try XCTUnwrap(ClaudeService.client(info: Self.on, transport: transport))
        XCTAssertEqual(client.baseURL, URL(string: "https://dienst.example"))
        let calls = await transport.calls
        XCTAssertEqual(calls, 0)
    }

    func testT12_LocalHTTPOnlyInDebug() async {
        let transport = CountingTransport()
        for url in ["http://localhost:8787", "http://127.0.0.1:8787"] {
            let client = ClaudeService.client(info: info(true, url), transport: transport)
            #if DEBUG
            XCTAssertEqual(client?.baseURL, URL(string: url), url)
            #else
            XCTAssertNil(client, url)
            #endif
        }
        let calls = await transport.calls
        XCTAssertEqual(calls, 0)
    }

    // MARK: T13 – Wert im Bündel
    // #344 (PO 2026-12-09): Quelle an mit Adresse, jeder Build trägt die Claude-Verbindung.
    // Das fertige Archiv belegt der Ablaufschritt „Check Claude switch in archive“ in jedem TestFlight-Lauf.

    private static let serviceURL = "https://restock.henemm.com"

    func testT13_BundleHasSwitchOnAndServiceURL() throws {
        let value = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "RSClaudeEnabled") as? NSNumber,
                                  "RSClaudeEnabled fehlt im Bündel")
        XCTAssertEqual(CFGetTypeID(value), CFBooleanGetTypeID(), "RSClaudeEnabled muss ein Bool sein")
        XCTAssertTrue(value.boolValue)
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "RSServiceURL") as? String, Self.serviceURL)
        XCTAssertNotNil(ClaudeService.client(info: Bundle.main.infoDictionary ?? [:], transport: CountingTransport()))
    }

    func testT13_PlistAndProjectYmlMirrorTheSwitch() throws {
        let plist = try String(contentsOf: Self.root.appending(path: "SmartCart/Generated-Info.plist"), encoding: .utf8)
        XCTAssertTrue(plist.range(of: #"<key>RSClaudeEnabled</key>\s*<true/>"#, options: .regularExpression) != nil)
        XCTAssertTrue(plist.range(of: #"<key>RSServiceURL</key>\s*<string>https://restock\.henemm\.com</string>"#,
                                  options: .regularExpression) != nil, "Generated-Info.plist ohne Dienstadresse")
        let yml = try String(contentsOf: Self.root.appending(path: "project.yml"), encoding: .utf8)
        XCTAssertTrue(yml.range(of: #"RSClaudeEnabled:\s*true"#, options: .regularExpression) != nil, "project.yml spiegelt den Schalter nicht")
        XCTAssertTrue(yml.range(of: #"RSServiceURL:\s*"?https://restock\.henemm\.com"?"#, options: .regularExpression) != nil,
                      "project.yml spiegelt die Adresse nicht")
    }

    // MARK: T14 – Quelltext

    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    private static let claudeFiles = ["ServiceClient.swift", "SessionStore.swift", "KeychainSessionStore.swift"]
    /// A2 (#289): Kontozustand, Nonce, Verdrahtung.
    private static let accountFiles = ["Nonce.swift", "AccountState.swift", "AccountWiring.swift"]

    private func source(_ name: String) throws -> String {
        try String(contentsOf: Self.root.appending(path: "SmartCart/Claude/\(name)"), encoding: .utf8)
    }

    func testT14_URLSessionOnlyInEphemeralURLSessionTransport() throws {
        let folder = Self.root.appending(path: "SmartCart/Claude")
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path()).filter { $0.hasSuffix(".swift") }
        // Dazu die Abschrift (A4, #291): sie nutzt kein Netz, das prüft die Schleife unten ebenfalls.
        // Dazu Sender und Auslöser der Abschrift (A5, #292).
        // Dazu Ausführung und Abholer der Aufträge (A6, #293), die fünf Arten und die Fassade „Laden ändern“ (A7, #294),
        // Gerät melden und Weckruf (A8, #295), offene Abmeldungen (#353).
        XCTAssertEqual(Set(names), Set(Self.claudeFiles + ["ClaudeTranscript.swift"] + Self.accountFiles
            + ["TranscriptSender.swift", "TranscriptTrigger.swift", "OrderExecutor.swift", "OrderPuller.swift",
               "OrderExecutor+Items.swift", "ShoppingItem+Move.swift"]
            + ["DeviceRegistration.swift", "PushWakeUp.swift"]
            + ["PendingLogout.swift"])) // offene Abmeldungen (#353)
        for name in names where name != "ServiceClient.swift" {
            XCTAssertFalse(try source(name).contains("URLSession("), name)
            XCTAssertFalse(try source(name).contains("URLSession."), name)
        }
        let client = try source("ServiceClient.swift")
        let start = try XCTUnwrap(client.range(of: "struct URLSessionTransport"))
        let block = try XCTUnwrap(client[start.lowerBound...].range(of: "\n}\n"))
        let inside = client[start.lowerBound..<block.upperBound]
        let outside = client[..<start.lowerBound] + client[block.upperBound...]
        XCTAssertTrue(inside.contains("URLSession(configuration: .ephemeral)"))
        XCTAssertFalse(outside.contains("URLSession("), "URLSession außerhalb von URLSessionTransport")
        XCTAssertFalse(outside.contains("URLSession."), "URLSession außerhalb von URLSessionTransport")
    }

    func testT14_NoFixedServiceAddressAndNoUserDefaults() throws {
        for name in Self.claudeFiles + Self.accountFiles {
            let text = try source(name)
            XCTAssertFalse(text.contains("https://"), "\(name): feste Dienstadresse")
            XCTAssertFalse(text.contains("http://"), "\(name): feste Dienstadresse")
            XCTAssertFalse(text.contains("UserDefaults"), "\(name): Sitzung nie in UserDefaults")
        }
    }

    // MARK: AC-10 – Herkunft in Zeile 1

    func testAC10_FirstLineNamesOriginAndAdaptation() throws {
        for name in Self.claudeFiles {
            let first = try XCTUnwrap(try source(name).split(separator: "\n").first.map(String.init), name)
            XCTAssertTrue(first.hasPrefix("//"), name)
            XCTAssertTrue(first.contains("henemm/loose-ends"), name)
            XCTAssertTrue(first.contains("df675ef"), name)
        }
        let client = try XCTUnwrap(try source("ServiceClient.swift").split(separator: "\n").first)
        XCTAssertTrue(client.contains("503"), "Abweichung 5xx/503 fehlt in Zeile 1")
        XCTAssertTrue(client.contains("Rückfall"), "fehlender Rückfall-Dienst fehlt in Zeile 1")
    }
}
