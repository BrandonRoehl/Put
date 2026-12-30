import Foundation
import Testing

@testable import Put

private actor RegisterLoadGate {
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

private actor FakeRegisterLoader: RegisterLoading {
    private(set) var active: [RegisterSummary]
    private(set) var searchResults: [String: [RegisterSummary]]
    private(set) var loaded: [UUID: LoadedRegister]
    private(set) var summaryRequests: [(putboardID: UUID, query: String)] = []
    private(set) var batchRequests: [[UUID]] = []
    private(set) var singleRequests: [UUID] = []
    private let gate: RegisterLoadGate?

    init(
        active: [RegisterSummary],
        searchResults: [String: [RegisterSummary]] = [:],
        loaded: [UUID: LoadedRegister] = [:],
        gate: RegisterLoadGate? = nil
    ) {
        self.active = active
        self.searchResults = searchResults
        self.loaded = loaded
        self.gate = gate
    }

    func summaries(
        onPutboard putboardID: UUID,
        matching query: String
    ) async throws -> RegisterSummaryList {
        summaryRequests.append((putboardID, query))
        let visible = query.isEmpty ? active : (searchResults[query] ?? [])
        return RegisterSummaryList(active: active, visible: visible)
    }

    func loadRegisters(ids: [UUID]) async throws -> [LoadedRegister] {
        batchRequests.append(ids)
        return ids.compactMap { loaded[$0] }
    }

    func loadRegister(id: UUID) async throws -> LoadedRegister? {
        singleRequests.append(id)
        if let gate {
            await gate.hold()
        }
        return loaded[id]
    }

    func replaceActive(_ active: [RegisterSummary]) {
        self.active = active
    }

    func updateLoaded(_ register: LoadedRegister) {
        loaded[register.snapshot.id] = register
    }
}

struct OverlayLazyLoadingTests {
    private func summary(_ id: UUID) -> RegisterSummary {
        RegisterSummary(id: id)
    }

    private func loadedRegister(
        id: UUID,
        text: String,
        missingReferences: [MissingFileReference] = []
    ) -> LoadedRegister {
        let snapshot = RegisterSnapshot(
            id: id,
            putboardID: PutboardIdentifiers.clipboardHistory,
            kind: .text,
            text: text,
            isSyncEligible: true,
            captureTime: Date(timeIntervalSince1970: 100),
            entryTime: Date(timeIntervalSince1970: 100),
            updatedAt: Date(timeIntervalSince1970: 100)
        )
        return RegisterCardPresentationBuilder.make(
            register: snapshot,
            missingReferences: missingReferences
        )
    }

    @Test func presentsSummariesAndLoadsOnlyVisibleViewportRegisters() async throws {
        let ids = (0..<5).map { _ in UUID() }
        let summaries = ids.map(summary)
        let texts = ["A", "B", "C", "D", "E"]
        var keyed: [UUID: LoadedRegister] = [:]
        for (index, id) in ids.enumerated() {
            keyed[id] = loadedRegister(id: id, text: texts[index])
        }
        let loader = FakeRegisterLoader(active: summaries, loaded: keyed)
        let overlay = OverlayStore(loader: loader)
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()

        #expect(overlay.visibleRegisterSummaries.map(\.id) == ids)
        #expect(overlay.selectedRegisterID == ids[0])
        #expect(await loader.summaryRequests.count == 1)
        #expect(await loader.summaryRequests.first?.query == "")
        #expect(await loader.batchRequests.isEmpty)
        #expect(overlay.loadedRegister(for: ids[0]) == nil)

        await overlay.setVisibleRange(0..<2)
        #expect(overlay.loadedRegister(for: ids[0])?.snapshot.text == "A")
        #expect(overlay.loadedRegister(for: ids[1])?.snapshot.text == "B")
        #expect(overlay.loadedRegister(for: ids[2]) == nil)
        #expect(await loader.batchRequests.last == [ids[0], ids[1]])

        await overlay.setVisibleRange(2..<4)
        #expect(overlay.loadedRegister(for: ids[0]) == nil)
        #expect(overlay.loadedRegister(for: ids[1]) == nil)
        #expect(overlay.loadedRegister(for: ids[2])?.snapshot.text == "C")
        #expect(overlay.loadedRegister(for: ids[3])?.snapshot.text == "D")
        #expect(await loader.batchRequests.last == [ids[2], ids[3]])

        await overlay.setVisibleRange(1..<3)
        #expect(overlay.loadedRegister(for: ids[1])?.snapshot.text == "B")
        #expect(overlay.loadedRegister(for: ids[2])?.snapshot.text == "C")
        #expect(overlay.loadedRegister(for: ids[0]) == nil)
        #expect(overlay.loadedRegister(for: ids[3]) == nil)
        #expect(await loader.batchRequests.last == [ids[1]])
    }

    @Test func commitAndQuickPasteFetchOffscreenRegistersOnDemandAndRespectMissingReferences()
        async throws
    {
        let ids = (0..<10).map { _ in UUID() }
        let summaries = ids.map(summary)
        var loaded: [UUID: LoadedRegister] = [:]
        for (index, id) in ids.enumerated() {
            loaded[id] = loadedRegister(id: id, text: "R\(index + 1)")
        }
        loaded[ids[8]] = loadedRegister(
            id: ids[8],
            text: "R9",
            missingReferences: [MissingFileReference(index: 0, displayName: "gone.txt")]
        )
        let loader = FakeRegisterLoader(active: summaries, loaded: loaded)
        var committed: [UUID] = []
        let overlay = OverlayStore(loader: loader)
        overlay.onCommit = { committed.append($0.id) }
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        overlay.selectNext()

        let blocked = await overlay.quickPasteLazily(slot: 9)
        #expect(blocked == nil)
        #expect(committed.isEmpty)
        #expect(await loader.singleRequests.contains(ids[8]))

        let committedNinth = await overlay.quickPasteLazily(slot: 3)
        #expect(committedNinth?.id == ids[2])
        #expect(committed == [ids[2]])

        let selected = await overlay.commitSelectedLazily()
        #expect(selected?.id == ids[1])
        #expect(committed == [ids[2], ids[1]])
        #expect(overlay.loadedRegister(for: ids[2]) == nil)
        #expect(overlay.loadedRegister(for: ids[1]) == nil)

        let viaCard = await overlay.commitLazily(registerID: ids[0])
        #expect(viaCard?.id == ids[0])
        #expect(committed == [ids[2], ids[1], ids[0]])
        #expect(overlay.loadedRegister(for: ids[0]) == nil)
    }

    @Test func dismissingDuringOnDemandCommitLoadCancelsCommit() async throws {
        let id = UUID()
        var committed: [UUID] = []
        let gate = RegisterLoadGate()
        let loader = FakeRegisterLoader(
            active: [summary(id)],
            loaded: [id: loadedRegister(id: id, text: "A")],
            gate: gate
        )
        let overlay = OverlayStore(loader: loader)
        overlay.onCommit = { committed.append($0.id) }
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()

        let commitTask = Task {
            await overlay.commitLazily(registerID: id)
        }
        await gate.waitUntilHeld()
        overlay.markDismissed()
        await gate.release()
        let result = await commitTask.value
        #expect(result == nil)
        #expect(committed.isEmpty)
    }

    @Test func viewportEvictionDismissesPreviewForUnloadedRegister() async throws {
        let ids = (0..<5).map { _ in UUID() }
        let summaries = ids.map(summary)
        var loaded: [UUID: LoadedRegister] = [:]
        for (index, id) in ids.enumerated() {
            loaded[id] = loadedRegister(id: id, text: "R\(index)")
        }
        let loader = FakeRegisterLoader(active: summaries, loaded: loaded)
        let overlay = OverlayStore(loader: loader)
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()

        await overlay.setVisibleRange(0..<2)
        #expect(overlay.loadedRegister(for: ids[0]) != nil)
        overlay.togglePreview()
        #expect(overlay.isPreviewPresented)

        await overlay.setVisibleRange(2..<4)
        #expect(overlay.loadedRegister(for: ids[0]) == nil)
        #expect(!overlay.isPreviewPresented)
    }

    @Test func lazyReloadDismissesPreview() async throws {
        let (a, b) = (UUID(), UUID())
        var loaded: [UUID: LoadedRegister] = [:]
        loaded[a] = loadedRegister(id: a, text: "A")
        loaded[b] = loadedRegister(id: b, text: "B")
        let loader = FakeRegisterLoader(
            active: [summary(a), summary(b)],
            loaded: loaded
        )
        let overlay = OverlayStore(loader: loader)
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        await overlay.setVisibleRange(0..<2)
        overlay.togglePreview()
        #expect(overlay.isPreviewPresented)

        overlay.reloadRegisters()
        await overlay.waitForPendingSummaryLoad()
        #expect(!overlay.isPreviewPresented)
    }

    @Test func searchReloadsVisibleSummariesWithoutChangingSelection() async throws {
        let (a, b, c) = (UUID(), UUID(), UUID())
        let summaries = [summary(c), summary(b), summary(a)]
        let loader = FakeRegisterLoader(
            active: summaries,
            searchResults: ["beta": [summary(b)]]
        )
        let overlay = OverlayStore(loader: loader)
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        #expect(overlay.selectedRegisterID == c)

        overlay.searchQuery = "beta"
        await overlay.waitForPendingSummaryLoad()
        #expect(overlay.visibleRegisterSummaries.map(\.id) == [b])
        #expect(overlay.selectedRegisterID == c)
        #expect(await loader.summaryRequests.last?.query == "beta")

        let selectionScrollToken = overlay.scrollToSelectionToken
        overlay.collapseSearch()
        await overlay.waitForPendingSummaryLoad()
        #expect(overlay.visibleRegisterSummaries.map(\.id) == [c, b, a])
        #expect(overlay.selectedRegisterID == c)
        #expect(overlay.scrollToSelectionToken > selectionScrollToken)
    }

    @Test func missingReferencesFollowViewportEvictionAndReloadKeepsSelection() async throws {
        let (a, b, c) = (UUID(), UUID(), UUID())
        var loaded: [UUID: LoadedRegister] = [:]
        loaded[a] = loadedRegister(id: a, text: "A")
        loaded[b] = loadedRegister(
            id: b,
            text: "B",
            missingReferences: [MissingFileReference(index: 0, displayName: "lost.txt")]
        )
        loaded[c] = loadedRegister(id: c, text: "C")
        let loader = FakeRegisterLoader(
            active: [summary(a), summary(b), summary(c)],
            loaded: loaded
        )
        let overlay = OverlayStore(loader: loader)
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        #expect(overlay.missingReferences(for: b).isEmpty)

        await overlay.setVisibleRange(1..<2)
        #expect(overlay.missingReferences(for: b).map(\.displayName) == ["lost.txt"])
        #expect(overlay.loadedRegister(for: a) == nil)

        overlay.selectNext()
        #expect(overlay.selectedRegisterID == b)
        await loader.replaceActive([summary(a), summary(c)])
        overlay.reloadRegisters()
        await overlay.waitForPendingSummaryLoad()
        #expect(overlay.activeRegisterSummaries.map(\.id) == [a, c])
        #expect(overlay.selectedRegisterID == a)
        #expect(overlay.loadedRegister(for: b) == nil)
        #expect(overlay.missingReferences(for: b).isEmpty)
    }
}
