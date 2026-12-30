import Foundation
import SwiftData

/// Canonical local SwiftData store. Never configured with CloudKit.
final class SwiftDataPutStore: PutStore {
    let container: ModelContainer
    lazy var search = SwiftDataRegisterSearch(container: container)
    let context: ModelContext
    let imageExportMaintenance: (any ImageExportMaintaining)?
    /// Deterministic test seam: the next saveOrRollback fails and rolls back.
    var injectedSaveFailure: Error?
    /// Deterministic test seam for observing Register fetch breadth through public operations.
    var registerFetchObserver: ((FetchDescriptor<Register>, Int) -> Void)?

    init(
        container: ModelContainer,
        imageExportMaintenance: (any ImageExportMaintaining)? = nil
    ) {
        self.container = container
        self.context = ModelContext(container)
        self.imageExportMaintenance = imageExportMaintenance
    }

    convenience init(
        configuration: ModelConfiguration,
        imageExportMaintenance: (any ImageExportMaintaining)? = nil
    ) throws {
        let container = try ModelContainer(
            for: CanonicalSchema.schema,
            configurations: [configuration]
        )
        self.init(container: container, imageExportMaintenance: imageExportMaintenance)
    }

    /// Best-effort cleanup for derived image exports after canonical deletion succeeds.
    func cleanupImageExports(for registerIDs: [UUID]) {
        guard let imageExportMaintenance, !registerIDs.isEmpty else { return }
        imageExportMaintenance.removeExports(for: registerIDs)
    }

    /// Register identities used by the launch sweep for orphaned image exports.
    func registerIDs() throws -> Set<UUID> {
        Set(try context.fetch(FetchDescriptor<Register>()).map(\.id))
    }

    func fetchRegisters(_ descriptor: FetchDescriptor<Register>) throws -> [Register] {
        let models = try context.fetch(descriptor)
        registerFetchObserver?(descriptor, models.count)
        return models
    }

    // MARK: - RegisterBins

    func saveRegisterBin(_ board: RegisterBinSnapshot) throws {
        if let model = try fetchRegisterBin(id: board.id) {
            apply(board, to: model)
        } else {
            let model = RegisterBin(id: board.id)
            apply(board, to: model)
            context.insert(model)
        }
        try context.save()
    }

    func deleteRegisterBin(id: UUID) throws {
        try deleteCustomRegisterBin(id: id, at: Date())
    }

    func registerBin(id: UUID) throws -> RegisterBinSnapshot? {
        try fetchRegisterBin(id: id).map { RegisterBinSnapshot(model: $0) }
    }

    func registerBins() throws -> [RegisterBinSnapshot] {
        try context.fetch(FetchDescriptor<RegisterBin>())
            .map { RegisterBinSnapshot(model: $0) }
            .sorted { StorageSnapshotSorting.boards($0, $1) }
    }

    // MARK: - Registers

    func deleteRegister(id: UUID) throws {
        _ = try removeRegisters(try mutationModels(ids: [id], accessible: nil))
    }

    /// Resolve ownership once, before touching any model. Single-Register
    /// storage operations have already applied their caller's access policy.
    func mutationModels(ids: [UUID], accessible: Set<UUID>?) throws -> [Register] {
        guard !ids.isEmpty else { return [] }
        let descriptor = FetchDescriptor<Register>(
            predicate: #Predicate { register in ids.contains(register.id) }
        )
        let models = try fetchRegisters(descriptor)
        if let accessible {
            for model in models {
                if let owner = model.registerBinID, !accessible.contains(owner) {
                    throw RegisterBinAccessError.inaccessibleRegisterBin(owner)
                }
            }
        }
        return models
    }

    @discardableResult
    func deleteRegisters(ids: [UUID], accessible: Set<UUID>) throws -> Set<UUID> {
        try removeRegisters(try mutationModels(ids: ids, accessible: accessible))
    }

    private func removeRegisters(_ models: [Register]) throws -> Set<UUID> {
        guard !models.isEmpty else { return [] }
        let registerIDs = models.map(\.id)
        for model in models {
            context.delete(model)
        }
        try saveOrRollback()
        cleanupImageExports(for: registerIDs)
        return Set(registerIDs)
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
        let historyID = RegisterBinIdentifiers.clipboardHistory
        var descriptor = FetchDescriptor<Register>(
            predicate: #Predicate { register in register.registerBinID == historyID },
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
        let evictedIDs: [UUID]
        do {
            try stageHistoryCapacity(count, updatedAt: now)
            evictedIDs = try evictOverflowingHistory(at: now, capacity: count)
        } catch {
            context.rollback()
            throw error
        }
        try saveOrRollback()
        cleanupImageExports(for: evictedIDs)
    }

    func historyCapacity() throws -> Int {
        guard let raw = try setting(forKey: HistoryCapacity.settingKey), let count = Int(raw) else {
            return HistoryCapacity.defaultCount
        }
        return count
    }

    // MARK: - Projection source

    func canonicalProjectionSource() throws -> CanonicalProjectionSource {
        CanonicalProjectionSource(
            registerBins: try registerBins(),
            registers: try registers(),
            historyCapacity: try historyCapacity(),
            historyCapacityUpdatedAt: try fetchSetting(key: HistoryCapacity.settingKey)?.updatedAt
        )
    }

    func projectionSnapshot() throws -> ProjectionSnapshot {
        try ProjectionSnapshotConversion.convertSynchronously(
            try canonicalProjectionSource()
        )
    }
}
