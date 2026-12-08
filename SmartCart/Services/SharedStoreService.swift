// Issue #294 (A7): discardLocalDeletion nimmt einen Löschvermerk zurück, wenn das Speichern eines Auftrags scheitert.
import CloudKit
import Foundation
import UIKit

/// Datenbankzugriff von `SharedStoreService` (Issue #121): `CKDatabase` ist die Produktivinstanz,
/// Tests hängen einen Fake ein, der die CloudKit-Produktion nachstellt.
protocol SharedStoreDatabase {
    func record(for recordID: CKRecord.ID) async throws -> CKRecord
    func save(_ record: CKRecord) async throws -> CKRecord
}

extension CKDatabase: SharedStoreDatabase {}

actor SharedStoreService {
    private static let containerID = "iCloud.com.johannesemmrich.SmartCart"
    static let shared = SharedStoreService(database: CKContainer(identifier: containerID).publicCloudDatabase)

    private let container = CKContainer(identifier: containerID)
    /// Records lesen und speichern; Subscriptions laufen weiter direkt über `container`.
    let database: SharedStoreDatabase
    private static let recordType = "SharedStore"

    init(database: SharedStoreDatabase) {
        self.database = database
    }

    // MARK: - Code generation

    // 10 chars from a 32-char alphabet ≈ 1.15×10^15 combinations — brute-forcing/enumerating a
    // valid code against the public database is computationally infeasible, unlike the previous
    // 6-char code (~1.07×10^9 combinations, guessable by a scripted client). This is a mitigation
    // for the code-guessing attack vector; it does not change the underlying public-database
    // access model (see SharedStoreService's public `database` property).
    static func generateCode() -> String {
        let chars = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        return String((0..<10).map { _ in chars.randomElement()! })
    }

    // MARK: - Publish / push (owner or member uploads local state)
    //
    // Both the initial "create share" and every subsequent upload go through `syncToCloud`,
    // which always pulls the current remote record first and merges it with the local snapshot
    // (per-item last-write-wins by `lastModified`, tombstone-aware) before saving. This prevents
    // one device's stale local snapshot from clobbering an addition another device already synced.
    // A save can still lose that race against a *third* device that saves in between our fetch and
    // our save; CloudKit detects that itself (default save policy is `.ifServerRecordUnchanged`)
    // and throws `.serverRecordChanged` with the record that won, so we re-merge against that and
    // retry exactly once instead of silently overwriting it.

    @discardableResult
    func publish(store: Store) async throws -> String {
        let code = try await syncToCloud(store: store).code
        return code
    }

    @discardableResult
    func push(store: Store) async throws -> (items: [SharedItemData], members: [String], deletedIDs: Set<UUID>, prices: [String: Double], priceDates: [String: Date], priceUnits: [String: String], categories: [String: CustomCategoryEntry], assignments: [String: CategoryAssignmentEntry], stations: StationConfig?, usedSchemaFallback: Bool, schemaRejection: Error?)? {
        guard store.shareID != nil else { return nil }
        let (_, m, schemaRejection) = try await syncToCloud(store: store)
        return (m.items, m.members, m.deletedIDs, m.prices, m.priceDates, m.priceUnits, m.categories, m.assignments, m.stations, schemaRejection != nil, schemaRejection)
    }

    /// Issue #121: Lehnt die CloudKit-Produktion das Speichern ab, weil ihr Schema ein Feld nicht
    /// kennt („production schema“), wird genau einmal ohne `SharedStoreSchema.optionalExtensionFields`
    /// gespeichert. Der Record dafür wird frisch geladen bzw. neu angelegt, damit die Felder auch
    /// nicht als geändert (`changedKeys()`) mitreisen. `schemaRejection` meldet dem Aufrufer, dass
    /// das Fallback griff. Fallback und `serverRecordChanged`-Wiederholung erlauben je einen
    /// Zusatzversuch, zusammen also höchstens drei Speicherversuche.
    private func syncToCloud(store: Store) async throws -> (code: String, merged: MergedState, schemaRejection: Error?) {
        let code = store.shareID ?? Self.generateCode()
        var (record, isNewRecord) = await currentRecord(code: code)
        var retriedServerChange = false
        var schemaRejection: Error?
        while true {
            let merged = mergeIntoRecord(record, store: store, code: code, isNewRecord: isNewRecord,
                                         includeExtensionFields: schemaRejection == nil)
            do {
                let saved = try await database.save(record)
                markSynced(shareID: code, at: saved.modificationDate ?? Date())
                pruneDeletions(shareID: code, stillPresent: Set(merged.items.map(\.id)))
                return (code, merged, schemaRejection)
            } catch let error as CKError where error.code == .serverRecordChanged && !retriedServerChange {
                // Another device saved between our fetch and our save. Re-merge against the
                // record that actually won instead of blindly overwriting it a second time.
                guard let serverRecord = error.serverRecord else { throw error }
                record = serverRecord
                isNewRecord = false
                retriedServerChange = true
            } catch let error where schemaRejection == nil && SharedStoreSchema.isProductionSchemaRejection(error) {
                schemaRejection = error
                (record, isNewRecord) = await currentRecord(code: code)
            }
        }
    }

    /// Der aktuelle Server-Record oder, falls keiner geladen werden kann, ein neuer.
    private func currentRecord(code: String) async -> (record: CKRecord, isNew: Bool) {
        let recordID = CKRecord.ID(recordName: code)
        do {
            return (try await database.record(for: recordID), false)
        } catch {
            return (CKRecord(recordType: Self.recordType, recordID: recordID), true)
        }
    }

    typealias MergedState = (items: [SharedItemData], members: [String], deletedIDs: Set<UUID>, prices: [String: Double], priceDates: [String: Date], priceUnits: [String: String], categories: [String: CustomCategoryEntry], assignments: [String: CategoryAssignmentEntry], stations: StationConfig?)

    /// Merges local store state into `record` in place and returns the merged items/members/
    /// tombstones/prices. `includeExtensionFields == false` (Schema-Fallback, Issue #121) schreibt
    /// `categoriesJSON`/`assignmentsJSON`/`stationsJSON` nicht; der Merge selbst bleibt gleich.
    func mergeIntoRecord(_ record: CKRecord, store: Store, code: String, isNewRecord: Bool, includeExtensionFields: Bool = true) -> MergedState {
        let remoteItems = decodeItems(record["itemsJSON"] as? String ?? "[]")
        let remoteMembers = decodeMembers(record["membersJSON"] as? String ?? "[]")
        let remoteDeletedIDs = decodeIDs(record["deletedJSON"] as? String ?? "[]")
        let remotePrices = LearnedPriceSync.decode(record["pricesJSON"] as? String ?? "{}")
        // Issue #85: eigene Kategorien des Ladens — pro Name gewinnt der spätere Stand, auch ein
        // Löschvermerk (`StoreCategories.merge`).
        let mergedCategories = StoreCategories.merge(
            local: store.customCategoryEntries,
            remote: decodeCategories(record["categoriesJSON"] as? String ?? "{}")
        )
        // Issue #94: gemerkte Zuordnungen Artikel → eigene Kategorie, gleiche Regel pro Artikel.
        let mergedAssignments = StoreCategories.mergeAssignments(
            local: store.categoryAssignmentEntries,
            remote: decodeAssignments(record["assignmentsJSON"] as? String ?? "{}")
        )

        let localTombstones = pendingDeletions(shareID: code)
        let allTombstones = localTombstones.union(remoteDeletedIDs)
        let localItems = sharedItemData(from: store.items ?? [])
        let mergedItems = merge(local: localItems, remote: remoteItems, tombstones: allTombstones)
        let mergedPriceState = LearnedPriceSync.merge(local: LearnedPriceSync.State(store: store), remote: remotePrices)
        let (mergedPrices, mergedPriceDates, mergedPriceUnits) = (mergedPriceState.prices, mergedPriceState.dates, mergedPriceState.units)
        // Always include this device's own display name: whoever pushes is by definition a
        // member. This also self-heals lists whose join-time `addSelfAsMember` write failed
        // (e.g. rejected by CloudKit permissions) — the member appears with their next push.
        let selfName = UserIdentity.displayName
        let mergedMembers = Array(Set(remoteMembers + store.members + [selfName]).filter { !$0.isEmpty }).sorted()
        // Tombstones only grow (a UUID string is ~36 bytes; even thousands of deletions over the
        // list's lifetime stay trivially small), so any device's deletion is visible to every
        // other device's next pull, not just this device's own future syncs.
        let mergedDeletedIDs = remoteDeletedIDs.union(localTombstones)

        record["storeName"] = store.name as CKRecordValue
        record["storeEmoji"] = store.emoji as CKRecordValue
        record["storeColorHex"] = store.colorHex as CKRecordValue
        // Don't stomp the original owner's name every time some other member pushes an edit.
        if isNewRecord {
            record["ownerDevice"] = UserIdentity.displayName as CKRecordValue
        }
        record["itemsJSON"] = encodeItems(mergedItems) as CKRecordValue
        record["membersJSON"] = encodeMembers(mergedMembers) as CKRecordValue
        record["deletedJSON"] = encodeIDs(mergedDeletedIDs) as CKRecordValue
        record["pricesJSON"] = LearnedPriceSync.encode(mergedPriceState) as CKRecordValue
        let mergedStations = mergeStations(into: record, store: store, write: includeExtensionFields)
        if includeExtensionFields {
            record["categoriesJSON"] = encodeCategories(mergedCategories) as CKRecordValue
            record["assignmentsJSON"] = encodeAssignments(mergedAssignments) as CKRecordValue
        }
        return (mergedItems, mergedMembers, mergedDeletedIDs, mergedPrices, mergedPriceDates, mergedPriceUnits, mergedCategories, mergedAssignments, mergedStations)
    }

    /// Issue #234, D3: Gänge als Ganzstand gegen den Record mergen; geschrieben wird nur ein
    /// nicht leeres Ergebnis und nur mit Erweiterungsfeldern (Schema-Fallback lässt das Feld unberührt).
    private func mergeStations(into record: CKRecord, store: Store, write: Bool) -> StationConfig? {
        let remote = StoreCategories.decodeStationConfig(record["stationsJSON"] as? String)
        let merged = StoreCategories.mergeStationConfig(local: store.stationConfig, remote: remote)
        if write, let merged {
            record["stationsJSON"] = StoreCategories.encodeStationConfig(merged) as CKRecordValue
        }
        return merged
    }

    /// Per-item last-write-wins merge: an id present in both is resolved by the newer `lastModified`.
    /// Ids the caller has tombstoned (deleted locally or by another device) are dropped entirely.
    func merge(local: [SharedItemData], remote: [SharedItemData], tombstones: Set<UUID>) -> [SharedItemData] {
        var byID: [UUID: SharedItemData] = [:]
        for item in remote where !tombstones.contains(item.id) {
            byID[item.id] = item
        }
        for item in local where !tombstones.contains(item.id) {
            if let existing = byID[item.id], existing.lastModified > item.lastModified {
                continue
            }
            byID[item.id] = item
        }
        return Array(byID.values)
    }

    // MARK: - Fetch preview (before joining)

    func fetchPreview(shareID: String) async throws -> SharedStorePreview {
        let recordID = CKRecord.ID(recordName: shareID.uppercased())
        let record = try await database.record(for: recordID)
        return SharedStorePreview(
            shareID: shareID.uppercased(),
            storeName: record["storeName"] as? String ?? "Unbekannt",
            storeEmoji: record["storeEmoji"] as? String ?? "🛒",
            storeColorHex: record["storeColorHex"] as? String ?? "#4A90D9",
            ownerDevice: record["ownerDevice"] as? String ?? "Unbekannt",
            modifiedAt: record.modificationDate ?? .distantPast
        )
    }

    // MARK: - Pull (download remote items if newer)

    func pull(shareID: String) async throws -> (items: [SharedItemData], members: [String], deletedIDs: Set<UUID>, prices: [String: Double], priceDates: [String: Date], priceUnits: [String: String], categories: [String: CustomCategoryEntry], assignments: [String: CategoryAssignmentEntry], stations: StationConfig?, modifiedAt: Date)? {
        let recordID = CKRecord.ID(recordName: shareID)
        let record = try await database.record(for: recordID)
        let remoteModified = record.modificationDate ?? .distantPast
        let lastSync = lastSyncDate(shareID: shareID)

        guard remoteModified > lastSync else { return nil }

        let localTombstones = pendingDeletions(shareID: shareID)
        let remoteDeletedIDs = decodeIDs(record["deletedJSON"] as? String ?? "[]")
        let allTombstones = localTombstones.union(remoteDeletedIDs)
        let allRemoteItems = decodeItems(record["itemsJSON"] as? String ?? "[]")
        let items = allRemoteItems.filter { !allTombstones.contains($0.id) }
        let members = decodeMembers(record["membersJSON"] as? String ?? "[]")
        // Preise werden NICHT hier schon gemergt (anders als beim Push in `mergeIntoRecord`) —
        // der Aufrufer (SyncCoordinator.apply) entscheidet pro Schlüssel gegen den LOKALEN Stand
        // zum Anwendungszeitpunkt, exakt wie er es für `items` per `lastModified` auch schon tut.
        let priceState = LearnedPriceSync.decode(record["pricesJSON"] as? String ?? "{}")
        let categories = decodeCategories(record["categoriesJSON"] as? String ?? "{}")
        let assignments = decodeAssignments(record["assignmentsJSON"] as? String ?? "{}")
        // Gänge (#234, D3) als Rohwert; `SyncCoordinator.apply` mergt gegen den lokalen Stand.
        let stations = StoreCategories.decodeStationConfig(record["stationsJSON"] as? String)
        pruneDeletions(shareID: shareID, stillPresent: Set(allRemoteItems.map(\.id)))
        // Not marked synced here: the caller (SyncCoordinator) only advances the watermark once
        // this result has actually been applied and saved into the local SwiftData store, so a
        // failed/interrupted apply doesn't permanently skip the merge that would have fixed it.
        return (items, members, allTombstones, priceState.prices, priceState.dates, priceState.units, categories, assignments, stations, remoteModified)
    }

    // MARK: - Members

    /// Adds the local user's display name to the shared store's remote member list (owner or joiner).
    func addSelfAsMember(shareID: String) async throws -> [String] {
        let recordID = CKRecord.ID(recordName: shareID)
        let record: CKRecord
        do {
            record = try await database.record(for: recordID)
        } catch {
            return []
        }
        var members = decodeMembers(record["membersJSON"] as? String ?? "[]")
        let name = UserIdentity.displayName
        if !name.isEmpty, !members.contains(name) {
            members.append(name)
            record["membersJSON"] = encodeMembers(members) as CKRecordValue
            _ = try await database.save(record)
        }
        return members
    }

    // MARK: - Push subscriptions (real-time updates)

    /// Creates (or idempotently updates) a silent-push subscription so other members of this
    /// shared store are notified immediately when the record changes, instead of waiting for
    /// the next poll. Requires the Push Notifications + Background Modes (remote-notification)
    /// capabilities and can only be verified on a real device via a signed build.
    func subscribe(shareID: String) async throws {
        let subscriptionID = "sub-\(shareID)"
        let predicate = NSPredicate(format: "recordID = %@", CKRecord.ID(recordName: shareID))
        let subscription = CKQuerySubscription(
            recordType: Self.recordType,
            predicate: predicate,
            subscriptionID: subscriptionID,
            options: [.firesOnRecordUpdate]
        )
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        subscription.notificationInfo = info
        _ = try await container.publicCloudDatabase.save(subscription)
    }

    func unsubscribe(shareID: String) async {
        try? await container.publicCloudDatabase.deleteSubscription(withID: "sub-\(shareID)")
    }

    /// Räumt die Sharing-Verbindung eines geteilten Stores auf (Push-Abmeldung), wenn er lokal
    /// gelöscht wird — dieselbe Aufräum-Logik wie der explizite "Teilen beenden"-Button in
    /// `StoreShareSheet`. No-op ohne shareID (nicht geteilter Store). Gilt gleichermaßen für
    /// Eigentümer und Beigetretene (beide sollten sauber abmelden, statt nur lokal zu
    /// verschwinden); der geteilte CloudKit-Datensatz selbst bleibt für die übrigen Mitglieder
    /// unverändert bestehen — nur die eigene Push-Subscription wird entfernt.
    ///
    /// Nimmt bewusst nur die shareID (String) entgegen, nicht den `Store` selbst: der Aufrufer
    /// soll den lokalen `context.delete(store)` NICHT auf diesen Aufruf verzögern (das öffnete
    /// ein Zeitfenster, in dem der Store — z. B. für geteilte Stores, die eh schon asynchron
    /// laufen — noch in `activeStores` sichtbar ist und durch ein zwischenzeitliches
    /// Sync-Update lokal "wiederauferstehen" könnte, bevor die eigentliche Löschung greift).
    /// Stattdessen: shareID VOR dem Löschen sichern, synchron löschen, diesen Aufruf danach
    /// unabhängig (fire-and-forget) hinterherschicken.
    func leaveBeforeDeleting(shareID: String?) async {
        guard let shareID else { return }
        await unsubscribe(shareID: shareID)
    }

    // MARK: - Last sync tracking

    /// `at` should be the CKRecord's server `modificationDate` whenever available, not this
    /// device's local clock — a locally-skewed clock could set a watermark ahead of the server's
    /// actual timestamp and cause a later, legitimate update from another device to be skipped.
    func markSynced(shareID: String, at date: Date = Date()) {
        UserDefaults.standard.set(date, forKey: "lastSync_\(shareID)")
    }

    func lastSyncDate(shareID: String) -> Date {
        UserDefaults.standard.object(forKey: "lastSync_\(shareID)") as? Date ?? .distantPast
    }

    // MARK: - Local deletion tombstones
    //
    // When an item is deleted from a shared store, the deleting device records it here so that
    // a pull-before-push merge (or a plain pull) doesn't resurrect it from the still-stale remote
    // copy before the deletion itself has been pushed. The confirmed set is also merged into the
    // CKRecord's `deletedJSON` on every push, so other devices learn about the deletion even if
    // they never overlap with this device's own local tombstone state.

    func recordLocalDeletion(shareID: String, itemID: UUID) {
        var ids = pendingDeletions(shareID: shareID)
        ids.insert(itemID)
        persistDeletions(shareID: shareID, ids: ids)
    }

    /// Gegenstück zu `recordLocalDeletion`: entfernt genau diese Kennung (der Artikel steht nach einem Rollback noch).
    func discardLocalDeletion(shareID: String, itemID: UUID) {
        persistDeletions(shareID: shareID, ids: pendingDeletions(shareID: shareID).subtracting([itemID]))
    }

    func pendingDeletions(shareID: String) -> Set<UUID> {
        guard let strings = UserDefaults.standard.array(forKey: "deletedTombstones_\(shareID)") as? [String] else { return [] }
        return Set(strings.compactMap(UUID.init))
    }

    private func pruneDeletions(shareID: String, stillPresent: Set<UUID>) {
        let remaining = pendingDeletions(shareID: shareID).intersection(stillPresent)
        persistDeletions(shareID: shareID, ids: remaining)
    }

    private func persistDeletions(shareID: String, ids: Set<UUID>) {
        UserDefaults.standard.set(ids.map(\.uuidString), forKey: "deletedTombstones_\(shareID)")
    }

    // MARK: - Encode / decode

    private func sharedItemData(from items: [ShoppingItem]) -> [SharedItemData] {
        items.map { item in
            SharedItemData(
                id: item.id,
                name: item.name,
                category: item.category,
                categoryManuallySet: item.categoryManuallySet,
                quantity: item.quantity,
                quantityAmount: item.quantityAmount,
                unit: item.unit,
                isCompleted: item.isCompleted,
                isUrgent: item.isUrgent,
                note: item.note,
                assignedTo: item.assignedTo,
                addedBy: item.addedBy,
                completedBy: item.completedBy,
                lastModified: item.lastModified,
                hasPhoto: item.hasPhoto
            )
        }
    }

    func encodeItems(_ items: [SharedItemData]) -> String {
        let dicts: [[String: Any]] = items.map { item in [
            "id": item.id.uuidString,
            "name": item.name,
            "category": item.category,
            "categoryManuallySet": item.categoryManuallySet,
            "quantity": item.quantity,
            "quantityAmount": item.quantityAmount,
            "unit": item.unit,
            "isCompleted": item.isCompleted,
            "isUrgent": item.isUrgent,
            "note": item.note,
            "assignedTo": item.assignedTo,
            "addedBy": item.addedBy,
            "completedBy": item.completedBy,
            "lastModified": item.lastModified.timeIntervalSince1970,
            "hasPhoto": item.hasPhoto
        ]}
        guard let data = try? JSONSerialization.data(withJSONObject: dicts),
              let str = String(data: data, encoding: .utf8) else { return "[]" }
        return str
    }

    func decodeItems(_ json: String) -> [SharedItemData] {
        guard let data = json.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return arr.compactMap { dict in
            guard let name = dict["name"] as? String, !name.isEmpty else { return nil }
            return SharedItemData(
                id: UUID(uuidString: dict["id"] as? String ?? "") ?? UUID(),
                name: name,
                category: dict["category"] as? String ?? "",
                categoryManuallySet: dict["categoryManuallySet"] as? Bool ?? false,
                quantity: dict["quantity"] as? String ?? "1",
                quantityAmount: dict["quantityAmount"] as? Double ?? 1.0,
                unit: dict["unit"] as? String ?? "",
                isCompleted: dict["isCompleted"] as? Bool ?? false,
                isUrgent: dict["isUrgent"] as? Bool ?? false,
                note: dict["note"] as? String ?? "",
                assignedTo: dict["assignedTo"] as? String ?? "",
                addedBy: dict["addedBy"] as? String ?? "",
                // Optional-with-default like every other field: payloads written before this
                // field existed simply decode as "" instead of failing.
                completedBy: dict["completedBy"] as? String ?? "",
                lastModified: (dict["lastModified"] as? TimeInterval).map(Date.init(timeIntervalSince1970:)) ?? .distantPast,
                // Same additive/defaulted pattern as `completedBy` above: payloads written before
                // this field existed simply decode as `false`.
                hasPhoto: dict["hasPhoto"] as? Bool ?? false
            )
        }
    }

    /// Eigene Kategorien (Issue #85) als JSON: Name → {emoji (fehlt = gelöscht), date}.
    func encodeCategories(_ categories: [String: CustomCategoryEntry]) -> String {
        guard let data = try? JSONEncoder().encode(categories),
              let str = String(data: data, encoding: .utf8) else { return "{}" }
        return str
    }

    func decodeCategories(_ json: String) -> [String: CustomCategoryEntry] {
        guard let data = json.data(using: .utf8),
              let categories = try? JSONDecoder().decode([String: CustomCategoryEntry].self, from: data) else { return [:] }
        return categories
    }

    /// Gemerkte Zuordnungen (Issue #94) als JSON: Artikelschlüssel → {category (fehlt = vergessen), date}.
    func encodeAssignments(_ assignments: [String: CategoryAssignmentEntry]) -> String {
        guard let data = try? JSONEncoder().encode(assignments),
              let str = String(data: data, encoding: .utf8) else { return "{}" }
        return str
    }

    func decodeAssignments(_ json: String) -> [String: CategoryAssignmentEntry] {
        guard let data = json.data(using: .utf8),
              let assignments = try? JSONDecoder().decode([String: CategoryAssignmentEntry].self, from: data) else { return [:] }
        return assignments
    }
    func encodeMembers(_ members: [String]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: members),
              let str = String(data: data, encoding: .utf8) else { return "[]" }
        return str
    }

    func decodeMembers(_ json: String) -> [String] {
        guard let data = json.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [String] else { return [] }
        return arr
    }

    private func encodeIDs(_ ids: Set<UUID>) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: ids.map(\.uuidString)),
              let str = String(data: data, encoding: .utf8) else { return "[]" }
        return str
    }

    private func decodeIDs(_ json: String) -> Set<UUID> {
        guard let data = json.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [String] else { return [] }
        return Set(arr.compactMap(UUID.init))
    }
}

// MARK: - Schema (Issue #121)

/// Felder des Record-Typs `SharedStore` und die Erkennung einer Ablehnung durch das
/// CloudKit-Produktions-Schema.
/// Neue Felder müssen vor dem TestFlight-Upload im CloudKit-Dashboard nach Production
/// veröffentlicht werden (docs/testflight-setup.md, Drift-Test in `SharedStoreSchemaTests`).
enum SharedStoreSchema {
    /// Felder, ohne die kein Abgleich möglich ist (`ownerDevice` nur beim neuen Record).
    static let coreFields: Set<String> = [
        "storeName", "storeEmoji", "storeColorHex", "ownerDevice",
        "itemsJSON", "membersJSON", "deletedJSON", "pricesJSON",
    ]
    /// Später hinzugekommene Felder, ohne die der Kern (Artikel, Preise, Mitglieder) abgleicht.
    static let optionalExtensionFields: Set<String> = ["categoriesJSON", "assignmentsJSON", "stationsJSON"]

    /// Regel statt Feldabgleich: Der Fehlertext (`ServerErrorDescription`, sonst
    /// `localizedDescription`) enthält „production schema“, Groß-/Kleinschreibung egal. Bei
    /// `partialFailure` zählen die Teilfehler.
    static func isProductionSchemaRejection(_ error: Error) -> Bool {
        if let ck = error as? CKError, ck.code == .partialFailure {
            return ck.partialErrorsByItemID?.values.contains { isProductionSchemaRejection($0) } ?? false
        }
        return errorText(error).range(of: "production schema", options: .caseInsensitive) != nil
    }

    static func errorText(_ error: Error) -> String {
        (error as NSError).userInfo["ServerErrorDescription"] as? String ?? error.localizedDescription
    }
}

// MARK: - Data types

struct SharedStorePreview {
    let shareID: String
    let storeName: String
    let storeEmoji: String
    let storeColorHex: String
    let ownerDevice: String
    let modifiedAt: Date
}

struct SharedItemData {
    let id: UUID
    let name: String
    let category: String
    // Muss mitreisen: sonst kommt eine manuell gewählte Kategorie beim Partner als "automatisch"
    // an und dessen gruppierte Ansichten leiten sie wieder aus dem Namen ab (andere Sektion!).
    let categoryManuallySet: Bool
    let quantity: String
    let quantityAmount: Double
    let unit: String
    let isCompleted: Bool
    let isUrgent: Bool
    let note: String
    let assignedTo: String
    let addedBy: String
    let completedBy: String
    let lastModified: Date
    // Single scalar, additive with a default like `completedBy` above — the only photo-related
    // signal on this hot path. The actual bytes travel separately via `SharedItemPhotoService`,
    // fetched lazily and on-demand, never as part of this JSON blob.
    let hasPhoto: Bool
}

/// Abgleich gelernter Preise geteilter Listen (`pricesJSON`) — reine Funktionen, damit Push-Merge,
/// Pull-Anwendung und Kodierung ohne CloudKit prüfbar sind.
///
/// Issue #53: Seit #10 trägt jeder gelernte Preis eine Bezugsgröße (`Store.learnedPriceUnits`);
/// ein Preis ohne sie wird nie angewendet. Die Einheit reist deshalb im selben JSON-Eintrag mit
/// (`"unit"`) und wird überall GEMEINSAM mit Betrag und Zeitstempel entschieden — der spätere
/// Zeitstempel gewinnt, Betrag und Einheit kommen immer von derselben Seite.
///
/// Format: Preis-Schlüssel → {price, date, unit?}-Objekt, damit jeder Eintrag seinen eigenen
/// Zeitstempel mitführt ("später gewinnt"). Fehlende Werte defaulten beim Decode auf leer, damit ein
/// älterer Record ohne diese Felder nicht bricht.
enum LearnedPriceSync {
    struct State: Equatable {
        var prices: [String: Double] = [:]
        var dates: [String: Date] = [:]
        var units: [String: String] = [:]
    }

    /// Schreibt Betrag, Datum und — falls bekannt — die Einheit. Ältere App-Versionen lesen nur
    /// `price`/`date` und ignorieren das zusätzliche Feld.
    static func encode(_ state: State) -> String {
        var dicts: [String: [String: Any]] = [:]
        for (key, price) in state.prices {
            var entry: [String: Any] = ["price": price, "date": (state.dates[key] ?? .distantPast).timeIntervalSince1970]
            if let unit = state.units[key] { entry["unit"] = unit }
            dicts[key] = entry
        }
        guard let data = try? JSONSerialization.data(withJSONObject: dicts),
              let str = String(data: data, encoding: .utf8) else { return "{}" }
        return str
    }

    static func decode(_ json: String) -> State {
        guard let data = json.data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: [String: Any]] else { return State() }
        var state = State()
        for (key, entry) in dict {
            guard let price = entry["price"] as? Double else { continue }
            state.prices[key] = price
            if let ts = entry["date"] as? TimeInterval {
                state.dates[key] = Date(timeIntervalSince1970: ts)
            }
            if let unit = entry["unit"] as? String, !unit.isEmpty {
                state.units[key] = unit
            }
        }
        return state
    }

    /// Push-Merge, per Schlüssel last-write-wins wie der Item-Merge: ein Schlüssel auf beiden
    /// Seiten wird per Zeitstempel entschieden (bei Gleichstand gewinnt lokal), ein Schlüssel nur
    /// auf einer Seite bleibt erhalten — Preise werden hier nie gelöscht, nur überschrieben.
    ///
    /// Gleicher Zeitstempel und lokal ohne Einheit, remote mit: dann ist es derselbe Preis, nur
    /// hat ein Gerät die Einheit nicht (mehr) — die bekannte Einheit bleibt erhalten, statt durch
    /// ein älteres Gerät ohne Einheiten-Kenntnis gelöscht zu werden.
    static func merge(local: State, remote: State) -> State {
        var merged = remote
        for (key, localPrice) in local.prices {
            let localDate = local.dates[key] ?? .distantPast
            let remoteDate = remote.dates[key] ?? .distantPast
            guard localDate >= remoteDate else { continue }
            let keepRemoteUnit = localDate == remoteDate && local.units[key] == nil
                && remote.prices[key] == localPrice
            merged.prices[key] = localPrice
            merged.dates[key] = localDate
            merged.units[key] = keepRemoteUnit ? remote.units[key] : local.units[key]
        }
        return merged
    }

    /// Pull-Anwendung auf den lokalen Laden, dieselbe Regel wie `merge`, nur von der anderen
    /// Seite: remote gewinnt bei späterem oder gleichem Zeitstempel. Kommt ein Preis ohne Einheit
    /// (älteres Gerät), wird auch die lokale Einheit entfernt — sonst stünde der neue Betrag unter
    /// der Bezugsgröße des alten. Ausnahme wie in `merge`: gleicher Zeitstempel und gleicher
    /// Betrag, dann ist es derselbe Preis und die bekannte Einheit bleibt.
    static func apply(_ remote: State, to store: Store) {
        for (key, remotePrice) in remote.prices {
            let remoteDate = remote.dates[key] ?? .distantPast
            let localDate = store.learnedPriceDates[key] ?? .distantPast
            guard remoteDate >= localDate else { continue }
            let samePrice = remoteDate == localDate && store.learnedPrices[key] == remotePrice
            if remote.units[key] == nil, samePrice { continue }
            // Herkunft bleibt lokal (Issue #151): ein fremder, abweichender Preis ist nicht mehr
            // „unser“ Bon/bezahlter Betrag → Eintrag weg, Anzeige „gelernt“.
            if !samePrice { store.learnedPriceOrigins.removeValue(forKey: key) }
            store.learnedPrices[key] = remotePrice
            store.learnedPriceDates[key] = remoteDate
            store.learnedPriceUnits[key] = remote.units[key]
        }
    }
}

extension LearnedPriceSync.State {
    init(store: Store) {
        self.init(prices: store.learnedPrices, dates: store.learnedPriceDates, units: store.learnedPriceUnits)
    }
}
