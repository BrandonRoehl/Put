import Foundation
import Testing

@testable import Put

extension OverlaySearchFilterTests {
	@Test func sessionUnlockIncludesRegisterBinInSearchAndDismissalRelocksIt()
		async throws
	{
		let store = try makeStore()
		let locked = try store.createRegisterBin(
			name: "Private",
			color: .red,
			at: base
		)
		let history = try save(
			"Needle History",
			on: historyID,
			time: 10,
			in: store
		)
		let secret = try save(
			"Needle Secret",
			on: locked.id,
			time: 30,
			in: store
		)
		try store.setLockedRegisterBinIDs([locked.id])

		let provider = FakeRegisterBinUnlockProvider()
		provider.immediateOutcome = .unlocked
		let overlay = makeOverlay(store: store, unlockProvider: provider)
		await overlay.presentForTesting()
		#expect(overlay.searchableRegisterBins.map(\.id) == [historyID])
		#expect(!overlay.isRegisterBinAccessible(locked.id))

		// Unlocking for the overlay session makes the RegisterBin accessible to Search.
		overlay.selectRegisterBin(id: locked.id)
		await overlay.waitForPendingUnlock()
		await overlay.loadVisibleRegistersForTesting()
		#expect(provider.requestedReasons.count == 1)
		#expect(overlay.activeRegisterBinID == locked.id)
		#expect(overlay.isRegisterBinSessionUnlocked(locked.id))
		#expect(overlay.isRegisterBinAccessible(locked.id))
		#expect(
			overlay.searchableRegisterBins.map(\.id) == [historyID, locked.id]
		)
		#expect(try store.lockedRegisterBinIDs() == [locked.id])

		overlay.toggleSearch()
		#expect(
			overlay.searchFilters
				== SearchFilters(activeRegisterBinID: locked.id)
		)
		overlay.toggleSearchRegisterBin(id: historyID)
		await overlay.updateSearchForTesting("needle")
		#expect(overlay.searchFilters.registerBinIDs == [locked.id, historyID])
		#expect(overlay.visibleRegisters.map(\.id) == [secret.id, history.id])
		#expect(
			overlay.registerBinContext(forRegisterID: secret.id)?.name
				== "Private"
		)

		// Escape collapses Search, then dismisses and clears session unlocks.
		let controller = makeController(store: overlay)
		controller.handleEscape()
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.isPresented)
		#expect(!overlay.isSearchExpanded)
		#expect(overlay.searchQuery.isEmpty)
		#expect(
			overlay.searchFilters
				== SearchFilters(activeRegisterBinID: locked.id)
		)
		controller.handleEscape()
		#expect(!overlay.isPresented)
		#expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
		#expect(!overlay.isRegisterBinAccessible(locked.id))
		#expect(overlay.searchableRegisterBins.map(\.id) == [historyID])
		#expect(try store.lockedRegisterBinIDs() == [locked.id])
		#expect(try store.lastViewedRegisterBinID() == locked.id)

		// Reopening falls back to Clipboard History and excludes the RegisterBin again.
		await overlay.presentForTesting()
		#expect(overlay.activeRegisterBinID == historyID)
		#expect(overlay.searchableRegisterBins.map(\.id) == [historyID])
		#expect(overlay.accessibleRegisterBinIDs == [historyID])
		overlay.toggleSearch()
		#expect(
			overlay.searchFilters
				== SearchFilters(activeRegisterBinID: historyID)
		)
		overlay.toggleSearchRegisterBin(id: locked.id)
		overlay.setSearchRegisterBinSelected(locked.id, true)
		#expect(overlay.searchFilters.registerBinIDs == [historyID])
		await overlay.updateSearchForTesting("needle")
		#expect(overlay.visibleRegisters.map(\.id) == [history.id])
		#expect(!overlay.visibleRegisters.contains { $0.id == secret.id })
	}

	@Test
	func lockingSelectedNonActiveRegisterBinRefreshesFilterChoicesAndResults()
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
		_ = try save("Needle A", on: boardA.id, time: 20, in: store)
		let b = try save("Needle B", on: boardB.id, time: 30, in: store)
		let provider = FakeRegisterBinUnlockProvider()
		let overlay = makeOverlay(store: store, unlockProvider: provider)
		await overlay.presentForTesting()
		overlay.toggleSearch()
		overlay.toggleSearchRegisterBin(id: boardB.id)
		await overlay.updateSearchForTesting("needle")
		#expect(overlay.searchFilters.registerBinIDs == [historyID, boardB.id])
		#expect(overlay.visibleRegisters.map(\.id) == [b.id, history.id])

		#expect(overlay.lockRegisterBin(id: boardB.id))
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.activeRegisterBinID == historyID)
		#expect(overlay.searchQuery == "needle")
		#expect(overlay.lockedRegisterBinIDs == [boardB.id])
		#expect(
			overlay.searchableRegisterBins.map(\.id) == [historyID, boardA.id]
		)
		#expect(overlay.searchFilters.registerBinIDs == [historyID])
		#expect(overlay.visibleRegisters.map(\.id) == [history.id])
		#expect(!overlay.visibleRegisters.contains { $0.id == b.id })
		#expect(!overlay.isSearchRegisterBinSelected(boardB.id))
		overlay.toggleSearchRegisterBin(id: boardB.id)
		#expect(overlay.searchFilters.registerBinIDs == [historyID])
	}

	@Test func externalLockChangeRefreshesSearchScopeWhilePresented()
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
		_ = try save("Needle A", on: boardA.id, time: 20, in: store)
		let b = try save("Needle B", on: boardB.id, time: 30, in: store)

		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		overlay.toggleSearch()
		overlay.toggleSearchRegisterBin(id: boardB.id)
		await overlay.updateSearchForTesting("needle")
		#expect(overlay.visibleRegisters.map(\.id) == [b.id, history.id])

		try store.addLockedRegisterBinID(boardB.id)
		overlay.loadRegisterBins()
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.activeRegisterBinID == historyID)
		#expect(overlay.searchQuery == "needle")
		#expect(
			overlay.searchableRegisterBins.map(\.id) == [historyID, boardA.id]
		)
		#expect(overlay.searchFilters.registerBinIDs == [historyID])
		#expect(overlay.visibleRegisters.map(\.id) == [history.id])
		#expect(!overlay.visibleRegisters.contains { $0.id == b.id })
	}
}
