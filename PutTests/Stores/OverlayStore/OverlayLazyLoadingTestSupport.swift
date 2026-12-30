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
    private let summariesByPutboard: [UUID: [RegisterSummary]]
    private(set) var searchResults: [String: [RegisterSummary]]
    private(set) var loaded: [UUID: LoadedRegister]
    private(set) var summaryRequests: [(putboardID: UUID, query: String)] = []
    private(set) var scopeSummaryRequests: [(putboardIDs: [UUID], query: String)] = []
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
    private let throwsOnCancellation: Bool

    init(
        active: [RegisterSummary],
        summariesByPutboard: [UUID: [RegisterSummary]] = [:],
        searchResults: [String: [RegisterSummary]] = [:],
        loaded: [UUID: LoadedRegister] = [:],
        healthResults: [UUID: Bool] = [:],
        loadGates: [UUID: RegisterLoadGate] = [:],
        healthGates: [UUID: RegisterLoadGate] = [:],
        summaryGate: RegisterGenerationGate? = nil,
        batchGate: RegisterGenerationGate? = nil,
        throwsOnCancellation: Bool = false
    ) {
        self.active = active
        self.summariesByPutboard = summariesByPutboard
        self.searchResults = searchResults
        self.loaded = loaded
        self.healthResults = healthResults
        self.loadGates = loadGates
        self.healthGates = healthGates
        self.summaryGate = summaryGate
        self.batchGate = batchGate
        self.throwsOnCancellation = throwsOnCancellation
    }

    func summaries(
        onPutboard putboardID: UUID,
        matching query: String
    ) async throws -> RegisterSummaryList {
        summaryRequests.append((putboardID, query))
        scopeSummaryRequests.append(([putboardID], query))
        let generation = summaryRequests.count
        if let summaryGate {
            await summaryGate.hold(generation)
        }
        summaryCancellationStates[generation] = Task.isCancelled
        if throwsOnCancellation && Task.isCancelled {
            throw CancellationError()
        }
        let boardActive = summariesByPutboard[putboardID] ?? active
        let visible = query.isEmpty ? boardActive : (searchResults[query] ?? [])
        return RegisterSummaryList(active: boardActive, visible: visible)
    }

    func summaries(
        onPutboards putboardIDs: [UUID],
        matching query: String
    ) async throws -> RegisterSummaryList {
        if putboardIDs.count == 1, let putboardID = putboardIDs.first {
            return try await summaries(onPutboard: putboardID, matching: query)
        }
        summaryRequests.append((putboardIDs.first ?? UUID(), query))
        scopeSummaryRequests.append((putboardIDs, query))
        let generation = summaryRequests.count
        if let summaryGate {
            await summaryGate.hold(generation)
        }
        summaryCancellationStates[generation] = Task.isCancelled
        if throwsOnCancellation && Task.isCancelled {
            throw CancellationError()
        }
        var combinedActive: [RegisterSummary] = []
        for putboardID in putboardIDs {
            let boardActive =
                summariesByPutboard[putboardID]
                ?? (putboardID == PutboardIdentifiers.clipboardHistory ? active : [])
            combinedActive.append(
                contentsOf: boardActive.map {
                    RegisterSummary(
                        id: $0.id,
                        putboardID: $0.putboardID ?? putboardID,
                        entryTime: $0.entryTime
                    )
                }
            )
        }
        let selectedIDs = Set(putboardIDs)
        let activeOrdered = combinedActive.filter { summary in
            summary.putboardID.map(selectedIDs.contains) ?? true
        }
        guard !query.isEmpty else {
            return RegisterSummaryList(active: activeOrdered, visible: activeOrdered)
        }
        let visible = (searchResults[query] ?? []).compactMap { summary -> RegisterSummary? in
            guard let putboardID = summary.putboardID,
                !selectedIDs.contains(putboardID)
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
        return ids.compactMap { id in
            guard let source = loaded[id] else { return nil }
            presentationBuilds += 1
            return RegisterCardPresentationBuilder.make(
                register: source.snapshot,
                missingReferences: source.presentation.missingReferences
            )
        }
    }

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
