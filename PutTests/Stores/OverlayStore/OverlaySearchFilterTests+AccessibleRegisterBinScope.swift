import Foundation
import Testing

@testable import Put

extension OverlaySearchFilterTests {
	@Test func queryFilterAndBoardChangesResetAndScrollToFirstVisible()
		async throws
	{
		let store = try makeStore()
		let boardA = try store.createRegisterBin(
			name: "A",
			color: .blue,
			at: base
		)
		let history = try save(
			"Alpha History",
			on: historyID,
			time: 10,
			in: store
		)
		let a = try save("Alpha A", on: boardA.id, time: 20, in: store)

		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		#expect(overlay.selectedRegisterID == history.id)
		overlay.toggleSearch()
		overlay.toggleSearchRegisterBin(id: boardA.id)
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
		#expect(
			overlay.searchFilters
				== SearchFilters(activeRegisterBinID: historyID)
		)
		#expect(overlay.visibleRegisters.map(\.id) == [history.id])
		#expect(overlay.selectedRegisterID == history.id)
		#expect(overlay.searchResetToken > collapseResetToken)

		// Expanding initializes filters to the active RegisterBin.
		await overlay.selectRegisterBinForTesting(id: boardA.id)
		overlay.toggleSearch()
		#expect(
			overlay.searchFilters
				== SearchFilters(activeRegisterBinID: boardA.id)
		)
		#expect(overlay.visibleRegisters.map(\.id) == [a.id])
		overlay.toggleSearchRegisterBin(id: historyID)
		await overlay.updateSearchForTesting("alpha")
		#expect(overlay.visibleRegisters.map(\.id) == [a.id, history.id])

		// Switching the active RegisterBin while searching resets query and filters.
		await overlay.selectRegisterBinForTesting(id: historyID)
		#expect(overlay.searchQuery.isEmpty)
		#expect(
			overlay.searchFilters
				== SearchFilters(activeRegisterBinID: historyID)
		)
		#expect(overlay.visibleRegisters.map(\.id) == [history.id])
		#expect(overlay.selectedRegisterID == history.id)
		#expect(!overlay.searchResultsSpanMultipleRegisterBins)

		// Escape collapses search and resets query/filters to the active RegisterBin.
		await overlay.selectRegisterBinForTesting(id: boardA.id)
		overlay.toggleSearchRegisterBin(id: historyID)
		await overlay.updateSearchForTesting("alpha")
		#expect(overlay.searchFilters.registerBinIDs == [boardA.id, historyID])
		let controller = makeController(store: overlay)
		controller.handleEscape()
		await overlay.waitForPendingSummaryLoad()
		#expect(!overlay.isSearchExpanded)
		#expect(overlay.isPresented)
		#expect(overlay.searchQuery.isEmpty)
		#expect(
			overlay.searchFilters
				== SearchFilters(activeRegisterBinID: boardA.id)
		)
		#expect(overlay.visibleRegisters.map(\.id) == [a.id])

		// Dismissing resets query/filters and reopening starts from defaults.
		overlay.toggleSearch()
		overlay.toggleSearchRegisterBin(id: historyID)
		await overlay.updateSearchForTesting("alpha")
		overlay.markDismissed()
		#expect(!overlay.isPresented)
		#expect(!overlay.isSearchExpanded)
		#expect(overlay.searchQuery.isEmpty)
		#expect(
			overlay.searchFilters
				== SearchFilters(activeRegisterBinID: boardA.id)
		)
		#expect(overlay.selectedRegisterID == nil)
		#expect(!overlay.hasActiveSearchFilters)
		await overlay.presentForTesting()
		overlay.toggleSearch()
		#expect(
			overlay.searchFilters
				== SearchFilters(activeRegisterBinID: boardA.id)
		)
	}

	@Test
	func accessibleRegisterBinSeamExcludesLockedBoardsFromOptionsAndResults()
		async throws
	{
		let store = try makeStore()
		let boardA = try store.createRegisterBin(
			name: "A",
			color: .blue,
			at: base
		)
		let boardB = try store.createRegisterBin(
			name: "B",
			color: .green,
			at: base
		)
		let history = try save(
			"Needle History",
			on: historyID,
			time: 10,
			in: store
		)
		let a = try save("Needle A", on: boardA.id, time: 20, in: store)
		let b = try save("Needle B", on: boardB.id, time: 30, in: store)

		let access = OverlaySearchFilterTests.LockedRegisterBinAccessProvider(
			lockedIDs: [boardB.id]
		)
		let overlay = makeOverlay(store: store, registerBinAccess: access)
		await overlay.presentForTesting()
		overlay.toggleSearch()

		#expect(
			overlay.searchableRegisterBins.map(\.id) == [historyID, boardA.id]
		)
		#expect(!overlay.isSearchRegisterBinSelected(boardB.id))
		overlay.toggleSearchRegisterBin(id: boardB.id)
		overlay.setSearchRegisterBinSelected(boardB.id, true)
		#expect(overlay.searchFilters.registerBinIDs == [historyID])

		await overlay.updateSearchForTesting("needle")
		#expect(overlay.visibleRegisters.map(\.id) == [history.id])
		overlay.toggleSearchRegisterBin(id: boardA.id)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.visibleRegisters.map(\.id) == [a.id, history.id])
		#expect(!overlay.visibleRegisters.contains { $0.id == b.id })
		#expect(overlay.registerBinContext(forRegisterID: b.id) == nil)

		// Unlocking for the session makes the RegisterBin selectable and searchable.
		access.lockedIDs = []
		#expect(
			overlay.searchableRegisterBins.map(\.id) == [
				historyID, boardA.id, boardB.id,
			]
		)
		overlay.toggleSearchRegisterBin(id: boardB.id)
		await overlay.loadVisibleRegistersForTesting()
		#expect(
			overlay.searchFilters.registerBinIDs == [
				historyID, boardA.id, boardB.id,
			]
		)
		#expect(overlay.visibleRegisters.map(\.id) == [b.id, a.id, history.id])
		#expect(overlay.registerBinContext(forRegisterID: b.id)?.name == "B")

		// Relocking removes it from both the filter choices and search results.
		access.lockedIDs = [boardB.id]
		overlay.refreshAccessibleRegisterBins()
		await overlay.loadVisibleRegistersForTesting()
		#expect(
			overlay.searchableRegisterBins.map(\.id) == [historyID, boardA.id]
		)
		#expect(overlay.searchFilters.registerBinIDs == [historyID, boardA.id])
		#expect(overlay.visibleRegisters.map(\.id) == [a.id, history.id])
		#expect(!overlay.visibleRegisters.contains { $0.id == b.id })
		#expect(overlay.registerBinContext(forRegisterID: b.id) == nil)
	}
}
