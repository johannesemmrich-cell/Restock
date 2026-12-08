// Aus henemm/loose-ends (Stand df675ef, LooseEnds/Claude/DeviceRegistration.swift), angepasst für Restock (Issue #295): Info-Schlüssel RSApsEnvironment statt LEApsEnvironment, Subsystem com.johannesemmrich.Restock, Kategorie device-registration, ServiceClient.putDevice aus Restock, 5xx → serviceError.
import Foundation
import OSLog

/// Die APNs-Umgebung des Builds aus `RSApsEnvironment`; nur genau der Text „production“ ist `production`.
enum PushEnvironment: String, Sendable {
    case sandbox, production

    init(infoValue: Any?) {
        self = (infoValue as? String) == "production" ? .production : .sandbox
    }

    static var current: PushEnvironment {
        PushEnvironment(infoValue: Bundle.main.object(forInfoDictionaryKey: "RSApsEnvironment"))
    }
}

/// Meldet das APNs-Gerätetoken beim Dienst (`POST /app/device`), einmal je Paar (Hex, Umgebung) und Instanz, nur über
/// `AccountState.withSession`. Ein Fehlschlag wird nicht gemerkt; das Protokoll nennt nur den Fallnamen.
@MainActor final class DeviceRegistration {
    enum Failure: String, Error, Equatable {
        case unauthorized, tooManyRequests, unavailable, serviceError, cancelled, deviceIdentity
    }

    enum Outcome: Equatable { case registered, unchanged, busy, notSignedIn, failed(Failure) }

    private static let logger = Logger(subsystem: "com.johannesemmrich.Restock", category: "device-registration")

    private let account: AccountState
    private let device: () throws -> UUID
    private let environment: PushEnvironment
    private var sent: String?
    private var running = false

    init(account: AccountState, device: @escaping () throws -> UUID, environment: PushEnvironment = .current) {
        (self.account, self.device, self.environment) = (account, device, environment)
    }

    /// Kleinbuchstaben-Hex, zwei Stellen je Byte.
    nonisolated static func hex(_ token: Data) -> String {
        token.map { String(format: "%02x", $0) }.joined()
    }

    func register(token: Data) async -> Outcome {
        let pair = "\(Self.hex(token)) \(environment.rawValue)"
        guard sent != pair else { return .unchanged }
        guard !running else { return .busy }
        running = true
        defer { running = false }
        do {
            let done: Void? = try await account.withSession { client, session in
                guard let id = try? self.device() else { throw Failure.deviceIdentity }
                try await client.putDevice(
                    token: Self.hex(token), environment: self.environment, sessionToken: session, device: id
                )
            }
            guard done != nil else { return .notSignedIn }
            sent = pair
            return .registered
        } catch {
            let failure = Self.failure(for: error)
            Self.logger.error("registration failed: \(failure.rawValue, privacy: .public)")
            return .failed(failure)
        }
    }

    private static func failure(for error: any Error) -> Failure {
        switch error {
        case let failure as Failure: return failure
        case ServiceError.unauthorized: return .unauthorized
        case ServiceError.tooManyRequests: return .tooManyRequests
        case ServiceError.unavailable: return .unavailable
        case is CancellationError: return .cancelled
        default: return .serviceError
        }
    }
}
