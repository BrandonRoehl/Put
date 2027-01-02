import Foundation
import Testing

@testable import Put

extension OverlaySearchFilterTests {
	@Test
	func rapidFilterAndQueryChangesCancelObsoleteLoadsAndKeepLatestResults()
		async throws
	{
		let (h, a, b) = (UUID(), UUID(), UUID())
		let boardA = UUID()
		let boardB = UUID()
		let summaryH = RegisterSummary(
			id: h,
			registerBinID: historyID,
			entryTime: base
		)
		let summaryA = RegisterSummary(
			id: a,
			registerBinID: boardA,
			entryTime: base.addingTimeInterval(1)
		)
		let summaryB = RegisterSummary(
			id: b,
			registerBinID: boardB,
			entryTime: base.addingTimeInterval(2)
		)
		let gate = RegisterGenerationGate(holding: [2, 3])
		let loader = FakeRegisterLoader(
			active: [summaryH],
			summariesByRegisterBin: [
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
		overlay.setRegisterBins([
			.clipboardHistory(),
			RegisterBinSnapshot(id: boardA, name: "A"),
			RegisterBinSnapshot(id: boardB, name: "B"),
		])
		overlay.toggleSearch()

		overlay.searchQuery = "alpha"
		await gate.waitUntilHeld(2)
		overlay.toggleSearchRegisterBin(id: boardA)
		await gate.waitUntilHeld(3)
		overlay.toggleSearchRegisterBin(id: boardB)
		await gate.waitUntilCancelled(2)
		await gate.waitUntilCancelled(3)
		await overlay.waitForPendingSummaryLoad()

		#expect(overlay.visibleRegisterSummaries.map(\.id) == [b, a, h])
		#expect(overlay.selectedRegisterID == b)
		#expect(
			await loader.scopeSummaryRequests.map(\.registerBinIDs) == [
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
		#expect(
			overlay.searchFilters.registerBinIDs == [historyID, boardA, boardB]
		)
	}

	@Test func crossRegisterBinOrderContextChipQuickPasteAndNoResults()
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
			"Shared Needle",
			on: historyID,
			time: 30,
			in: store
		)
		let aNew = try save("Needle A New", on: boardA.id, time: 50, in: store)
		let aOld = try save("Needle A Old", on: boardA.id, time: 10, in: store)
		let b = try save("Needle B", on: boardB.id, time: 40, in: store)
		let uniqueA = try save("UniqueA", on: boardA.id, time: 60, in: store)

		var committed: [UUID] = []
		let overlay = makeOverlay(store: store) { committed.append($0.id) }
		await overlay.presentForTesting()
		overlay.toggleSearch()

		// Single-RegisterBin scope keeps newest-entered order and shows no context chip.
		overlay.toggleSearchRegisterBin(id: boardA.id)
		overlay.setSearchRegisterBinSelected(historyID, false)
		await overlay.updateSearchForTesting("needle")
		#expect(overlay.visibleRegisters.map(\.id) == [aNew.id, aOld.id])
		#expect(overlay.selectedRegisterID == aNew.id)
		#expect(!overlay.searchResultsSpanMultipleRegisterBins)
		#expect(overlay.registerBinContext(forRegisterID: aNew.id) == nil)
		#expect(overlay.visibleRegister(atQuickPasteSlot: 2)?.id == aOld.id)

		// Multi-RegisterBin scope sorts by entryTime descending, then RegisterBin order, then ID.
		overlay.toggleSearchRegisterBin(id: historyID)
		overlay.toggleSearchRegisterBin(id: boardB.id)
		await overlay.loadVisibleRegistersForTesting()
		#expect(
			overlay.visibleRegisters.map(\.id) == [
				aNew.id, b.id, history.id, aOld.id,
			]
		)
		#expect(overlay.searchResultsSpanMultipleRegisterBins)
		#expect(overlay.registerBinContext(forRegisterID: aNew.id)?.name == "A")
		#expect(overlay.registerBinContext(forRegisterID: b.id)?.name == "B")
		#expect(
			overlay.registerBinContext(forRegisterID: b.id)?.colorName
				== RegisterBinPalette.green.rawValue
		)
		#expect(
			overlay.registerBinContext(forRegisterID: history.id)?.name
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

		// Multiple selected RegisterBins whose matches all live on one RegisterBin show no chip.
		await overlay.updateSearchForTesting("uniquea")
		#expect(overlay.visibleRegisters.map(\.id) == [uniqueA.id])
		#expect(overlay.selectedRegisterID == uniqueA.id)
		#expect(!overlay.searchResultsSpanMultipleRegisterBins)
		#expect(overlay.registerBinContext(forRegisterID: uniqueA.id) == nil)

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
}
