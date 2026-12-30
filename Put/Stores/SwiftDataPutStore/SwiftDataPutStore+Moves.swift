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
            model.searchableText = RegisterSnapshot(model: model).searchableText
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

    @discardableResult
    func refreshEntryTime(
        id: UUID,
        at date: Date
    ) throws -> RegisterSnapshot? {
        guard let model = try fetchRegister(id: id) else { return nil }
        let latestOtherEntry = try context.fetch(FetchDescriptor<Register>())
            .filter { $0.putboardID == model.putboardID && $0.id != model.id }
            .compactMap(\.entryTime)
            .max()
        model.entryTime = freshEntryBase(after: latestOtherEntry, now: date)
        model.updatedAt = date
        try saveOrRollback()
        return RegisterSnapshot(model: model)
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
