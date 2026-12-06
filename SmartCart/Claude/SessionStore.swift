// Aus henemm/loose-ends (Stand df675ef, LooseEnds/Claude/SessionStore.swift), angepasst für Restock (Issue #288): nur Kommentare übersetzt, Logik unverändert.
import Foundation
import Synchronization

/// Wo das Sitzungs-Token des Claude-Dienstes liegt. `load` liefert `nil`, wenn nichts gespeichert ist;
/// `clear` ohne gespeichertes Token ist kein Fehler. Der Schlüsselbund-Speicher ist `KeychainSessionStore`.
protocol SessionStoring: Sendable {
    func load() throws -> String?
    func save(_ token: String) throws
    func clear() throws
}

/// Ein Fehler des Speichers: von einem Test eingespielt, ein Schlüsselbund-Status oder ein Eintrag, der kein Token ist.
/// Trägt nie ein Token.
enum SessionStoreError: Error, Equatable {
    case injected
    case keychain(OSStatus)
    case corruptData
}

/// Der Speicher im Arbeitsspeicher: für Tests und ab A2 für UI-Tests. Fehlerfrei, außer ein Fehler ist eingespielt.
final class InMemorySessionStore: SessionStoring {
    private struct Contents {
        var token: String?
        var failLoad = false, failSave = false, failClear = false
    }

    private let contents: Mutex<Contents>

    init(token: String? = nil) {
        contents = Mutex(Contents(token: token))
    }

    var token: String? { contents.withLock { $0.token } }

    /// Das nächste hier genannte `load`, `save` oder `clear` wirft einmal `SessionStoreError.injected`.
    func failNext(load: Bool = false, save: Bool = false, clear: Bool = false) {
        contents.withLock {
            $0.failLoad = $0.failLoad || load
            $0.failSave = $0.failSave || save
            $0.failClear = $0.failClear || clear
        }
    }

    func load() throws -> String? {
        try contents.withLock {
            if $0.failLoad { $0.failLoad = false; throw SessionStoreError.injected }
            return $0.token
        }
    }

    func save(_ token: String) throws {
        try contents.withLock {
            if $0.failSave { $0.failSave = false; throw SessionStoreError.injected }
            $0.token = token
        }
    }

    func clear() throws {
        try contents.withLock {
            if $0.failClear { $0.failClear = false; throw SessionStoreError.injected }
            $0.token = nil
        }
    }
}
