// Testmuster aus henemm/loose-ends (Stand df675ef, LooseEndsTests/ClaudeSyncTriggerTests.swift), angepasst für Restock (Issue #292): XCTest, nur Senden (kein pull/wake), Schein-Uhr statt echter Entprellzeit, echter Startweg `startForApp`.
import CoreData
import SwiftData
import UIKit
import XCTest
@testable import Restock

/// Issue #292 (Epic #279, A5): die Auslöser der Abschrift nach `docs/specs/services/claude-abschrift-senden.md`.
/// Die Aktion wird hereingereicht und gezählt; die Mitteilungen sind die echten Namen des Systems, von Hand gepostet.
/// Ein Import-Ereignis lässt sich nicht von Hand bauen (`NSPersistentCloudKitContainer.Event` hat keinen Initialisierer),
/// deshalb geht es wie bei `CloudMirrorMonitor.handle` über `handleCloudEvent(type:succeeded:endDate:)`.
@MainActor final class TranscriptTriggerTests: XCTestCase {
    /// Jeder Aufruf der Aktionen in Reihenfolge: `send` beim Beginn, `sent` beim Ende, `active` für `onActive`.
    @MainActor final class Calls {
        var trace: [String] = []
        /// Die nächste Sendung bleibt offen, bis `release()` gerufen wird.
        var holdNext = false
        private var gate: CheckedContinuation<Void, Never>?
        private(set) var running = 0
        private(set) var overlapped = false

        var sends: Int { trace.filter { $0 == "send" }.count }
        var finished: Int { trace.filter { $0 == "sent" }.count }

        func send() async {
            running += 1
            if running > 1 { overlapped = true }
            trace.append("send")
            if holdNext {
                holdNext = false
                await withCheckedContinuation { gate = $0 }
            }
            trace.append("sent")
            running -= 1
        }

        func release() {
            gate?.resume()
            gate = nil
        }

        func active() { trace.append("active") }

        /// Abholen ohne Spur in `trace` (Auslöser aus `make`); erst danach ist die Startrunde vorbei.
        var silentPulls = 0

        // Abholen (Issue #293): `pull` beim Beginn, `pulled` beim Ende.

        /// Das nächste Abholen bleibt offen, bis `releasePull()` gerufen wird.
        var holdNextPull = false
        /// Läuft in jedem Abholen, bevor es endet (ein Auftrag, der beim Ausführen speichert).
        var pullAction: (() -> Void)?
        private var pullGate: CheckedContinuation<Void, Never>?

        var pulls: Int { trace.filter { $0 == "pull" }.count }
        var pulled: Int { trace.filter { $0 == "pulled" }.count }

        func pull() async {
            running += 1
            if running > 1 { overlapped = true }
            trace.append("pull")
            pullAction?()
            if holdNextPull {
                holdNextPull = false
                await withCheckedContinuation { pullGate = $0 }
            }
            trace.append("pulled")
            running -= 1
        }

        func releasePull() {
            pullGate?.resume()
            pullGate = nil
        }
    }

    /// Schein-Uhr für die Entprellzeit: hält jedes Warten offen, bis der Test es ablaufen lässt; ein abgebrochenes
    /// Warten wirft wie `Task.sleep`.
    @MainActor final class FakeClock {
        private var waiters: [Int: CheckedContinuation<Void, any Error>] = [:]
        private var next = 0
        private(set) var requested: [Duration] = []
        private(set) var cancelled = 0

        var waiting: Int { waiters.count }

        func sleep(_ duration: Duration) async throws {
            requested.append(duration)
            let id = next
            next += 1
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                    if Task.isCancelled {
                        cancelled += 1
                        continuation.resume(throwing: CancellationError())
                    } else {
                        waiters[id] = continuation
                    }
                }
            } onCancel: {
                Task { @MainActor in self.cancel(id) }
            }
        }

        /// Lässt jedes offene Warten ablaufen.
        func fire() {
            let open = waiters
            waiters = [:]
            open.values.forEach { $0.resume() }
        }

        private func cancel(_ id: Int) {
            guard let waiter = waiters.removeValue(forKey: id) else { return }
            cancelled += 1
            waiter.resume(throwing: CancellationError())
        }
    }

    private var triggers: [TranscriptTrigger] = []
    private var container: ModelContainer!
    /// Eigene Ablage für Ledger und Kennungsliste des echten Startwegs (Issue #293), nie die App-Gruppe.
    private var suiteName = ""
    private var defaults: UserDefaults!
    private let deviceID = UUID()

    /// Zählt `ModelContext.didSave` im ganzen Prozess, auch aus Kontexten, die nicht zu diesem Test gehören.
    private final class SaveCount: @unchecked Sendable { var value = 0 }

    override func setUp() async throws {
        // #344: Die Testhost-App hat Claude an und hält schon eine Instanz; sonst lieferte startForApp deren statt der eigenen.
        TranscriptTrigger.running?.stop()
        try await flushForeignContexts()
        container = try TranscriptFixtures.container()
        suiteName = "test.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    /// SwiftData speichert bei `didBecomeActive` von sich aus Kontexte, die frühere Tests der Suite übrig gelassen haben,
    /// und jedes dieser Speichern ist für den Auslöser ein echtes `didSave`. Damit kein Test davon abhängt, dass ein
    /// anderer vor ihm die erste Mitteilung gepostet hat, wird hier gepostet, bis eine Mitteilung kein Speichern mehr auslöst.
    private func flushForeignContexts() async throws {
        let saves = SaveCount()
        let observer = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: nil, queue: .main) { _ in
            saves.value += 1
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        for _ in 0..<20 {
            saves.value = 0
            becomeActive()
            try await Task.sleep(for: .milliseconds(50))
            if saves.value == 0 { return }
        }
        XCTFail("Fremdkontexte speichern nach 20 Mitteilungen noch immer")
    }

    override func tearDown() async throws {
        triggers.forEach { $0.stop() }
        triggers = []
        container = nil
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
    }

    /// Ein Auslöser mit gezählter Aktion und Schein-Uhr; die Entprellzeit ist die Vorgabe des Typs (2 s).
    private func make(_ calls: Calls, _ clock: FakeClock) -> TranscriptTrigger {
        let trigger = TranscriptTrigger(
            send: { @MainActor in await calls.send() },
            pull: { @MainActor in calls.silentPulls += 1 },
            onActive: { calls.active() }, sleep: { try await clock.sleep($0) }
        )
        triggers.append(trigger)
        return trigger
    }

    /// Wie `make`, dazu das gezählte Abholen (Issue #293).
    private func makeWithPull(_ calls: Calls, _ clock: FakeClock) -> TranscriptTrigger {
        let trigger = TranscriptTrigger(
            send: { @MainActor in await calls.send() }, pull: { @MainActor in await calls.pull() }, onActive: { calls.active() },
            sleep: { try await clock.sleep($0) }
        )
        triggers.append(trigger)
        return trigger
    }

    /// Die erste Runde nach dem Start: senden, danach abholen.
    private static let firstRound = ["send", "sent", "pull", "pulled"]

    private func startedWithPull(_ calls: Calls, _ clock: FakeClock) async throws -> TranscriptTrigger {
        let trigger = makeWithPull(calls, clock)
        trigger.start()
        try await waitUntil("Sendung und Abholen beim Start") { calls.trace == Self.firstRound }
        return trigger
    }

    /// Der echte Startweg mit eigener Ablage und fester Kennung statt App-Gruppe und Schlüsselbund.
    private func startForApp(_ account: AccountState?) -> TranscriptTrigger? {
        let id = deviceID
        return TranscriptTrigger.startForApp(
            container: container, account: account, ledger: OrderLedger(defaults: defaults), device: { id }
        )
    }

    /// Nur die Aufrufe an `app/transcript`: mit Sitzung folgt auf die Sendung ein `claim` (Issue #293).
    private func transcripts(_ wire: AccountWire) async -> [URLRequest] {
        await wire.requests.filter { $0.url?.path() == "/app/transcript" }
    }

    private func started(_ calls: Calls, _ clock: FakeClock) async throws -> TranscriptTrigger {
        let trigger = make(calls, clock)
        trigger.start()
        try await waitUntil("Sendung und Abholen beim Start") { calls.trace == ["send", "sent"] && calls.silentPulls == 1 }
        return trigger
    }

    private func becomeActive() {
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    private func postSave() {
        NotificationCenter.default.post(name: ModelContext.didSave, object: nil)
    }

    /// Wartet mit Frist auf eine Bedingung, nie mit fester langer Pause.
    private func waitUntil(
        _ what: String, timeout: Duration = .seconds(3), line: UInt = #line, _ condition: @MainActor () -> Bool
    ) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while !condition() {
            guard clock.now < deadline else { return XCTFail("Frist abgelaufen: \(what)", line: line) }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    /// Lang genug, dass ein noch ausstehender Aufruf gekommen wäre.
    private func settle(_ duration: Duration = .milliseconds(250)) async throws {
        try await Task.sleep(for: duration)
    }

    private func count(_ wire: AccountWire) async -> Int { await wire.requests.count }

    // MARK: A5-T19 – Start

    func testA5T19_StartSendsOnceAndASecondStartChangesNothing() async throws {
        let calls = Calls(), clock = FakeClock()
        let trigger = make(calls, clock)
        try await settle()
        XCTAssertEqual(calls.trace, [], "Erzeugen sendet nichts")
        trigger.start()
        try await waitUntil("Sendung beim Start") { calls.trace == ["send", "sent"] }
        trigger.start()
        try await settle()
        XCTAssertEqual(calls.trace, ["send", "sent"])
        XCTAssertEqual(clock.requested, [], "der Start wartet nicht")
        postSave()
        try await waitUntil("Warten nach dem Speichern") { clock.waiting == 1 }
        try await settle()
        XCTAssertEqual(clock.requested.count, 1, "zweiter start() hat zweite Beobachter angemeldet")
    }

    // MARK: A5-T20 – Speichern entprellt

    func testA5T20_SavesAreDebouncedIntoOneSendAfterTheLastOne() async throws {
        let calls = Calls(), clock = FakeClock()
        _ = try await started(calls, clock)
        for _ in 0..<5 { postSave() }
        try await waitUntil("ein offenes Warten") { clock.waiting == 1 && clock.requested.count >= 1 }
        try await settle()
        XCTAssertEqual(clock.waiting, 1)
        XCTAssertEqual(Set(clock.requested), [.seconds(2)], "Entprellzeit ist nicht 2 s")
        XCTAssertEqual(calls.sends, 1, "gesendet vor Ablauf der Entprellzeit")
        clock.fire()
        try await waitUntil("Sendung nach Ablauf") { calls.finished == 2 }
        try await settle()
        XCTAssertEqual(calls.sends, 2)
        XCTAssertEqual(clock.waiting, 0)

        // Eine neue Mitteilung vor Ablauf verschiebt die Sendung: das alte Warten wird abgebrochen.
        postSave()
        try await waitUntil("Warten") { clock.waiting == 1 }
        let requestsBefore = clock.requested.count, cancelledBefore = clock.cancelled
        postSave()
        try await waitUntil("neues Warten ersetzt das alte") {
            clock.requested.count == requestsBefore + 1 && clock.cancelled == cancelledBefore + 1 && clock.waiting == 1
        }
        XCTAssertEqual(calls.sends, 2)
        clock.fire()
        try await waitUntil("Sendung nach dem verschobenen Ablauf") { calls.finished == 3 }
        try await settle()
        XCTAssertEqual(calls.sends, 3)
        XCTAssertFalse(calls.overlapped)
    }

    // MARK: A5-T21 – nie zwei Sendungen zugleich, eine wird nachgeholt

    func testA5T21_TriggersDuringASendLeadToExactlyOneMoreRightAfterIt() async throws {
        let calls = Calls(), clock = FakeClock()
        calls.holdNext = true
        let trigger = make(calls, clock)
        trigger.start()
        try await waitUntil("erste Sendung läuft") { calls.trace == ["send"] }
        becomeActive()
        becomeActive()
        try await settle()
        XCTAssertEqual(calls.sends, 1, "zweite Sendung begann während der ersten")
        calls.release()
        try await waitUntil("nachgeholte Sendung") { calls.finished == 2 }
        try await settle()
        XCTAssertEqual(calls.trace.filter { $0 != "active" }, ["send", "sent", "send", "sent"])
        XCTAssertFalse(calls.overlapped)
        XCTAssertEqual(clock.requested, [], "die nachgeholte Sendung wurde entprellt")
    }

    // MARK: A5-T22 – Vordergrund: erst onActive, dann sofort senden

    func testA5T22_BecomingActiveCallsOnActiveBeforeSendingAndNothingElseDoes() async throws {
        let calls = Calls(), clock = FakeClock()
        let trigger = try await started(calls, clock)
        becomeActive()
        try await waitUntil("Sendung nach Vordergrund") { calls.finished == 2 }
        XCTAssertEqual(calls.trace, ["send", "sent", "active", "send", "sent"])
        XCTAssertEqual(clock.requested, [], "der Wechsel in den Vordergrund wartet nicht")

        postSave()
        try await waitUntil("Warten nach Speichern") { clock.waiting == 1 }
        clock.fire()
        try await waitUntil("Sendung nach Speichern") { calls.finished == 3 }
        trigger.handleCloudEvent(type: .import, succeeded: true, endDate: Date())
        try await waitUntil("Warten nach Import") { clock.waiting == 1 }
        clock.fire()
        try await waitUntil("Sendung nach Import") { calls.finished == 4 }
        XCTAssertEqual(calls.trace.filter { $0 == "active" }.count, 1, "onActive bei Speichern oder Import gerufen")
    }

    // MARK: A5-T23 – nur ein beendeter, erfolgreicher Import löst aus

    func testA5T23_OnlyAFinishedSuccessfulImportTriggers() async throws {
        let calls = Calls(), clock = FakeClock()
        let trigger = try await started(calls, clock)
        let end = Date()
        trigger.handleCloudEvent(type: .import, succeeded: true, endDate: nil)
        trigger.handleCloudEvent(type: .import, succeeded: false, endDate: end)
        trigger.handleCloudEvent(type: .export, succeeded: true, endDate: end)
        trigger.handleCloudEvent(type: .setup, succeeded: true, endDate: end)
        try await settle()
        XCTAssertEqual(clock.requested, [])
        XCTAssertEqual(calls.sends, 1)
        trigger.handleCloudEvent(type: .import, succeeded: true, endDate: end)
        try await waitUntil("Warten nach Import") { clock.waiting == 1 }
        XCTAssertEqual(calls.sends, 1)
        clock.fire()
        try await waitUntil("Sendung nach Import") { calls.finished == 2 }
    }

    // MARK: A5-T24 – ein echtes save() feuert ModelContext.didSave (AC-1a)

    /// Schlägt dieser Test fehl, wird angehalten und berichtet; kein Ausweichen auf den Core-Data-Stringnamen.
    func testA5T24_ARealSaveOnAnInMemoryContainerTriggers() async throws {
        let calls = Calls(), clock = FakeClock()
        _ = try await started(calls, clock)
        XCTAssertEqual(clock.requested, [])
        try TranscriptFixtures.addItem("Milch", to: container)
        try await waitUntil("ModelContext.didSave nach echtem save()") { clock.waiting == 1 }
        clock.fire()
        try await waitUntil("Sendung nach dem Speichern") { calls.finished == 2 }
        XCTAssertEqual(calls.sends - 1, 1, "das Speichern löst genau eine Sendung aus")
    }

    // MARK: A5-T25 – Fehlschlag wird beim nächsten Auslöser nachgeholt, ohne zu blockieren (AC-2)

    func testA5T25_AFailedSendIsCaughtUpByTheNextTriggerWithoutWaiting() async throws {
        try TranscriptFixtures.addItem("Milch", to: container)
        let (account, _, wire) = TranscriptFixtures.account([.status(503), .status(204)])
        let sender = TranscriptSender(account: account, container: container, now: { Date() }, calendar: .current)
        let clock = FakeClock()
        var endings: [TranscriptSender.Ending] = []
        let trigger = TranscriptTrigger(
            send: { endings.append(await sender.send()) }, sleep: { try await clock.sleep($0) }
        )
        triggers.append(trigger)
        trigger.start()
        try await waitUntil("erste Sendung") { endings.count == 1 }
        XCTAssertEqual(endings, [.stopped(.serverError)])
        try await settle()
        var sent = await count(wire)
        XCTAssertEqual(sent, 1, "der Fehlschlag wurde in einer Schleife wiederholt")
        becomeActive()
        try await waitUntil("zweite Sendung") { endings.count == 2 }
        XCTAssertEqual(endings, [.stopped(.serverError), .done])
        sent = await count(wire)
        XCTAssertEqual(sent, 2)
        XCTAssertEqual(clock.requested, [], "zwischen Fehlschlag und Nachholen wurde gewartet")
        XCTAssertEqual(account.status, .signedIn)
    }

    // MARK: A5-T26 bis A5-T29 – der echte Startweg der App

    func testA5T26_WithoutAnAccountNothingIsStarted() async throws {
        XCTAssertNil(TranscriptTrigger.startForApp(container: container, account: nil))
        try TranscriptFixtures.addItem("Milch", to: container)
        becomeActive()
        try await settle()
        // Es wurde keine Instanz gehalten: der nächste Start mit Kontozustand bekommt eine frische.
        let (account, _, wire) = TranscriptFixtures.account([], token: nil)
        let trigger = try XCTUnwrap(TranscriptTrigger.startForApp(container: container, account: account))
        triggers.append(trigger)
        try await settle()
        let sent = await count(wire)
        XCTAssertEqual(sent, 0)
    }

    func testA5T27_SignedOutAccountStartsObserversButNeverSends() async throws {
        let (account, _, wire) = TranscriptFixtures.account([.status(204), .status(204)], token: nil)
        let trigger = try XCTUnwrap(TranscriptTrigger.startForApp(container: container, account: account))
        triggers.append(trigger)
        try TranscriptFixtures.addItem("Milch", to: container)
        becomeActive()
        try await settle(.milliseconds(2600))
        let sent = await count(wire)
        XCTAssertEqual(sent, 0)
        XCTAssertEqual(account.status, .signedOut)

        // stop() meldet ab und gibt die gehaltene Instanz frei.
        trigger.stop()
        let (other, _, otherWire) = TranscriptFixtures.account([], token: nil)
        let second = try XCTUnwrap(TranscriptTrigger.startForApp(container: container, account: other))
        triggers.append(second)
        XCTAssertFalse(second === trigger, "stop() hat die statische Instanz nicht freigegeben")
        let otherSent = await count(otherWire)
        XCTAssertEqual(otherSent, 0)
    }

    func testA5T28_SignedInAccountSendsTheTranscriptOnceAtStart() async throws {
        try TranscriptFixtures.addItem("Milch", to: container)
        let (account, _, wire) = TranscriptFixtures.account([.status(204), .status(204)])
        let trigger = try XCTUnwrap(startForApp(account))
        triggers.append(trigger)
        var sent = 0
        for _ in 0..<500 where sent == 0 {
            try await Task.sleep(for: .milliseconds(10))
            sent = await transcripts(wire).count
        }
        try await settle()
        // Gezählt werden nur Aufrufe an `app/transcript`; der `claim` danach bekommt 204 (Issue #293).
        let requests = await transcripts(wire)
        XCTAssertEqual(requests.count, 1)
        let request = try XCTUnwrap(requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path(), "/app/transcript")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer T1")
        let transcript = try ClaudeTranscript.decode(try XCTUnwrap(request.httpBody))
        XCTAssertEqual(transcript.items.map(\.name), ["Milch"])
    }

    func testA5T29_StartForAppIsIdempotent() async throws {
        try TranscriptFixtures.addItem("Milch", to: container)
        let (account, _, wire) = TranscriptFixtures.account([.status(204), .status(204), .status(204), .status(204)])
        let (other, _, otherWire) = TranscriptFixtures.account([.status(204), .status(204)])
        let first = try XCTUnwrap(startForApp(account))
        triggers.append(first)
        // Gezählt werden nur Aufrufe an `app/transcript`; der `claim` nach der ersten Sendung bekommt 204 (Issue #293).
        var sent = 0
        for _ in 0..<500 where sent == 0 {
            try await Task.sleep(for: .milliseconds(10))
            sent = await transcripts(wire).count
        }
        XCTAssertEqual(sent, 1)

        let again = try XCTUnwrap(startForApp(account))
        let withOther = try XCTUnwrap(startForApp(other))
        triggers += [again, withOther]
        XCTAssertTrue(again === first)
        XCTAssertTrue(withOther === first)
        try await settle()
        sent = await transcripts(wire).count
        XCTAssertEqual(sent, 1, "zweiter Start-Aufruf")

        // Ein save() löst genau eine Sendung aus (echte Entprellzeit von 2 s).
        try TranscriptFixtures.addItem("Brot", to: container)
        for _ in 0..<500 where sent == 1 {
            try await Task.sleep(for: .milliseconds(10))
            sent = await transcripts(wire).count
        }
        try await settle(.milliseconds(600))
        sent = await transcripts(wire).count
        XCTAssertEqual(sent, 2, "ein save() löste nicht genau eine Sendung aus")
        let otherSent = await count(otherWire)
        XCTAssertEqual(otherSent, 0, "der zweite Kontozustand wurde benutzt")
    }

    // MARK: A6-T33 bis A6-T36 – senden, danach abholen (Issue #293, Spec docs/specs/services/claude-auftraege-abholen.md)

    func testA6T33_StartSendsFirstAndPullsOnlyAfterTheSendHasEnded() async throws {
        let calls = Calls(), clock = FakeClock()
        calls.holdNext = true
        let trigger = makeWithPull(calls, clock)
        try await settle()
        XCTAssertEqual(calls.trace, [], "Erzeugen sendet nichts und holt nichts ab")
        trigger.start()
        try await waitUntil("Sendung läuft") { calls.trace == ["send"] }
        try await settle()
        XCTAssertEqual(calls.trace, ["send"], "das Abholen begann vor dem Ende der Sendung")
        calls.release()
        try await waitUntil("Abholen nach der Sendung") { calls.trace == Self.firstRound }
        trigger.start()
        try await settle()
        XCTAssertEqual(calls.trace, Self.firstRound)
        XCTAssertFalse(calls.overlapped, "Senden und Abholen liefen zugleich")
        XCTAssertEqual(clock.requested, [], "der Start wartet nicht")
    }

    func testA6T34_BecomingActiveCallsOnActiveThenSendsThenPulls() async throws {
        let calls = Calls(), clock = FakeClock()
        _ = try await startedWithPull(calls, clock)
        becomeActive()
        try await waitUntil("Runde nach Vordergrund") { calls.pulled == 2 }
        try await settle()
        XCTAssertEqual(calls.trace, Self.firstRound + ["active"] + Self.firstRound)
        XCTAssertFalse(calls.overlapped)
        XCTAssertEqual(clock.requested, [], "der Wechsel in den Vordergrund wartet nicht")
    }

    func testA6T35_SavesAndImportsSendButNeverPull() async throws {
        let calls = Calls(), clock = FakeClock()
        let trigger = try await startedWithPull(calls, clock)
        for _ in 0..<5 { postSave() }
        try await waitUntil("ein offenes Warten") { clock.waiting == 1 }
        try await settle()
        XCTAssertEqual(calls.sends, 1, "gesendet vor Ablauf der Entprellzeit")
        clock.fire()
        try await waitUntil("Sendung nach dem Speichern") { calls.finished == 2 }
        try await settle()
        XCTAssertEqual(calls.sends, 2, "fünf Speichern lösten nicht genau eine Sendung aus")

        trigger.handleCloudEvent(type: .import, succeeded: true, endDate: Date())
        try await waitUntil("Warten nach Import") { clock.waiting == 1 }
        clock.fire()
        try await waitUntil("Sendung nach Import") { calls.finished == 3 }
        try await settle()
        XCTAssertEqual(calls.sends, 3)
        XCTAssertEqual(calls.pulls, 1, "Speichern oder Import haben abgeholt")
        XCTAssertEqual(calls.trace, Self.firstRound + ["send", "sent", "send", "sent"])
    }

    func testA6T36_ActiveDuringASendLeadsToExactlyOneMoreRoundWithPull() async throws {
        let calls = Calls(), clock = FakeClock()
        _ = try await startedWithPull(calls, clock)
        // Eine Sendung nach dem Speichern läuft (sie selbst holt nicht ab); währenddessen kommt der Vordergrund.
        postSave()
        try await waitUntil("Warten nach dem Speichern") { clock.waiting == 1 }
        calls.holdNext = true
        clock.fire()
        try await waitUntil("Sendung läuft") { calls.sends == 2 }
        becomeActive()
        becomeActive()
        try await settle()
        XCTAssertEqual(calls.sends, 2, "zweite Sendung begann während der ersten")
        XCTAssertEqual(calls.pulls, 1, "abgeholt während der Sendung")
        calls.release()
        try await waitUntil("nachgeholte Runde") { calls.pulled == 2 }
        try await settle()
        XCTAssertEqual(
            calls.trace.filter { $0 != "active" }, Self.firstRound + ["send", "sent"] + Self.firstRound,
            "nach dem Ende folgt genau eine Runde send, pull"
        )
        XCTAssertFalse(calls.overlapped)
        XCTAssertEqual(clock.requested.count, 1, "die nachgeholte Runde wurde entprellt")
    }

    func testA6T36b_ASaveDuringThePullLeadsToExactlyOneMoreSendWithoutPull() async throws {
        let calls = Calls(), clock = FakeClock()
        calls.holdNextPull = true
        let trigger = makeWithPull(calls, clock)
        trigger.start()
        try await waitUntil("Abholen läuft") { calls.trace == ["send", "sent", "pull"] }
        postSave()
        try await settle()
        XCTAssertEqual(calls.trace, ["send", "sent", "pull"], "gesendet während des Abholens")
        XCTAssertEqual(clock.requested, [], "der Auslöser während des Laufs wurde entprellt statt gemerkt")
        calls.releasePull()
        try await waitUntil("nachgeholte Sendung") { calls.finished == 2 }
        try await settle()
        XCTAssertEqual(calls.trace, Self.firstRound + ["send", "sent"], "nach dem Ende folgt genau eine Sendung ohne pull")
        XCTAssertFalse(calls.overlapped)
        XCTAssertEqual(clock.requested, [], "die nachgeholte Sendung wurde entprellt")
    }

    func testA6T36c_APullThatSavesItselfEndsAfterExactlyOneMoreSend() async throws {
        let calls = Calls(), clock = FakeClock()
        var saved = 0
        calls.pullAction = { [unowned self] in
            saved += 1
            try? TranscriptFixtures.addItem("Artikel \(saved)", to: self.container)
        }
        let trigger = makeWithPull(calls, clock)
        trigger.start()
        try await waitUntil("Sendung nach dem speichernden Abholen") { calls.finished == 2 }
        try await settle(.milliseconds(500))
        XCTAssertEqual(calls.trace, Self.firstRound + ["send", "sent"], "die Folge endet nicht nach genau einer Sendung")
        XCTAssertEqual(saved, 1, "es wurde ein zweites Mal abgeholt (Schleife)")
        XCTAssertEqual(clock.requested, [], "die Sendung nach dem Ausführen wurde entprellt")
        XCTAssertEqual(clock.waiting, 0)
        XCTAssertFalse(calls.overlapped)
    }

    // MARK: A8-T20, A8-T21 – der Weckruf: senden, dann abholen (Issue #295, Spec docs/specs/services/claude-geraet-weckruf.md)

    /// Hält fest, ob `wake()` zurückgekehrt ist und wie die Spur in diesem Moment aussah.
    @MainActor final class WakeReturn {
        var returned = false
        var traceAtReturn: [String] = []
    }

    func testA8T20_WakeSendsThenPullsAndReturnsOnlyAfterwards() async throws {
        let calls = Calls(), clock = FakeClock()
        let trigger = try await startedWithPull(calls, clock)
        await trigger.wake()
        XCTAssertEqual(calls.trace, Self.firstRound + Self.firstRound, "wake kehrte vor dem Ende von send und pull zurück")
        try await settle()
        XCTAssertEqual(calls.trace, Self.firstRound + Self.firstRound, "nach wake lief noch etwas")
        XCTAssertFalse(calls.overlapped)
        XCTAssertEqual(clock.requested, [], "der Weckruf wartet nicht auf die Entprellzeit")
    }

    func testA8T20_WakeWorksWithoutAStartedTrigger() async throws {
        let calls = Calls(), clock = FakeClock()
        let trigger = makeWithPull(calls, clock)
        await trigger.wake()
        XCTAssertEqual(calls.trace, Self.firstRound)
        XCTAssertFalse(calls.overlapped)
    }

    func testA8T21_WakeDuringARunningSendWaitsAndLeadsToExactlyOneMoreRoundWithPull() async throws {
        let calls = Calls(), clock = FakeClock()
        let trigger = try await startedWithPull(calls, clock)
        // Eine Sendung nach dem Speichern läuft (sie selbst holt nicht ab); währenddessen kommt der Weckruf.
        postSave()
        try await waitUntil("Warten nach dem Speichern") { clock.waiting == 1 }
        calls.holdNext = true
        clock.fire()
        try await waitUntil("Sendung läuft") { calls.sends == 2 }
        let done = WakeReturn()
        let waker = Task { @MainActor in
            await trigger.wake()
            done.traceAtReturn = calls.trace
            done.returned = true
        }
        try await settle()
        XCTAssertEqual(calls.sends, 2, "eine zweite Sendung begann während der ersten")
        XCTAssertEqual(calls.pulls, 1, "abgeholt während der Sendung")
        XCTAssertFalse(done.returned, "wake kehrte während der laufenden Sendung zurück")
        calls.release()
        try await waitUntil("wake kehrt zurück") { done.returned }
        await waker.value
        let expected = Self.firstRound + ["send", "sent"] + Self.firstRound
        XCTAssertEqual(done.traceAtReturn, expected, "wake kehrte nicht genau nach der einen weiteren Runde zurück")
        try await settle()
        XCTAssertEqual(calls.trace, expected, "es folgte mehr als genau eine Runde (Schleife)")
        XCTAssertFalse(calls.overlapped, "zwei Läufe zugleich")
    }

    func testA8T21_WakeDuringARunningPullWaitsForOneMoreFullRound() async throws {
        let calls = Calls(), clock = FakeClock()
        calls.holdNextPull = true
        let trigger = makeWithPull(calls, clock)
        trigger.start()
        try await waitUntil("Abholen läuft") { calls.trace == ["send", "sent", "pull"] }
        let done = WakeReturn()
        let waker = Task { @MainActor in
            await trigger.wake()
            done.traceAtReturn = calls.trace
            done.returned = true
        }
        try await settle()
        XCTAssertEqual(calls.trace, ["send", "sent", "pull"], "gesendet während des Abholens")
        XCTAssertFalse(done.returned)
        calls.releasePull()
        try await waitUntil("wake kehrt zurück") { done.returned }
        await waker.value
        XCTAssertEqual(done.traceAtReturn, Self.firstRound + Self.firstRound)
        try await settle()
        XCTAssertEqual(calls.trace, Self.firstRound + Self.firstRound, "es folgte mehr als genau eine Runde")
        XCTAssertFalse(calls.overlapped)
        XCTAssertEqual(clock.requested, [])
    }
}
