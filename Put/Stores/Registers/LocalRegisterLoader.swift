import Foundation

/// Request observed by a local loading hook so tests can gate or cancel work
/// deterministically without a SwiftData container.
nonisolated enum LocalRegisterLoadRequest: Equatable, Sendable {
    case summaries(index: Int, registerBinID: UUID, query: String)
    case sourceApps(index: Int, registerBinIDs: [UUID])
    case loadRegisters(index: Int, ids: [UUID])
    case loadSnapshot(id: UUID)
    case canCommit(id: UUID)
}

/// In-memory `RegisterLoading` adapter for SwiftUI previews and deterministic
/// overlay tests. It preserves production summary ordering, localized Search
/// matching, viewport presentation building, snapshot-only reads, and
/// fresh file-health checks without requiring a SwiftData container.
actor LocalRegisterLoader: RegisterLoading {
    typealias PresentationBuilder = @Sendable (
        RegisterSnapshot,
        [MissingFileReference]
    ) throws -> LoadedRegister

    private var snapshots: [UUID: RegisterSnapshot]
    private var missingReferences: [UUID: [MissingFileReference]]
    private var healthResults: [UUID: Bool]
    private let onRequest: (@Sendable (LocalRegisterLoadRequest) async throws -> Void)?
    private let makePresentation: PresentationBuilder
    private var summaryCount = 0
    private var sourceAppCount = 0
    private var viewportCount = 0

    init(
        registers: [RegisterSnapshot] = [],
        missingReferences: [UUID: [MissingFileReference]] = [:],
        healthResults: [UUID: Bool] = [:],
        onRequest: (@Sendable (LocalRegisterLoadRequest) async throws -> Void)? = nil,
        makePresentation: @escaping PresentationBuilder = {
            try RegisterCardPresentationBuilder.makeCancellable(
                register: $0,
                missingReferences: $1
            )
        }
    ) {
        var keyed: [UUID: RegisterSnapshot] = [:]
        for register in registers {
            keyed[register.id] = register
        }
        self.snapshots = keyed
        self.missingReferences = missingReferences
        self.healthResults = healthResults
        self.onRequest = onRequest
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
        try await summariesWithOptionalFilters(
            onRegisterBins: registerBinIDs,
            matching: query,
            filters: nil,
            now: Date(),
            calendar: .current
        )
    }

    func summaries(
        onRegisterBins registerBinIDs: [UUID],
        matching query: String,
        filters: SearchFilters,
        now: Date,
        calendar: Calendar,
        cachedActive: [RegisterSummary]? = nil
    ) async throws -> RegisterSummaryList {
        try await summariesWithOptionalFilters(
            onRegisterBins: registerBinIDs,
            matching: query,
            filters: filters,
            now: now,
            calendar: calendar,
            cachedActive: cachedActive
        )
    }

    private func summariesWithOptionalFilters(
        onRegisterBins registerBinIDs: [UUID],
        matching query: String,
        filters: SearchFilters?,
        now: Date,
        calendar: Calendar,
        cachedActive: [RegisterSummary]? = nil
    ) async throws -> RegisterSummaryList {
        try Task.checkCancellation()
        let boards = deduplicated(registerBinIDs)
        guard !boards.isEmpty else {
            return RegisterSummaryList(active: [], visible: [])
        }
        summaryCount += 1
        try await onRequest?(
            .summaries(index: summaryCount, registerBinID: boards[0], query: query)
        )
        try Task.checkCancellation()
        let active = cachedActive ?? orderedSnapshots(onRegisterBins: boards).map { snapshot in
            RegisterSummary(
                id: snapshot.id,
                registerBinID: snapshot.registerBinID,
                entryTime: snapshot.entryTime
            )
        }
        guard !query.isEmpty || filters?.hasAdditionalFilters == true else {
            return RegisterSummaryList(active: active, visible: active)
        }
        try Task.checkCancellation()
        let visible = active.compactMap { summary -> RegisterSummary? in
            guard let snapshot = snapshots[summary.id],
                snapshot.matchesSearch(query),
                filters.map { $0.matches(snapshot, now: now, calendar: calendar) } ?? true
            else {
                return nil
            }
            return summary
        }
        try Task.checkCancellation()
        return RegisterSummaryList(active: active, visible: visible)
    }

    func sourceApps(
        onRegisterBins registerBinIDs: [UUID]
    ) async throws -> [SearchSourceAppOption] {
        try Task.checkCancellation()
        let boards = deduplicated(registerBinIDs)
        guard !boards.isEmpty else { return [] }
        sourceAppCount += 1
        try await onRequest?(.sourceApps(index: sourceAppCount, registerBinIDs: boards))
        try Task.checkCancellation()
        let selected = Set(boards)
        let scoped = snapshots.values.filter { snapshot in
            snapshot.registerBinID.map(selected.contains) ?? false
        }
        try Task.checkCancellation()
        return SearchSourceAppOption.options(from: Array(scoped))
    }

    func loadRegisters(ids: [UUID]) async throws -> [LoadedRegister] {
        try Task.checkCancellation()
        viewportCount += 1
        let uniqueIDs = deduplicated(ids)
        try await onRequest?(.loadRegisters(index: viewportCount, ids: uniqueIDs))
        try Task.checkCancellation()
        var loaded: [LoadedRegister] = []
        loaded.reserveCapacity(uniqueIDs.count)
        for (index, id) in uniqueIDs.enumerated() {
            if index % 32 == 0 {
                try Task.checkCancellation()
            }
            guard let snapshot = snapshots[id] else { continue }
            try Task.checkCancellation()
            loaded.append(
                try makePresentation(snapshot, missingReferences[id] ?? [])
            )
        }
        try Task.checkCancellation()
        return loaded
    }

    func loadSnapshot(id: UUID) async throws -> RegisterSnapshot? {
        try Task.checkCancellation()
        try await onRequest?(.loadSnapshot(id: id))
        try Task.checkCancellation()
        return snapshots[id]
    }

    func canCommit(_ snapshot: RegisterSnapshot) async -> Bool {
        guard !Task.isCancelled else { return false }
        do {
            try await onRequest?(.canCommit(id: snapshot.id))
        } catch {
            return false
        }
        guard !Task.isCancelled else { return false }
        if let health = healthResults[snapshot.id] {
            return health
        }
        if let missing = missingReferences[snapshot.id] {
            return missing.isEmpty
        }
        return snapshot.localFileReferences.isEmpty
    }

    func replaceRegisters(_ registers: [RegisterSnapshot]) {
        var keyed: [UUID: RegisterSnapshot] = [:]
        for register in registers {
            keyed[register.id] = register
        }
        snapshots = keyed
    }

    func setMissingReferences(_ references: [MissingFileReference], for id: UUID) {
        missingReferences[id] = references
    }

    func setHealth(_ healthy: Bool, for id: UUID) {
        healthResults[id] = healthy
    }

    private func orderedSnapshots(onRegisterBins registerBinIDs: [UUID]) -> [RegisterSnapshot] {
        if registerBinIDs.count == 1 {
            let registerBinID = registerBinIDs[0]
            return snapshots.values
                .filter { $0.registerBinID == registerBinID }
                .sorted { StorageSnapshotSorting.registers($0, $1) }
        }
        let registerBinOrder = Dictionary(
            uniqueKeysWithValues: registerBinIDs.enumerated().map { ($1, $0) }
        )
        let selected = Set(registerBinIDs)
        return snapshots.values
            .filter { snapshot in
                snapshot.registerBinID.map(selected.contains) ?? false
            }
            .sorted { lhs, rhs in
                StorageSnapshotSorting.multiRegisterBinRegisterOrder(
                    lhsEntry: lhs.entryTime,
                    lhsRegisterBinIndex: lhs.registerBinID.flatMap { registerBinOrder[$0] } ?? Int.max,
                    lhsID: lhs.id,
                    rhsEntry: rhs.entryTime,
                    rhsRegisterBinIndex: rhs.registerBinID.flatMap { registerBinOrder[$0] } ?? Int.max,
                    rhsID: rhs.id
                )
            }
    }

    private func deduplicated(_ ids: [UUID]) -> [UUID] {
        var seen = Set<UUID>()
        return ids.filter { seen.insert($0).inserted }
    }

    /// Small in-memory fixtures for SwiftUI previews.
    static func preview() -> LocalRegisterLoader {
        let now = Date()
        let history = RegisterBinIdentifiers.clipboardHistory
        let registers = [
            RegisterSnapshot(
                id: UUID(),
                registerBinID: history,
                kind: .text,
                text: "Copied from Notes",
                sourceAppName: "Notes",
                isSyncEligible: true,
                captureTime: now,
                entryTime: now,
                updatedAt: now
            ),
            RegisterSnapshot(
                id: UUID(),
                registerBinID: history,
                kind: .text,
                text: "https://put.app",
                sourceAppName: "Safari",
                isSyncEligible: true,
                captureTime: now.addingTimeInterval(-60),
                entryTime: now.addingTimeInterval(-60),
                updatedAt: now.addingTimeInterval(-60)
            ),
            RegisterSnapshot(
                id: UUID(),
                registerBinID: history,
                kind: .text,
                text: "A small preview fixture",
                sourceAppName: "Terminal",
                isSyncEligible: true,
                captureTime: now.addingTimeInterval(-120),
                entryTime: now.addingTimeInterval(-120),
                updatedAt: now.addingTimeInterval(-120)
            ),
        ]
        return LocalRegisterLoader(registers: registers)
    }
}
