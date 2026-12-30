import Foundation

/// Lightweight ordered identity of a Register, without payload blobs.
nonisolated struct RegisterSummary: Equatable, Hashable, Identifiable, Sendable {
    let id: UUID

    init(id: UUID) {
        self.id = id
    }
}

/// Ordered active Register identities plus the filtered view for a search query.
nonisolated struct RegisterSummaryList: Equatable, Sendable {
    var active: [RegisterSummary]
    var visible: [RegisterSummary]
}

/// Background reads the overlay uses to load only summaries and viewport Registers.
nonisolated protocol RegisterLoading: Sendable {
    func summaries(
        onPutboard putboardID: UUID,
        matching query: String
    ) async throws -> RegisterSummaryList
    func loadRegisters(ids: [UUID]) async throws -> [LoadedRegister]
    func loadRegister(id: UUID) async throws -> LoadedRegister?
    func canCommit(_ loaded: LoadedRegister) async -> Bool
}

extension RegisterLoading {
    func canCommit(_ loaded: LoadedRegister) async -> Bool {
        loaded.presentation.missingReferences.isEmpty
            && loaded.snapshot.localFileReferences.isEmpty
    }
}
