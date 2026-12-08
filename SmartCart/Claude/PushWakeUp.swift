// Aus henemm/loose-ends (Stand df675ef, LooseEnds/Claude/PushWakeUp.swift), angepasst für Restock (Issue #295): Schlüssel restock statt looseends, wake ist TranscriptTrigger.wake(), nur iOS, RSApsEnvironment über DeviceRegistration, Subsystem com.johannesemmrich.Restock, Kategorie push-wake-up.
import Foundation
import Observation
import OSLog
import UIKit

/// Der Knoten des stillen Weckrufs: erkennt ihn am Schlüssel `restock`, führt `wake` gegen eine Frist aus (erstes Ende
/// gewinnt, nie `.failed`), reicht das Gerätetoken an `DeviceRegistration` und fordert bei jeder Anmeldung ein Token an.
@MainActor final class PushWakeUp {
    enum Result: String, Equatable {
        case woken, deadline, notOurs

        /// Nie `.failed`: iOS drosselte danach spätere Weckrufe.
        var fetchResult: UIBackgroundFetchResult { self == .woken ? .newData : .noData }
    }

    /// Der Knoten der App; `nil`, solange die Verbindung aus ist (dann läuft jede Mitteilung den bisherigen Weg).
    static var current: PushWakeUp?
    static let defaultDeadline: Duration = .seconds(20)
    private static let logger = Logger(subsystem: "com.johannesemmrich.Restock", category: "push-wake-up")

    /// Wie oft ein Weckruf an iOS beendet wurde.
    private(set) var completions = 0
    private let account: AccountState
    private let registration: DeviceRegistration
    private let wake: @MainActor () async -> Void
    private let registerForRemote: @MainActor () -> Void
    private let deadline: Duration
    private var observing = false
    private var wasSignedIn = false

    init(account: AccountState, registration: DeviceRegistration, wake: @escaping @MainActor () async -> Void,
         registerForRemote: @escaping @MainActor () -> Void, deadline: Duration = PushWakeUp.defaultDeadline) {
        (self.account, self.registration, self.wake) = (account, registration, wake)
        (self.registerForRemote, self.deadline) = (registerForRemote, deadline)
    }

    /// Nur das Vorhandensein des Schlüssels zählt; sein Inhalt wird nie gelesen.
    nonisolated static func isWake(_ userInfo: [AnyHashable: Any]) -> Bool {
        userInfo["restock"] != nil
    }

    func didReceive(token: Data) async -> DeviceRegistration.Outcome {
        await registration.register(token: token)
    }

    func handle(isWake: Bool) async -> Result {
        let result = isWake ? await race() : .notOurs
        if isWake { completions += 1 }
        Self.logger.info("wake-up ended: \(result.rawValue, privacy: .public)")
        return result
    }

    /// `wake` gegen die Frist; wer zuerst endet, liefert. Ein spätes `wake` läuft weiter und beendet nichts mehr.
    private func race() async -> Result {
        await withCheckedContinuation { (continuation: CheckedContinuation<Result, Never>) in
            let once = FinishOnce(continuation)
            let timer = Task { @MainActor [deadline] in
                guard (try? await Task.sleep(for: deadline)) != nil else { return }
                once.finish(.deadline)
            }
            Task { @MainActor [wake] in
                await wake()
                timer.cancel()
                once.finish(.woken)
            }
        }
    }

    /// Fordert bei jedem Übergang nach `signedIn` einmal ein Token an; ein zweiter Aufruf beobachtet nicht doppelt.
    func observeSignIn() {
        guard !observing else { return }
        observing = true
        track()
    }

    private func track() {
        let signedIn = withObservationTracking { account.status == .signedIn } onChange: { [weak self] in
            Task { @MainActor in self?.track() }
        }
        if signedIn, !wasSignedIn { registerForRemote() }
        wasSignedIn = signedIn
    }
}

/// Gibt das Ergebnis genau einmal weiter; spätere Enden tun nichts.
@MainActor private final class FinishOnce {
    private var continuation: CheckedContinuation<PushWakeUp.Result, Never>?

    init(_ continuation: CheckedContinuation<PushWakeUp.Result, Never>) { self.continuation = continuation }

    func finish(_ result: PushWakeUp.Result) {
        continuation?.resume(returning: result)
        continuation = nil
    }
}
