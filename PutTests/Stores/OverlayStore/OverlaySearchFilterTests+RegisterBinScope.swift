import Foundation
import Testing

@testable import Put

extension OverlaySearchFilterTests {
	@Test func registerBinScopeAppliesWithoutTextAndResetsOnExit() async throws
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
			"Alpha History",
			on: historyID,
			time: 30,
			in: store
		)
		let a = try save("Alpha A", on: boardA.id, time: 40, in: store)
		let b = try save("Alpha B", on: boardB.id, time: 20, in: store)

		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		#expect(
			overlay.searchableRegisterBins.map(\.id) == [
				historyID, boardA.id, boardB.id,
			]
		)
		#expect(
			overlay.searchFilters
				== SearchFilters(activeRegisterBinID: historyID)
		)
		#expect(!overlay.hasActiveSearchFilters)
		#expect(overlay.activeSearchFilterCount == 0)
		#expect(overlay.selectedSearchRegisterBinCount == 1)

		overlay.toggleSearch()
		#expect(overlay.isSearchExpanded)
		#expect(
			overlay.searchFilters
				== SearchFilters(activeRegisterBinID: historyID)
		)

		let initialScrollToken = overlay.scrollToStartToken
		await overlay.updateSearchForTesting("alpha")
		#expect(overlay.visibleRegisters.map(\.id) == [history.id])
		#expect(overlay.selectedRegisterID == history.id)
		#expect(overlay.scrollToStartToken > initialScrollToken)
		#expect(!overlay.searchResultsSpanMultipleRegisterBins)
		#expect(overlay.registerBinContext(forRegisterID: history.id) == nil)

		overlay.toggleSearchRegisterBin(id: boardA.id)
		#expect(overlay.searchFilters.registerBinIDs == [historyID, boardA.id])
		#expect(overlay.hasActiveSearchFilters)
		#expect(overlay.activeSearchFilterCount == 2)
		#expect(
			overlay.selectedSearchRegisterBins.map(\.id) == [
				historyID, boardA.id,
			]
		)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.visibleRegisters.map(\.id) == [a.id, history.id])
		#expect(overlay.selectedRegisterID == a.id)
		#expect(overlay.searchResultsSpanMultipleRegisterBins)
		let contextA = try #require(
			overlay.registerBinContext(forRegisterID: a.id)
		)
		#expect(contextA.name == "A")
		#expect(contextA.colorName == RegisterBinPalette.blue.rawValue)
		let contextHistory = try #require(
			overlay.registerBinContext(forRegisterID: history.id)
		)
		#expect(contextHistory.name == "Clipboard History")
		#expect(contextHistory.colorName == nil)

		overlay.toggleSearchRegisterBin(id: boardB.id)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.visibleRegisters.map(\.id) == [a.id, history.id, b.id])

		overlay.toggleSearchRegisterBin(id: historyID)
		#expect(overlay.searchFilters.registerBinIDs == [boardA.id, boardB.id])
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.visibleRegisters.map(\.id) == [a.id, b.id])

		let emptyQueryScrollToken = overlay.scrollToStartToken
		await overlay.updateSearchForTesting("")
		#expect(overlay.searchQuery.isEmpty)
		#expect(overlay.visibleRegisters.map(\.id) == [a.id, b.id])
		#expect(overlay.selectedRegisterID == a.id)
		#expect(overlay.scrollToStartToken > emptyQueryScrollToken)
		#expect(overlay.searchFilters.registerBinIDs == [boardA.id, boardB.id])
		#expect(overlay.searchResultsSpanMultipleRegisterBins)

		overlay.toggleSearchRegisterBin(id: boardB.id)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.visibleRegisters.map(\.id) == [a.id])
		#expect(!overlay.searchResultsSpanMultipleRegisterBins)

		await overlay.updateSearchForTesting("alpha")
		#expect(overlay.visibleRegisters.map(\.id) == [a.id])
		#expect(overlay.selectedRegisterID == a.id)

		overlay.collapseSearch()
		#expect(!overlay.isSearchExpanded)
		#expect(overlay.searchQuery.isEmpty)
		#expect(
			overlay.searchFilters
				== SearchFilters(activeRegisterBinID: historyID)
		)
		#expect(!overlay.hasActiveSearchFilters)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.visibleRegisters.map(\.id) == [history.id])
		#expect(!overlay.searchResultsSpanMultipleRegisterBins)
	}

	@Test func filterChangeReloadsScopeOnceAndQueryDoesNotFanOutPerRegisterBin()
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
		overlay.toggleSearchRegisterBin(id: boardA.id)
		await overlay.loadVisibleRegistersForTesting()
		#expect(fetches.summaryObservations.count - beforeA == 2)
		#expect(
			fetches.summaryObservations.suffix(2).map(\.resultCount) == [4, 4]
		)

		let beforeB = fetches.summaryObservations.count
		overlay.toggleSearchRegisterBin(id: boardB.id)
		await overlay.loadVisibleRegistersForTesting()
		#expect(fetches.summaryObservations.count - beforeB == 2)
		#expect(
			fetches.summaryObservations.suffix(2).map(\.resultCount) == [6, 6]
		)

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
}
