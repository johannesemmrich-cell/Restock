// Testmuster aus henemm/loose-ends (Stand df675ef, LooseEndsTests/KeychainSessionStoreTests.swift), auf XCTest
// umgestellt; Service-Kennung Restock, dazu der Rundlauf gegen den echten Schlüsselbund (T10, Issue #288).
import Security
import XCTest
@testable import Restock

/// Issue #288 (Epic #279, A1): Die Sitzung des Claude-Dienstes liegt im Schlüsselbund, nie in `UserDefaults`.
/// Die Logik wird gegen einen Ersatz-Schlüsselbund geprüft, der Rundlauf zusätzlich gegen den echten.
final class KeychainSessionStoreTests: XCTestCase {
    /// Hält jeden Aufruf fest; der Speicher verhält sich wie ein Schlüsselbund mit höchstens einem Eintrag,
    /// außer ein Status ist für die Operation fest eingespielt.
    final class FakeKeychain: KeychainOperations, @unchecked Sendable {
        enum Op: Equatable { case add, copy, update, delete }
        private let lock = NSLock()
        private var stored: Data?
        private var forced: [Op: OSStatus]
        private var log: [(Op, [String: Any], [String: Any]?)] = []

        init(stored: Data? = nil, forced: [Op: OSStatus] = [:]) {
            self.stored = stored
            self.forced = forced
        }

        var ops: [Op] { lock.withLock { log.map(\.0) } }
        var queries: [[String: Any]] { lock.withLock { log.map(\.1) } }
        var updateAttributes: [[String: Any]] { lock.withLock { log.compactMap(\.2) } }
        var storedData: Data? { lock.withLock { stored } }

        private func record(_ op: Op, _ query: [String: Any], _ attributes: [String: Any]? = nil) -> OSStatus? {
            lock.withLock {
                log.append((op, query, attributes))
                return forced[op]
            }
        }

        func add(_ attributes: [String: Any]) -> OSStatus {
            if let status = record(.add, attributes) { return status }
            return lock.withLock {
                if stored != nil { return errSecDuplicateItem }
                stored = attributes[kSecValueData as String] as? Data
                return errSecSuccess
            }
        }

        func copyMatching(_ query: [String: Any]) -> (OSStatus, Data?) {
            if let status = record(.copy, query) { return (status, lock.withLock { stored }) }
            return lock.withLock { stored == nil ? (errSecItemNotFound, nil) : (errSecSuccess, stored) }
        }

        func update(_ query: [String: Any], _ attributes: [String: Any]) -> OSStatus {
            if let status = record(.update, query, attributes) { return status }
            return lock.withLock {
                guard stored != nil else { return errSecItemNotFound }
                stored = attributes[kSecValueData as String] as? Data
                return errSecSuccess
            }
        }

        func delete(_ query: [String: Any]) -> OSStatus {
            if let status = record(.delete, query) { return status }
            return lock.withLock {
                guard stored != nil else { return errSecItemNotFound }
                stored = nil
                return errSecSuccess
            }
        }
    }

    static let token = "SECRET-TOKEN"
    static let service = "com.johannesemmrich.Restock.claude.session"

    private func assertBase(_ query: [String: Any], _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(query[kSecClass as String] as? String, kSecClassGenericPassword as String, label, file: file, line: line)
        XCTAssertEqual(query[kSecAttrService as String] as? String, Self.service, label, file: file, line: line)
        XCTAssertEqual(query[kSecAttrAccount as String] as? String, "session", label, file: file, line: line)
        XCTAssertEqual(query[kSecUseDataProtectionKeychain as String] as? Bool, true, label, file: file, line: line)
        XCTAssertNil(query[kSecAttrSynchronizable as String], label, file: file, line: line)
    }

    // MARK: T7 – Speichern, Lesen, Überschreiben, Löschen

    func testT7_SaveLoadOverwriteClear() throws {
        let fake = FakeKeychain()
        let store = KeychainSessionStore(operations: fake)
        try store.save(Self.token)
        XCTAssertEqual(try store.load(), Self.token)

        try store.save("T2")
        XCTAssertEqual(try store.load(), "T2")
        XCTAssertEqual(fake.ops, [.add, .copy, .add, .update, .copy], "Überschreiben = add → Duplikat → update, nie delete")
        XCTAssertEqual(fake.updateAttributes.count, 1)
        XCTAssertEqual(Array(fake.updateAttributes[0].keys), [kSecValueData as String], "update ändert nur den Wert")

        try store.clear()
        XCTAssertNil(try store.load())
        XCTAssertNoThrow(try store.clear(), "clear ohne Eintrag ist kein Fehler")
        for (op, query) in zip(fake.ops, fake.queries) { assertBase(query, "\(op)") }
    }

    func testT7_AddQueryIsThisDeviceOnly() throws {
        let fake = FakeKeychain()
        try KeychainSessionStore(operations: fake).save(Self.token)
        let add = try XCTUnwrap(fake.queries.first)
        XCTAssertEqual(add[kSecAttrAccessible as String] as? String, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
        XCTAssertEqual(add[kSecValueData as String] as? Data, Data(Self.token.utf8))
    }

    func testT7_UpdateWithoutHitIsErrorWithoutRetry() {
        let fake = FakeKeychain(forced: [.add: errSecDuplicateItem, .update: errSecItemNotFound])
        XCTAssertThrowsError(try KeychainSessionStore(operations: fake).save("T2")) {
            XCTAssertEqual($0 as? SessionStoreError, .keychain(errSecItemNotFound))
        }
        XCTAssertEqual(fake.ops, [.add, .update])
    }

    func testT7_NeverInUserDefaults() throws {
        try KeychainSessionStore(operations: FakeKeychain()).save(Self.token)
        let everything = UserDefaults.standard.dictionaryRepresentation().values.map { String(describing: $0) }
        XCTAssertFalse(everything.contains { $0.contains(Self.token) })
    }

    // MARK: T8 – -34018 ist nie „abgemeldet“

    func testT8_MissingEntitlementIsKeychainErrorNotNil() {
        let missing = errSecMissingEntitlement
        XCTAssertEqual(missing, -34018)
        XCTAssertThrowsError(try KeychainSessionStore(operations: FakeKeychain(forced: [.copy: missing])).load()) {
            XCTAssertEqual($0 as? SessionStoreError, .keychain(-34018))
        }
        XCTAssertThrowsError(try KeychainSessionStore(operations: FakeKeychain(forced: [.add: missing])).save("T1")) {
            XCTAssertEqual($0 as? SessionStoreError, .keychain(-34018))
        }
        XCTAssertThrowsError(try KeychainSessionStore(operations: FakeKeychain(forced: [.delete: missing])).clear()) {
            XCTAssertEqual($0 as? SessionStoreError, .keychain(-34018))
        }
    }

    func testT8_ErrorsCarryNoToken() {
        let fake = FakeKeychain(stored: Data(Self.token.utf8), forced: [.copy: errSecInteractionNotAllowed])
        XCTAssertThrowsError(try KeychainSessionStore(operations: fake).load()) {
            XCTAssertFalse(String(describing: $0).contains(Self.token))
        }
    }

    // MARK: T9 – kaputte Daten

    func testT9_EmptyOrNonUTF8IsCorruptData() {
        for data in [Data(), Data([0xFF, 0xFE])] {
            let fake = FakeKeychain(forced: [.copy: errSecSuccess])
            let store = KeychainSessionStore(operations: FakeKeychain(stored: data))
            XCTAssertThrowsError(try store.load(), "\(data as NSData)") {
                XCTAssertEqual($0 as? SessionStoreError, .corruptData)
            }
            XCTAssertThrowsError(try KeychainSessionStore(operations: fake).load()) {
                XCTAssertEqual($0 as? SessionStoreError, .corruptData, "Erfolg ohne Daten")
            }
        }
    }

    // MARK: T10 – Rundlauf gegen den echten Schlüsselbund

    func testT10_RoundTripAgainstRealKeychain() throws {
        let store = KeychainSessionStore(service: "com.johannesemmrich.Restock.claude.session.test-\(UUID().uuidString)")
        defer { try? store.clear() }
        do {
            try store.save("REAL-1")
        } catch SessionStoreError.keychain(let status) where status == errSecMissingEntitlement {
            throw XCTSkip("Echter Schlüsselbund liefert -34018 (Testhost ohne Team-Signatur); Rundlauf lokal nachweisen.")
        }
        XCTAssertEqual(try store.load(), "REAL-1")
        try store.save("REAL-2")
        XCTAssertEqual(try store.load(), "REAL-2")
        try store.clear()
        XCTAssertNil(try store.load())
        XCTAssertNoThrow(try store.clear())
    }

    // MARK: InMemorySessionStore

    func testInMemoryStoreFailsOnceWhenInjected() throws {
        let store = InMemorySessionStore(token: "A")
        store.failNext(load: true)
        XCTAssertThrowsError(try store.load()) { XCTAssertEqual($0 as? SessionStoreError, .injected) }
        XCTAssertEqual(try store.load(), "A")
        try store.save("B")
        XCTAssertEqual(store.token, "B")
        try store.clear()
        XCTAssertNil(try store.load())
    }
}
