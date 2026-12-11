// Aus henemm/loose-ends (Stand df675ef, LooseEnds/Claude/AccountState.swift), angepasst für Restock (Issue #289): 5xx (serverError, auch 503) bei der Anmeldung → retryLater statt signedOut; withSession kam mit Issue #292 (A5) dazu; dropSession kommt ohne during: aus (nur Löschen), clearStore() ist neu; Protokoll-Subsystem Restock. Issue #295: Abmelden sendet X-Device (DeviceIdentity mit try?). Issue #342: sessionEpoch. Issue #347: ledger.
import Foundation
import Observation
import OSLog

enum AccountError: Error, Equatable {
    case notPossibleNow
    /// Die Ablage war nicht lesbar (z. B. -34018); das heißt nie „abgemeldet“.
    case sessionUnreadable
}

/// Ob dieses Gerät beim Claude-Dienst angemeldet ist, und die Schritte Anmelden, Abmelden, Konto löschen. `signingIn` und
/// `deleting` sind zugleich die Sperre gegen einen zweiten Request: alles läuft auf dem Hauptakteur. Weder Zustand noch
/// Fehler noch Protokollzeile nennen je ein Token oder eine Nonce.
@MainActor @Observable final class AccountState {
    enum Status: Equatable, Sendable { case signedOut, signingIn, signedIn, deleting, notAllowed, retryLater }
    enum Problem: Equatable, Sendable { case retryLater }

    /// Abmelden, Löschen und eine neue Anmeldung setzen `lastSync` zurück (#290); ein gescheitertes Löschen nicht.
    private(set) var status: Status { didSet { if [.signedOut, .signingIn].contains(status) { lastSync = nil } } }
    private(set) var lastProblem: Problem?
    /// Zeitpunkt des letzten Abgleichs mit Claude (#290); nur `recordSync(at:)` setzt ihn (A5, #292).
    private(set) var lastSync: Date?
    /// #342: zählt neue Sitzungen; Start mit gespeicherter Sitzung = 0.
    private(set) var sessionEpoch = 0
    @ObservationIgnored private let client: ServiceClient
    @ObservationIgnored private let store: any SessionStoring
    @ObservationIgnored private let ledger: OrderLedger? // Liste „von Claude angelegt“ (#347); `nil` lässt die App-Gruppe unberührt
    @ObservationIgnored private let device: () throws -> UUID // `X-Device` beim Abmelden (#295), erst nach dem lokalen Abmelden gelesen
    /// Offen zwischen `beginSignIn` und dem Request von `completeSignIn`, der sie verbraucht.
    @ObservationIgnored private var nonce: Nonce?

    private static let logger = Logger(subsystem: "com.johannesemmrich.Restock", category: "account")

    /// Liest die Ablage einmal und sendet nichts.
    init(
        client: ServiceClient, store: any SessionStoring, ledger: OrderLedger? = nil,
        device: @escaping () throws -> UUID = { try DeviceIdentity.current() }
    ) {
        self.client = client
        self.store = store
        self.ledger = ledger
        self.device = device
        status = Self.storedToken(in: store) == nil ? .signedOut : .signedIn
    }

    /// Die Adresse für den Connector in Claude (#299), aus derselben Dienstadresse wie alle Dienstwege.
    var connectorAddress: String { client.baseURL.appending(path: "mcp").absoluteString }

    /// Beginnt eine Anmeldung und liefert die gehashte Nonce für Apple. Nur aus `signedOut`, `notAllowed`, `retryLater`.
    func beginSignIn() throws -> String {
        guard [.signedOut, .notAllowed, .retryLater].contains(status) else { throw AccountError.notPossibleNow }
        let fresh = try Nonce()
        nonce = fresh
        status = .signingIn
        lastProblem = nil
        return fresh.hashed
    }

    /// Gibt Apples Antwort mit der rohen Nonce an den Dienst; erst das gespeicherte Sitzungs-Token gilt als angemeldet.
    func completeSignIn(identityToken: String, code: String) async {
        guard status == .signingIn, let open = nonce else { return }
        nonce = nil
        let token: String
        do {
            token = try await client.signIn(identityToken: identityToken, nonce: open.raw, code: code)
        } catch {
            status = Self.signInStatus(after: error)
            return
        }
        ledger?.adopt(identityToken: identityToken) // vor dem Speichern: das neue Konto sieht nie die alte Liste (#347)
        do {
            try store.save(token)
            sessionEpoch += 1
            status = .signedIn
        } catch {
            Self.logger.error("sign-in not stored: \(String(describing: type(of: error)), privacy: .public)")
            status = .signedOut
        }
    }

    func recordSync(at date: Date) { lastSync = date }

    /// Verwirft eine offene Nonce, bevor ihr Request startet; in jedem anderen Zustand wirkungslos.
    func cancelSignIn() {
        guard status == .signingIn, nonce != nil else { return }
        nonce = nil
        status = .signedOut
    }

    /// Beendet die Sitzung zuerst hier, dann beim Dienst; dessen Antwort ändert nichts.
    func signOut() async {
        guard status != .signingIn, status != .deleting else { return }
        guard let token = Self.storedToken(in: store) else {
            status = .signedOut
            return
        }
        clearStore()
        status = .signedOut
        lastProblem = nil
        do {
            try await client.logout(sessionToken: token, device: try? device())
        } catch {
            Self.logger.info("logout at service failed: \(Self.caseName(error), privacy: .public)")
        }
    }

    /// Löscht das Konto hinter der gespeicherten Sitzung. Nur aus `signedIn`; ein Fehler lässt die Sitzung sichtbar.
    func deleteAccount() async {
        guard status == .signedIn else { return }
        guard let token = Self.storedToken(in: store) else {
            status = .signedOut
            return
        }
        status = .deleting
        lastProblem = nil
        do {
            try await client.deleteAccount(sessionToken: token)
            clearStore()
            ledger?.clear()
            status = .signedOut
        } catch ServiceError.unauthorized {
            status = dropSession(token)
        } catch is CancellationError {
            status = .signedIn
        } catch {
            Self.logger.error("delete failed: \(Self.caseName(error), privacy: .public)")
            status = .signedIn
            lastProblem = .retryLater
        }
    }

    /// Gibt Client und Token für genau einen Request an `body`. `nil` ohne Sitzung; 401 aus `body` beendet die Sitzung.
    func withSession<T>(_ body: (ServiceClient, String) async throws -> T) async throws -> T? {
        guard status == .signedIn else { return nil }
        let stored: String?
        do {
            stored = try store.load()
        } catch {
            Self.logger.error("session not readable: \(String(describing: type(of: error)), privacy: .public)")
            throw AccountError.sessionUnreadable
        }
        guard let token = stored else {
            status = .signedOut
            return nil
        }
        do {
            return try await body(client, token)
        } catch ServiceError.unauthorized {
            let next = dropSession(token)
            if status == .signedIn { status = next }
            throw ServiceError.unauthorized
        }
    }

    /// Der Dienst kennt `token` nicht mehr: die Ablage nur leeren, wenn sie noch genau dieses hält (ein neueres bleibt).
    private func dropSession(_ token: String) -> Status {
        Self.logger.info("session unknown at service")
        guard let stored = Self.storedToken(in: store) else { return .signedOut }
        guard stored == token else { return .signedIn }
        clearStore()
        return .signedOut
    }

    private func clearStore() {
        do {
            try store.clear()
        } catch {
            Self.logger.error("store not cleared: \(String(describing: type(of: error)), privacy: .public)")
        }
    }

    /// Das gespeicherte Token; ein Lesefehler zählt als keines und wird protokolliert.
    private static func storedToken(in store: any SessionStoring) -> String? {
        do {
            return try store.load()
        } catch {
            logger.error("store not readable: \(String(describing: type(of: error)), privacy: .public)")
            return nil
        }
    }

    private static func signInStatus(after error: any Error) -> Status {
        switch error {
        case ServiceError.unauthorized: return .notAllowed
        case ServiceError.unavailable, ServiceError.serverError: return .retryLater
        case is CancellationError: return .signedOut
        default:
            logger.error("sign-in failed: \(caseName(error), privacy: .public)")
            return .signedOut
        }
    }

    /// Der Name des Fehlers, nie ein Wert außer einem Statuscode.
    private static func caseName(_ error: any Error) -> String {
        if let service = error as? ServiceError { return String(describing: service) }
        return String(describing: type(of: error))
    }
}
