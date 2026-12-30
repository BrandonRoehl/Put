import Foundation
import SwiftData

/// Owns committed Search reads and one resumable migration per canonical store.
/// Each context lives entirely inside a synchronous actor-isolated fetch.
actor SwiftDataRegisterSearch {
    static let defaultBackfillBatchSize = 100
    private let container: ModelContainer
    private let backfillBatchSize: Int
    private let backfillObserver: (@Sendable (SearchTextBackfillBatch) async throws -> Void)?
    private let fetchObserver: (@Sendable (RegisterFetchObservation) -> Void)?
    private var backfillTask: Task<Void, Never>?
    private var backfillError: Error?
    private var didCompleteSearchTextBackfill = false

    init(
        container: ModelContainer,
        batchSize: Int = SwiftDataRegisterSearch.defaultBackfillBatchSize,
        observer: (@Sendable (SearchTextBackfillBatch) async throws -> Void)? = nil,
        fetchObserver: (@Sendable (RegisterFetchObservation) -> Void)? = nil
    ) {
        self.container = container
        self.backfillBatchSize = max(1, batchSize)
        self.backfillObserver = observer
        self.fetchObserver = fetchObserver
    }

    private func prepare(_ query: String) async throws {
        try Task.checkCancellation()
        if query.isEmpty {
            startSearchTextBackfillIfNeeded()
        } else {
            try await ensureSearchTextBackfillCompleted()
            try Task.checkCancellation()
        }
    }

    func summaries(
        onRegisterBins ids: [UUID], matching query: String,
        filters: SearchFilters? = nil, now: Date = Date(), calendar: Calendar = .current,
        cachedActive: [RegisterSummary]? = nil
    ) async throws -> RegisterSummaryList {
        let registerBinIDs = deduplicatedRegisterBinIDs(ids)
        guard !registerBinIDs.isEmpty else { return RegisterSummaryList(active: [], visible: []) }
        try await prepare(query)
        let active = try cachedActive ?? fetchOrderedSummaries(
            onRegisterBins: registerBinIDs,
            purpose: .summaries(query: query),
            matching: nil
        )
        guard !query.isEmpty else {
            return RegisterSummaryList(active: active, visible: active)
        }
        try Task.checkCancellation()
        // Matching runs as one storage predicate over the selected RegisterBins,
        // the single derived searchable-text projection, and active filter
        // groups; only lightweight identities return, never full searchable
        // text or payloads.
        let visible = try fetchOrderedSummaries(
            onRegisterBins: registerBinIDs,
            purpose: .summaries(query: query),
            matching: query,
            filters: filters,
            now: now,
            calendar: calendar
        )
        try Task.checkCancellation()
        return RegisterSummaryList(active: active, visible: visible)
    }

    func sourceApps(
        onRegisterBins registerBinIDs: [UUID]
    ) async throws -> [SearchSourceAppOption] {
        try Task.checkCancellation()
        let boards = deduplicatedRegisterBinIDs(registerBinIDs)
        guard !boards.isEmpty else { return [] }
        let optionalRegisterBinIDs: [UUID?] = boards.map(Optional.some)
        let predicate = #Predicate<Register> { register in
            optionalRegisterBinIDs.contains(register.registerBinID)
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

    private func deduplicatedRegisterBinIDs(_ ids: [UUID]) -> [UUID] {
        var seen = Set<UUID>()
        return ids.filter { seen.insert($0).inserted }
    }

    private func fetchOrderedSummaries(
        onRegisterBins registerBinIDs: [UUID],
        purpose: RegisterFetchPurpose,
        matching query: String?,
        filters: SearchFilters? = nil,
        now: Date = Date(),
        calendar: Calendar = .current
    ) throws -> [RegisterSummary] {
        try Task.checkCancellation()
        let predicate = summaryPredicate(onRegisterBins: registerBinIDs, matching: query)
        let isMultiRegisterBin = registerBinIDs.count > 1
        let activeFilters = filters.flatMap { $0.hasAdditionalFilters ? $0 : nil }
        // A fresh context prevents a partial summary fetch from sharing
        // registered model state with the storage predicate fetch.
        let context = ModelContext(container)
        var descriptor = FetchDescriptor<Register>(predicate: predicate)
        var fetchProperties: [PartialKeyPath<Register>] = [\.id, \.entryTime]
        var properties = ["id", "entryTime"]
        if isMultiRegisterBin {
            fetchProperties.append(\.registerBinID)
            properties.append("registerBinID")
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
        var rows: [(id: UUID, entryTime: Date?, registerBinID: UUID?)] = []
        rows.reserveCapacity(models.count)
        let singleRegisterBinID = registerBinIDs.first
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
                    isMultiRegisterBin ? model.registerBinID : singleRegisterBinID
                )
            )
        }
        try Task.checkCancellation()
        if isMultiRegisterBin {
            let registerBinOrder = Dictionary(
                uniqueKeysWithValues: registerBinIDs.enumerated().map { ($1, $0) }
            )
            rows.sort { lhs, rhs in
                StorageSnapshotSorting.multiRegisterBinRegisterOrder(
                    lhsEntry: lhs.entryTime,
                    lhsRegisterBinIndex: lhs.registerBinID.flatMap { registerBinOrder[$0] } ?? Int.max,
                    lhsID: lhs.id,
                    rhsEntry: rhs.entryTime,
                    rhsRegisterBinIndex: rhs.registerBinID.flatMap { registerBinOrder[$0] } ?? Int.max,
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
                registerBinID: $0.registerBinID,
                entryTime: $0.entryTime
            )
        }
    }

    /// External consumers need preview fields, never full pasteboard payloads.
    func matches(_ request: RegisterSearchRequest) async throws -> [RegisterSnapshot] {
        guard !request.boardIDs.isEmpty, request.limit > 0 else { return [] }
        let query = request.query
        try await prepare(query)
        let predicate = summaryPredicate(
            onRegisterBins: Array(request.boardIDs), matching: query.isEmpty ? nil : query,
            kind: request.kind
        )
        let context = ModelContext(container)
        var descriptor = FetchDescriptor<Register>(predicate: predicate)
        descriptor.propertiesToFetch = [
            \.id, \.registerBinID, \.kindRawValue, \.text, \.sourceAppBundleID,
            \.sourceAppName, \.captureTime, \.entryTime,
        ]
        let models = try context.fetch(descriptor)
        try Task.checkCancellation()
        var matches: [RegisterSnapshot] = []
        for model in models {
            try Task.checkCancellation()
            matches.append(RegisterSnapshot(
                id: model.id, registerBinID: model.registerBinID,
                kind: RegisterKind(rawValue: model.kindRawValue) ?? .text,
                text: model.text, sourceAppBundleID: model.sourceAppBundleID,
                sourceAppName: model.sourceAppName, isSyncEligible: false,
                captureTime: model.captureTime, entryTime: model.entryTime, updatedAt: nil
            ))
        }
        matches.sort(by: request.precedes)
        try Task.checkCancellation()
        return Array(matches.prefix(request.limit))
    }

    private func summaryPredicate(
        onRegisterBins registerBinIDs: [UUID],
        matching query: String?,
        kind: RegisterKind? = nil
    ) -> Predicate<Register> {
        if let kind {
            let ids: [UUID?] = registerBinIDs.map(Optional.some)
            let raw = kind.rawValue
            if let query {
                return #Predicate<Register> { register in
                    ids.contains(register.registerBinID) && register.kindRawValue == raw
                        && register.searchableText?.localizedStandardContains(query) == true
                }
            }
            return #Predicate<Register> { register in
                ids.contains(register.registerBinID) && register.kindRawValue == raw
            }
        }
        if registerBinIDs.count == 1 {
            let registerBinID = registerBinIDs[0]
            if let query {
                return #Predicate<Register> { register in
                    register.registerBinID == registerBinID
                        && register.searchableText?.localizedStandardContains(query) == true
                }
            }
            return #Predicate<Register> { register in
                register.registerBinID == registerBinID
            }
        }
        let optionalRegisterBinIDs: [UUID?] = registerBinIDs.map(Optional.some)
        if let query {
            return #Predicate<Register> { register in
                optionalRegisterBinIDs.contains(register.registerBinID)
                    && register.searchableText?.localizedStandardContains(query) == true
            }
        }
        return #Predicate<Register> { register in
            optionalRegisterBinIDs.contains(register.registerBinID)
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
                registerBinID: nil,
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
