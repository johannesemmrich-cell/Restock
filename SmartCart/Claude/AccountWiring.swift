// Muster aus henemm/loose-ends (Stand df675ef, LooseEnds/Claude/AccountWiring.swift), angepasst für Restock (Issue #289): extension ClaudeService statt eigenem Typ; ohne fallbackURL, isEnabled/serviceURL, --ui-testing und UITestTransport; Debug-Argumente nach Restock-Muster nur unter DEBUG, Host auch 127.0.0.1. Issue #388: Speicherfehler für UI-Tests, nur unter DEBUG.
import Foundation
#if DEBUG
import Synchronization
#endif

extension ClaudeService {
    /// Der Debug-Weg zu einem Dienst auf diesem Rechner: zwei Launch-Argumente, Adresse und Sitzungs-Token, nur im
    /// Debug-Build. Adresse genau http, Host `localhost` oder `127.0.0.1`, mit Port, ohne Benutzer und Passwort, Pfad
    /// leer oder `/`, ohne Query und Fragment; Token nicht leer. Alles andere `nil`. Nur gegen eine Wegwerf-Datenbank.
    static func debugService(
        arguments: [String], allowsLocalHTTP: Bool = ClaudeService.allowsLocalHTTP
    ) -> (url: URL, token: String)? {
        #if DEBUG
        guard allowsLocalHTTP else { return nil }
        guard let address = value(after: "-claudeDebugServiceForUITests", in: arguments),
              let token = value(after: "-claudeDebugSessionForUITests", in: arguments),
              !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let parts = URLComponents(string: address), let url = URL(string: address),
              parts.scheme?.lowercased() == "http", ["localhost", "127.0.0.1"].contains(parts.host?.lowercased() ?? ""),
              parts.port != nil, parts.user == nil, parts.password == nil, ["", "/"].contains(parts.path),
              parts.query == nil, parts.fragment == nil else { return nil }
        return (url, token)
        #else
        return nil
        #endif
    }

    /// Der Sitzungsspeicher des Debug-Wegs, nur im Arbeitsspeicher; im Debug-Build auf Wunsch mit dauerhaftem Fehler (#388).
    private static func debugStore(token: String, arguments: [String]) -> any SessionStoring {
        let store = InMemorySessionStore(token: token)
        #if DEBUG
        if let name = value(after: "-claudeDebugStoreErrorForUITests", in: arguments), let fault = FailingSessionStore.Fault(rawValue: name) {
            return FailingSessionStore(base: store, fault: fault)
        }
        #endif
        return store
    }

    #if DEBUG
    private static func value(after flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }
    #endif

    /// Der eine Kontozustand der App, oder `nil` ohne Schalter und gültige Adresse. Der Debug-Weg gilt auch ohne
    /// Schalter und hält die Sitzung nur im Speicher; `persistentStore` wird dann nie angefordert. Erzeugen sendet nichts.
    /// Beide Wege wirken auf `ledger` (#347), in der App auf das der App-Gruppe. Offene Abmeldungen (#353) liegen im echten
    /// Weg in `pendingStore` (eigener Schlüsselbund-Eintrag), im Debug-Weg nur im Speicher; `pendingStore` dann nie angefordert.
    @MainActor static func account(
        info: [String: Any], arguments: [String], transport: any HTTPTransport = URLSessionTransport(),
        ledger: OrderLedger = OrderLedger(), persistentStore: @autoclosure () -> any SessionStoring = KeychainSessionStore(),
        pendingStore: @autoclosure () -> any SessionStoring = KeychainSessionStore(service: pendingLogoutService)
    ) -> AccountState? {
        if let debug = debugService(arguments: arguments) {
            let client = ServiceClient(baseURL: debug.url, transport: transport)
            return AccountState(
                client: client, store: debugStore(token: debug.token, arguments: arguments), ledger: ledger,
                pending: InMemorySessionStore()
            )
        }
        guard let client = client(info: info, transport: transport) else { return nil }
        return AccountState(client: client, store: persistentStore(), ledger: ledger, pending: pendingStore())
    }

    /// Der Schlüsselbund-Eintrag offener Abmeldungen (#353).
    static let pendingLogoutService = "com.johannesemmrich.Restock.claude.pendingLogout"
}

#if DEBUG
/// Wirft dauerhaft, nicht einmalig: der Abschrift-Sender liest beim Start mit und verbrauchte einen einmaligen Fehler (#388).
private final class FailingSessionStore: SessionStoring {
    /// `load`: das erste Lesen (`AccountState.init`) gelingt, jedes weitere wirft. `clear`: jedes Leeren wirft.
    enum Fault: String { case load, clear }

    private let base: InMemorySessionStore
    private let fault: Fault
    private let reads = Mutex(0)

    init(base: InMemorySessionStore, fault: Fault) {
        self.base = base
        self.fault = fault
    }

    func load() throws -> String? {
        let count = reads.withLock { $0 += 1; return $0 }
        if fault == .load, count > 1 { throw SessionStoreError.injected }
        return try base.load()
    }

    func save(_ token: String) throws { try base.save(token) }

    func clear() throws {
        if fault == .clear { throw SessionStoreError.injected }
        try base.clear()
    }
}
#endif
