// Aus henemm/loose-ends (Stand df675ef, LooseEnds/Claude/ClaudeSync.swift, Sende-Teil), angepasst für Restock (Issue #292): nur Senden (kein pull, keine Warteliste); Sitzung nur über AccountState.withSession; Merker für unveränderte und abgelehnte Abschrift; generatedAt nie in derselben Sekunde wie die letzte Sendung. Zusatz (#333): eine angenommene Sendung setzt „Letzter Abgleich“ (recordSync), solange die Sitzung noch besteht. Issue #293: addedByClaude aus der Kennungsliste. Issue #342: Merker je Sitzung (sessionEpoch).
import Foundation
import OSLog
import SwiftData

/// Rechnet die Abschrift (`ClaudeTranscript`) und legt sie beim Dienst ab. Ohne angemeldete Sitzung wird weder geladen
/// noch gesendet. Das Protokoll nennt nur den Ausgang, nie Inhalt, Token oder Adresse.
@MainActor final class TranscriptSender {
    enum Reason: Equatable, Sendable {
        case unauthorized, serverError, unavailable, serviceError, cancelled, storeUnreadable, sessionUnreadable
    }

    enum Ending: Equatable, Sendable { case notSignedIn, unchanged, done, rejected(Int), stopped(Reason) }

    private let account: AccountState
    private let container: ModelContainer
    private let now: () -> Date
    private let calendar: Calendar
    private let addedByClaude: () -> Set<UUID>
    /// Der zuletzt angenommene oder abgelehnte Inhalt (mit festem `generatedAt`); lebt nur im Prozess.
    private var lastContent: Data?
    /// Der Statuscode, mit dem `lastContent` abgelehnt wurde; `nil` heißt angenommen.
    private var lastRejection: Int?
    /// Die Sitzung (`AccountState.sessionEpoch`), zu der der Merker gehört (#342).
    private var lastEpoch: Int?
    private var lastGeneratedAt: Date?

    private static let logger = Logger(subsystem: "com.johannesemmrich.Restock", category: "claude-transcript")

    init(
        account: AccountState, container: ModelContainer, now: @escaping () -> Date, calendar: Calendar,
        addedByClaude: @escaping () -> Set<UUID> = { OrderLedger().addedItems() }
    ) {
        self.addedByClaude = addedByClaude
        self.account = account
        self.container = container
        self.now = now
        self.calendar = calendar
    }

    /// Verwirft einen Ablehnungs-Merker (Wechsel in den Vordergrund), einen Erfolgs-Merker nicht.
    func forgetRejection() {
        guard lastRejection != nil else { return }
        lastContent = nil
        lastRejection = nil
    }

    func send() async -> Ending {
        let ending = await attempt()
        Self.logger.info("send ended: \(String(describing: ending), privacy: .public)")
        return ending
    }

    private func attempt() async -> Ending {
        guard account.status == .signedIn else { return .notSignedIn }
        let epoch = account.sessionEpoch
        let content: Data, body: Data, generatedAt: Date
        do {
            let context = container.mainContext
            var transcript = ClaudeTranscript.make(
                stores: try context.fetch(FetchDescriptor<Store>()),
                items: try context.fetch(FetchDescriptor<ShoppingItem>()),
                records: try context.fetch(FetchDescriptor<PurchaseRecord>()),
                now: now(), addedByClaude: addedByClaude(), calendar: calendar
            )
            generatedAt = max(transcript.generatedAt, lastGeneratedAt.map { $0.addingTimeInterval(1) } ?? .distantPast)
            transcript.generatedAt = Date(timeIntervalSince1970: 0)
            content = try ClaudeTranscript.encode(transcript)
            if content == lastContent, epoch == lastEpoch { return lastRejection.map(Ending.rejected) ?? .unchanged }
            transcript.generatedAt = generatedAt
            body = try ClaudeTranscript.encode(transcript)
        } catch {
            return .stopped(.storeUnreadable)
        }
        do {
            let sent: Void? = try await account.withSession { client, token in
                try await client.putTranscript(body, sessionToken: token)
            }
            guard sent != nil else { return .notSignedIn }
        } catch {
            return ending(after: error, content: content, epoch: epoch)
        }
        lastGeneratedAt = generatedAt
        if account.sessionEpoch == epoch { (lastContent, lastRejection, lastEpoch) = (content, nil, epoch) }
        if account.status == .signedIn { account.recordSync(at: generatedAt) }
        return .done
    }

    /// Nur eine 4xx außer 401, 409 und 429 ist eine Ablehnung und setzt den Merker.
    private func ending(after error: any Error, content: Data, epoch: Int) -> Ending {
        switch error {
        case ServiceError.unauthorized: return .stopped(.unauthorized)
        case ServiceError.serverError: return .stopped(.serverError)
        case ServiceError.unavailable: return .stopped(.unavailable)
        case ServiceError.rejected(let code) where (400...499).contains(code):
            if account.sessionEpoch == epoch { (lastContent, lastRejection, lastEpoch) = (content, code, epoch) }
            return .rejected(code)
        case AccountError.sessionUnreadable: return .stopped(.sessionUnreadable)
        case is CancellationError: return .stopped(.cancelled)
        default: return .stopped(.serviceError)
        }
    }
}
