import Foundation
import Testing

@testable import Put

private extension RegisterFetchRecorder {
    var summaryObservations: [RegisterFetchObservation] {
        observations.filter {
            if case .summaries = $0.purpose { return true }
            return false
        }
    }
}

private final class LockedPutboardAccessProvider: PutboardAccessProviding {
    var lockedIDs: Set<UUID>

    init(lockedIDs: Set<UUID> = []) {
        self.lockedIDs = lockedIDs
    }

    func accessiblePutboards(in store: any PutStore) throws -> [PutboardSnapshot] {
        try store.putboards().filter { !lockedIDs.contains($0.id) }
    }

    func isPutboardAccessible(_ id: UUID, in store: any PutStore) throws -> Bool {
        guard !lockedIDs.contains(id) else { return false }
        return try store.putboard(id: id) != nil
    }
}

struct OverlaySearchFilterTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = PutboardIdentifiers.clipboardHistory

    private func makeStore() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.savePutboard(.clipboardHistory(updatedAt: base))
        return store
    }

    private func save(
        _ text: String,
        on boardID: UUID,
        time: TimeInterval,
        sourceApp: String? = "Notes",
        in store: SwiftDataPutStore,
        id: UUID = UUID()
    ) throws -> RegisterSnapshot {
        let date = base.addingTimeInterval(time)
        let register = RegisterSnapshot(
            id: id,
            putboardID: boardID,
            kind: .text,
            text: text,
            sourceAppName: sourceApp,
            isSyncEligible: true,
            captureTime: date,
            entryTime: date,
            updatedAt: date
        )
        try store.saveRegister(register)
        return register
    }

    private func makeOverlay(
        store: SwiftDataPutStore,
        putboardAccess: (any PutboardAccessProviding)? = nil,
        onCommit: ((RegisterSnapshot) -> Void)? = nil
    ) -> OverlayStore {
        OverlayStore(
            store: store,
            loader: SwiftDataRegisterLoader(container: store.container),
            putboardAccess: putboardAccess,
            onCommit: onCommit
        )
    }

    private func makeController(store: OverlayStore) -> OverlayController {
        let executor = CommitExecutor(
            pasteboard: FakePasteboard(),
            toastPresenter: FakeToastPresenter(),
            recordOwnWrite: { _ in }
        )
        return OverlayController(
            store: store,
            menuController: AppMenuController(),
            commitExecutor: executor
        )
    }

    @Test func defaultScopeEmptyQueryIgnoreResetAndMultiSelectionBehavior() async throws {
        let store = try makeStore()
        let boardA = try store.createPutboard(name: "A", color: .blue, at: base)
        let boardB = try store.createPutboard(name: "B", color: .green, at: base)
        let history = try save("Alpha History", on: historyID, time: 30, in: store)
        let a = try save("Alpha A", on: boardA.id, time: 40, in: store)
        let b = try save("Alpha B", on: boardB.id, time: 20, in: store)

        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        #expect(
            overlay.searchablePutboards.map(\.id) == [
                historyID, boardA.id, boardB.id,
            ]
        )
        #expect(overlay.searchFilters == SearchFilters(activePutboardID: historyID))
        #expect(!overlay.hasActiveSearchFilters)
        #expect(overlay.activeSearchFilterCount == 0)
        #expect(overlay.selectedSearchPutboardCount == 1)

        overlay.toggleSearch()
        #expect(overlay.isSearchExpanded)
        #expect(overlay.searchFilters == SearchFilters(activePutboardID: historyID))

        let initialScrollToken = overlay.scrollToStartToken
        await overlay.updateSearchForTesting("alpha")
        #expect(overlay.visibleRegisters.map(\.id) == [history.id])
        #expect(overlay.selectedRegisterID == history.id)
        #expect(overlay.scrollToStartToken > initialScrollToken)
        #expect(!overlay.searchResultsSpanMultiplePutboards)
        #expect(overlay.putboardContext(forRegisterID: history.id) == nil)

        overlay.toggleSearchPutboard(id: boardA.id)
        #expect(overlay.searchFilters.putboardIDs == [historyID, boardA.id])
        #expect(overlay.hasActiveSearchFilters)
        #expect(overlay.activeSearchFilterCount == 1)
        #expect(
            overlay.selectedSearchPutboards.map(\.id) == [historyID, boardA.id]
        )
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.visibleRegisters.map(\.id) == [a.id, history.id])
        #expect(overlay.selectedRegisterID == a.id)
        #expect(overlay.searchResultsSpanMultiplePutboards)
        let contextA = try #require(overlay.putboardContext(forRegisterID: a.id))
        #expect(contextA.name == "A")
        #expect(contextA.colorName == PutboardPalette.blue.rawValue)
        let contextHistory = try #require(
            overlay.putboardContext(forRegisterID: history.id)
        )
        #expect(contextHistory.name == "Clipboard History")
        #expect(contextHistory.colorName == nil)

        overlay.toggleSearchPutboard(id: boardB.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.visibleRegisters.map(\.id) == [a.id, history.id, b.id])

        overlay.toggleSearchPutboard(id: historyID)
        #expect(overlay.searchFilters.putboardIDs == [boardA.id, boardB.id])
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.visibleRegisters.map(\.id) == [a.id, b.id])

        let emptyQueryScrollToken = overlay.scrollToStartToken
        await overlay.updateSearchForTesting("")
        #expect(overlay.searchQuery.isEmpty)
        #expect(overlay.visibleRegisters.map(\.id) == [history.id])
        #expect(overlay.selectedRegisterID == history.id)
        #expect(overlay.scrollToStartToken > emptyQueryScrollToken)
        #expect(overlay.searchFilters.putboardIDs == [boardA.id, boardB.id])
        #expect(!overlay.searchResultsSpanMultiplePutboards)

        await overlay.updateSearchForTesting("alpha")
        #expect(overlay.visibleRegisters.map(\.id) == [a.id, b.id])
        #expect(overlay.selectedRegisterID == a.id)

        overlay.resetSearchFilters()
        #expect(overlay.searchFilters == SearchFilters(activePutboardID: historyID))
        #expect(!overlay.hasActiveSearchFilters)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.visibleRegisters.map(\.id) == [history.id])
        #expect(!overlay.searchResultsSpanMultiplePutboards)
    }

    @Test func atLeastOnePutboardRemainsSelectedAndResetRestoresActive() async throws {
        let store = try makeStore()
        let boardA = try store.createPutboard(name: "A", color: .red, at: base)
        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        overlay.toggleSearch()

        overlay.toggleSearchPutboard(id: historyID)
        #expect(overlay.searchFilters.putboardIDs == [historyID])
        overlay.setSearchPutboardSelected(historyID, false)
        #expect(overlay.searchFilters.putboardIDs == [historyID])

        overlay.toggleSearchPutboard(id: boardA.id)
        #expect(overlay.searchFilters.putboardIDs == [historyID, boardA.id])
        overlay.setSearchPutboardSelected(historyID, false)
        #expect(overlay.searchFilters.putboardIDs == [boardA.id])

        overlay.toggleSearchPutboard(id: boardA.id)
        #expect(overlay.searchFilters.putboardIDs == [boardA.id])
        overlay.setSearchPutboardSelected(boardA.id, false)
        #expect(overlay.searchFilters.putboardIDs == [boardA.id])
        #expect(overlay.selectedSearchPutboardCount == 1)

        overlay.resetSearchFilters()
        #expect(overlay.searchFilters.putboardIDs == [historyID])
        #expect(overlay.selectedSearchPutboards.map(\.id) == [historyID])
        #expect(!overlay.hasActiveSearchFilters)
    }

    @Test func filterChangeReloadsScopeOnceAndQueryDoesNotFanOutPerPutboard() async throws {
        let store = try makeStore()
        let boardA = try store.createPutboard(name: "A", color: .blue, at: base)
        let boardB = try store.createPutboard(name: "B", color: .green, at: base)
        _ = try save("Alpha History 1", on: historyID, time: 1, in: store)
        _ = try save("Alpha History 2", on: historyID, time: 2, in: store)
        _ = try save("Alpha A 1", on: boardA.id, time: 3, in: store)
        _ = try save("Alpha A 2", on: boardA.id, time: 4, in: store)
        _ = try save("Alpha B 1", on: boardB.id, time: 5, in: store)
        _ = try save("Alpha B 2", on: boardB.id, time: 6, in: store)

        let fetches = RegisterFetchRecorder()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            fetchObserver: { fetches.record($0) }
        )
        let overlay = OverlayStore(store: store, loader: loader)
        await overlay.presentForTesting()
        overlay.toggleSearch()
        let beforeQuery = fetches.summaryObservations.count
        await overlay.updateSearchForTesting("alpha")
        #expect(fetches.summaryObservations.count - beforeQuery == 2)
        #expect(fetches.summaryObservations.suffix(2).map(\.resultCount) == [2, 2])

        let beforeA = fetches.summaryObservations.count
        overlay.toggleSearchPutboard(id: boardA.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(fetches.summaryObservations.count - beforeA == 2)
        #expect(fetches.summaryObservations.suffix(2).map(\.resultCount) == [4, 4])

        let beforeB = fetches.summaryObservations.count
        overlay.toggleSearchPutboard(id: boardB.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(fetches.summaryObservations.count - beforeB == 2)
        #expect(fetches.summaryObservations.suffix(2).map(\.resultCount) == [6, 6])

        let beforeSecondQuery = fetches.summaryObservations.count
        await overlay.updateSearchForTesting("alph")
        #expect(fetches.summaryObservations.count - beforeSecondQuery == 2)
        #expect(fetches.summaryObservations.suffix(2).map(\.resultCount) == [6, 6])
    }

    @Test func rapidFilterAndQueryChangesCancelObsoleteLoadsAndKeepLatestResults()
        async throws
    {
        let (h, a, b) = (UUID(), UUID(), UUID())
        let boardA = UUID()
        let boardB = UUID()
        let summaryH = RegisterSummary(
            id: h,
            putboardID: historyID,
            entryTime: base
        )
        let summaryA = RegisterSummary(
            id: a,
            putboardID: boardA,
            entryTime: base.addingTimeInterval(1)
        )
        let summaryB = RegisterSummary(
            id: b,
            putboardID: boardB,
            entryTime: base.addingTimeInterval(2)
        )
        let gate = RegisterGenerationGate(holding: [2, 3])
        let loader = FakeRegisterLoader(
            active: [summaryH],
            summariesByPutboard: [
                historyID: [summaryH],
                boardA: [summaryA],
                boardB: [summaryB],
            ],
            searchResults: ["alpha": [summaryB, summaryA, summaryH]],
            summaryGate: gate
        )
        let overlay = OverlayStore(loader: loader)
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()
        overlay.setPutboards([
            .clipboardHistory(),
            PutboardSnapshot(id: boardA, name: "A"),
            PutboardSnapshot(id: boardB, name: "B"),
        ])
        overlay.toggleSearch()

        overlay.searchQuery = "alpha"
        await gate.waitUntilHeld(2)
        overlay.toggleSearchPutboard(id: boardA)
        await gate.waitUntilHeld(3)
        overlay.toggleSearchPutboard(id: boardB)
        await gate.waitUntilCancelled(2)
        await gate.waitUntilCancelled(3)
        await overlay.waitForPendingSummaryLoad()

        #expect(overlay.visibleRegisterSummaries.map(\.id) == [b, a, h])
        #expect(overlay.selectedRegisterID == b)
        #expect(
            await loader.scopeSummaryRequests.map(\.putboardIDs) == [
                [historyID],
                [historyID],
                [historyID, boardA],
                [historyID, boardA, boardB],
            ]
        )

        await gate.release(3)
        await gate.release(2)
        for _ in 0..<16 {
            await Task.yield()
        }
        #expect(await loader.summaryCancellationStates[2] == true)
        #expect(await loader.summaryCancellationStates[3] == true)
        #expect(overlay.visibleRegisterSummaries.map(\.id) == [b, a, h])
        #expect(overlay.selectedRegisterID == b)
        #expect(overlay.searchFilters.putboardIDs == [historyID, boardA, boardB])
    }

    @Test func crossPutboardOrderContextChipQuickPasteAndNoResults() async throws {
        let store = try makeStore()
        let boardA = try store.createPutboard(name: "A", color: .blue, at: base)
        let boardB = try store.createPutboard(name: "B", color: .green, at: base)
        let history = try save("Shared Needle", on: historyID, time: 30, in: store)
        let aNew = try save("Needle A New", on: boardA.id, time: 50, in: store)
        let aOld = try save("Needle A Old", on: boardA.id, time: 10, in: store)
        let b = try save("Needle B", on: boardB.id, time: 40, in: store)
        let uniqueA = try save("UniqueA", on: boardA.id, time: 60, in: store)

        var committed: [UUID] = []
        let overlay = makeOverlay(store: store) { committed.append($0.id) }
        await overlay.presentForTesting()
        overlay.toggleSearch()

        // Single-Putboard scope keeps newest-entered order and shows no context chip.
        overlay.toggleSearchPutboard(id: boardA.id)
        overlay.setSearchPutboardSelected(historyID, false)
        await overlay.updateSearchForTesting("needle")
        #expect(overlay.visibleRegisters.map(\.id) == [aNew.id, aOld.id])
        #expect(overlay.selectedRegisterID == aNew.id)
        #expect(!overlay.searchResultsSpanMultiplePutboards)
        #expect(overlay.putboardContext(forRegisterID: aNew.id) == nil)
        #expect(overlay.visibleRegister(atQuickPasteSlot: 2)?.id == aOld.id)

        // Multi-Putboard scope sorts by entryTime descending, then Putboard order, then ID.
        overlay.toggleSearchPutboard(id: historyID)
        overlay.toggleSearchPutboard(id: boardB.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(
            overlay.visibleRegisters.map(\.id) == [
                aNew.id, b.id, history.id, aOld.id,
            ]
        )
        #expect(overlay.searchResultsSpanMultiplePutboards)
        #expect(overlay.putboardContext(forRegisterID: aNew.id)?.name == "A")
        #expect(overlay.putboardContext(forRegisterID: b.id)?.name == "B")
        #expect(
            overlay.putboardContext(forRegisterID: b.id)?.colorName
                == PutboardPalette.green.rawValue
        )
        #expect(
            overlay.putboardContext(forRegisterID: history.id)?.name
                == "Clipboard History"
        )

        overlay.updateModifierFlags([.command])
        #expect(overlay.quickPasteBadge(for: 2) == "⌘2")
        #expect(overlay.quickPasteBadge(forRegisterID: b.id) == "⌘2")
        #expect(overlay.quickPasteBadge(forRegisterID: aOld.id) == "⌘4")
        #expect(overlay.visibleRegister(atQuickPasteSlot: 2)?.id == b.id)
        #expect(await overlay.quickPasteLazily(slot: 2)?.id == b.id)
        #expect(committed == [b.id])
        overlay.updateModifierFlags([])

        // Multiple selected Putboards whose matches all live on one Putboard show no chip.
        await overlay.updateSearchForTesting("uniquea")
        #expect(overlay.visibleRegisters.map(\.id) == [uniqueA.id])
        #expect(overlay.selectedRegisterID == uniqueA.id)
        #expect(!overlay.searchResultsSpanMultiplePutboards)
        #expect(overlay.putboardContext(forRegisterID: uniqueA.id) == nil)

        let noResultsScrollToken = overlay.scrollToStartToken
        await overlay.updateSearchForTesting("no match anywhere")
        #expect(overlay.visibleRegisters.isEmpty)
        #expect(overlay.selectedRegisterID == nil)
        #expect(overlay.scrollToStartToken > noResultsScrollToken)
        #expect(overlay.emptyState == .noSearchResults)
        #expect(overlay.emptyState?.symbolName == "magnifyingglass")
        #expect(overlay.emptyState?.message == "No matching Registers.")
        #expect(await overlay.quickPasteLazily(slot: 1) == nil)
    }

    @Test func queryFilterAndBoardChangesResetAndScrollToFirstVisible() async throws {
        let store = try makeStore()
        let boardA = try store.createPutboard(name: "A", color: .blue, at: base)
        let history = try save("Alpha History", on: historyID, time: 10, in: store)
        let a = try save("Alpha A", on: boardA.id, time: 20, in: store)

        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        #expect(overlay.selectedRegisterID == history.id)
        overlay.toggleSearch()
        overlay.toggleSearchPutboard(id: boardA.id)
        let filterScrollToken = overlay.scrollToStartToken
        await overlay.updateSearchForTesting("alpha")
        #expect(overlay.visibleRegisters.map(\.id) == [a.id, history.id])
        #expect(overlay.selectedRegisterID == a.id)
        #expect(overlay.scrollToStartToken > filterScrollToken)

        let collapseResetToken = overlay.searchResetToken
        overlay.collapseSearch()
        await overlay.loadVisibleRegistersForTesting()
        #expect(!overlay.isSearchExpanded)
        #expect(overlay.searchQuery.isEmpty)
        #expect(overlay.searchFilters == SearchFilters(activePutboardID: historyID))
        #expect(overlay.visibleRegisters.map(\.id) == [history.id])
        #expect(overlay.selectedRegisterID == history.id)
        #expect(overlay.searchResetToken > collapseResetToken)

        // Expanding initializes filters to the active Putboard.
        await overlay.selectPutboardForTesting(id: boardA.id)
        overlay.toggleSearch()
        #expect(overlay.searchFilters == SearchFilters(activePutboardID: boardA.id))
        #expect(overlay.visibleRegisters.map(\.id) == [a.id])
        overlay.toggleSearchPutboard(id: historyID)
        await overlay.updateSearchForTesting("alpha")
        #expect(overlay.visibleRegisters.map(\.id) == [a.id, history.id])

        // Switching the active Putboard while searching resets query and filters.
        await overlay.selectPutboardForTesting(id: historyID)
        #expect(overlay.searchQuery.isEmpty)
        #expect(overlay.searchFilters == SearchFilters(activePutboardID: historyID))
        #expect(overlay.visibleRegisters.map(\.id) == [history.id])
        #expect(overlay.selectedRegisterID == history.id)
        #expect(!overlay.searchResultsSpanMultiplePutboards)

        // Escape collapses search and resets query/filters to the active Putboard.
        await overlay.selectPutboardForTesting(id: boardA.id)
        overlay.toggleSearchPutboard(id: historyID)
        await overlay.updateSearchForTesting("alpha")
        #expect(overlay.searchFilters.putboardIDs == [boardA.id, historyID])
        let controller = makeController(store: overlay)
        controller.handleEscape()
        await overlay.waitForPendingSummaryLoad()
        #expect(!overlay.isSearchExpanded)
        #expect(overlay.isPresented)
        #expect(overlay.searchQuery.isEmpty)
        #expect(overlay.searchFilters == SearchFilters(activePutboardID: boardA.id))
        #expect(overlay.visibleRegisters.map(\.id) == [a.id])

        // Dismissing resets query/filters and reopening starts from defaults.
        overlay.toggleSearch()
        overlay.toggleSearchPutboard(id: historyID)
        await overlay.updateSearchForTesting("alpha")
        overlay.markDismissed()
        #expect(!overlay.isPresented)
        #expect(!overlay.isSearchExpanded)
        #expect(overlay.searchQuery.isEmpty)
        #expect(overlay.searchFilters == SearchFilters(activePutboardID: boardA.id))
        #expect(overlay.selectedRegisterID == nil)
        #expect(!overlay.hasActiveSearchFilters)
        await overlay.presentForTesting()
        overlay.toggleSearch()
        #expect(overlay.searchFilters == SearchFilters(activePutboardID: boardA.id))
    }

    @Test func accessiblePutboardSeamExcludesLockedBoardsFromOptionsAndResults() async throws {
        let store = try makeStore()
        let boardA = try store.createPutboard(name: "A", color: .blue, at: base)
        let boardB = try store.createPutboard(name: "B", color: .green, at: base)
        let history = try save("Needle History", on: historyID, time: 10, in: store)
        let a = try save("Needle A", on: boardA.id, time: 20, in: store)
        let b = try save("Needle B", on: boardB.id, time: 30, in: store)

        let access = LockedPutboardAccessProvider(lockedIDs: [boardB.id])
        let overlay = makeOverlay(store: store, putboardAccess: access)
        await overlay.presentForTesting()
        overlay.toggleSearch()

        #expect(overlay.searchablePutboards.map(\.id) == [historyID, boardA.id])
        #expect(!overlay.isSearchPutboardSelected(boardB.id))
        overlay.toggleSearchPutboard(id: boardB.id)
        overlay.setSearchPutboardSelected(boardB.id, true)
        #expect(overlay.searchFilters.putboardIDs == [historyID])

        await overlay.updateSearchForTesting("needle")
        #expect(overlay.visibleRegisters.map(\.id) == [history.id])
        overlay.toggleSearchPutboard(id: boardA.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.visibleRegisters.map(\.id) == [a.id, history.id])
        #expect(!overlay.visibleRegisters.contains { $0.id == b.id })
        #expect(overlay.putboardContext(forRegisterID: b.id) == nil)

        // Unlocking for the session makes the Putboard selectable and searchable.
        access.lockedIDs = []
        #expect(
            overlay.searchablePutboards.map(\.id) == [
                historyID, boardA.id, boardB.id,
            ]
        )
        overlay.toggleSearchPutboard(id: boardB.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.searchFilters.putboardIDs == [historyID, boardA.id, boardB.id])
        #expect(overlay.visibleRegisters.map(\.id) == [b.id, a.id, history.id])
        #expect(overlay.putboardContext(forRegisterID: b.id)?.name == "B")

        // Relocking removes it from both the filter choices and search results.
        access.lockedIDs = [boardB.id]
        overlay.refreshAccessiblePutboards()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.searchablePutboards.map(\.id) == [historyID, boardA.id])
        #expect(overlay.searchFilters.putboardIDs == [historyID, boardA.id])
        #expect(overlay.visibleRegisters.map(\.id) == [a.id, history.id])
        #expect(!overlay.visibleRegisters.contains { $0.id == b.id })
        #expect(overlay.putboardContext(forRegisterID: b.id) == nil)
    }
}
