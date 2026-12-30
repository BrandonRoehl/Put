import Foundation
import SwiftData

/// Background SwiftData reader for lightweight summaries, search, and viewport
/// Register snapshots plus their derived card presentations.
actor SwiftDataRegisterLoader: RegisterLoading {
    static let defaultBackfillBatchSize = 100

    typealias PresentationBuilder = @Sendable (
        RegisterSnapshot,
        [MissingFileReference]
    ) -> LoadedRegister

    private let container: ModelContainer
    private let fileReferences: (any MissingReferenceChecking)?
    private let backfillBatchSize: Int
    private let backfillObserver: (@Sendable (SearchTextBackfillBatch) async throws -> Void)?
    private let fetchObserver: (@Sendable (RegisterFetchObservation) -> Void)?
    private let makePresentation: PresentationBuilder
    private var backfillTask: Task<Void, Never>?
    private var backfillError: Error?
    private var didCompleteSearchTextBackfill = false

    init(
        container: ModelContainer,
        fileReferences: (any MissingReferenceChecking)? = nil,
        searchTextBackfillBatchSize: Int = SwiftDataRegisterLoader.defaultBackfillBatchSize,
        searchTextBackfillObserver: (@Sendable (SearchTextBackfillBatch) async throws -> Void)? =
            nil,
        fetchObserver: (@Sendable (RegisterFetchObservation) -> Void)? = nil,
        makePresentation: @escaping PresentationBuilder = {
            RegisterCardPresentationBuilder.make(
                register: $0,
                missingReferences: $1
            )
        }
    ) {
        self.container = container
        self.fileReferences = fileReferences
        self.backfillBatchSize = max(1, searchTextBackfillBatchSize)
        self.backfillObserver = searchTextBackfillObserver
        self.fetchObserver = fetchObserver
        self.makePresentation = makePresentation
    }

    func summaries(
        onPutboard putboardID: UUID,
        matching query: String
    ) async throws -> RegisterSummaryList {
        try Task.checkCancellation()
        if query.isEmpty {
            startSearchTextBackfillIfNeeded()
            return try fetchSummaries(onPutboard: putboardID, query: "")
        }
        try await ensureSearchTextBackfillCompleted()
        try Task.checkCancellation()
        return try fetchSummaries(onPutboard: putboardID, query: query)
    }

    func loadRegisters(ids: [UUID]) async throws -> [LoadedRegister] {
        try Task.checkCancellation()
        guard !ids.isEmpty else { return [] }
        let uniqueIDs = Array(Set(ids))
        try Task.checkCancellation()
        let context = ModelContext(container)
        let descriptor = FetchDescriptor<Register>(
            predicate: #Predicate { register in uniqueIDs.contains(register.id) }
        )
        let models = try context.fetch(descriptor)
        fetchObserver?(
            RegisterFetchObservation(
                purpose: .loadRegisters,
                properties: nil,
                fetchLimit: descriptor.fetchLimit,
                resultCount: models.count
            )
        )
        try Task.checkCancellation()
        var loaded: [LoadedRegister] = []
        loaded.reserveCapacity(models.count)
        for model in models {
            loaded.append(try loadedRegister(from: model))
        }
        try Task.checkCancellation()
        return loaded
    }

    func loadSnapshot(id: UUID) async throws -> RegisterSnapshot? {
        try Task.checkCancellation()
        let context = ModelContext(container)
        let descriptor = FetchDescriptor<Register>(
            predicate: #Predicate { register in register.id == id }
        )
        let models = try context.fetch(descriptor)
        fetchObserver?(
            RegisterFetchObservation(
                purpose: .loadSnapshot,
                properties: nil,
                fetchLimit: descriptor.fetchLimit,
                resultCount: models.count
            )
        )
        try Task.checkCancellation()
        guard let model = models.first else { return nil }
        return RegisterSnapshot(model: model)
    }

    func canCommit(_ snapshot: RegisterSnapshot) async -> Bool {
        guard !Task.isCancelled else { return false }
        guard let fileReferences else {
            return !Task.isCancelled
                && snapshot.localFileReferences.isEmpty
        }
        let missing = fileReferences.missingReferences(for: snapshot)
        guard !Task.isCancelled else { return false }
        return missing.isEmpty
    }

    private func loadedRegister(from model: Register) throws -> LoadedRegister {
        try Task.checkCancellation()
        let snapshot = RegisterSnapshot(model: model)
        try Task.checkCancellation()
        let missing = fileReferences?.missingReferences(for: snapshot) ?? []
        try Task.checkCancellation()
        let loaded = makePresentation(snapshot, missing)
        try Task.checkCancellation()
        return loaded
    }

    // MARK: - Summaries

    private func fetchSummaries(
        onPutboard putboardID: UUID,
        query: String
    ) throws -> RegisterSummaryList {
        let active = try fetchOrderedSummaries(
            purpose: .summaries(query: query),
            predicate: #Predicate { register in
                register.putboardID == putboardID
            }
        )
        guard !query.isEmpty else {
            return RegisterSummaryList(active: active, visible: active)
        }
        try Task.checkCancellation()
        // Matching runs as a storage predicate over the single derived
        // searchable-text projection; only lightweight identities return.
        let visible = try fetchOrderedSummaries(
            purpose: .summaries(query: query),
            predicate: #Predicate { register in
                register.putboardID == putboardID
                    && register.searchableText?.localizedStandardContains(query) == true
            }
        )
        try Task.checkCancellation()
        return RegisterSummaryList(active: active, visible: visible)
    }

    private func fetchOrderedSummaries(
        purpose: RegisterFetchPurpose,
        predicate: Predicate<Register>
    ) throws -> [RegisterSummary] {
        try Task.checkCancellation()
        // A fresh context prevents a partial summary fetch from sharing
        // registered model state with the storage predicate fetch.
        let context = ModelContext(container)
        var descriptor = FetchDescriptor<Register>(predicate: predicate)
        descriptor.propertiesToFetch = [\.id, \.entryTime]
        let models = try context.fetch(descriptor)
        fetchObserver?(
            RegisterFetchObservation(
                purpose: purpose,
                properties: ["id", "entryTime"],
                fetchLimit: descriptor.fetchLimit,
                resultCount: models.count
            )
        )
        try Task.checkCancellation()
        var rows: [(id: UUID, entryTime: Date?)] = []
        rows.reserveCapacity(models.count)
        for (index, model) in models.enumerated() {
            if index % 64 == 0 {
                try Task.checkCancellation()
            }
            rows.append((model.id, model.entryTime))
        }
        try Task.checkCancellation()
        rows.sort { lhs, rhs in
            let lhsEntry = lhs.entryTime ?? .distantPast
            let rhsEntry = rhs.entryTime ?? .distantPast
            if lhsEntry != rhsEntry { return lhsEntry > rhsEntry }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        try Task.checkCancellation()
        return rows.map { RegisterSummary(id: $0.id) }
    }

    // MARK: - Legacy derived-text backfill

    private func startSearchTextBackfillIfNeeded() {
        guard backfillTask == nil, !didCompleteSearchTextBackfill else { return }
        backfillError = nil
        let task = Task(priority: .utility) { [weak self] in
            guard let self else { return }
            await self.runSearchTextBackfill()
        }
        backfillTask = task
    }

    private func ensureSearchTextBackfillCompleted() async throws {
        while true {
            try Task.checkCancellation()
            if didCompleteSearchTextBackfill { return }
            startSearchTextBackfillIfNeeded()
            guard let task = backfillTask else {
                if didCompleteSearchTextBackfill { return }
                if let backfillError { throw backfillError }
                continue
            }
            await withTaskCancellationHandler {
                await task.value
            } onCancel: {
                task.cancel()
            }
            try Task.checkCancellation()
            if didCompleteSearchTextBackfill { return }
            if let backfillError { throw backfillError }
            // A different cancelled waiter may have stopped the shared task;
            // a live caller retries from the remaining legacy rows.
        }
    }

    private func runSearchTextBackfill() async {
        do {
            try await performSearchTextBackfill()
            backfillError = nil
        } catch is CancellationError {
            backfillError = nil
        } catch {
            backfillError = error
        }
        backfillTask = nil
    }

    private func performSearchTextBackfill() async throws {
        try Task.checkCancellation()
        if try hasCompletionMarker() {
            didCompleteSearchTextBackfill = true
            return
        }

        var batchIndex = 0
        while true {
            try Task.checkCancellation()
            let batchIDs = try migrateNextBackfillBatch()
            guard !batchIDs.isEmpty else { break }
            batchIndex += 1
            if let backfillObserver {
                try await backfillObserver(
                    SearchTextBackfillBatch(index: batchIndex, registerIDs: batchIDs)
                )
            }
            try Task.checkCancellation()
        }

        while true {
            try Task.checkCancellation()
            let remaining = try countLegacyRegisters()
            if remaining == 0 { break }
            let batchIDs = try migrateNextBackfillBatch()
            guard !batchIDs.isEmpty else {
                throw SearchTextBackfillError.rowsRemainAfterEmptyBatch(remaining)
            }
            batchIndex += 1
            if let backfillObserver {
                try await backfillObserver(
                    SearchTextBackfillBatch(index: batchIndex, registerIDs: batchIDs)
                )
            }
            try Task.checkCancellation()
        }

        try Task.checkCancellation()
        try writeCompletionMarker()
        didCompleteSearchTextBackfill = true
    }

    /// Migrates one bounded batch in a fresh context and saves only that batch.
    private func migrateNextBackfillBatch() throws -> [UUID] {
        try Task.checkCancellation()
        let context = ModelContext(container)
        var descriptor = FetchDescriptor<Register>(
            predicate: #Predicate { register in register.searchableText == nil }
        )
        descriptor.fetchLimit = backfillBatchSize
        descriptor.propertiesToFetch = [
            \.id, \.text, \.sourceAppName, \.snapshotPayload, \.localMetadataPayload,
        ]
        let models = try context.fetch(descriptor)
        fetchObserver?(
            RegisterFetchObservation(
                purpose: .backfillBatch,
                properties: [
                    "id", "text", "sourceAppName", "snapshotPayload", "localMetadataPayload",
                ],
                fetchLimit: backfillBatchSize,
                resultCount: models.count
            )
        )
        try Task.checkCancellation()
        guard !models.isEmpty else { return [] }

        var migratedIDs: [UUID] = []
        migratedIDs.reserveCapacity(models.count)
        for (index, model) in models.enumerated() {
            if index % 64 == 0 {
                try Task.checkCancellation()
            }
            let snapshot = RegisterSnapshot(
                id: model.id,
                putboardID: nil,
                kind: .text,
                text: model.text,
                sourceAppName: model.sourceAppName,
                snapshotPayload: model.snapshotPayload,
                localMetadataPayload: model.localMetadataPayload
            )
            let capturedSnapshot = snapshot.capturedSnapshot
            let localMetadata = snapshot.localMetadata
            model.searchableText = snapshot.searchableText(
                capturedSnapshot: capturedSnapshot,
                localMetadata: localMetadata
            )
            migratedIDs.append(model.id)
        }
        try Task.checkCancellation()
        try context.save()
        try Task.checkCancellation()
        return migratedIDs
    }

    private func countLegacyRegisters() throws -> Int {
        try Task.checkCancellation()
        let context = ModelContext(container)
        let descriptor = FetchDescriptor<Register>(
            predicate: #Predicate { register in register.searchableText == nil }
        )
        let count = try context.fetchCount(descriptor)
        try Task.checkCancellation()
        return count
    }

    private func hasCompletionMarker() throws -> Bool {
        try Task.checkCancellation()
        let context = ModelContext(container)
        let key = SearchTextBackfillSettingKeys.completed
        let descriptor = FetchDescriptor<AppSetting>(
            predicate: #Predicate { setting in setting.key == key }
        )
        return try !context.fetch(descriptor).isEmpty
    }

    private func writeCompletionMarker() throws {
        try Task.checkCancellation()
        let context = ModelContext(container)
        let key = SearchTextBackfillSettingKeys.completed
        let descriptor = FetchDescriptor<AppSetting>(
            predicate: #Predicate { setting in setting.key == key }
        )
        if let existing = try context.fetch(descriptor).first {
            existing.value = "1"
            existing.updatedAt = Date()
        } else {
            context.insert(AppSetting(key: key, value: "1", updatedAt: Date()))
        }
        try context.save()
    }
}

private enum SearchTextBackfillError: Error, Equatable {
    case rowsRemainAfterEmptyBatch(Int)
}
