// Issue #353 (Epic #279): offene Abmeldungen beim Dienst, bis er sie beantwortet hat (Spec `claude-abmelden-nachholen.md`).
import Foundation
import OSLog

/// Ein Logout, den der Dienst noch nicht beantwortet hat. Die Installationskennung steht nie hier, sie wird beim Nachholen
/// neu gelesen; `withDevice` sagt nur, ob der Request sie tragen soll.
struct PendingLogout: Codable, Equatable, Sendable {
    let token: String
    var withDevice: Bool
    let at: Date
}

/// Die Liste offener Abmeldungen als JSON in einem `SessionStoring` (in der App ein eigener Schlüsselbund-Eintrag).
/// Höchstens `limit` Einträge, der älteste fällt zuerst; Einträge älter als `maxAge` werden beim Lesen verworfen.
/// Eine leere Liste löscht den Eintrag im Speicher.
struct PendingLogouts {
    static let limit = 10
    /// `SESSION_IDLE_DAYS` des Dienstes: danach ist die Sitzung ohnehin abgelaufen.
    static let maxAge: TimeInterval = 90 * 24 * 60 * 60

    private static let logger = Logger(subsystem: "com.johannesemmrich.Restock", category: "account")

    private let store: any SessionStoring
    private let now: () -> Date

    init(store: any SessionStoring, now: @escaping () -> Date = Date.init) {
        self.store = store
        self.now = now
    }

    /// Die offenen Einträge, älteste zuerst, ohne abgelaufene.
    func entries() throws -> [PendingLogout] {
        guard let text = try store.load() else { return [] }
        guard let list = try? JSONDecoder().decode([PendingLogout].self, from: Data(text.utf8)) else {
            throw SessionStoreError.corruptData
        }
        let oldest = now().addingTimeInterval(-Self.maxAge)
        return list.filter { $0.at >= oldest }
    }

    /// Ein nicht lesbarer Inhalt (kein JSON der Liste) wird verworfen, sonst sperrte er das Nachholen für immer.
    func append(token: String) throws {
        var list: [PendingLogout]
        do {
            list = try entries()
        } catch SessionStoreError.corruptData {
            Self.logger.error("pending logouts corrupt, starting over")
            list = []
        }
        try write((list + [PendingLogout(token: token, withDevice: true, at: now())]).suffix(Self.limit))
    }

    func remove(token: String) throws {
        try write(entries().filter { $0.token != token })
    }

    /// Nach einer Neuanmeldung: kein offener Logout trägt mehr `X-Device` (die neue Gerätezeile bleibt).
    func dropDevice() throws {
        let list = try entries()
        guard list.contains(where: \.withDevice) else { return }
        try write(list.map { var entry = $0; entry.withDevice = false; return entry })
    }

    private func write(_ list: some Collection<PendingLogout>) throws {
        guard !list.isEmpty else { return try store.clear() }
        let data = try JSONEncoder().encode(Array(list))
        try store.save(String(decoding: data, as: UTF8.self))
    }
}
