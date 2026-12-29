import Foundation
import SwiftData

extension SwiftDataPutStore {
    @discardableResult
    func moveRegisters(
        ids: [UUID],
        toPutboard destinationID: UUID,
        at date: Date
    ) throws -> [RegisterSnapshot] {
        try requirePutboardExists(destinationID)
        var seen = Set<UUID>()
        var models: [Register] = []
        for id in ids where seen.insert(id).inserted {
            guard let model = try fetchRegister(id: id) else {
                throw PutStoreError.registerNotFound(id)
            }
            models.append(model)
        }
        let moving = models.filter { $0.putboardID != destinationID }
        guard !moving.isEmpty else {
            return models.map { RegisterSnapshot(model: $0) }
        }
        let movingIDs = Set(moving.map(\.id))
        let destinationLatest = try context.fetch(FetchDescriptor<Register>())
            .filter { $0.putboardID == destinationID && !movingIDs.contains($0.id) }
            .compactMap(\.entryTime)
            .max()
        let base = freshEntryBase(after: destinationLatest, now: date)
        for (index, model) in moving.enumerated() {
            model.putboardID = destinationID
            model.entryTime = base.addingTimeInterval(-Double(index) * entryStep)
            model.updatedAt = date
        }
        if destinationID == PutboardIdentifiers.clipboardHistory {
            _ = try evictOverflowingHistory(at: date)
        }
        let snapshots = moving.map { RegisterSnapshot(model: $0) }
        try saveOrRollback()
        return snapshots
    }

    func moveRegister(
        id: UUID,
        toPutboard destinationID: UUID,
        at date: Date
    ) throws -> RegisterSnapshot? {
        try moveRegisters(ids: [id], toPutboard: destinationID, at: date).first
    }

    func trimClipboardHistory() throws {
        _ = try trimClipboardHistory(at: Date())
    }

    @discardableResult
    func trimClipboardHistory(at date: Date) throws -> [UUID] {
        let evicted = try evictOverflowingHistory(at: date)
        guard !evicted.isEmpty else { return [] }
        try saveOrRollback()
        return evicted
    }

    /// Deletes canonical Clipboard History Registers in one save; custom Putboards stay intact.
    @discardableResult
    func clearClipboardHistory() throws -> Int {
        let all = try context.fetch(FetchDescriptor<Register>())
        let history = all.filter { $0.putboardID == PutboardIdentifiers.clipboardHistory }
        guard !history.isEmpty else { return 0 }
        for model in history {
            context.delete(model)
        }
        try saveOrRollback()
        return history.count
    }
}

extension SwiftDataPutStore {
    var entryStep: TimeInterval { 0.001 }

    func saveOrRollback() throws {
        do {
            if let injectedSaveFailure {
                self.injectedSaveFailure = nil
                throw injectedSaveFailure
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    func isHistoryBoard(_ model: Putboard) -> Bool {
        model.isClipboardHistory || model.id == PutboardIdentifiers.clipboardHistory
    }

    func freshEntryBase(after latest: Date?, now: Date) -> Date {
        guard let latest, latest >= now else { return now }
        return latest.addingTimeInterval(entryStep)
    }

    func boardModelOrder(_ lhs: Putboard, _ rhs: Putboard) -> Bool {
        if lhs.orderIndex != rhs.orderIndex { return lhs.orderIndex < rhs.orderIndex }
        return lhs.id.uuidString < rhs.id.uuidString
    }

    func evictOverflowingHistory(at date: Date, capacity: Int? = nil) throws -> [UUID] {
        let limit: Int
        if let capacity {
            limit = max(0, capacity)
        } else {
            limit = max(0, try historyCapacity())
        }
        let all = try context.fetch(FetchDescriptor<Register>())
        let history =
            all
            .filter { $0.putboardID == PutboardIdentifiers.clipboardHistory }
            .map { RegisterSnapshot(model: $0) }
            .sorted { StorageSnapshotSorting.registers($0, $1) }
        guard history.count > limit else { return [] }
        let evicted = Array(history.dropFirst(limit))
        let modelsByID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
        for snapshot in evicted {
            if let model = modelsByID[snapshot.id] {
                context.delete(model)
            }
        }
        return evicted.map(\.id)
    }
}
