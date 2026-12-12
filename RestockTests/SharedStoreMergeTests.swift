import XCTest
import SwiftData
import CloudKit
@testable import Restock

/// Merge-Logik geteilter Läden ohne CloudKit (Issue #98, Durchgang 4).
///
/// Teil A prüft `SyncCoordinator.apply` (Remote-Stand auf lokalen Laden), Teil B den Push-Merge
/// `SharedStoreService.mergeIntoRecord`/`merge` mit einem echten, aber nie hochgeladenen `CKRecord`.
///
/// OFFENE GRENZE: Echtes Teilen mit zweitem iCloud-Konto, Einladung/Annahme, stille Push-
/// Benachrichtigung, serverseitige Rechte der `publicCloudDatabase` und die Wiederholung nach
/// `serverRecordChanged` in `syncToCloud` sind hier NICHT geprüft — dafür braucht es zwei angemeldete
/// iCloud-Konten auf echten Geräten; Simulator und CI haben das nicht.
@MainActor
final class SharedStoreMergeTests: XCTestCase {

    private var container: ModelContainer!
    private var context: ModelContext!
    private var shareIDs: [String] = []
    private var storeIDs: [UUID] = []
    private var originalContext: ModelContext?

    private let t1 = Date(timeIntervalSince1970: 1_000_000)
    private let t2 = Date(timeIntervalSince1970: 2_000_000)
    private let t3 = Date(timeIntervalSince1970: 3_000_000)
    private var service: SharedStoreService { SharedStoreService.shared }

    override func setUpWithError() throws {
        // Reste eines vorherigen Tests (gleich welcher Reihenfolge) oder Laufs fallen hier auf.
        // Sie werden danach entfernt, damit ein einmaliger Fehler nicht jeden Folgelauf rot färbt.
        let leftovers = Self.utSyncKeys()
        XCTAssertEqual(leftovers, [], "Sync-Schlüssel eines früheren Tests wurden nicht aufgeräumt")
        leftovers.forEach(UserDefaults.standard.removeObject(forKey:))
        let schema = Schema(versionedSchema: SchemaV1.self)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        container = try ModelContainer(for: schema, configurations: config)
        context = ModelContext(container)
        originalContext = SyncCoordinator.shared.modelContext
        SyncCoordinator.shared.modelContext = context
    }

    override func tearDown() {
        SyncCoordinator.shared.modelContext = originalContext
        removeSyncKeys()
        XCTAssertEqual(Self.utSyncKeys(), [], "tearDown hat Sync-Schlüssel stehen lassen")
        container = nil
        context = nil
    }

    // MARK: - Teil A: SyncCoordinator.apply

    func testApplyAddsMembersWithoutDuplicates() async {
        let store = makeStore()
        store.addMember("Anna")
        await SyncCoordinator.shared.apply(items: [], members: ["Anna", "Ben", " "], modifiedAt: nil, to: store)
        XCTAssertEqual(store.members, ["Anna", "Ben"])
    }

    func testApplyMergesCategoriesAssignmentsAndPrices() async {
        let store = makeStore()
        store.customCategoryEntries = [
            "A": CustomCategoryEntry(emoji: "🥫", date: t1),
            "B": CustomCategoryEntry(emoji: "🍞", date: t3),
        ]
        store.categoryAssignmentEntries = [
            "feta": CategoryAssignmentEntry(category: "A", date: t1),
            "brot": CategoryAssignmentEntry(category: "B", date: t3),
        ]
        store.learnedPrices = ["milch": 1.0, "brot": 3.0]
        store.learnedPriceDates = ["milch": t1, "brot": t3]
        store.learnedPriceUnits = ["milch": "stk", "brot": "stk"]

        await SyncCoordinator.shared.apply(
            items: [], members: [],
            prices: ["milch": 2.0, "brot": 9.0, "käse": 4.0],
            priceDates: ["milch": t2, "brot": t2, "käse": t2],
            priceUnits: ["milch": "stk", "brot": "stk", "käse": "g"],
            categories: [
                "A": CustomCategoryEntry(emoji: "🧀", date: t2),
                "B": CustomCategoryEntry(emoji: "🥖", date: t2),
            ],
            assignments: [
                "feta": CategoryAssignmentEntry(category: "B", date: t2),
                "brot": CategoryAssignmentEntry(category: "A", date: t2),
            ],
            modifiedAt: nil, to: store
        )

        XCTAssertEqual(store.customCategoryEntries["A"]?.emoji, "🧀", "neuerer Remote-Stand gewinnt")
        XCTAssertEqual(store.customCategoryEntries["B"]?.emoji, "🍞", "neuerer lokaler Stand bleibt")
        XCTAssertEqual(store.categoryAssignmentEntries["feta"]?.category, "B")
        XCTAssertEqual(store.categoryAssignmentEntries["brot"]?.category, "B")
        XCTAssertEqual(store.learnedPrices["milch"], 2.0)
        XCTAssertEqual(store.learnedPrices["brot"], 3.0)
        XCTAssertEqual(store.learnedPrices["käse"], 4.0)
        XCTAssertEqual(store.learnedPriceUnits["käse"], "g")
    }

    func testApplyDeletesOnlyTombstonedItems() async throws {
        let store = makeStore()
        let deleted = makeItem(in: store, name: "Weg")
        let kept = makeItem(in: store, name: "Bleibt, fehlt nur remote")
        await SyncCoordinator.shared.apply(items: [], members: [], deletedIDs: [deleted.id], modifiedAt: nil, to: store)
        let names = try context.fetch(FetchDescriptor<ShoppingItem>()).map(\.name)
        XCTAssertEqual(names, [kept.name])
    }

    func testApplyLastWriteWinsPerItem() async {
        let store = makeStore()
        let item = makeItem(in: store, name: "Alt")
        item.lastModified = t2

        await SyncCoordinator.shared.apply(
            items: [remoteItem(id: item.id, name: "Älter", isCompleted: true, lastModified: t1)],
            members: [], modifiedAt: nil, to: store)
        XCTAssertEqual(item.name, "Alt", "älterer Remote-Stand ändert nichts")
        XCTAssertFalse(item.isCompleted)

        await SyncCoordinator.shared.apply(
            items: [remoteItem(id: item.id, name: "Neu", quantity: "3", unit: "kg", isCompleted: true,
                               isUrgent: true, note: "Notiz", assignedTo: "Ben", addedBy: "Anna",
                               completedBy: "Ben", lastModified: t3, hasPhoto: true)],
            members: [], modifiedAt: nil, to: store)
        XCTAssertEqual(item.name, "Neu")
        XCTAssertEqual(item.quantity, "3")
        XCTAssertEqual(item.unit, "kg")
        XCTAssertTrue(item.isCompleted)
        XCTAssertTrue(item.isUrgent)
        XCTAssertEqual(item.note, "Notiz")
        XCTAssertEqual(item.assignedTo, "Ben")
        XCTAssertEqual(item.addedBy, "Anna")
        XCTAssertEqual(item.completedBy, "Ben")
        XCTAssertEqual(item.lastModified, t3)
        XCTAssertTrue(item.hasPhoto)
    }

    func testApplyCreatesUnknownRemoteItemWithSenderCategory() async throws {
        let store = makeStore()
        // Lokal ist für „Feta“ eine eigene Kategorie gemerkt; die des Absenders muss trotzdem gelten.
        store.customCategoryEmojis["Kühltheke"] = "🧊"
        store.categoryAssignments[ShoppingRoute.itemKey("Feta")] = "Kühltheke"
        let id = UUID()

        await SyncCoordinator.shared.apply(
            items: [remoteItem(id: id, name: "Feta", category: "Milchprodukte", categoryManuallySet: true,
                               addedBy: "Anna", lastModified: t2)],
            members: [], modifiedAt: nil, to: store)

        let created = try XCTUnwrap(context.fetch(FetchDescriptor<ShoppingItem>()).first)
        XCTAssertEqual(created.id, id)
        XCTAssertEqual(created.name, "Feta")
        XCTAssertEqual(created.category, "Milchprodukte")
        XCTAssertTrue(created.categoryManuallySet)
        XCTAssertEqual(created.addedBy, "Anna")
        XCTAssertEqual(created.lastModified, t2)
    }

    /// #346 / AC-1, AC-5 und #364 / AC-1, AC-2 (T1): Was ein anderes Mitglied abhakt, steht mit dem Zeitpunkt des Abhakens
    /// unter „kürzlich erledigt“ der Abschrift und zählt jetzt auch im sichtbaren Fortschritt der App mit.
    /// `recentlyCompletedItems` rechnet mit der echten Uhr (Fenster 3600 s), die Zeiten liegen deshalb deutlich darin.
    func testRemoteCheckOffReachesClaudeTranscript() async throws {
        let store = makeStore()
        let now = Date(timeIntervalSince1970: (Date().timeIntervalSince1970).rounded(.down))
        let known = makeItem(in: store, name: "Milch")
        known.lastModified = now.addingTimeInterval(-7200)
        let newID = UUID(), milkAt = now.addingTimeInterval(-3000), breadAt = now.addingTimeInterval(-1800)

        await SyncCoordinator.shared.apply(
            items: [remoteItem(id: known.id, name: "Milch", isCompleted: true, completedBy: "Ben", lastModified: milkAt),
                    remoteItem(id: newID, name: "Brot", isCompleted: true, completedBy: "Ben", lastModified: breadAt)],
            members: [], modifiedAt: nil, to: store)

        let made = try transcript(of: store, now: now)
        XCTAssertEqual(made.recentlyCompleted.map(\.id), [newID.uuidString, known.id.uuidString])
        XCTAssertEqual(made.recentlyCompleted.map(\.completedAt), [breadAt, milkAt])
        XCTAssertEqual(made.items.map(\.name), [])
        XCTAssertEqual(Set(store.recentlyCompletedItems.map(\.name)), ["Brot", "Milch"],
                       "fremde Haken fehlen im sichtbaren Fortschritt der App")
    }

    /// #364 / AC-1 (T2): Hakt ein Fremder einen lokal offenen Artikel ab, gilt seine Absenderzeit als Datum.
    func testRemoteCheckOffOfOpenItemSetsSenderDate() async {
        let store = makeStore()
        let now = Date(timeIntervalSince1970: (Date().timeIntervalSince1970).rounded(.down))
        let item = makeItem(in: store, name: "Milch")
        item.lastModified = now.addingTimeInterval(-7200)
        let checkedAt = now.addingTimeInterval(-600)

        await SyncCoordinator.shared.apply(
            items: [remoteItem(id: item.id, name: "Milch", isCompleted: true, completedBy: "Ben", lastModified: checkedAt)],
            members: [], modifiedAt: nil, to: store)

        XCTAssertTrue(item.isCompleted)
        XCTAssertEqual(item.completedDate, checkedAt)
    }

    /// #364 / AC-2 (T3): Ein unbekannter, schon abgehakter fremder Artikel bekommt die Absenderzeit, ein neuer offener keins.
    func testRemoteNewItemsGetDateOnlyWhenCompleted() async throws {
        let store = makeStore()
        let now = Date(timeIntervalSince1970: (Date().timeIntervalSince1970).rounded(.down))
        let doneID = UUID(), openID = UUID(), doneAt = now.addingTimeInterval(-900)

        await SyncCoordinator.shared.apply(
            items: [remoteItem(id: doneID, name: "Brot", isCompleted: true, completedBy: "Ben", lastModified: doneAt),
                    remoteItem(id: openID, name: "Käse", lastModified: now.addingTimeInterval(-800))],
            members: [], modifiedAt: nil, to: store)

        let items = try context.fetch(FetchDescriptor<ShoppingItem>())
        let done = try XCTUnwrap(items.first { $0.id == doneID })
        let open = try XCTUnwrap(items.first { $0.id == openID })
        XCTAssertEqual(done.completedDate, doneAt)
        XCTAssertNil(open.completedDate)
    }

    /// #364 / AC-3 (T4): Eine vorgehende Absenderuhr erzeugt nie ein Datum in der Zukunft; höchstens „jetzt“.
    func testRemoteCheckOffFromFutureClockIsClampedToNow() async throws {
        let store = makeStore()
        let item = makeItem(in: store, name: "Milch")
        item.lastModified = Date().addingTimeInterval(-7200)
        let before = Date()

        await SyncCoordinator.shared.apply(
            items: [remoteItem(id: item.id, name: "Milch", isCompleted: true, completedBy: "Ben",
                               lastModified: before.addingTimeInterval(7200))],
            members: [], modifiedAt: nil, to: store)
        let after = Date()

        let date = try XCTUnwrap(item.completedDate, "fremder Haken ohne Datum")
        XCTAssertGreaterThanOrEqual(date, before)
        XCTAssertLessThanOrEqual(date, after, "Datum liegt in der Zukunft")
    }

    /// #364 / AC-4 (T5): Liegt die Absenderzeit vor dem jüngsten eigenen Kaufdatensatz, kommt das Datum 1 ms danach;
    /// ein späteres Zurücknehmen auf diesem Gerät löscht den eigenen Datensatz deshalb nicht.
    func testRemoteCheckOffWithLaggingClockKeepsOwnPurchaseRecordOnUndo() async throws {
        let store = makeStore()
        let now = Date(timeIntervalSince1970: (Date().timeIntervalSince1970).rounded(.down))
        let item = makeItem(in: store, name: "Milch")
        let record = PurchaseRecord(itemName: "Milch", storeName: store.name)
        record.date = now.addingTimeInterval(-300)
        record.item = item
        context.insert(record)
        item.purchaseRecords = [record]
        item.lastModified = now.addingTimeInterval(-7200)

        await SyncCoordinator.shared.apply(
            items: [remoteItem(id: item.id, name: "Milch", isCompleted: true, completedBy: "Ben",
                               lastModified: now.addingTimeInterval(-3600))],
            members: [], modifiedAt: nil, to: store)
        XCTAssertEqual(item.completedDate, record.date.addingTimeInterval(0.001))

        item.markPending()
        XCTAssertEqual(item.purchaseRecords?.map(\.id), [record.id], "eigener Kaufdatensatz wurde gelöscht")
    }

    /// #364 / AC-5 (T6): Eine Folgeänderung (Notiz) an einem fremd abgehakten Artikel lässt dessen Datum stehen.
    func testRemoteFollowUpEditKeepsRemoteCheckOffDate() async {
        let store = makeStore()
        let now = Date(timeIntervalSince1970: (Date().timeIntervalSince1970).rounded(.down))
        let item = makeItem(in: store, name: "Milch")
        item.lastModified = now.addingTimeInterval(-7200)
        let checkedAt = now.addingTimeInterval(-1200)
        await SyncCoordinator.shared.apply(
            items: [remoteItem(id: item.id, name: "Milch", isCompleted: true, completedBy: "Ben", lastModified: checkedAt)],
            members: [], modifiedAt: nil, to: store)
        XCTAssertEqual(item.completedDate, checkedAt, "Vorbedingung: fremder Haken trägt ein Datum")

        await SyncCoordinator.shared.apply(
            items: [remoteItem(id: item.id, name: "Milch", isCompleted: true, note: "laktosefrei", completedBy: "Ben",
                               lastModified: now.addingTimeInterval(-600))],
            members: [], modifiedAt: nil, to: store)

        XCTAssertEqual(item.note, "laktosefrei")
        XCTAssertEqual(item.completedDate, checkedAt)
    }

    /// #364 / AC-6 (T7): Öffnet ein Fremder einen fremd abgehakten Artikel wieder, verliert er das Datum.
    func testRemoteReopenAfterRemoteCheckOffClearsDate() async {
        let store = makeStore()
        let now = Date(timeIntervalSince1970: (Date().timeIntervalSince1970).rounded(.down))
        let item = makeItem(in: store, name: "Milch")
        item.lastModified = now.addingTimeInterval(-7200)
        let checkedAt = now.addingTimeInterval(-1200)
        await SyncCoordinator.shared.apply(
            items: [remoteItem(id: item.id, name: "Milch", isCompleted: true, completedBy: "Ben", lastModified: checkedAt)],
            members: [], modifiedAt: nil, to: store)
        XCTAssertEqual(item.completedDate, checkedAt, "Vorbedingung: fremder Haken trägt ein Datum")

        await SyncCoordinator.shared.apply(
            items: [remoteItem(id: item.id, name: "Milch", lastModified: now.addingTimeInterval(-600))],
            members: [], modifiedAt: nil, to: store)

        XCTAssertFalse(item.isCompleted)
        XCTAssertNil(item.completedDate)
    }

    /// #364 / AC-5, AC-8 (T8): Altbestand (abgehakt ohne Datum) bleibt bei Folgeänderungen ohne Datum; die Abschrift
    /// nutzt weiter `lastModified`. Regelwächter: heute schon grün, muss grün bleiben.
    func testLegacyCompletedItemWithoutDateStaysWithoutDate() async throws {
        let store = makeStore()
        let now = Date(timeIntervalSince1970: (Date().timeIntervalSince1970).rounded(.down))
        let item = makeItem(in: store, name: "Milch")
        item.isCompleted = true
        item.completedDate = nil
        item.lastModified = now.addingTimeInterval(-7200)
        let editedAt = now.addingTimeInterval(-600)

        await SyncCoordinator.shared.apply(
            items: [remoteItem(id: item.id, name: "Milch", isCompleted: true, note: "Bio", completedBy: "Ben",
                               lastModified: editedAt)],
            members: [], modifiedAt: nil, to: store)

        XCTAssertNil(item.completedDate)
        XCTAssertEqual(try transcript(of: store, now: now).recentlyCompleted.map(\.completedAt), [editedAt])
    }

    /// #346 / AC-4: Öffnet ein anderes Mitglied einen selbst abgehakten Artikel wieder, gilt das eigene alte Datum nicht mehr.
    func testRemoteReopenForgetsOwnCheckOffDate() async throws {
        let store = makeStore()
        let now = Date(timeIntervalSince1970: (Date().timeIntervalSince1970).rounded(.down))
        let item = makeItem(in: store, name: "Milch")
        item.isCompleted = true
        item.completedDate = now.addingTimeInterval(-8 * 86400)
        item.lastModified = now.addingTimeInterval(-8 * 86400)

        await SyncCoordinator.shared.apply(
            items: [remoteItem(id: item.id, name: "Milch", lastModified: now.addingTimeInterval(-7200))],
            members: [], modifiedAt: nil, to: store)
        XCTAssertFalse(item.isCompleted)
        let hourAgo = now.addingTimeInterval(-3600)
        await SyncCoordinator.shared.apply(
            items: [remoteItem(id: item.id, name: "Milch", isCompleted: true, completedBy: "Ben", lastModified: hourAgo)],
            members: [], modifiedAt: nil, to: store)

        XCTAssertEqual(try transcript(of: store, now: now).recentlyCompleted.map(\.completedAt), [hourAgo])
    }

    /// Gegenprobe zu #346: Das Echo des eigenen Abhakens (Stand gleich oder neuer, weiter abgehakt) lässt das eigene Datum stehen.
    func testRemoteEchoKeepsOwnCheckOffDate() async throws {
        let store = makeStore()
        let item = makeItem(in: store, name: "Milch")
        item.isCompleted = true
        item.completedDate = t1
        item.lastModified = t1
        await SyncCoordinator.shared.apply(
            items: [remoteItem(id: item.id, name: "Milch", isCompleted: true, lastModified: t2)],
            members: [], modifiedAt: nil, to: store)
        XCTAssertEqual(item.completedDate, t1)
    }

    func testApplyAdvancesWatermarkOnlyAfterSaveAndWithModifiedAt() async {
        let store = makeStore()
        let shareID = register(shareID: "UT-\(UUID().uuidString)", for: store)
        let before = await service.lastSyncDate(shareID: shareID)
        XCTAssertEqual(before, .distantPast)

        await SyncCoordinator.shared.apply(items: [], members: [], modifiedAt: nil, to: store)
        let afterNil = await service.lastSyncDate(shareID: shareID)
        XCTAssertEqual(afterNil, .distantPast, "ohne modifiedAt (Push-Fall) bleibt der Wasserstand")

        await SyncCoordinator.shared.apply(items: [], members: [], modifiedAt: t2, to: store)
        let afterSave = await service.lastSyncDate(shareID: shareID)
        XCTAssertEqual(afterSave, t2)

        // Reihenfolge: Im Moment des Speicherns (`ModelContext.willSave`) darf der Wasserstand
        // noch nicht vorgerückt sein — sonst bliebe er bei einem fehlschlagenden Save stehen.
        // Ein echter Save-Fehler lässt sich im In-Memory-Kontext ohne Produkteingriff nicht
        // erzeugen; dieser Beobachter fängt das Verschieben von `markSynced` vor `save`.
        // GRENZE: Belegt ist nur die Reihenfolge (der Wasserstand rückt erst nach Beginn des
        // Speicherns vor), NICHT das Verhalten bei einem tatsächlich fehlschlagenden `save`.
        let probe = WatermarkAtSave(key: "lastSync_\(shareID)")
        let token = NotificationCenter.default.addObserver(
            forName: ModelContext.willSave, object: context, queue: nil
        ) { _ in probe.capture() }
        defer { NotificationCenter.default.removeObserver(token) }
        await SyncCoordinator.shared.apply(
            items: [remoteItem(id: UUID(), name: "Erzwingt Änderung", lastModified: t3)],
            members: [], modifiedAt: t3, to: store)
        XCTAssertEqual(probe.seen, [t2], "beim Speichern stand noch der alte Wasserstand")
        let afterSecondSave = await service.lastSyncDate(shareID: shareID)
        XCTAssertEqual(afterSecondSave, t3)

        // Ohne Kontext bricht `apply` vor dem Speichern ab: der Wasserstand darf nicht vorrücken.
        let orphan = Store(name: "Waise", emoji: "🛒", colorHex: "#000000")
        let orphanShare = register(shareID: "UT-\(UUID().uuidString)", for: orphan)
        SyncCoordinator.shared.modelContext = nil
        await SyncCoordinator.shared.apply(items: [], members: [], modifiedAt: t3, to: orphan)
        let orphanMark = await service.lastSyncDate(shareID: orphanShare)
        XCTAssertEqual(orphanMark, .distantPast)
    }

    func testApplyWithoutShareIDWritesNoWatermark() async {
        let store = makeStore()
        XCTAssertNil(store.shareID)
        // Der Schlüssel trägt die shareID, die es hier nicht gibt — also alle `lastSync_*`
        // vorher/nachher vergleichen statt nach einem erwarteten Namen zu suchen.
        let before = Self.lastSyncSnapshot()
        await SyncCoordinator.shared.apply(items: [], members: [], modifiedAt: t2, to: store)
        let after = Self.lastSyncSnapshot()
        // Was auch immer fälschlich geschrieben wurde, wird wieder entfernt.
        for key in after.keys where before[key] == nil { UserDefaults.standard.removeObject(forKey: key) }
        XCTAssertEqual(after, before, "ohne shareID darf kein Wasserstand geschrieben werden")
    }

    // MARK: - Teil B: Push-Merge

    func testPushMergeKeepsItemsFromBothSides() async throws {
        let store = makeStore()
        let code = register(shareID: "UT-\(UUID().uuidString)", for: store)
        let local = makeItem(in: store, name: "Nur lokal")
        let remote = remoteItem(id: UUID(), name: "Nur Server", lastModified: t1)
        let record = await makeRecord(code: code, items: [remote])

        let result = await service.mergeIntoRecord(record, store: store, code: code, isNewRecord: false)

        XCTAssertEqual(Set(result.items.map(\.id)), [local.id, remote.id])
        let written = await service.decodeItems(record["itemsJSON"] as? String ?? "[]")
        XCTAssertEqual(Set(written.map(\.id)), [local.id, remote.id])
    }

    func testPushMergeLastWriteWinsBothDirections() async throws {
        let store = makeStore()
        let code = register(shareID: "UT-\(UUID().uuidString)", for: store)
        let id = UUID()

        let localNewer = makeItem(in: store, name: "Lokal neuer")
        localNewer.id = id
        localNewer.lastModified = t3
        var record = await makeRecord(code: code, items: [remoteItem(id: id, name: "Server älter", lastModified: t1)])
        var result = await service.mergeIntoRecord(record, store: store, code: code, isNewRecord: false)
        XCTAssertEqual(result.items.first { $0.id == id }?.name, "Lokal neuer")

        localNewer.lastModified = t1
        record = await makeRecord(code: code, items: [remoteItem(id: id, name: "Server neuer", lastModified: t3)])
        result = await service.mergeIntoRecord(record, store: store, code: code, isNewRecord: false)
        XCTAssertEqual(result.items.first { $0.id == id }?.name, "Server neuer")
    }

    func testPushMergeTombstonesOnlyGrowAndRemoveItems() async throws {
        let store = makeStore()
        let code = register(shareID: "UT-\(UUID().uuidString)", for: store)
        let remotelyDeleted = makeItem(in: store, name: "Server hat gelöscht")
        let locallyDeleted = remoteItem(id: UUID(), name: "Lokal gelöscht", lastModified: t1)
        await service.recordLocalDeletion(shareID: code, itemID: locallyDeleted.id)
        let record = await makeRecord(code: code, items: [locallyDeleted], deleted: [remotelyDeleted.id])

        let result = await service.mergeIntoRecord(record, store: store, code: code, isNewRecord: false)

        XCTAssertTrue(result.items.isEmpty, "Artikel mit Vermerk fehlen, auch wenn die Gegenseite sie noch hat")
        XCTAssertEqual(result.deletedIDs, [remotelyDeleted.id, locallyDeleted.id])
        let written = try deletedIDs(in: record)
        XCTAssertEqual(written, [remotelyDeleted.id, locallyDeleted.id])
    }

    func testPushMergeMembersIncludeOwnNameSortedUnique() async throws {
        let store = makeStore()
        let code = register(shareID: "UT-\(UUID().uuidString)", for: store)
        store.members = ["Ben", "Anna", ""]
        let record = await makeRecord(code: code, members: ["Zed", "Anna", ""])

        let result = await service.mergeIntoRecord(record, store: store, code: code, isNewRecord: false)

        let expected = Set(["Zed", "Anna", "Ben", UserIdentity.displayName]).sorted()
        XCTAssertEqual(result.members, expected)
        let writtenMembers = await service.decodeMembers(record["membersJSON"] as? String ?? "[]")
        XCTAssertEqual(writtenMembers, expected)
    }

    func testPushMergeOwnerOnlyForNewRecord() async {
        let store = makeStore()
        let code = register(shareID: "UT-\(UUID().uuidString)", for: store)

        let fresh = await makeRecord(code: code)
        _ = await service.mergeIntoRecord(fresh, store: store, code: code, isNewRecord: true)
        XCTAssertEqual(fresh["ownerDevice"] as? String, UserIdentity.displayName)

        let existing = await makeRecord(code: code)
        existing["ownerDevice"] = "Besitzer" as CKRecordValue
        _ = await service.mergeIntoRecord(existing, store: store, code: code, isNewRecord: false)
        XCTAssertEqual(existing["ownerDevice"] as? String, "Besitzer")
    }

    func testPushMergeWritesMetadataCategoriesAssignmentsPrices() async {
        let store = makeStore()
        let code = register(shareID: "UT-\(UUID().uuidString)", for: store)
        // Je Art: ein Schlüssel nur lokal, einer nur auf dem Server, ein gemeinsamer mit lokal
        // neuerem Stand („L-neu“) und einer mit Server-neuerem Stand („S-neu“).
        store.customCategoryEntries = [
            "Lokal": CustomCategoryEntry(emoji: "🧊", date: t2),
            "L-neu": CustomCategoryEntry(emoji: "🍏", date: t3),
            "S-neu": CustomCategoryEntry(emoji: "🍐", date: t1),
        ]
        store.categoryAssignmentEntries = [
            "feta": CategoryAssignmentEntry(category: "Lokal", date: t2),
            "apfel": CategoryAssignmentEntry(category: "Lokal", date: t3),
            "birne": CategoryAssignmentEntry(category: "Lokal", date: t1),
        ]
        store.learnedPrices = ["milch": 1.5, "butter": 2.0, "quark": 0.8]
        store.learnedPriceDates = ["milch": t2, "butter": t3, "quark": t1]
        store.learnedPriceUnits = ["milch": "stk", "butter": "stk", "quark": "stk"]
        let record = await makeRecord(code: code)
        record["categoriesJSON"] = await service.encodeCategories([
            "Server": CustomCategoryEntry(emoji: "🥫", date: t1),
            "L-neu": CustomCategoryEntry(emoji: "🥝", date: t1),
            "S-neu": CustomCategoryEntry(emoji: "🍌", date: t3),
        ]) as CKRecordValue
        record["assignmentsJSON"] = await service.encodeAssignments([
            "brot": CategoryAssignmentEntry(category: "Server", date: t1),
            "apfel": CategoryAssignmentEntry(category: "Server", date: t1),
            "birne": CategoryAssignmentEntry(category: "Server", date: t3),
        ]) as CKRecordValue
        record["pricesJSON"] = LearnedPriceSync.encode(.init(
            prices: ["käse": 4.0, "butter": 9.0, "quark": 1.2],
            dates: ["käse": t1, "butter": t1, "quark": t3],
            units: ["käse": "g", "butter": "g", "quark": "g"])) as CKRecordValue

        _ = await service.mergeIntoRecord(record, store: store, code: code, isNewRecord: false)

        XCTAssertEqual(record["storeName"] as? String, store.name)
        XCTAssertEqual(record["storeEmoji"] as? String, store.emoji)
        XCTAssertEqual(record["storeColorHex"] as? String, store.colorHex)
        let categories = await service.decodeCategories(record["categoriesJSON"] as? String ?? "{}")
        XCTAssertEqual(categories.mapValues(\.emoji), ["Lokal": "🧊", "Server": "🥫", "L-neu": "🍏", "S-neu": "🍌"])
        XCTAssertEqual(categories["L-neu"]?.date, t3, "lokal neuer gewinnt samt Datum")
        XCTAssertEqual(categories["S-neu"]?.date, t3, "Server neuer gewinnt samt Datum")
        let assignments = await service.decodeAssignments(record["assignmentsJSON"] as? String ?? "{}")
        XCTAssertEqual(assignments.mapValues(\.category),
                       ["feta": "Lokal", "brot": "Server", "apfel": "Lokal", "birne": "Server"])
        XCTAssertEqual(assignments["apfel"]?.date, t3)
        XCTAssertEqual(assignments["birne"]?.date, t3)
        let prices = LearnedPriceSync.decode(record["pricesJSON"] as? String ?? "{}")
        XCTAssertEqual(prices.prices, ["milch": 1.5, "käse": 4.0, "butter": 2.0, "quark": 1.2])
        XCTAssertEqual(prices.dates, ["milch": t2, "käse": t1, "butter": t3, "quark": t3])
        XCTAssertEqual(prices.units, ["milch": "stk", "käse": "g", "butter": "stk", "quark": "g"])
    }

    // MARK: - Teil C: Gänge (Issue #234, Durchgang 3, `docs/specs/services/shared-store-stations-sync.md`)

    /// M1 / AC-4: GIVEN Server-Record mit Gängen (T3) und lokal älter (T1) WHEN `mergeIntoRecord`
    /// THEN Feld unverändert, `MergedState.stations` ist der Remote-Stand.
    func testPushMergeStationsRemoteNewerKeepsRecord() async {
        let store = makeStore()
        let code = register(shareID: "UT-\(UUID().uuidString)", for: store)
        store.stationConfig = stations(["Kasse"], date: t1)
        let remote = stations(["Weinregal", "Körbe"], date: t3)
        let record = await makeRecord(code: code)
        let remoteJSON = StoreCategories.encodeStationConfig(remote)
        record["stationsJSON"] = remoteJSON as CKRecordValue

        let result = await service.mergeIntoRecord(record, store: store, code: code, isNewRecord: false)

        XCTAssertEqual(record["stationsJSON"] as? String, remoteJSON)
        XCTAssertEqual(result.stations, remote)
    }

    /// M2 / AC-4: GIVEN Server-Record älter (T1) und lokal neuer (T3) THEN trägt der Record den lokalen Stand.
    func testPushMergeStationsLocalNewerWritesRecord() async {
        let store = makeStore()
        let code = register(shareID: "UT-\(UUID().uuidString)", for: store)
        let local = stations(["Kasse", "Weinregal"], date: t3)
        store.stationConfig = local
        let record = await makeRecord(code: code)
        record["stationsJSON"] = StoreCategories.encodeStationConfig(stations(["Körbe"], date: t1)) as CKRecordValue

        let result = await service.mergeIntoRecord(record, store: store, code: code, isNewRecord: false)

        XCTAssertEqual(StoreCategories.decodeStationConfig(record["stationsJSON"] as? String), local)
        XCTAssertEqual(result.stations, local)
    }

    /// M3 / AC-4, AC-9: GIVEN Record ohne Feld und lokal keine Gänge THEN Feld fehlt weiter, Ergebnis `nil`;
    /// GIVEN `includeExtensionFields: false` THEN bleibt `stationsJSON` unberührt, auch mit lokalen Gängen.
    func testPushMergeStationsAbsentOrWithoutExtensionFields() async {
        let store = makeStore()
        let code = register(shareID: "UT-\(UUID().uuidString)", for: store)
        let empty = await makeRecord(code: code)

        let result = await service.mergeIntoRecord(empty, store: store, code: code, isNewRecord: false)

        XCTAssertNil(empty["stationsJSON"], "weder \"\" noch {} schreiben")
        XCTAssertFalse(empty.allKeys().contains("stationsJSON"))
        XCTAssertNil(result.stations)

        store.stationConfig = stations(["Kasse"], date: t3)
        let record = await makeRecord(code: code)
        let remoteJSON = StoreCategories.encodeStationConfig(stations(["Körbe"], date: t1))
        record["stationsJSON"] = remoteJSON as CKRecordValue
        _ = await service.mergeIntoRecord(record, store: store, code: code, isNewRecord: false,
                                          includeExtensionFields: false)
        XCTAssertEqual(record["stationsJSON"] as? String, remoteJSON, "Fallback fasst das Feld nicht an")
        let bare = await makeRecord(code: code)
        _ = await service.mergeIntoRecord(bare, store: store, code: code, isNewRecord: false,
                                          includeExtensionFields: false)
        XCTAssertNil(bare["stationsJSON"])
    }

    /// M4 / AC-5, AC-8: GIVEN lokal T1 WHEN `apply(stations:)` mit T2 THEN Remote-Stand mit Datum des Absenders.
    func testApplyStationsRemoteNewerAdoptsWithSenderDate() async {
        let store = makeStore()
        store.stationConfig = stations(["Kasse"], date: t1)
        let remote = stations(["Weinregal", "Körbe"], date: t2)

        await SyncCoordinator.shared.apply(items: [], members: [], stations: remote, modifiedAt: nil, to: store)

        XCTAssertEqual(store.stationConfig, remote)
        XCTAssertEqual(store.stationConfig?.date, t2, "kein Stempel von „jetzt“")
        XCTAssertTrue(store.isCustomCategory("Weinregal"), "Gang-Name als eigene Kategorie")
    }

    /// M5 / AC-3, AC-5: GIVEN lokal T3 WHEN `apply` mit T2 oder ohne Feld THEN bleibt der lokale Stand.
    func testApplyStationsOlderOrMissingKeepsLocal() async {
        let store = makeStore()
        let local = stations(["Kasse"], date: t3)
        store.stationConfig = local
        let json = store.stationConfigJSON

        await SyncCoordinator.shared.apply(items: [], members: [], stations: stations(["Körbe"], date: t2),
                                           modifiedAt: nil, to: store)
        XCTAssertEqual(store.stationConfig, local)
        await SyncCoordinator.shared.apply(items: [], members: [], stations: nil, modifiedAt: nil, to: store)
        XCTAssertEqual(store.stationConfigJSON, json)
    }

    /// M6 / AC-6: GIVEN lokaler Löschvermerk T3 und Remote-Gänge T2 THEN gewinnt der Vermerk in beide Richtungen.
    func testStationTombstoneWinsBothDirections() async {
        let store = makeStore()
        let code = register(shareID: "UT-\(UUID().uuidString)", for: store)
        let tombstone = StationConfig(stations: [], hidden: [], date: t3)
        store.stationConfig = tombstone
        let remote = stations(["Kasse", "Weinregal"], date: t2)

        await SyncCoordinator.shared.apply(items: [], members: [], stations: remote, modifiedAt: nil, to: store)
        XCTAssertEqual(store.stationConfig, tombstone, "Gänge des Partners kommen nicht zurück")
        XCTAssertFalse(store.hasStations)

        let record = await makeRecord(code: code)
        record["stationsJSON"] = StoreCategories.encodeStationConfig(remote) as CKRecordValue
        let result = await service.mergeIntoRecord(record, store: store, code: code, isNewRecord: false)
        XCTAssertEqual(StoreCategories.decodeStationConfig(record["stationsJSON"] as? String), tombstone)
        XCTAssertEqual(result.stations, tombstone)
    }

    /// M7 / AC-5, AC-7: GIVEN `apply` zweimal mit demselben Remote-Stand THEN schreibt der zweite nichts,
    /// keine Weg-Version, Datum bleibt das des Absenders.
    func testApplySameStationsTwiceWritesOnce() async {
        let store = makeStore()
        let remote = stations(["Kasse"], date: t2)
        await SyncCoordinator.shared.apply(items: [], members: [], stations: remote, modifiedAt: nil, to: store)
        XCTAssertEqual(store.stationConfig, remote, "Vorbedingung: erste Übernahme")
        let json = store.stationConfigJSON
        let revision = Self.routeRevision

        await SyncCoordinator.shared.apply(items: [], members: [], stations: remote, modifiedAt: nil, to: store)

        XCTAssertEqual(store.stationConfigJSON, json)
        XCTAssertEqual(Self.routeRevision, revision, "keine zweite Weg-Version")
        XCTAssertEqual(store.stationConfig?.date, t2)
    }

    /// M8 / AC-8: GIVEN die Quelltexte aller Aufrufer von `apply(items:…)` (Abgleich, Push-Antwort,
    /// Beitritt in `StoreShareSheet.join`) WHEN ein Aufruf `categories:` weiterreicht THEN reicht er
    /// auch `stations:` weiter — sonst bekommt etwa ein neues Mitglied beim Beitritt keine Gänge,
    /// obwohl `pull` sie liefert. Quelltextprüfung, weil `join` CloudKit braucht.
    func testEveryApplyCallPassesStations() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let files = ["SmartCart/Views/Store/StoreShareSheet.swift", "SmartCart/Services/SyncCoordinator.swift"]
        var found = 0
        for file in files {
            let source = try String(contentsOf: root.appendingPathComponent(file), encoding: .utf8)
            for (index, line) in source.components(separatedBy: "\n").enumerated()
            where line.contains("apply(items:") && !line.contains("func apply(items") {
                found += 1
                if line.contains("categories:") {
                    XCTAssertTrue(line.contains("stations:"),
                                  "\(file):\(index + 1) ruft apply mit categories:, aber ohne stations: auf")
                }
            }
        }
        // Mindestzahl, sonst prüft der Test nach einer Umbenennung nichts mehr.
        XCTAssertGreaterThanOrEqual(found, 3, "zu wenige apply(items:)-Aufrufe gefunden: \(found)")
    }

    // MARK: - Gleichstand (Ist-Verhalten festgehalten, kein Beschluss)

    /// Bei identischem `lastModified` entscheiden Push-Merge (`>`: lokal gewinnt) und `apply`
    /// (`>=`: Remote gewinnt) verschieden. Das ist KEIN Beschluss, dass es so sein soll — bei
    /// identischem Zeitstempel sind die Daten praktisch gleich. Wer die Regel ändert, tut das
    /// bewusst und passt diesen Test an.
    func testTieOnLastModifiedPushLocalWinsApplyRemoteWins() async {
        let store = makeStore()
        let code = register(shareID: "UT-\(UUID().uuidString)", for: store)
        let item = makeItem(in: store, name: "Lokal")
        item.lastModified = t2
        let tied = remoteItem(id: item.id, name: "Remote", lastModified: t2)

        let record = await makeRecord(code: code, items: [tied])
        let pushed = await service.mergeIntoRecord(record, store: store, code: code, isNewRecord: false)
        XCTAssertEqual(pushed.items.first?.name, "Lokal", "Push-Merge: bei Gleichstand gewinnt lokal")

        await SyncCoordinator.shared.apply(items: [tied], members: [], modifiedAt: nil, to: store)
        XCTAssertEqual(item.name, "Remote", "apply: bei Gleichstand gewinnt Remote")
    }

    // MARK: - Aufräumen

    /// Schreibt beide Schlüsselarten und lässt sie bewusst stehen: Aufräumen muss das echte
    /// `tearDown()` leisten. Geprüft wird das dort (Assertion nach `removeSyncKeys`) und im
    /// `setUp` jedes folgenden Tests (keine Reste aus `utSyncKeys()`),
    /// unabhängig von der Reihenfolge der Tests.
    func testTearDownLeavesNoSyncKeys() async {
        let store = makeStore()
        let code = register(shareID: "UT-\(UUID().uuidString)", for: store)
        await SyncCoordinator.shared.apply(items: [], members: [], modifiedAt: t2, to: store)
        await service.recordLocalDeletion(shareID: code, itemID: UUID())
        XCTAssertNotNil(UserDefaults.standard.object(forKey: "lastSync_\(code)"))
        XCTAssertNotNil(UserDefaults.standard.object(forKey: "deletedTombstones_\(code)"))
        XCTAssertEqual(Self.utSyncKeys(), ["deletedTombstones_\(code)", "lastSync_\(code)"])
    }

    // MARK: - Helpers

    private func makeStore() -> Store {
        let store = Store(name: "Testladen", emoji: "🛒", colorHex: "#4A90D9")
        context.insert(store)
        storeIDs.append(store.id)
        return store
    }

    /// Setzt `shareID` (liegt in `UserDefaults.standard`) und merkt sie fürs Aufräumen.
    private func register(shareID: String, for store: Store) -> String {
        store.shareID = shareID
        shareIDs.append(shareID)
        if !storeIDs.contains(store.id) { storeIDs.append(store.id) }
        return shareID
    }

    private func stations(_ names: [String], date: Date) -> StationConfig {
        StationConfig(stations: names.map { Station(name: $0, emoji: "🧾", builtIns: [], keywords: []) },
                      hidden: [], date: date)
    }

    private static var routeRevision: Int {
        UserDefaults(suiteName: "group.com.johannesemmrich.SmartCart")?.integer(forKey: Store.routeRevisionKey) ?? 0
    }

    /// Die Abschrift, wie sie der Dienst für Claude bekommt, aus dem Stand im Container (#346).
    private func transcript(of store: Store, now: Date) throws -> ClaudeTranscript {
        ClaudeTranscript.make(stores: [store], items: try context.fetch(FetchDescriptor<ShoppingItem>()), records: [],
                              now: now, banner: .init())
    }

    private func makeItem(in store: Store, name: String) -> ShoppingItem {
        let item = ShoppingItem(name: name, store: store)
        context.insert(item)
        return item
    }

    private func remoteItem(
        id: UUID, name: String, category: String = "", categoryManuallySet: Bool = false,
        quantity: String = "1", unit: String = "", isCompleted: Bool = false, isUrgent: Bool = false,
        note: String = "", assignedTo: String = "", addedBy: String = "", completedBy: String = "",
        lastModified: Date, hasPhoto: Bool = false
    ) -> SharedItemData {
        SharedItemData(
            id: id, name: name, category: category, categoryManuallySet: categoryManuallySet,
            quantity: quantity, quantityAmount: Double(quantity) ?? 1, unit: unit,
            isCompleted: isCompleted, isUrgent: isUrgent, note: note, assignedTo: assignedTo,
            addedBy: addedBy, completedBy: completedBy, lastModified: lastModified, hasPhoto: hasPhoto)
    }

    /// Ein nie hochgeladener `CKRecord` als Server-Stand.
    private func makeRecord(code: String, items: [SharedItemData] = [], members: [String] = [], deleted: [UUID] = []) async -> CKRecord {
        let record = CKRecord(recordType: "SharedStore", recordID: CKRecord.ID(recordName: code))
        record["itemsJSON"] = await service.encodeItems(items) as CKRecordValue
        record["membersJSON"] = await service.encodeMembers(members) as CKRecordValue
        record["deletedJSON"] = jsonArray(deleted.map(\.uuidString)) as CKRecordValue
        return record
    }

    private func jsonArray(_ strings: [String]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: strings),
              let str = String(data: data, encoding: .utf8) else { return "[]" }
        return str
    }

    private func deletedIDs(in record: CKRecord) throws -> Set<UUID> {
        let json = try XCTUnwrap(record["deletedJSON"] as? String)
        let strings = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String])
        return Set(strings.compactMap(UUID.init))
    }

    private func removeSyncKeys() {
        let defaults = UserDefaults.standard
        for id in shareIDs {
            defaults.removeObject(forKey: "lastSync_\(id)")
            defaults.removeObject(forKey: "deletedTombstones_\(id)")
        }
        for id in storeIDs {
            for prefix in ["shareID_", "members_", "isSharedByMe_"] {
                defaults.removeObject(forKey: "\(prefix)\(id.uuidString)")
            }
        }
        shareIDs = []
        storeIDs = []
    }

    /// Alle Sync-Schlüssel mit Test-shareID (`lastSync_UT-…`, `deletedTombstones_UT-…`) in
    /// `UserDefaults.standard`, sortiert. `shareID_<Laden>` ist bewusst nicht dabei: es wird von
    /// `CloudPreferencesSync` in den iCloud-KV-Speicher gespiegelt und beim App-Start von dort
    /// wieder eingesetzt, ein Entfernen allein aus `UserDefaults` hält also nicht.
    private static func utSyncKeys() -> [String] {
        UserDefaults.standard.dictionaryRepresentation().keys
            .filter { $0.hasPrefix("lastSync_UT-") || $0.hasPrefix("deletedTombstones_UT-") }
            .sorted()
    }

    private static func lastSyncSnapshot() -> [String: Date] {
        UserDefaults.standard.dictionaryRepresentation()
            .filter { $0.key.hasPrefix("lastSync_") }
            .compactMapValues { $0 as? Date }
    }
}

/// Liest den Wasserstand in dem Moment, in dem `ModelContext.willSave` feuert.
private final class WatermarkAtSave: @unchecked Sendable {
    private let key: String
    private(set) var seen: [Date] = []
    init(key: String) { self.key = key }
    func capture() {
        seen.append(UserDefaults.standard.object(forKey: key) as? Date ?? .distantPast)
    }
}
