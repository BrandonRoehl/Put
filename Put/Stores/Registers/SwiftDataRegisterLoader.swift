import Foundation
import SwiftData

/// Background SwiftData reader for lightweight summaries, search, and viewport
/// Register snapshots plus their derived card presentations.
actor SwiftDataRegisterLoader: RegisterLoading {
    static let maxConcurrentPresentations = 4

    typealias PresentationBuilder = @Sendable (
        RegisterSnapshot,
        [MissingFileReference]
    ) throws -> LoadedRegister

    private let container: ModelContainer
    private let fileReferences: (any MissingReferenceChecking)?
    private let search: SwiftDataRegisterSearch
    private let fetchObserver: (@Sendable (RegisterFetchObservation) -> Void)?
    private let makePresentation: PresentationBuilder

    init(
        container: ModelContainer,
        fileReferences: (any MissingReferenceChecking)? = nil,
        search: SwiftDataRegisterSearch? = nil,
        searchTextBackfillBatchSize: Int = SwiftDataRegisterSearch.defaultBackfillBatchSize,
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
        self.search = search ?? SwiftDataRegisterSearch(
            container: container, batchSize: searchTextBackfillBatchSize,
            observer: searchTextBackfillObserver, fetchObserver: fetchObserver
        )
        self.fetchObserver = fetchObserver
        self.makePresentation = makePresentation
    }

    func summaries(
        onRegisterBin registerBinID: UUID,
        matching query: String
    ) async throws -> RegisterSummaryList {
        try await summaries(onRegisterBins: [registerBinID], matching: query)
    }

    func summaries(
        onRegisterBins registerBinIDs: [UUID],
        matching query: String
    ) async throws -> RegisterSummaryList {
        try await search.summaries(onRegisterBins: registerBinIDs, matching: query)
    }

    func summaries(
        onRegisterBins ids: [UUID], matching query: String, filters: SearchFilters,
        now: Date, calendar: Calendar, cachedActive: [RegisterSummary]? = nil
    ) async throws -> RegisterSummaryList {
        try await search.summaries(
            onRegisterBins: ids, matching: query, filters: filters, now: now,
            calendar: calendar, cachedActive: cachedActive
        )
    }

    func sourceApps(onRegisterBins ids: [UUID]) async throws -> [SearchSourceAppOption] {
        try await search.sourceApps(onRegisterBins: ids)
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
