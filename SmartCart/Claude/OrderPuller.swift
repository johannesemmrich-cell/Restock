// Aus henemm/loose-ends (Stand df675ef, LooseEnds/Claude/ClaudeSync.swift pullOrders und DeviceIdentity.swift), angepasst für Restock (Issue #293, mit #294: Ausführung async): Ausführung als Closure mit zwei Ausgängen; 5xx ist serverError; die Kennung liegt im Schlüsselbund unter eigenem Dienstnamen, ohne zweiten Lesevorgang.
import Foundation
import OSLog

/// Die Installations-Kennung für `X-Device`: einmal angelegt, nie ersetzt; ein kaputter Eintrag ist ein Fehler.
enum DeviceIdentity {
    static let service = "com.johannesemmrich.Restock.claude.device"

    static func current(store: any SessionStoring = KeychainSessionStore(service: DeviceIdentity.service)) throws -> UUID {
        let stored = try store.load(), text = stored ?? UUID().uuidString
        guard let id = UUID(uuidString: text) else { throw SessionStoreError.corruptData }
        if stored == nil { try store.save(text) }
        return id
    }
}

/// Holt Aufträge ab, führt sie über `execute` aus und meldet je Auftrag ein Ergebnis, höchstens 15 je Durchgang. Kein
/// Fehlschlag wird wiederholt; das Protokoll nennt nur den Ausgang. Eigene Sperre, weil der Weckruf (A8) allein abholt.
@MainActor final class OrderPuller {
    enum Reason: String, Equatable, Error {
        case unauthorized, tooManyRequests, serverError, unavailable, serviceError, cancelled
        case deviceIdentity, sessionUnreadable, unreadableOrder, executionFailed
    }

    enum Ending: Equatable { case notSignedIn, busy, done, limitReached, stopped(Reason) }

    static let maxOrdersPerPass = 15
    private static let logger = Logger(subsystem: "com.johannesemmrich.Restock", category: "claude-orders")

    private let account: AccountState
    private let execute: @MainActor (Data) async -> OrderExecution
    private let device: () throws -> UUID
    private var pulling = false

    init(account: AccountState, execute: @escaping @MainActor (Data) async -> OrderExecution, device: @escaping () throws -> UUID) {
        (self.account, self.execute, self.device) = (account, execute, device)
    }

    func pull() async -> Ending {
        guard account.status == .signedIn else { return .notSignedIn }
        guard !pulling else { return .busy }
        pulling = true
        defer { pulling = false }
        let ending = await pass()
        Self.logger.info("pull ended: \(String(describing: ending), privacy: .public)")
        return ending
    }

    private func pass() async -> Ending {
        var known: UUID?
        do {
            for _ in 0..<Self.maxOrdersPerPass {
                let answer = try await account.withSession { client, token in
                    guard let id = known ?? (try? self.device()) else { throw Reason.deviceIdentity }
                    known = id
                    return try await client.claimOrder(sessionToken: token, device: id)
                }
                guard let claim = answer, let id = known else { return .notSignedIn }
                guard let order = claim else { return .done }
                let result: Data
                switch await execute(order) {
                case .stopped(let reason): return .stopped(reason)
                case .report(let data): result = data
                }
                do {
                    _ = try await account.withSession { try await $0.putResult(result, sessionToken: $1, device: id) }
                } catch ServiceError.refused {}
            }
            return .limitReached
        } catch {
            return .stopped(Self.reason(for: error))
        }
    }

    private static func reason(for error: any Error) -> Reason {
        switch error {
        case let reason as Reason: return reason
        case ServiceError.unauthorized: return .unauthorized
        case ServiceError.tooManyRequests: return .tooManyRequests
        case ServiceError.serverError: return .serverError
        case ServiceError.unavailable: return .unavailable
        case AccountError.sessionUnreadable: return .sessionUnreadable
        case is CancellationError: return .cancelled
        default: return .serviceError
        }
    }
}
