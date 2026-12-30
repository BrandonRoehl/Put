import Foundation
import SwiftData

/// Background SwiftData reader for lightweight summaries, search, and viewport
/// Register snapshots plus their derived card presentations.
actor SwiftDataRegisterLoader: RegisterLoading {
    static let defaultBackfillBatchSize = 100
    static let maxConcurrentPresentations = 4

    typealias PresentationBuilder = @Sendable (
        RegisterSnapshot,
        [MissingFileReference]
    ) throws -> LoadedRegister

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
            try RegisterCardPresentationBuilder.makeCancellable(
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
        try await summaries(onPutboards: [putboardID], matching: query)
    }

    func summaries(
        onPutboards putboardIDs: [UUID],
        matching query: String
    ) async throws -> RegisterSummaryList {
        try Task.checkCancellation()
        let boards = deduplicatedPutboardIDs(putboardIDs)
        guard !boards.isEmpty else {
            return RegisterSummaryList(active: [], visible: [])
        }
        if query.isEmpty {
            startSearchTextBackfillIfNeeded()
        } else {
            try await ensureSearchTextBackfillCompleted()
            try Task.checkCancellation()
        }
        return try fetchSummaries(onPutboards: boards, query: query)
    }

    func summaries(
        onPutboards putboardIDs: [UUID],
        matching query: String,
        filters: SearchFilters,
        now: Date,
        calendar: Calendar
    ) async throws -> RegisterSummaryList {
        try Task.checkCancellation()
        let boards = deduplicatedPutboardIDs(putboardIDs)
        guard !boards.isEmpty else {
            return RegisterSummaryList(active: [], visible: [])
        }
        if query.isEmpty {
            startSearchTextBackfillIfNeeded()
        } else {
            try await ensureSearchTextBackfillCompleted()
            try Task.checkCancellation()
        }
        try Task.checkCancellation()
        return try fetchSummaries(
            onPutboards: boards,
            query: query,
            filters: filters,
            now: now,
            calendar: calendar
        )
    }

    func sourceApps(
        onPutboards putboardIDs: [UUID]
    ) async throws -> [SearchSourceAppOption] {
        try Task.checkCancellation()
        let boards = deduplicatedPutboardIDs(putboardIDs)
        guard !boards.isEmpty else { return [] }
        let optionalPutboardIDs: [UUID?] = boards.map(Optional.some)
        let predicate = #Predicate<Register> { register in
            optionalPutboardIDs.contains(register.putboardID)
        }
        let context = ModelContext(container)
        var descriptor = FetchDescriptor<Register>(predicate: predicate)
        descriptor.propertiesToFetch = [\.sourceAppBundleID, \.sourceAppName]
        let models = try context.fetch(descriptor)
        fetchObserver?(
            RegisterFetchObservation(
                purpose: .sourceApps,
                properties: ["sourceAppBundleID", "sourceAppName"],
                fetchLimit: descriptor.fetchLimit,
                resultCount: models.count
            )
        )
        try Task.checkCancellation()
        var namesByID: [SourceAppFilterID: String] = [:]
        for (index, model) in models.enumerated() {
            if index % 64 == 0 {
                try Task.checkCancellation()
            }
            SearchSourceAppOption.merge(
                bundleID: model.sourceAppBundleID,
                sourceAppName: model.sourceAppName,
                into: &namesByID
            )
        }
        try Task.checkCancellation()
        return SearchSourceAppOption.sorted(namesByID)
    }

    func loadRegisters(ids: [UUID]) async throws -> [LoadedRegister] {
        try Task.checkCancellation()
        guard !ids.isEmpty else { return [] }
        var seenIDs = Set<UUID>()
        let uniqueIDs = ids.filter { seenIDs.insert($0).inserted }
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

        // Materialize immutable snapshots and serial file health on the owning
        // actor before any child task begins. Models and the ModelContext never
        // cross the presentation concurrency seam.
        var modelsByID: [UUID: Register] = [:]
        modelsByID.reserveCapacity(models.count)
        for (index, model) in models.enumerated() {
            if index % 64 == 0 {
                try Task.checkCancellation()
            }
            modelsByID[model.id] = model
        }
        var requests: [PresentationRequest] = []
        requests.reserveCapacity(models.count)
        for (index, id) in uniqueIDs.enumerated() {
            if index % 32 == 0 {
                try Task.checkCancellation()
            }
            guard let model = modelsByID[id] else { continue }
            let snapshot = RegisterSnapshot(model: model)
            try Task.checkCancellation()
            // File-health adapters stay serialized on this actor; they are not
            // assumed to be safe for concurrent calls.
            let missing = fileReferences?.missingReferences(for: snapshot) ?? []
            try Task.checkCancellation()
            requests.append(
                PresentationRequest(
                    index: requests.count,
                    snapshot: snapshot,
                    missingReferences: missing
                )
            )
        }
        try Task.checkCancellation()
        return try await buildPresentations(for: requests)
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

    /// Builds independent presentations with a fixed, small concurrency bound.
    /// Only immutable snapshot requests and the `@Sendable` builder cross into
    /// child tasks; completed results are placed by request index so completion
    /// order cannot change the returned order.
    private func buildPresentations(
        for requests: [PresentationRequest]
    ) async throws -> [LoadedRegister] {
        guard !requests.isEmpty else { return [] }
        try Task.checkCancellation()
        let builder = makePresentation
        let concurrency = min(Self.maxConcurrentPresentations, requests.count)
        let cancellation = PresentationCancellationFlag()
        var results = [LoadedRegister?](repeating: nil, count: requests.count)
        try await withThrowingTaskGroup(of: PresentationResult.self) { group in
            for index in 0..<concurrency {
                let request = requests[index]
                group.addTask(priority: .userInitiated) {
                    try await PresentationBuildWorker.build(
                        request,
                        using: builder,
                        cancellation: cancellation
                    )
                }
            }
            var nextIndex = concurrency
            while let result = try await group.next() {
                results[result.index] = result.loaded
                if Task.isCancelled || cancellation.isCancelled {
                    cancellation.cancel()
                    group.cancelAll()
                    throw CancellationError()
                }
                guard nextIndex < requests.count else { continue }
                let request = requests[nextIndex]
                nextIndex += 1
                group.addTask(priority: .userInitiated) {
                    try await PresentationBuildWorker.build(
                        request,
                        using: builder,
                        cancellation: cancellation
                    )
                }
            }
        }
        try Task.checkCancellation()
        return results.compactMap { $0 }
    }

    // MARK: - Summaries

    private func deduplicatedPutboardIDs(_ ids: [UUID]) -> [UUID] {
        var seen = Set<UUID>()
        return ids.filter { seen.insert($0).inserted }
    }

    private func fetchSummaries(
        onPutboards putboardIDs: [UUID],
        query: String,
        filters: SearchFilters? = nil,
        now: Date = Date(),
        calendar: Calendar = .current
    ) throws -> RegisterSummaryList {
        let active = try fetchOrderedSummaries(
            onPutboards: putboardIDs,
            purpose: .summaries(query: query),
            matching: nil
        )
        guard !query.isEmpty else {
            return RegisterSummaryList(active: active, visible: active)
        }
        try Task.checkCancellation()
        // Matching runs as one storage predicate over the selected Putboards,
        // the single derived searchable-text projection, and active filter
        // groups; only lightweight identities return, never full searchable
        // text or payloads.
        let visible = try fetchOrderedSummaries(
            onPutboards: putboardIDs,
            purpose: .summaries(query: query),
            matching: query,
            filters: filters,
            now: now,
            calendar: calendar
        )
        try Task.checkCancellation()
        return RegisterSummaryList(active: active, visible: visible)
    }

    private func fetchOrderedSummaries(
        onPutboards putboardIDs: [UUID],
        purpose: RegisterFetchPurpose,
        matching query: String?,
        filters: SearchFilters? = nil,
        now: Date = Date(),
        calendar: Calendar = .current
    ) throws -> [RegisterSummary] {
        try Task.checkCancellation()
        let predicate = summaryPredicate(onPutboards: putboardIDs, matching: query)
        let isMultiPutboard = putboardIDs.count > 1
        let activeFilters = filters.flatMap { $0.hasAdditionalFilters ? $0 : nil }
        // A fresh context prevents a partial summary fetch from sharing
        // registered model state with the storage predicate fetch.
        let context = ModelContext(container)
        var descriptor = FetchDescriptor<Register>(predicate: predicate)
        var fetchProperties: [PartialKeyPath<Register>] = [\.id, \.entryTime]
        var properties = ["id", "entryTime"]
        if isMultiPutboard {
            fetchProperties.append(\.putboardID)
            properties.append("putboardID")
        }
        if activeFilters != nil {
            fetchProperties.append(contentsOf: [
                \.kindRawValue, \.sourceAppBundleID, \.sourceAppName, \.captureTime,
            ])
            properties.append(contentsOf: [
                "kindRawValue", "sourceAppBundleID", "sourceAppName", "captureTime",
            ])
        }
        descriptor.propertiesToFetch = fetchProperties
        let models = try context.fetch(descriptor)
        fetchObserver?(
            RegisterFetchObservation(
                purpose: purpose,
                properties: properties,
                fetchLimit: descriptor.fetchLimit,
                resultCount: models.count
            )
        )
        try Task.checkCancellation()
        var rows: [(id: UUID, entryTime: Date?, putboardID: UUID?)] = []
        rows.reserveCapacity(models.count)
        let singlePutboardID = putboardIDs.first
        for (index, model) in models.enumerated() {
            if index % 64 == 0 {
                try Task.checkCancellation()
            }
            if let activeFilters {
                guard
                    activeFilters.matches(
                        kind: RegisterKind(rawValue: model.kindRawValue) ?? .text,
                        sourceAppBundleID: model.sourceAppBundleID,
                        sourceAppName: model.sourceAppName,
                        captureTime: model.captureTime,
                        now: now,
                        calendar: calendar
                    )
                else {
                    continue
                }
            }
            rows.append(
                (
                    model.id,
                    model.entryTime,
                    isMultiPutboard ? model.putboardID : singlePutboardID
                )
            )
        }
        try Task.checkCancellation()
        if isMultiPutboard {
            let putboardOrder = Dictionary(
                uniqueKeysWithValues: putboardIDs.enumerated().map { ($1, $0) }
            )
            rows.sort { lhs, rhs in
                StorageSnapshotSorting.multiPutboardRegisterOrder(
                    lhsEntry: lhs.entryTime,
                    lhsPutboardIndex: lhs.putboardID.flatMap { putboardOrder[$0] } ?? Int.max,
                    lhsID: lhs.id,
                    rhsEntry: rhs.entryTime,
                    rhsPutboardIndex: rhs.putboardID.flatMap { putboardOrder[$0] } ?? Int.max,
                    rhsID: rhs.id
                )
            }
        } else {
            rows.sort { lhs, rhs in
                StorageSnapshotSorting.registerEntryOrder(
                    lhsEntry: lhs.entryTime,
                    lhsID: lhs.id,
                    rhsEntry: rhs.entryTime,
                    rhsID: rhs.id
                )
            }
        }
        try Task.checkCancellation()
        return rows.map {
            RegisterSummary(
                id: $0.id,
                putboardID: $0.putboardID,
                entryTime: $0.entryTime
            )
        }
    }

    private func summaryPredicate(
        onPutboards putboardIDs: [UUID],
        matching query: String?
    ) -> Predicate<Register> {
        if putboardIDs.count == 1 {
            let putboardID = putboardIDs[0]
            if let query {
                return #Predicate<Register> { register in
                    register.putboardID == putboardID
                        && register.searchableText?.localizedStandardContains(query) == true
                }
            }
            return #Predicate<Register> { register in
                register.putboardID == putboardID
            }
        }
        let optionalPutboardIDs: [UUID?] = putboardIDs.map(Optional.some)
        if let query {
            return #Predicate<Register> { register in
                optionalPutboardIDs.contains(register.putboardID)
                    && register.searchableText?.localizedStandardContains(query) == true
            }
        }
        return #Predicate<Register> { register in
            optionalPutboardIDs.contains(register.putboardID)
        }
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

private nonisolated struct PresentationRequest: Sendable {
    let index: Int
    let snapshot: RegisterSnapshot
    let missingReferences: [MissingFileReference]
}

private nonisolated struct PresentationResult: Sendable {
    let index: Int
    let loaded: LoadedRegister
}

/// `@unchecked Sendable` invariant: `NSLock` guards the single boolean flag so
/// sibling presentation tasks and the scheduling parent can observe cancellation
/// without touching actor state.
private nonisolated final class PresentationCancellationFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }
}

private nonisolated enum PresentationBuildWorker {
    /// `@concurrent` keeps value-only presentation builds off the loader actor and
    /// off MainActor so the bounded group can run them in parallel.
    @concurrent
    static func build(
        _ request: PresentationRequest,
        using makePresentation: @escaping @Sendable (
            RegisterSnapshot,
            [MissingFileReference]
        ) throws -> LoadedRegister,
        cancellation: PresentationCancellationFlag
    ) async throws -> PresentationResult {
        try checkCancellation(cancellation)
        let loaded = try makePresentation(request.snapshot, request.missingReferences)
        try checkCancellation(cancellation)
        return PresentationResult(index: request.index, loaded: loaded)
    }

    private static func checkCancellation(
        _ cancellation: PresentationCancellationFlag
    ) throws {
        if Task.isCancelled || cancellation.isCancelled {
            cancellation.cancel()
            throw CancellationError()
        }
    }
}

private enum SearchTextBackfillError: Error, Equatable {
    case rowsRemainAfterEmptyBatch(Int)
}
