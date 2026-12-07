import XCTest
@testable import Restock

/// Issue #289 (Epic #279, A2): der Zufallswert der Apple-Anmeldung. Apple bekommt `hashed`, der Dienst `raw`.
final class NonceTests: XCTestCase {
    // MARK: T1 – 32 Zufallsbytes als base64url ohne Auffüllung

    func testT1_RawIsBase64URLWithoutPaddingAndDiffersEachTime() throws {
        let allowed = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")
        let first = try Nonce(), second = try Nonce()
        for nonce in [first, second] {
            XCTAssertEqual(nonce.raw.count, 43)
            XCTAssertTrue(nonce.raw.allSatisfy { allowed.contains($0) }, nonce.raw)
            for forbidden in ["=", "+", "/"] { XCTAssertFalse(nonce.raw.contains(forbidden), forbidden) }
        }
        XCTAssertNotEqual(first.raw, second.raw)
    }

    // MARK: T2 – SHA-256 als Kleinbuchstaben-Hex

    func testT2_HashedIsLowercaseSHA256Hex() {
        let hashed = Nonce(raw: "abc").hashed
        XCTAssertEqual(hashed, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        XCTAssertEqual(hashed.count, 64)
    }
}
