// Aus henemm/loose-ends (Stand df675ef, LooseEnds/Claude/Nonce.swift), angepasst für Restock (Issue #289): Kommentare übersetzt, die ungenutzte statische Funktion hash(_:) entfällt, Verhalten sonst unverändert.
import CryptoKit
import Foundation
import Security

enum NonceError: Error, Equatable {
    case randomUnavailable(Int32)
}

/// Der Zufallswert einer Apple-Anmeldung: Apple bekommt `hashed`, der Dienst `raw` und vergleicht SHA-256 der
/// UTF-8-Bytes als Kleinbuchstaben-Hex mit dem Anspruch im Identitäts-Token.
struct Nonce: Sendable, Equatable {
    let raw: String

    /// 32 Zufallsbytes, base64url ohne Auffüllung (43 Zeichen). Eine ausfallende Zufallsquelle wirft, nie ein schwächerer Wert.
    init() throws {
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else { throw NonceError.randomUnavailable(status) }
        raw = Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    init(raw: String) {
        self.raw = raw
    }

    var hashed: String { SHA256.hash(data: Data(raw.utf8)).map { String(format: "%02x", $0) }.joined() }
}
