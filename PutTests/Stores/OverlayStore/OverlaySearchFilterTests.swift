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
        unlockProvider: (any PutboardUnlockProviding)? = nil,
        onCommit: ((RegisterSnapshot) -> Void)? = nil,
        loader: (any RegisterLoading)? = nil,
        now: @escaping @Sendable () -> Date = Date.init,
        calendar: Calendar = .current
    ) -> OverlayStore {
        OverlayStore(
            store: store,
            loader: loader ?? SwiftDataRegisterLoader(container: store.container),
            unlockProvider: unlockProvider,
            putboardAccess: putboardAccess,
            onCommit: onCommit,
            now: now,
            calendar: calendar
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
        #expect(fetches.summaryObservations.count - beforeQuery == 1)
        #expect(fetches.summaryObservations.last?.resultCount == 2)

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
        #expect(fetches.summaryObservations.count - beforeSecondQuery == 1)
        #expect(fetches.summaryObservations.last?.resultCount == 6)

        let added = try save("Alpha new", on: boardA.id, time: 7, in: store)
        let beforeSave = fetches.summaryObservations.count
        overlay.reloadRegisters()
        await overlay.waitForPendingSummaryLoad()
        #expect(fetches.summaryObservations.count - beforeSave == 2)
        #expect(overlay.activeRegisterSummaries.first?.id == added.id)
        #expect(overlay.visibleRegisterSummaries.first?.id == added.id)

        overlay.markDismissed()
        let beforeReopen = fetches.summaryObservations.count
        overlay.reloadRegisters()
        await overlay.waitForPendingSummaryLoad()
        #expect(fetches.summaryObservations.count == beforeReopen)
        await overlay.presentForTesting()
        #expect(fetches.summaryObservations.count - beforeReopen == 1)
        #expect(overlay.activeRegisterSummaries.count == 2)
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

    // MARK: - Kind, Source app, and capture date filters

    private func filterCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    private func localDate(
        _ calendar: Calendar,
        year: Int,
        month: Int,
        day: Int,
        hour: Int = 0
    ) -> Date {
        calendar.date(
            from: DateComponents(year: year, month: month, day: day, hour: hour)
        )!
    }

    private func saveFiltered(
        _ text: String,
        kind: RegisterKind = .text,
        boardID: UUID,
        bundleID: String? = nil,
        sourceAppName: String? = nil,
        captureTime: Date? = nil,
        entryTime: Date? = nil,
        in store: SwiftDataPutStore,
        id: UUID = UUID()
    ) throws -> RegisterSnapshot {
        let register = RegisterSnapshot(
            id: id,
            putboardID: boardID,
            kind: kind,
            text: text,
            sourceAppBundleID: bundleID,
            sourceAppName: sourceAppName,
            isSyncEligible: kind.supportsSync,
            captureTime: captureTime,
            entryTime: entryTime ?? captureTime,
            updatedAt: entryTime ?? captureTime
        )
        try store.saveRegister(register)
        return register
    }

    @Test func kindSourceAndDateFiltersCombineWithQueryOrderingAndReset() async throws {
        let store = try makeStore()
        let boardA = try store.createPutboard(name: "A", color: .blue, at: base)
        let calendar = filterCalendar()
        let now = localDate(calendar, year: 2026, month: 3, day: 15, hour: 15)
        let today = localDate(calendar, year: 2026, month: 3, day: 15, hour: 9)
        let todayLater = localDate(calendar, year: 2026, month: 3, day: 15, hour: 10)
        let todayEarlier = localDate(calendar, year: 2026, month: 3, day: 15, hour: 0)
        let recent = localDate(calendar, year: 2026, month: 3, day: 12, hour: 9)
        let old = localDate(calendar, year: 2026, month: 3, day: 1, hour: 9)

        let hLink = try saveFiltered(
            "Alpha Safari Link",
            kind: .link,
            boardID: historyID,
            bundleID: "com.apple.Safari",
            sourceAppName: "Safari",
            captureTime: today,
            in: store
        )
        let hText = try saveFiltered(
            "Alpha Text",
            kind: .text,
            boardID: historyID,
            captureTime: todayLater,
            in: store
        )
        let hOld = try saveFiltered(
            "Alpha Old Link",
            kind: .link,
            boardID: historyID,
            bundleID: "com.apple.Safari",
            sourceAppName: "Safari",
            captureTime: old,
            in: store
        )
        let aRecent = try saveFiltered(
            "Alpha A Link",
            kind: .link,
            boardID: boardA.id,
            bundleID: "com.apple.Safari",
            sourceAppName: "Safari",
            captureTime: recent,
            in: store
        )
        let aImage = try saveFiltered(
            "Alpha A Image",
            kind: .image,
            boardID: boardA.id,
            bundleID: "com.apple.Safari",
            sourceAppName: "Safari",
            captureTime: todayEarlier,
            in: store
        )

        var committed: [UUID] = []
        let overlay = makeOverlay(
            store: store,
            onCommit: { committed.append($0.id) },
            now: { now },
            calendar: calendar
        )
        await overlay.presentForTesting()
        overlay.toggleSearch()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.searchKindOptions == RegisterKind.allCases)
        #expect(overlay.searchDateFilterOptions == [.any, .today, .last7Days, .last30Days])
        #expect(overlay.searchSourceAppOptions.map(\.displayName) == ["Safari"])
        #expect(!overlay.hasActiveSearchFilters)
        #expect(overlay.activeSearchFilterCount == 0)

        await overlay.updateSearchForTesting("alpha")
        #expect(overlay.visibleRegisters.map(\.id) == [hText.id, hLink.id, hOld.id])

        // Kind filter alone reloads results and selects/scrolls to the first visible.
        let kindScroll = overlay.scrollToStartToken
        overlay.toggleSearchKind(.link)
        #expect(overlay.isSearchKindSelected(.link))
        #expect(overlay.hasActiveSearchFilters)
        #expect(overlay.activeSearchFilterCount == 1)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.visibleRegisters.map(\.id) == [hLink.id, hOld.id])
        #expect(overlay.selectedRegisterID == hLink.id)
        #expect(overlay.scrollToStartToken > kindScroll)

        // Source app filter combines with kind and excludes missing Source apps.
        let safariID = try #require(overlay.searchSourceAppOptions.first?.id)
        overlay.toggleSearchSourceApp(safariID)
        #expect(overlay.isSearchSourceAppSelected(safariID))
        #expect(overlay.activeSearchFilterCount == 2)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.visibleRegisters.map(\.id) == [hLink.id, hOld.id])

        // Capture date filter uses the injected local calendar and excludes nil times.
        let dateScroll = overlay.scrollToStartToken
        overlay.setSearchDateFilter(.today)
        #expect(overlay.isSearchDateFilterSelected(.today))
        #expect(overlay.activeSearchFilterCount == 3)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.visibleRegisters.map(\.id) == [hLink.id])
        #expect(overlay.selectedRegisterID == hLink.id)
        #expect(overlay.scrollToStartToken > dateScroll)

        // Expanding Putboard scope combines with every other group and keeps multi-board order.
        overlay.toggleSearchPutboard(id: boardA.id)
        #expect(overlay.activeSearchFilterCount == 4)
        #expect(overlay.searchFilters.putboardIDs == [historyID, boardA.id])
        let lastSevenScroll = overlay.scrollToStartToken
        overlay.setSearchDateFilter(.last7Days)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.visibleRegisters.map(\.id) == [hLink.id, aRecent.id])
        #expect(overlay.selectedRegisterID == hLink.id)
        #expect(overlay.scrollToStartToken > lastSevenScroll)
        #expect(overlay.searchResultsSpanMultiplePutboards)
        #expect(overlay.putboardContext(forRegisterID: hLink.id)?.name == "Clipboard History")
        #expect(overlay.putboardContext(forRegisterID: aRecent.id)?.name == "A")
        #expect(overlay.quickPasteBadge(for: 1) == nil)
        overlay.updateModifierFlags([.command])
        #expect(overlay.quickPasteBadge(for: 1) == "⌘1")
        #expect(overlay.quickPasteBadge(for: 2) == "⌘2")
        #expect(overlay.visibleRegister(atQuickPasteSlot: 2)?.id == aRecent.id)
        #expect(await overlay.quickPasteLazily(slot: 2)?.id == aRecent.id)
        #expect(committed == [aRecent.id])
        overlay.updateModifierFlags([])

        // Query and filters combine; no match uses existing empty state and clears selection.
        await overlay.updateSearchForTesting("missing")
        #expect(overlay.visibleRegisters.isEmpty)
        #expect(overlay.selectedRegisterID == nil)
        #expect(overlay.emptyState == .noSearchResults)

        // Reset restores the active Putboard default and clears every other group.
        await overlay.updateSearchForTesting("alpha")
        overlay.resetSearchFilters()
        #expect(overlay.searchFilters == SearchFilters(activePutboardID: historyID))
        #expect(!overlay.hasActiveSearchFilters)
        #expect(overlay.activeSearchFilterCount == 0)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.visibleRegisters.map(\.id) == [hText.id, hLink.id, hOld.id])
        #expect(!overlay.searchResultsSpanMultiplePutboards)
        #expect(overlay.putboardContext(forRegisterID: hLink.id) == nil)
        #expect(overlay.selectedRegisterID == hText.id)

        await overlay.selectPutboardForTesting(id: boardA.id)
        #expect(overlay.searchQuery.isEmpty)
        #expect(overlay.searchFilters == SearchFilters(activePutboardID: boardA.id))
        #expect(overlay.visibleRegisters.map(\.id) == [aImage.id, aRecent.id])
    }

    @Test func emptyQueryIgnoresNewFiltersAndShowsActivePutboardNormalList() async throws {
        let store = try makeStore()
        let boardA = try store.createPutboard(name: "A", color: .blue, at: base)
        let calendar = filterCalendar()
        let now = localDate(calendar, year: 2026, month: 3, day: 15, hour: 15)
        let today = localDate(calendar, year: 2026, month: 3, day: 15, hour: 9)
        let todayLater = localDate(calendar, year: 2026, month: 3, day: 15, hour: 10)
        let hText = try saveFiltered(
            "Alpha",
            kind: .text,
            boardID: historyID,
            sourceAppName: "Notes",
            captureTime: todayLater,
            in: store
        )
        let hLink = try saveFiltered(
            "Beta",
            kind: .link,
            boardID: historyID,
            bundleID: "com.apple.Safari",
            sourceAppName: "Safari",
            captureTime: today,
            in: store
        )
        let hOld = try saveFiltered(
            "Gamma",
            kind: .text,
            boardID: historyID,
            sourceAppName: "Notes",
            captureTime: localDate(calendar, year: 2026, month: 2, day: 1, hour: 9),
            in: store
        )
        let a = try saveFiltered(
            "Alpha A",
            kind: .link,
            boardID: boardA.id,
            sourceAppName: "Safari",
            captureTime: today,
            in: store
        )

        let overlay = makeOverlay(store: store, now: { now }, calendar: calendar)
        await overlay.presentForTesting()
        overlay.selectNext()
        #expect(overlay.selectedRegisterID == hLink.id)
        overlay.toggleSearch()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.searchSourceAppOptions.map(\.displayName) == ["Notes", "Safari"])

        // Filters applied with an empty query affect selection/scroll but not the active list.
        let scrollBefore = overlay.scrollToStartToken
        overlay.toggleSearchKind(.image)
        overlay.setSearchDateFilter(.today)
        overlay.toggleSearchPutboard(id: boardA.id)
        #expect(overlay.hasActiveSearchFilters)
        #expect(overlay.activeSearchFilterCount == 3)
        #expect(overlay.visibleRegisters.map(\.id) == [hText.id, hLink.id, hOld.id])
        #expect(overlay.selectedRegisterID == hText.id)
        #expect(overlay.scrollToStartToken > scrollBefore)
        #expect(!overlay.searchResultsSpanMultiplePutboards)

        // Query makes the active filters take effect.
        await overlay.updateSearchForTesting("alpha")
        #expect(overlay.visibleRegisters.isEmpty)
        #expect(overlay.emptyState == .noSearchResults)

        // Clearing query ignores filters again and shows the active normal list.
        await overlay.updateSearchForTesting("")
        #expect(overlay.visibleRegisters.map(\.id) == [hText.id, hLink.id, hOld.id])
        #expect(overlay.selectedRegisterID == hText.id)
        #expect(overlay.searchFilters.kinds == [.image])
        #expect(overlay.searchFilters.dateFilter == .today)
        #expect(overlay.searchFilters.putboardIDs == [historyID, boardA.id])

        overlay.resetSearchFilters()
        #expect(overlay.searchFilters == SearchFilters(activePutboardID: historyID))
        #expect(overlay.visibleRegisters.map(\.id) == [hText.id, hLink.id, hOld.id])
        #expect(a.id != hOld.id)
    }

    @Test func newFilterGroupsResetOnCollapseEscapeBoardSwitchAndDismiss() async throws {
        let store = try makeStore()
        let boardA = try store.createPutboard(name: "A", color: .blue, at: base)
        let calendar = filterCalendar()
        let now = localDate(calendar, year: 2026, month: 3, day: 15, hour: 15)
        let today = localDate(calendar, year: 2026, month: 3, day: 15, hour: 9)
        let history = try saveFiltered(
            "Alpha History",
            kind: .link,
            boardID: historyID,
            bundleID: "com.apple.Safari",
            sourceAppName: "Safari",
            captureTime: today,
            in: store
        )
        let a = try saveFiltered(
            "Alpha A",
            kind: .link,
            boardID: boardA.id,
            bundleID: "com.apple.Safari",
            sourceAppName: "Safari",
            captureTime: today,
            in: store
        )

        let overlay = makeOverlay(store: store, now: { now }, calendar: calendar)
        await overlay.presentForTesting()
        overlay.toggleSearch()
        await overlay.loadVisibleRegistersForTesting()
        let safariID = try #require(overlay.searchSourceAppOptions.first?.id)
        await overlay.updateSearchForTesting("alpha")
        overlay.toggleSearchKind(.link)
        overlay.toggleSearchSourceApp(safariID)
        overlay.setSearchDateFilter(.today)
        overlay.toggleSearchPutboard(id: boardA.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activeSearchFilterCount == 4)

        overlay.collapseSearch()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.searchFilters == SearchFilters(activePutboardID: historyID))
        #expect(overlay.searchSourceAppOptions.isEmpty)
        #expect(overlay.activeSearchFilterCount == 0)
        #expect(overlay.searchQuery.isEmpty)
        #expect(overlay.visibleRegisters.map(\.id) == [history.id])

        // Expanding resets/initializes all groups to the active Putboard default.
        overlay.toggleSearch()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.searchFilters == SearchFilters(activePutboardID: historyID))
        #expect(overlay.searchSourceAppOptions.map(\.displayName) == ["Safari"])
        await overlay.updateSearchForTesting("alpha")
        overlay.toggleSearchKind(.link)
        overlay.toggleSearchSourceApp(safariID)
        overlay.setSearchDateFilter(.today)
        overlay.toggleSearchPutboard(id: boardA.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.visibleRegisters.map(\.id) == [history.id, a.id])

        // Switching active Putboard resets query and every filter group.
        await overlay.selectPutboardForTesting(id: boardA.id)
        #expect(overlay.searchQuery.isEmpty)
        #expect(overlay.searchFilters == SearchFilters(activePutboardID: boardA.id))
        #expect(overlay.searchSourceAppOptions.map(\.displayName) == ["Safari"])
        #expect(overlay.visibleRegisters.map(\.id) == [a.id])

        // Escape collapses and resets.
        await overlay.updateSearchForTesting("alpha")
        overlay.toggleSearchKind(.link)
        overlay.setSearchDateFilter(.last7Days)
        await overlay.loadVisibleRegistersForTesting()
        let controller = makeController(store: overlay)
        controller.handleEscape()
        await overlay.waitForPendingSummaryLoad()
        #expect(!overlay.isSearchExpanded)
        #expect(overlay.searchFilters == SearchFilters(activePutboardID: boardA.id))
        #expect(overlay.searchSourceAppOptions.isEmpty)

        // Dismissing resets and reopening starts from defaults.
        overlay.toggleSearch()
        await overlay.loadVisibleRegistersForTesting()
        await overlay.updateSearchForTesting("alpha")
        overlay.toggleSearchKind(.image)
        overlay.setSearchDateFilter(.last30Days)
        overlay.markDismissed()
        #expect(overlay.searchFilters == SearchFilters(activePutboardID: boardA.id))
        #expect(overlay.searchSourceAppOptions.isEmpty)
        #expect(!overlay.isSearchExpanded)
        await overlay.presentForTesting()
        overlay.toggleSearch()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.searchFilters == SearchFilters(activePutboardID: boardA.id))
    }

    @Test func sourceAppOptionsFollowAccessibleScopeAndExcludeLockedPutboards() async throws {
        let store = try makeStore()
        let boardA = try store.createPutboard(name: "A", color: .blue, at: base)
        let boardB = try store.createPutboard(name: "B", color: .green, at: base)
        _ = try saveFiltered(
            "Needle History",
            boardID: historyID,
            sourceAppName: "Notes",
            captureTime: base,
            in: store
        )
        let a = try saveFiltered(
            "Needle A",
            boardID: boardA.id,
            bundleID: "com.apple.Safari",
            sourceAppName: "Safari",
            captureTime: base,
            in: store
        )
        _ = try saveFiltered(
            "Needle B",
            boardID: boardB.id,
            bundleID: "com.apple.Terminal",
            sourceAppName: "Terminal",
            captureTime: base,
            in: store
        )

        let access = LockedPutboardAccessProvider(lockedIDs: [boardB.id])
        let overlay = makeOverlay(store: store, putboardAccess: access)
        await overlay.presentForTesting()
        overlay.toggleSearch()
        await overlay.loadVisibleRegistersForTesting()
        await overlay.updateSearchForTesting("needle")
        #expect(overlay.searchablePutboards.map(\.id) == [historyID, boardA.id])
        #expect(overlay.searchSourceAppOptions.map(\.displayName) == ["Notes"])

        overlay.toggleSearchPutboard(id: boardA.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.searchSourceAppOptions.map(\.displayName) == ["Notes", "Safari"])
        #expect(!overlay.searchSourceAppOptions.contains { $0.displayName == "Terminal" })
        #expect(overlay.visibleRegisters.contains { $0.id == a.id })

        // Selecting the locked Putboard is ignored; it never contributes choices.
        overlay.toggleSearchPutboard(id: boardB.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.searchFilters.putboardIDs == [historyID, boardA.id])
        #expect(overlay.searchSourceAppOptions.map(\.displayName) == ["Notes", "Safari"])
        #expect(overlay.visibleRegisters.contains { $0.id == a.id })

        // Locking a selected Putboard removes it from both filter choices and results.
        access.lockedIDs = [boardA.id, boardB.id]
        overlay.refreshAccessiblePutboards()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.searchablePutboards.map(\.id) == [historyID])
        #expect(overlay.searchFilters.putboardIDs == [historyID])
        #expect(overlay.searchSourceAppOptions.map(\.displayName) == ["Notes"])
        #expect(overlay.visibleRegisters.allSatisfy { $0.id != a.id })
        #expect(!overlay.searchSourceAppOptions.contains { $0.displayName == "Safari" })

        // Unlocking for the overlay session makes it available again.
        access.lockedIDs = []
        overlay.refreshAccessiblePutboards()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.searchablePutboards.map(\.id) == [historyID, boardA.id, boardB.id])
        #expect(overlay.searchFilters.putboardIDs == [historyID])
        #expect(overlay.searchSourceAppOptions.map(\.displayName) == ["Notes"])
        overlay.toggleSearchPutboard(id: boardA.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.searchSourceAppOptions.map(\.displayName) == ["Notes", "Safari"])
    }

    @Test func sourceAppOptionsLoadOncePerScopeNotPerKeystrokeAndRejectStaleWork() async throws {
        let store = try makeStore()
        let boardA = try store.createPutboard(name: "A", color: .blue, at: base)
        _ = try saveFiltered(
            "Alpha History",
            boardID: historyID,
            sourceAppName: "Notes",
            captureTime: base,
            in: store
        )
        _ = try saveFiltered(
            "Alpha A",
            boardID: boardA.id,
            bundleID: "com.apple.Safari",
            sourceAppName: "Safari",
            captureTime: base,
            in: store
        )
        let fetches = RegisterFetchRecorder()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            fetchObserver: { fetches.record($0) }
        )
        let overlay = makeOverlay(store: store, loader: loader)
        await overlay.presentForTesting()
        overlay.toggleSearch()
        await overlay.loadVisibleRegistersForTesting()
        let sourceFetchCountAfterExpand = fetches.observations.filter {
            $0.purpose == .sourceApps
        }.count
        #expect(sourceFetchCountAfterExpand == 1)
        #expect(overlay.searchSourceAppOptions.map(\.displayName) == ["Notes"])

        // Keystrokes query storage but do not refetch Source app choices.
        await overlay.updateSearchForTesting("a")
        await overlay.updateSearchForTesting("al")
        await overlay.updateSearchForTesting("alp")
        #expect(
            fetches.observations.filter { $0.purpose == .sourceApps }.count
                == sourceFetchCountAfterExpand
        )

        // Scope changes load choices once for the new scope.
        overlay.toggleSearchPutboard(id: boardA.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(
            fetches.observations.filter { $0.purpose == .sourceApps }.count
                == sourceFetchCountAfterExpand + 1
        )
        #expect(overlay.searchSourceAppOptions.map(\.displayName) == ["Notes", "Safari"])

        // Rapid scope changes cancel obsolete options loads and keep the latest scope.
        let gate = RegisterGenerationGate(holding: [1, 2])
        let snapshots = try store.registers()
        let local = LocalRegisterLoader(
            registers: snapshots,
            onRequest: { request in
                if case .sourceApps(let index, _) = request {
                    await gate.hold(index)
                }
            }
        )
        let gatedOverlay = OverlayStore(loader: local)
        gatedOverlay.markPresented()
        gatedOverlay.setPutboards([
            .clipboardHistory(),
            PutboardSnapshot(id: boardA.id, name: "A"),
        ])
        await gatedOverlay.waitForPendingSummaryLoad()
        gatedOverlay.toggleSearch()
        await gate.waitUntilHeld(1)
        gatedOverlay.toggleSearchPutboard(id: boardA.id)
        await gate.waitUntilHeld(2)
        await gate.waitUntilCancelled(1)
        await gate.release(2)
        await gate.release(1)
        await gatedOverlay.waitForPendingSummaryLoad()
        #expect(gatedOverlay.searchSourceAppOptions.map(\.displayName) == ["Notes", "Safari"])
        #expect(gatedOverlay.searchFilters.putboardIDs == [historyID, boardA.id])
    }

    @Test func lockedPutboardIsExcludedFromFilterChoicesAndSearchResults() async throws {
        let store = try makeStore()
        let boardA = try store.createPutboard(name: "A", color: .blue, at: base)
        let locked = try store.createPutboard(name: "Locked", color: .red, at: base)
        let history = try save("Needle History", on: historyID, time: 10, in: store)
        let a = try save("Needle A", on: boardA.id, time: 20, in: store)
        let secret = try save("Needle Secret", on: locked.id, time: 30, in: store)
        try store.setLockedPutboardIDs([locked.id])

        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        overlay.toggleSearch()

        #expect(overlay.searchablePutboards.map(\.id) == [historyID, boardA.id])
        #expect(!overlay.isSearchPutboardSelected(locked.id))
        #expect(overlay.selectedSearchPutboards.map(\.id) == [historyID])

        overlay.toggleSearchPutboard(id: locked.id)
        overlay.setSearchPutboardSelected(locked.id, true)
        #expect(overlay.searchFilters.putboardIDs == [historyID])
        #expect(overlay.selectedSearchPutboards.map(\.id) == [historyID])
        #expect(overlay.summaryPutboardIDs(for: "needle") == [historyID])

        overlay.toggleSearchPutboard(id: boardA.id)
        await overlay.updateSearchForTesting("needle")
        #expect(overlay.searchFilters.putboardIDs == [historyID, boardA.id])
        #expect(overlay.visibleRegisters.map(\.id) == [a.id, history.id])
        #expect(!overlay.visibleRegisters.contains { $0.id == secret.id })
        #expect(!overlay.visibleRegisterSummaries.contains { $0.putboardID == locked.id })
        #expect(overlay.summaryPutboardIDs(for: "needle") == [historyID, boardA.id])
    }

    @Test func sessionUnlockIncludesPutboardInSearchAndDismissalRelocksIt() async throws {
        let store = try makeStore()
        let locked = try store.createPutboard(name: "Private", color: .red, at: base)
        let history = try save("Needle History", on: historyID, time: 10, in: store)
        let secret = try save("Needle Secret", on: locked.id, time: 30, in: store)
        try store.setLockedPutboardIDs([locked.id])

        let provider = FakePutboardUnlockProvider()
        provider.immediateOutcome = .unlocked
        let overlay = makeOverlay(store: store, unlockProvider: provider)
        await overlay.presentForTesting()
        #expect(overlay.searchablePutboards.map(\.id) == [historyID])
        #expect(!overlay.isPutboardAccessible(locked.id))

        // Unlocking for the overlay session makes the Putboard accessible to Search.
        overlay.selectPutboard(id: locked.id)
        await overlay.waitForPendingUnlock()
        await overlay.loadVisibleRegistersForTesting()
        #expect(provider.requestedReasons.count == 1)
        #expect(overlay.activePutboardID == locked.id)
        #expect(overlay.isPutboardSessionUnlocked(locked.id))
        #expect(overlay.isPutboardAccessible(locked.id))
        #expect(overlay.searchablePutboards.map(\.id) == [historyID, locked.id])
        #expect(try store.lockedPutboardIDs() == [locked.id])

        overlay.toggleSearch()
        #expect(overlay.searchFilters == SearchFilters(activePutboardID: locked.id))
        overlay.toggleSearchPutboard(id: historyID)
        await overlay.updateSearchForTesting("needle")
        #expect(overlay.searchFilters.putboardIDs == [locked.id, historyID])
        #expect(overlay.visibleRegisters.map(\.id) == [secret.id, history.id])
        #expect(overlay.putboardContext(forRegisterID: secret.id)?.name == "Private")

        // Escape collapses Search, then dismisses and clears session unlocks.
        let controller = makeController(store: overlay)
        controller.handleEscape()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.isPresented)
        #expect(!overlay.isSearchExpanded)
        #expect(overlay.searchQuery.isEmpty)
        #expect(overlay.searchFilters == SearchFilters(activePutboardID: locked.id))
        controller.handleEscape()
        #expect(!overlay.isPresented)
        #expect(overlay.sessionUnlockedPutboardIDs.isEmpty)
        #expect(!overlay.isPutboardAccessible(locked.id))
        #expect(overlay.searchablePutboards.map(\.id) == [historyID])
        #expect(try store.lockedPutboardIDs() == [locked.id])
        #expect(try store.lastViewedPutboardID() == locked.id)

        // Reopening falls back to Clipboard History and excludes the Putboard again.
        await overlay.presentForTesting()
        #expect(overlay.activePutboardID == historyID)
        #expect(overlay.searchablePutboards.map(\.id) == [historyID])
        #expect(overlay.accessiblePutboardIDs == [historyID])
        overlay.toggleSearch()
        #expect(overlay.searchFilters == SearchFilters(activePutboardID: historyID))
        overlay.toggleSearchPutboard(id: locked.id)
        overlay.setSearchPutboardSelected(locked.id, true)
        #expect(overlay.searchFilters.putboardIDs == [historyID])
        await overlay.updateSearchForTesting("needle")
        #expect(overlay.visibleRegisters.map(\.id) == [history.id])
        #expect(!overlay.visibleRegisters.contains { $0.id == secret.id })
    }

    @Test func lockingSelectedNonActivePutboardRefreshesFilterChoicesAndResults() async throws {
        let store = try makeStore()
        let boardA = try store.createPutboard(name: "A", color: .blue, at: base)
        let boardB = try store.createPutboard(name: "B", color: .green, at: base)
        let history = try save("Needle History", on: historyID, time: 10, in: store)
        _ = try save("Needle A", on: boardA.id, time: 20, in: store)
        let b = try save("Needle B", on: boardB.id, time: 30, in: store)
        let provider = FakePutboardUnlockProvider()
        let overlay = makeOverlay(store: store, unlockProvider: provider)
        await overlay.presentForTesting()
        overlay.toggleSearch()
        overlay.toggleSearchPutboard(id: boardB.id)
        await overlay.updateSearchForTesting("needle")
        #expect(overlay.searchFilters.putboardIDs == [historyID, boardB.id])
        #expect(overlay.visibleRegisters.map(\.id) == [b.id, history.id])

        #expect(overlay.lockPutboard(id: boardB.id))
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activePutboardID == historyID)
        #expect(overlay.searchQuery == "needle")
        #expect(overlay.lockedPutboardIDs == [boardB.id])
        #expect(overlay.searchablePutboards.map(\.id) == [historyID, boardA.id])
        #expect(overlay.searchFilters.putboardIDs == [historyID])
        #expect(overlay.visibleRegisters.map(\.id) == [history.id])
        #expect(!overlay.visibleRegisters.contains { $0.id == b.id })
        #expect(!overlay.isSearchPutboardSelected(boardB.id))
        overlay.toggleSearchPutboard(id: boardB.id)
        #expect(overlay.searchFilters.putboardIDs == [historyID])
    }

    @Test func externalLockChangeRefreshesSearchScopeWhilePresented() async throws {
        let store = try makeStore()
        let boardA = try store.createPutboard(name: "A", color: .blue, at: base)
        let boardB = try store.createPutboard(name: "B", color: .green, at: base)
        let history = try save("Needle History", on: historyID, time: 10, in: store)
        _ = try save("Needle A", on: boardA.id, time: 20, in: store)
        let b = try save("Needle B", on: boardB.id, time: 30, in: store)

        let overlay = makeOverlay(store: store)
        await overlay.presentForTesting()
        overlay.toggleSearch()
        overlay.toggleSearchPutboard(id: boardB.id)
        await overlay.updateSearchForTesting("needle")
        #expect(overlay.visibleRegisters.map(\.id) == [b.id, history.id])

        try store.addLockedPutboardID(boardB.id)
        overlay.loadPutboards()
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activePutboardID == historyID)
        #expect(overlay.searchQuery == "needle")
        #expect(overlay.searchablePutboards.map(\.id) == [historyID, boardA.id])
        #expect(overlay.searchFilters.putboardIDs == [historyID])
        #expect(overlay.visibleRegisters.map(\.id) == [history.id])
        #expect(!overlay.visibleRegisters.contains { $0.id == b.id })
    }

    @Test func relockingDuringInFlightSearchRejectsStaleResult() async throws {
        let store = try makeStore()
        let locked = try store.createPutboard(name: "Locked", color: .red, at: base)
        let other = try store.createPutboard(name: "Other", color: .blue, at: base)
        try store.setLockedPutboardIDs([locked.id])
        let historyID = PutboardIdentifiers.clipboardHistory
        let (h, otherID, secretID) = (UUID(), UUID(), UUID())
        let historySummary = RegisterSummary(
            id: h,
            putboardID: historyID,
            entryTime: base
        )
        let otherSummary = RegisterSummary(
            id: otherID,
            putboardID: other.id,
            entryTime: base.addingTimeInterval(10)
        )
        let secretSummary = RegisterSummary(
            id: secretID,
            putboardID: locked.id,
            entryTime: base.addingTimeInterval(30)
        )
        let gate = RegisterGenerationGate(holding: [4])
        let loader = FakeRegisterLoader(
            active: [historySummary],
            summariesByPutboard: [
                historyID: [historySummary],
                other.id: [otherSummary],
                locked.id: [secretSummary],
            ],
            searchResults: [
                "needle": [secretSummary, historySummary, otherSummary]
            ],
            summaryGate: gate
        )
        let provider = FakePutboardUnlockProvider()
        provider.immediateOutcome = .unlocked
        let overlay = OverlayStore(
            store: store,
            loader: loader,
            unlockProvider: provider
        )
        overlay.markPresented()
        await overlay.waitForPendingSummaryLoad()

        overlay.selectPutboard(id: locked.id)
        await overlay.waitForPendingUnlock()
        await overlay.waitForPendingSummaryLoad()
        overlay.selectPutboard(id: historyID)
        await overlay.waitForPendingSummaryLoad()
        #expect(overlay.isPutboardSessionUnlocked(locked.id))

        overlay.toggleSearch()
        overlay.toggleSearchPutboard(id: locked.id)
        overlay.toggleSearchPutboard(id: other.id)
        overlay.searchQuery = "needle"
        await gate.waitUntilHeld(4)

        #expect(overlay.lockPutboard(id: locked.id))
        await gate.waitUntilCancelled(4)
        await overlay.waitForPendingSummaryLoad()
        await gate.release(4)
        for _ in 0..<8 {
            await Task.yield()
        }

        #expect(overlay.lockedPutboardIDs == [locked.id])
        #expect(overlay.sessionUnlockedPutboardIDs.isEmpty)
        #expect(overlay.searchablePutboards.map(\.id) == [historyID, other.id])
        #expect(overlay.searchFilters.putboardIDs == [historyID, other.id])
        #expect(overlay.visibleRegisterSummaries.map(\.id) == [h, otherID])
        #expect(!overlay.visibleRegisterSummaries.contains { $0.id == secretID })
        let scopes = await loader.scopeSummaryRequests.map(\.putboardIDs)
        #expect(
            Array(scopes.suffix(2)) == [
                [historyID, locked.id, other.id],
                [historyID, other.id],
            ]
        )
        #expect(await loader.summaryCancellationStates[4] == true)
    }
}
