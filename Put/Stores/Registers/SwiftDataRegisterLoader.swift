import Foundation
import SwiftData

/// Background SwiftData reader for lightweight summaries, search, and viewport
/// Register snapshots plus their derived card presentations.
actor SwiftDataRegisterLoader: RegisterLoading {
    private let container: ModelContainer
    private let fileReferences: (any MissingReferenceChecking)?
    private var didBackfillSearchText = false

    init(
        container: ModelContainer,
        fileReferences: (any MissingReferenceChecking)? = nil
    ) {
        self.container = container
        self.fileReferences = fileReferences
    }

    func summaries(
        onPutboard putboardID: UUID,
        matching query: String
    ) async throws -> RegisterSummaryList {
        try ensureSearchTextBackfill()
        let context = ModelContext(container)
        var descriptor = FetchDescriptor<Register>(
            predicate: #Predicate { register in register.putboardID == putboardID }
        )
        if query.isEmpty {
            descriptor.propertiesToFetch = [\.id, \.entryTime]
        } else {
            descriptor.propertiesToFetch = [\.id, \.entryTime, \.searchableText]
        }
        let models = try context.fetch(descriptor)
        let rows: [(id: UUID, entryTime: Date?, searchText: String)] = models.map {
            ($0.id, $0.entryTime, query.isEmpty ? "" : ($0.searchableText ?? ""))
        }
        let sorted = rows.sorted { lhs, rhs in
            let lhsEntry = lhs.entryTime ?? .distantPast
            let rhsEntry = rhs.entryTime ?? .distantPast
            if lhsEntry != rhsEntry { return lhsEntry > rhsEntry }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        let active = sorted.map { RegisterSummary(id: $0.id) }
        let visible =
            query.isEmpty
            ? active
            : sorted
                .filter {
                    RegisterSnapshot.matches(searchableText: $0.searchText, query: query)
                }
                .map { RegisterSummary(id: $0.id) }
        return RegisterSummaryList(active: active, visible: visible)
    }

    func loadRegisters(ids: [UUID]) async throws -> [LoadedRegister] {
        guard !ids.isEmpty else { return [] }
        let uniqueIDs = Array(Set(ids))
        let context = ModelContext(container)
        let descriptor = FetchDescriptor<Register>(
            predicate: #Predicate { register in uniqueIDs.contains(register.id) }
        )
        let models = try context.fetch(descriptor)
        return models.map(loadedRegister(from:))
    }

    func loadRegister(id: UUID) async throws -> LoadedRegister? {
        let context = ModelContext(container)
        let descriptor = FetchDescriptor<Register>(
            predicate: #Predicate { register in register.id == id }
        )
        guard let model = try context.fetch(descriptor).first else { return nil }
        return loadedRegister(from: model)
    }

    func canCommit(_ loaded: LoadedRegister) async -> Bool {
        guard let fileReferences else {
            return loaded.snapshot.localFileReferences.isEmpty
        }
        return fileReferences.missingReferences(for: loaded.snapshot).isEmpty
    }

    private func loadedRegister(from model: Register) -> LoadedRegister {
        let snapshot = RegisterSnapshot(model: model)
        let missing = fileReferences?.missingReferences(for: snapshot) ?? []
        return RegisterCardPresentationBuilder.make(
            register: snapshot,
            missingReferences: missing
        )
    }

    /// One-time background backfill for canonical rows saved before derived
    /// searchable text was persisted.
    private func ensureSearchTextBackfill() throws {
        guard !didBackfillSearchText else { return }
        let probeDescriptor = searchTextBackfillDescriptor(fetchLimit: 1)
        guard try ModelContext(container).fetch(probeDescriptor).isEmpty == false else {
            didBackfillSearchText = true
            return
        }

        let context = ModelContext(container)
        let legacy = try context.fetch(searchTextBackfillDescriptor())
        for model in legacy {
            model.searchableText = RegisterSnapshot(model: model).searchableText
        }
        if context.hasChanges {
            try context.save()
        }
        didBackfillSearchText = true
    }

    private func searchTextBackfillDescriptor(fetchLimit: Int? = nil) -> FetchDescriptor<Register> {
        var descriptor = FetchDescriptor<Register>(
            predicate: #Predicate { register in register.searchableText == nil }
        )
        if let fetchLimit {
            descriptor.fetchLimit = fetchLimit
        }
        return descriptor
    }
}
