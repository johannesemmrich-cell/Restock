// Aus henemm/loose-ends (Stand df675ef, LooseEnds/Claude/ClaudeSyncTrigger.swift), angepasst für Restock (Issue #292, #293): ohne Warteliste; onActive vor der Sendung beim Wechsel in den Vordergrund; Abholen nur nach der Sendung bei Start und Vordergrund, nie nach Speichern oder Import; startForApp hält die eine Instanz der App. Issue #295: abwartbares wake(); startForApp baut den Weckruf-Knoten PushWakeUp.
import CoreData
import SwiftData
import UIKit

/// Wann die Abschrift gesendet wird: beim Start und beim Wechsel in den Vordergrund sofort, nach dem Speichern und nach
/// einem beendeten, erfolgreichen iCloud-Import entprellt. Nie zwei Sendungen zugleich. Kennt weder Netz noch Daten.
@MainActor final class TranscriptTrigger {
    /// Nur lesbar von außen: Tests stoppen damit die Instanz der Testhost-App (#344, Claude in der Quelle an).
    private(set) static var running: TranscriptTrigger?

    private let send: () async -> Void
    private let pull: () async -> Void
    private let onActive: () -> Void
    private let debounce: Duration
    private let sleep: (Duration) async throws -> Void
    private var observers: [any NSObjectProtocol] = []
    private var started = false
    private var waiting: Task<Void, Never>?
    private var sending = false
    /// Ein Auslöser kam während einer Sendung: genau eine weitere folgt sofort danach.
    private var again = false
    /// Start und Vordergrund setzen es: die nächste Runde holt nach der Sendung ab. Speichern und Import setzen es nie.
    private var pullAfterSend = false
    private var wakeWaiters: [CheckedContinuation<Void, Never>] = [] // Weckrufe, die auf das Ende der Runden warten (#295)

    init(
        send: @escaping () async -> Void, pull: @escaping () async -> Void = {},
        onActive: @escaping () -> Void = {}, debounce: Duration = .seconds(2),
        sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.send = send
        self.pull = pull
        self.onActive = onActive
        self.debounce = debounce
        self.sleep = sleep
    }

    /// Der Start der App: ohne Kontozustand nichts; ein zweiter Aufruf liefert die laufende Instanz.
    static func startForApp(
        container: ModelContainer, account: AccountState?, ledger: OrderLedger = OrderLedger(),
        device: @escaping () throws -> UUID = { try DeviceIdentity.current() }
    ) -> TranscriptTrigger? {
        guard let account else { return nil }
        if let running { return running }
        let sender = TranscriptSender(
            account: account, container: container, now: { Date() }, calendar: .current, addedByClaude: ledger.addedItems
        )
        let puller = OrderPuller(account: account, execute: OrderExecutor(container: container, ledger: ledger).execute, device: device)
        let trigger = TranscriptTrigger(
            send: { _ = await sender.send() }, pull: { _ = await puller.pull() }, onActive: { sender.forgetRejection() }
        )
        running = trigger
        let push = PushWakeUp(
            account: account, registration: DeviceRegistration(account: account, device: device), wake: { await trigger.wake() },
            registerForRemote: { UIApplication.shared.registerForRemoteNotifications() }
        )
        PushWakeUp.current = push
        push.observeSignIn()
        trigger.start()
        return trigger
    }

    func start() {
        guard !started else { return }
        started = true
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.onActive()
                    self?.pullAfterSend = true
                    self?.sendNow()
                }
            },
            center.addObserver(forName: ModelContext.didSave, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.sendLater() }
            },
            center.addObserver(
                forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil, queue: .main
            ) { [weak self] note in
                let key = NSPersistentCloudKitContainer.eventNotificationUserInfoKey
                guard let event = note.userInfo?[key] as? NSPersistentCloudKitContainer.Event else { return }
                let type = event.type, succeeded = event.succeeded, endDate = event.endDate
                MainActor.assumeIsolated { self?.handleCloudEvent(type: type, succeeded: succeeded, endDate: endDate) }
            },
        ]
        pullAfterSend = true
        sendNow()
    }

    /// Meldet die Beobachter ab und gibt die Instanz der App wieder frei (für Tests).
    func stop() {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        waiting?.cancel()
        waiting = nil
        if Self.running === self { Self.running = nil }
    }

    /// Der Weckruf (#295): senden, dann abholen, unter derselben Sperre; kehrt nach dieser (oder der gemerkten) Runde zurück.
    func wake() async {
        pullAfterSend = true
        await withCheckedContinuation { wakeWaiters.append($0); sendNow() }
    }

    /// Nur ein beendeter, erfolgreicher Import löst aus.
    func handleCloudEvent(type: NSPersistentCloudKitContainer.EventType, succeeded: Bool, endDate: Date?) {
        guard type == .import, succeeded, endDate != nil else { return }
        sendLater()
    }

    /// Jeder neue Auslöser bricht nur das Warten ab und beginnt es neu; während einer Sendung wird er nur gemerkt.
    private func sendLater() {
        if sending { return again = true }
        waiting?.cancel()
        waiting = Task { [weak self, sleep, debounce] in
            guard (try? await sleep(debounce)) != nil, !Task.isCancelled else { return }
            self?.sendNow()
        }
    }

    private func sendNow() {
        guard !sending else {
            again = true
            return
        }
        sending = true
        Task {
            repeat {
                again = false
                let withPull = pullAfterSend
                pullAfterSend = false
                await send()
                if withPull { await pull() }
            } while again
            sending = false
            wakeWaiters.forEach { $0.resume() }
            wakeWaiters = []
        }
    }
}
