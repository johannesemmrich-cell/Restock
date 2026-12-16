// Aus henemm/loose-ends (Stand df675ef, LooseEnds/Claude/AccountState.swift), angepasst für Restock (Issue #289): 5xx (serverError, auch 503) bei der Anmeldung → retryLater statt signedOut; withSession kam mit Issue #292 (A5) dazu; dropSession kommt ohne during: aus (nur Löschen), clearStore() ist neu; Protokoll-Subsystem Restock. Issue #295: Abmelden sendet X-Device (DeviceIdentity mit try?). Issue #342: sessionEpoch. Issue #347: ledger. Issue #353: offene Abmeldungen (pending) werden nachgeholt. Issue #388: Abmelden und Löschen bei unlesbarer oder nicht leerbarer Ablage.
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
    /// `retryLater`: Dienst nicht erreichbar. Die zwei anderen: die Ablage ließ sich nicht leeren bzw. nicht lesen (#388).
    enum Problem: Equatable, Sendable { case retryLater, signOutFailed, deleteFailed }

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
    /// Speicher offener Abmeldungen (#353); `nil` holt nichts nach.
    @ObservationIgnored private let pending: (any SessionStoring)?
    /// Sperre gegen einen zweiten Nachholauf, solange einer auf eine Antwort wartet (#353).
    @ObservationIgnored private var flushing = false
    /// Tokens, deren Logout-Request gerade auf Antwort wartet (#353): das Nachholen sendet sie nicht ein zweites Mal.
    @ObservationIgnored private var inFlight: Set<String> = []

    private static let logger = Logger(subsystem: "com.johannesemmrich.Restock", category: "account")

    /// Liest die Ablage einmal und sendet nichts.
    init(
        client: ServiceClient, store: any SessionStoring, ledger: OrderLedger? = nil,
        device: @escaping () throws -> UUID = { try DeviceIdentity.current() }, pending: (any SessionStoring)? = nil
    ) {
        self.client = client
        self.store = store
        self.ledger = ledger
        self.device = device
        self.pending = pending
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
        ledger?.releaseItems(unlessOwnedBy: identityToken) // vor dem Speichern: das neue Konto sieht nie die alte Liste (#347)
        dropPendingDevice()
        do {
            try store.save(token)
            ledger?.setOwner(identityToken: identityToken) // erst jetzt, ohne await: sonst gehörte die Liste B, die Ablage noch A (#397)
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

    /// Beendet die Sitzung zuerst hier, dann beim Dienst; dessen Antwort ändert nichts. Der Logout steht vorher als offener
    /// Eintrag im Speicher (#353) und bleibt dort, bis der Dienst ihn beantwortet; ohne lesbare Kennung wird er nur nachgeholt.
    /// Ein nicht lesbares Token wird ohne Request geleert (#388).
    func signOut() async {
        guard status != .signingIn, status != .deleting else { return }
        let stored: String?
        do {
            stored = try Self.readToken(in: store)
        } catch {
            endSessionHere()
            return
        }
        guard let token = stored else {
            status = .signedOut
            lastProblem = nil
            return
        }
        let kept = keepPending(token)
        guard endSessionHere() else {
            if kept { removePending(token) } // ohne await seit keepPending: kein Nachholen sieht den Eintrag
            return
        }
        let id = try? device()
        if kept, id == nil { return } // ohne X-Device endete die Sitzung, die Gerätezeile bliebe (AC-3)
        await logout(token, device: id, kept: kept)
    }

    /// Leert die Ablage und meldet erst dann ab. Scheitert das, wird `status` nicht zugewiesen: sein `didSet` löschte `lastSync` (#388).
    @discardableResult private func endSessionHere() -> Bool {
        guard clearStore() else {
            lastProblem = .signOutFailed
            return false
        }
        status = .signedOut
        lastProblem = nil
        return true
    }

    /// Sendet offene Abmeldungen nacheinander, je Eintrag ein Request; die Kennung wird je Eintrag neu gelesen (#353).
    func flushPendingLogouts() async {
        guard let pending, !flushing else { return }
        flushing = true
        defer { flushing = false }
        let open: [PendingLogout]
        do {
            open = try PendingLogouts(store: pending).entries()
        } catch {
            Self.logger.error("pending logouts not readable: \(String(describing: type(of: error)), privacy: .public)")
            return
        }
        guard !open.isEmpty else {
            try? pending.clear() // verwirft auch abgelaufene Einträge
            return
        }
        Self.logger.info("pending logouts: \(open.count, privacy: .public)")
        for token in open.map(\.token) where !inFlight.contains(token) {
            // je Eintrag frisch gelesen: eine Neuanmeldung während des Laufs setzt withDevice zurück (AC-4)
            guard let entry = try? PendingLogouts(store: pending).entries().first(where: { $0.token == token }) else { continue }
            let id = entry.withDevice ? try? device() : nil
            if entry.withDevice, id == nil { continue }
            guard await logout(token, device: id, kept: true) else { return } // offline: die übrigen erst beim nächsten Auslöser
        }
    }

    /// Genau ein Logout-Request; bei Erfolg oder endgültiger Antwort wird der offene Eintrag entfernt. `false` heißt offline.
    @discardableResult private func logout(_ token: String, device id: UUID?, kept: Bool) async -> Bool {
        inFlight.insert(token)
        defer { inFlight.remove(token) }
        do {
            try await client.logout(sessionToken: token, device: id)
        } catch {
            Self.logger.info("logout at service failed: \(Self.caseName(error), privacy: .public)")
            if Self.isRetryable(error) { return (error as? ServiceError) != .unavailable }
        }
        if kept { removePending(token) }
        return true
    }

    private func removePending(_ token: String) {
        guard let pending else { return }
        do {
            try PendingLogouts(store: pending).remove(token: token)
        } catch {
            Self.logger.error("pending logout not removed: \(String(describing: type(of: error)), privacy: .public)")
        }
    }

    private func keepPending(_ token: String) -> Bool {
        guard let pending else { return false }
        do {
            try PendingLogouts(store: pending).append(token: token)
            return true
        } catch {
            Self.logger.error("pending logout not stored: \(String(describing: type(of: error)), privacy: .public)")
            return false
        }
    }

    /// Vor dem Speichern einer neuen Sitzung: offene Abmeldungen treffen die neue Gerätezeile nie (#353, AC-4).
    private func dropPendingDevice() {
        guard let pending else { return }
        do {
            try PendingLogouts(store: pending).dropDevice()
        } catch {
            Self.logger.error("pending logouts not updated: \(String(describing: type(of: error)), privacy: .public)")
        }
    }

    /// 5xx, 429, kein Netz, Abbruch und Unbekanntes bleiben offen; jede andere Antwort des Dienstes ist endgültig.
    private static func isRetryable(_ error: any Error) -> Bool {
        switch error {
        case ServiceError.unavailable, ServiceError.serverError, ServiceError.tooManyRequests: return true
        case is ServiceError: return false
        default: return true
        }
    }

    /// Löscht das Konto hinter der gespeicherten Sitzung. Nur aus `signedIn`; ein Fehler lässt die Sitzung sichtbar.
    /// Ein nicht lesbares Token bleibt liegen (#388): ohne es wäre das Konto nicht mehr löschbar.
    func deleteAccount() async {
        guard status == .signedIn else { return }
        lastProblem = nil
        let stored: String?
        do {
            stored = try Self.readToken(in: store)
        } catch {
            lastProblem = .deleteFailed
            return
        }
        guard let token = stored else {
            status = .signedOut
            return
        }
        status = .deleting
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

    @discardableResult private func clearStore() -> Bool {
        do {
            try store.clear()
            return true
        } catch {
            Self.logger.error("store not cleared: \(String(describing: type(of: error)), privacy: .public)")
            return false
        }
    }

    /// Das gespeicherte Token; ein Lesefehler zählt als keines.
    private static func storedToken(in store: any SessionStoring) -> String? { try? readToken(in: store) }

    /// `nil` heißt wirklich kein Token; ein Lesefehler wird protokolliert und geworfen (#388).
    private static func readToken(in store: any SessionStoring) throws -> String? {
        do {
            return try store.load()
        } catch {
            logger.error("store not readable: \(String(describing: type(of: error)), privacy: .public)")
            throw error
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
