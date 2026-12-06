// Aus henemm/loose-ends (Stand df675ef, LooseEnds/Claude/KeychainSessionStore.swift), angepasst für Restock (Issue #288): Service-Kennung com.johannesemmrich.Restock.claude.session, für den Rundlauf-Test im Initialisierer wählbar.
import Foundation
import Security

/// Die vier Schlüsselbund-Aufrufe, die der Speicher braucht; in den Tests ersetzt, wie `HTTPTransport`.
protocol KeychainOperations: Sendable {
    func add(_ attributes: [String: Any]) -> OSStatus
    func copyMatching(_ query: [String: Any]) -> (OSStatus, Data?)
    func update(_ query: [String: Any], _ attributes: [String: Any]) -> OSStatus
    func delete(_ query: [String: Any]) -> OSStatus
}

/// Der echte Schlüsselbund: nur die `SecItem*`-Aufrufe, keine Logik.
struct SystemKeychain: KeychainOperations {
    func add(_ attributes: [String: Any]) -> OSStatus { SecItemAdd(attributes as CFDictionary, nil) }

    func copyMatching(_ query: [String: Any]) -> (OSStatus, Data?) {
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        return (status, result as? Data)
    }

    func update(_ query: [String: Any], _ attributes: [String: Any]) -> OSStatus {
        SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
    }

    func delete(_ query: [String: Any]) -> OSStatus { SecItemDelete(query as CFDictionary) }
}

/// Die Abfragen des Sitzungseintrags: ein generisches Passwort nur auf diesem Gerät, nie synchronisiert.
enum KeychainQuery {
    static let service = "com.johannesemmrich.Restock.claude.session"
    static let account = "session"

    static func base(_ service: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecUseDataProtectionKeychain as String: true,
        ]
    }

    static func add(_ token: String, _ service: String) -> [String: Any] {
        base(service).merging([
            kSecValueData as String: Data(token.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]) { _, new in new }
    }

    static func read(_ service: String) -> [String: Any] {
        base(service).merging([kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]) { _, new in new }
    }

    /// Das einzige Attribut, das ein Update ändert.
    static func value(_ token: String) -> [String: Any] { [kSecValueData as String: Data(token.utf8)] }

    /// Jeder Status außer Erfolg ist ein Fehler, auch -34018 (fehlende Berechtigung): nie „abgemeldet“.
    static func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else { throw SessionStoreError.keychain(status) }
    }

    /// Leere Daten oder Daten ohne UTF-8 sind kein Token.
    static func decode(_ data: Data?) throws -> String {
        guard let data, !data.isEmpty, let token = String(data: data, encoding: .utf8) else {
            throw SessionStoreError.corruptData
        }
        return token
    }
}

/// Das Sitzungs-Token im Schlüsselbund, nie in den Benutzereinstellungen. In A1 ruft die App ihn nirgends auf.
struct KeychainSessionStore: SessionStoring {
    let operations: any KeychainOperations
    let service: String

    init(operations: any KeychainOperations = SystemKeychain(), service: String = KeychainQuery.service) {
        self.operations = operations
        self.service = service
    }

    /// Ein Duplikat wird nur im Wert aktualisiert, nie vorher gelöscht; ein Update ohne Treffer ist ein Fehler.
    func save(_ token: String) throws {
        let status = operations.add(KeychainQuery.add(token, service))
        guard status == errSecDuplicateItem else { return try KeychainQuery.check(status) }
        try KeychainQuery.check(operations.update(KeychainQuery.base(service), KeychainQuery.value(token)))
    }

    func load() throws -> String? {
        let (status, data) = operations.copyMatching(KeychainQuery.read(service))
        if status == errSecItemNotFound { return nil }
        try KeychainQuery.check(status)
        return try KeychainQuery.decode(data)
    }

    func clear() throws {
        let status = operations.delete(KeychainQuery.base(service))
        if status == errSecItemNotFound { return }
        try KeychainQuery.check(status)
    }
}
