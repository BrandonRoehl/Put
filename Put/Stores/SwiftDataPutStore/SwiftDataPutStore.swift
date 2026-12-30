import Foundation
import SwiftData

/// Canonical local SwiftData store. Never configured with CloudKit.
final class SwiftDataPutStore: PutStore {
    let container: ModelContainer
    let context: ModelContext
    /// Deterministic test seam: the next saveOrRollback fails and rolls back.
    var injectedSaveFailure: Error?
    /// Deterministic test seam for observing Register fetch breadth through public operations.
    var registerFetchObserver: ((FetchDescriptor<Register>, Int) -> Void)?

    init(container: ModelContainer) {
        self.container = container
        self.context = ModelContext(container)
    }

    convenience init(configuration: ModelConfiguration) throws {
        let container = try ModelContainer(
            for: CanonicalSchema.schema,
            configurations: [configuration]
        )
        self.init(container: container)
    }

    func fetchRegisters(_ descriptor: FetchDescriptor<Register>) throws -> [Register] {
        let models = try context.fetch(descriptor)
        registerFetchObserver?(descriptor, models.count)
        return models
    }

    // MARK: - Putboards

    func savePutboard(_ board: PutboardSnapshot) throws {
        if let model = try fetchPutboard(id: board.id) {
            apply(board, to: model)
        } else {
            let model = Putboard(id: board.id)
            apply(board, to: model)
            context.insert(model)
        }
        try context.save()
    }

    func deletePutboard(id: UUID) throws {
        try deleteCustomPutboard(id: id, at: Date())
    }

    func putboard(id: UUID) throws -> PutboardSnapshot? {
        try fetchPutboard(id: id).map { PutboardSnapshot(model: $0) }
    }

    func putboards() throws -> [PutboardSnapshot] {
        try context.fetch(FetchDescriptor<Putboard>())
            .map { PutboardSnapshot(model: $0) }
            .sorted { StorageSnapshotSorting.boards($0, $1) }
    }

    // MARK: - Registers

    func deleteRegister(id: UUID) throws {
        guard let model = try fetchRegister(id: id) else { return }
        context.delete(model)
        try context.save()
    }

    func register(id: UUID) throws -> RegisterSnapshot? {
        try fetchRegister(id: id).map { RegisterSnapshot(model: $0) }
    }

    func registers() throws -> [RegisterSnapshot] {
        try context.fetch(FetchDescriptor<Register>())
            .map { RegisterSnapshot(model: $0) }
            .sorted { StorageSnapshotSorting.registers($0, $1) }
    }

    func newestClipboardHistoryRegister() throws -> RegisterSnapshot? {
        let historyID = PutboardIdentifiers.clipboardHistory
        var descriptor = FetchDescriptor<Register>(
            predicate: #Predicate { register in register.putboardID == historyID },
            sortBy: [
                SortDescriptor(\.entryTime, order: .reverse),
                SortDescriptor(\.id, order: .forward),
            ]
        )
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first.map { RegisterSnapshot(model: $0) }
    }

    // MARK: - Settings

    func setSetting(_ value: String, forKey key: String) throws {
        if let model = try fetchSetting(key: key) {
            model.value = value
            model.updatedAt = Date()
        } else {
            context.insert(AppSetting(key: key, value: value, updatedAt: Date()))
        }
        try context.save()
    }

    func setting(forKey key: String) throws -> String? {
        try fetchSetting(key: key)?.value
    }

    func setHistoryCapacity(_ count: Int) throws {
        guard HistoryCapacity.allowedCounts.contains(count) else {
            throw PutStoreError.invalidHistoryCapacity(count)
        }
        let now = Date()
        do {
            try stageHistoryCapacity(count, updatedAt: now)
            _ = try evictOverflowingHistory(at: now, capacity: count)
        } catch {
            context.rollback()
            throw error
        }
        try saveOrRollback()
    }

    func historyCapacity() throws -> Int {
        guard let raw = try setting(forKey: HistoryCapacity.settingKey), let count = Int(raw) else {
            return HistoryCapacity.defaultCount
        }
        return count
    }

    // MARK: - Projection source

    func projectionSnapshot() throws -> ProjectionSnapshot {
        let boards = try putboards()
        let registers = try registers()
            .filter(\.isProjectionEligible)
            .map { ProjectedRegisterSnapshot(canonical: $0) }
            .sorted { StorageSnapshotSorting.projectedRegisters($0, $1) }
        let capacity = try historyCapacity()
        let capacityUpdatedAt = try fetchSetting(key: HistoryCapacity.settingKey)?.updatedAt
        return ProjectionSnapshot(
            putboards: boards,
            registers: registers,
            historyCapacity: capacity,
            historyCapacityUpdatedAt: capacityUpdatedAt
        )
    }
}
