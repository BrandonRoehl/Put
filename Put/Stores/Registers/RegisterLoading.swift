import Foundation

/// Lightweight ordered identity of a Register, without payload blobs.
///
/// `putboardID` and `entryTime` are optional so focused test fixtures and
/// legacy single-Putboard call sites can construct an identity with only `id`.
/// Production summaries populate both for cross-Putboard ordering and context.
nonisolated struct RegisterSummary: Equatable, Hashable, Identifiable, Sendable {
    let id: UUID
    let putboardID: UUID?
    let entryTime: Date?

    init(id: UUID, putboardID: UUID? = nil, entryTime: Date? = nil) {
        self.id = id
        self.putboardID = putboardID
        self.entryTime = entryTime
    }
}

/// Ordered active Register identities plus the filtered view for a search query.
nonisolated struct RegisterSummaryList: Equatable, Sendable {
    var active: [RegisterSummary]
    var visible: [RegisterSummary]
}

/// One bounded legacy derived-text backfill batch that has been saved.
nonisolated struct SearchTextBackfillBatch: Equatable, Sendable {
    let index: Int
    let registerIDs: [UUID]
}

/// Observable shape of a Register fetch used to verify bounded request behavior.
nonisolated enum RegisterFetchPurpose: Equatable, Sendable {
    case summaries(query: String)
    case sourceApps
    case backfillBatch
    case loadRegisters
    case loadSnapshot
}

nonisolated struct RegisterFetchObservation: Equatable, Sendable {
    let purpose: RegisterFetchPurpose
    let properties: [String]?
    let fetchLimit: Int?
    let resultCount: Int
}

/// Background reads the overlay uses to load summaries, viewport Registers with
/// card presentation, and snapshot-only reads for actions.
nonisolated protocol RegisterLoading: Sendable {
    func summaries(
        onPutboard putboardID: UUID,
        matching query: String
    ) async throws -> RegisterSummaryList
    /// Searches the ordered Putboard scope in one storage query, never one query
    /// per Putboard. A single-element scope preserves that Putboard's order.
    func summaries(
        onPutboards putboardIDs: [UUID],
        matching query: String
    ) async throws -> RegisterSummaryList
    /// Storage-driven filtered Search over the selected accessible Putboard
    /// scope. An empty query ignores filter groups and returns the normal list.
    /// Cached identities must belong to this exact ordered scope and revision.
    func summaries(
        onPutboards ids: [UUID], matching query: String, filters: SearchFilters,
        now: Date, calendar: Calendar, cachedActive: [RegisterSummary]?
    ) async throws -> RegisterSummaryList
    /// Distinct Source apps present in the selected Putboard scope, for the
    /// Search filter popover. One bounded storage read per scope load.
    func sourceApps(
        onPutboards putboardIDs: [UUID]
    ) async throws -> [SearchSourceAppOption]
    func loadRegisters(ids: [UUID]) async throws -> [LoadedRegister]
    func loadSnapshot(id: UUID) async throws -> RegisterSnapshot?
    func canCommit(_ snapshot: RegisterSnapshot) async -> Bool
}

extension RegisterLoading {
    func canCommit(_ snapshot: RegisterSnapshot) async -> Bool {
        snapshot.localFileReferences.isEmpty
    }

    /// Compatibility fallback for lightweight test adapters that only implement
    /// active-Putboard summaries. Production loaders override this with one
    /// storage predicate over the full selected scope.
    func summaries(
        onPutboards putboardIDs: [UUID],
        matching query: String
    ) async throws -> RegisterSummaryList {
        let boards = deduplicatedPutboardIDs(putboardIDs)
        guard !boards.isEmpty else {
            return RegisterSummaryList(active: [], visible: [])
        }
        if boards.count == 1 {
            return try await summaries(onPutboard: boards[0], matching: query)
        }
        var active: [RegisterSummary] = []
        var visible: [RegisterSummary] = []
        for boardID in boards {
            try Task.checkCancellation()
            let list = try await summaries(onPutboard: boardID, matching: query)
            active.append(
                contentsOf: list.active.map {
                    RegisterSummary(
                        id: $0.id,
                        putboardID: $0.putboardID ?? boardID,
                        entryTime: $0.entryTime
                    )
                }
            )
            visible.append(
                contentsOf: list.visible.map {
                    RegisterSummary(
                        id: $0.id,
                        putboardID: $0.putboardID ?? boardID,
                        entryTime: $0.entryTime
                    )
                }
            )
        }
        let boardOrder = Dictionary(
            uniqueKeysWithValues: boards.enumerated().map { ($1, $0) }
        )
        let sort: (RegisterSummary, RegisterSummary) -> Bool = { lhs, rhs in
            StorageSnapshotSorting.multiPutboardRegisterOrder(
                lhsEntry: lhs.entryTime,
                lhsPutboardIndex: boardOrder[lhs.putboardID ?? boards[0]] ?? Int.max,
                lhsID: lhs.id,
                rhsEntry: rhs.entryTime,
                rhsPutboardIndex: boardOrder[rhs.putboardID ?? boards[0]] ?? Int.max,
                rhsID: rhs.id
            )
        }
        return RegisterSummaryList(
            active: active.sorted(by: sort),
            visible: visible.sorted(by: sort)
        )
    }

    /// Compatibility fallback for lightweight test adapters that only implement
    /// the unfiltered summary overloads.
    func summaries(
        onPutboards putboardIDs: [UUID],
        matching query: String,
        filters: SearchFilters,
        now: Date,
        calendar: Calendar,
        cachedActive: [RegisterSummary]? = nil
    ) async throws -> RegisterSummaryList {
        try await summaries(onPutboards: putboardIDs, matching: query)
    }

    /// Compatibility fallback for lightweight test adapters without Source app
    /// metadata; production and local adapters provide distinct options.
    func sourceApps(
        onPutboards putboardIDs: [UUID]
    ) async throws -> [SearchSourceAppOption] {
        []
    }

    func sourceApps(
        onPutboard putboardID: UUID
    ) async throws -> [SearchSourceAppOption] {
        try await sourceApps(onPutboards: [putboardID])
    }

    private func deduplicatedPutboardIDs(_ ids: [UUID]) -> [UUID] {
        var seen = Set<UUID>()
        return ids.filter { seen.insert($0).inserted }
    }
}
