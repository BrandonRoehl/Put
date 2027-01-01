import Foundation
import Testing

@testable import Put

actor RegisterLoadGate {
    private var started = false
    private var startWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    func hold() async {
        started = true
        for waiter in startWaiters {
            waiter.resume()
        }
        startWaiters.removeAll()
        await withCheckedContinuation { continuation in
            releaseWaiter = continuation
        }
    }

    func waitUntilHeld() async {
        guard !started else { return }
        await withCheckedContinuation { continuation in
            startWaiters.append(continuation)
        }
    }

    func release() {
        releaseWaiter?.resume()
        releaseWaiter = nil
    }
}

/// Holds selected loader generations and records cooperative cancellation.
actor RegisterGenerationGate {
    private let heldGenerations: Set<Int>?
    private var started: Set<Int> = []
    private var cancelled: Set<Int> = []
    private var startWaiters: [Int: [CheckedContinuation<Void, Never>]] = [:]
    private var releaseWaiters: [Int: CheckedContinuation<Void, Never>] = [:]
    private var cancelWaiters: [Int: [CheckedContinuation<Void, Never>]] = [:]

    init(holding heldGenerations: Set<Int>? = nil) {
        self.heldGenerations = heldGenerations
    }

    func hold(_ generation: Int) async {
        started.insert(generation)
        for waiter in startWaiters.removeValue(forKey: generation) ?? [] {
            waiter.resume()
        }
        guard heldGenerations?.contains(generation) ?? true else { return }
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                releaseWaiters[generation] = continuation
            }
        } onCancel: {
            Task { await self.markCancelled(generation) }
        }
    }

    func waitUntilHeld(_ generation: Int) async {
        guard !started.contains(generation) else { return }
        await withCheckedContinuation { continuation in
            startWaiters[generation, default: []].append(continuation)
        }
    }

    func waitUntilCancelled(_ generation: Int) async {
        guard !cancelled.contains(generation) else { return }
        await withCheckedContinuation { continuation in
            cancelWaiters[generation, default: []].append(continuation)
        }
    }

    func release(_ generation: Int) {
        releaseWaiters.removeValue(forKey: generation)?.resume()
    }

    private func markCancelled(_ generation: Int) {
        cancelled.insert(generation)
        for waiter in cancelWaiters.removeValue(forKey: generation) ?? [] {
            waiter.resume()
        }
    }
}

actor FakeRegisterLoader: RegisterLoading {
    private(set) var active: [RegisterSummary]
    private let summariesByRegisterBin: [UUID: [RegisterSummary]]
    private(set) var searchResults: [String: [RegisterSummary]]
    private(set) var loaded: [UUID: LoadedRegister]
    private(set) var summaryRequests: [(registerBinID: UUID, query: String)] = []
    private(set) var scopeSummaryRequests: [(registerBinIDs: [UUID], query: String)] = []
    private(set) var summaryCancellationStates: [Int: Bool] = [:]
    private(set) var batchRequests: [[UUID]] = []
    private(set) var batchCancellationStates: [Int: Bool] = [:]
    private(set) var batchStartEvents: [Int: Int] = [:]
    private(set) var batchFinishEvents: [Int: Int] = [:]
    private var batchEventCount = 0
    private(set) var singleSnapshotRequests: [UUID] = []
    private(set) var healthChecks: [UUID] = []
    private(set) var presentationBuilds = 0
    private var healthResults: [UUID: Bool]
    private let loadGates: [UUID: RegisterLoadGate]
    private let healthGates: [UUID: RegisterLoadGate]
    private let summaryGate: RegisterGenerationGate?
    private let batchGate: RegisterGenerationGate?
    private let failingBatches: Set<Int>
    private let failingSummaries: Set<Int>
    private let throwsOnCancellation: Bool

    init(
        active: [RegisterSummary],
        summariesByRegisterBin: [UUID: [RegisterSummary]] = [:],
        searchResults: [String: [RegisterSummary]] = [:],
        loaded: [UUID: LoadedRegister] = [:],
        healthResults: [UUID: Bool] = [:],
        loadGates: [UUID: RegisterLoadGate] = [:],
        healthGates: [UUID: RegisterLoadGate] = [:],
        summaryGate: RegisterGenerationGate? = nil,
        batchGate: RegisterGenerationGate? = nil,
        failingBatches: Set<Int> = [],
        failingSummaries: Set<Int> = [],
        throwsOnCancellation: Bool = false
    ) {
        self.active = active
        self.summariesByRegisterBin = summariesByRegisterBin
        self.searchResults = searchResults
        self.loaded = loaded
        self.healthResults = healthResults
        self.loadGates = loadGates
        self.healthGates = healthGates
        self.summaryGate = summaryGate
        self.batchGate = batchGate
        self.failingBatches = failingBatches
        self.failingSummaries = failingSummaries
        self.throwsOnCancellation = throwsOnCancellation
    }

    func summaries(
        onRegisterBin registerBinID: UUID,
        matching query: String
    ) async throws -> RegisterSummaryList {
        summaryRequests.append((registerBinID, query))
        scopeSummaryRequests.append(([registerBinID], query))
        let generation = summaryRequests.count
        if let summaryGate {
            await summaryGate.hold(generation)
        }
        summaryCancellationStates[generation] = Task.isCancelled
        if throwsOnCancellation && Task.isCancelled {
            throw CancellationError()
        }
        if failingSummaries.contains(generation) { throw LoadFailure.injected }
        let boardActive = summariesByRegisterBin[registerBinID] ?? active
        let visible = query.isEmpty ? boardActive : (searchResults[query] ?? [])
        return RegisterSummaryList(active: boardActive, visible: visible)
    }

    func summaries(
        onRegisterBins registerBinIDs: [UUID],
        matching query: String
    ) async throws -> RegisterSummaryList {
        if registerBinIDs.count == 1, let registerBinID = registerBinIDs.first {
            return try await summaries(onRegisterBin: registerBinID, matching: query)
        }
        summaryRequests.append((registerBinIDs.first ?? UUID(), query))
        scopeSummaryRequests.append((registerBinIDs, query))
        let generation = summaryRequests.count
        if let summaryGate {
            await summaryGate.hold(generation)
        }
        summaryCancellationStates[generation] = Task.isCancelled
        if throwsOnCancellation && Task.isCancelled {
            throw CancellationError()
        }
        if failingSummaries.contains(generation) { throw LoadFailure.injected }
        var combinedActive: [RegisterSummary] = []
        for registerBinID in registerBinIDs {
            let boardActive =
                summariesByRegisterBin[registerBinID]
                ?? (registerBinID == RegisterBinIdentifiers.clipboardHistory ? active : [])
            combinedActive.append(
                contentsOf: boardActive.map {
                    RegisterSummary(
                        id: $0.id,
                        registerBinID: $0.registerBinID ?? registerBinID,
                        entryTime: $0.entryTime
                    )
                }
            )
        }
        let selectedIDs = Set(registerBinIDs)
        let activeOrdered = combinedActive.filter { summary in
            summary.registerBinID.map(selectedIDs.contains) ?? true
        }
        guard !query.isEmpty else {
            return RegisterSummaryList(active: activeOrdered, visible: activeOrdered)
        }
        let visible = (searchResults[query] ?? []).compactMap { summary -> RegisterSummary? in
            guard let registerBinID = summary.registerBinID,
                !selectedIDs.contains(registerBinID)
            else {
                return summary
            }
            return nil
        }
        return RegisterSummaryList(active: activeOrdered, visible: visible)
    }

    func loadRegisters(ids: [UUID]) async throws -> [LoadedRegister] {
        batchRequests.append(ids)
        let generation = batchRequests.count
        batchStartEvents[generation] = nextBatchEvent()
        defer { batchFinishEvents[generation] = nextBatchEvent() }
        if let batchGate {
            await batchGate.hold(generation)
        }
        batchCancellationStates[generation] = Task.isCancelled
        if throwsOnCancellation && Task.isCancelled {
            throw CancellationError()
        }
        if failingBatches.contains(generation) { throw LoadFailure.injected }
        return ids.compactMap { id in
            guard let source = loaded[id] else { return nil }
            presentationBuilds += 1
            var result = RegisterCardPresentationBuilder.make(
                register: source.snapshot,
                missingReferences: source.presentation.missingReferences
            )
            result.presentation.sourceAppIcon = source.presentation.sourceAppIcon
            return result
        }
    }

    private enum LoadFailure: Error { case injected }

    private func nextBatchEvent() -> Int {
        batchEventCount += 1
        return batchEventCount
    }

    func loadSnapshot(id: UUID) async throws -> RegisterSnapshot? {
        singleSnapshotRequests.append(id)
        if let gate = loadGates[id] {
            await gate.hold()
        }
        return loaded[id]?.snapshot
    }

    func canCommit(_ snapshot: RegisterSnapshot) async -> Bool {
        healthChecks.append(snapshot.id)
        if let gate = healthGates[snapshot.id] {
            await gate.hold()
        }
        if let result = healthResults[snapshot.id] {
            return result
        }
        return snapshot.localFileReferences.isEmpty
    }

    func replaceActive(_ active: [RegisterSummary]) {
        self.active = active
    }

    func updateLoaded(_ register: LoadedRegister) {
        loaded[register.snapshot.id] = register
    }

    func setHealth(_ healthy: Bool, for id: UUID) {
        healthResults[id] = healthy
    }
}
