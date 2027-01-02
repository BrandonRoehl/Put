import Foundation
import Testing

@testable import Put

extension OverlaySearchFilterTests {
	@Test
	func popoverOpenScopeChangesAndRelockingDropStaleChoicesAndResults()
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
		let history = try saveFiltered(
			"Needle History",
			boardID: historyID,
			bundleID: "com.apple.Notes",
			sourceAppName: "Notes",
			captureTime: base,
			in: store
		)
		_ = try saveFiltered(
			"Needle A",
			boardID: boardA.id,
			bundleID: "com.apple.Safari",
			sourceAppName: "Safari",
			captureTime: base.addingTimeInterval(10),
			in: store
		)
		let b = try saveFiltered(
			"Needle B",
			boardID: boardB.id,
			bundleID: "com.apple.Terminal",
			sourceAppName: "Terminal",
			captureTime: base.addingTimeInterval(20),
			in: store
		)

		let provider = FakeRegisterBinUnlockProvider()
		let overlay = makeOverlay(store: store, unlockProvider: provider)
		await overlay.presentForTesting()
		overlay.toggleSearch()
		await overlay.loadVisibleRegistersForTesting()
		overlay.setFilterPopoverPresented(true)
		overlay.setFilterPopoverWindowNumber(42)

		overlay.setSearchRegisterBinSelected(boardB.id, true)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.isFilterPopoverPresented)
		#expect(
			overlay.searchableRegisterBins.map(\.id) == [
				historyID, boardA.id, boardB.id,
			]
		)
		#expect(overlay.searchFilters.registerBinIDs == [historyID, boardB.id])
		#expect(
			overlay.searchSourceAppOptions.map(\.displayName) == [
				"Notes", "Terminal",
			]
		)

		await overlay.updateSearchForTesting("needle")
		#expect(overlay.visibleRegisters.map(\.id) == [b.id, history.id])

		#expect(overlay.lockRegisterBin(id: boardB.id))
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.isFilterPopoverPresented)
		#expect(
			overlay.searchableRegisterBins.map(\.id) == [historyID, boardA.id]
		)
		#expect(overlay.searchFilters.registerBinIDs == [historyID])
		#expect(!overlay.isSearchRegisterBinSelected(boardB.id))
		#expect(
			overlay.searchSourceAppOptions.map(\.displayName) == ["Notes"]
		)
		#expect(overlay.visibleRegisters.map(\.id) == [history.id])
		#expect(!overlay.visibleRegisters.contains { $0.id == b.id })
		#expect(
			!overlay.searchFilterChips.contains {
				$0.value == .bin(boardB.id)
			}
		)

		overlay.setSearchRegisterBinSelected(boardB.id, true)
		#expect(overlay.searchFilters.registerBinIDs == [historyID])
	}

	@Test
	func popoverOpenExternalRelockRemovesInaccessibleChoicesAndKeepsOrder()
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
		let history = try saveFiltered(
			"Needle History",
			boardID: historyID,
			bundleID: "com.apple.Notes",
			sourceAppName: "Notes",
			captureTime: base,
			in: store
		)
		let b = try saveFiltered(
			"Needle B",
			boardID: boardB.id,
			bundleID: "com.apple.Terminal",
			sourceAppName: "Terminal",
			captureTime: base.addingTimeInterval(10),
			in: store
		)
		let a = try saveFiltered(
			"Needle A",
			boardID: boardA.id,
			bundleID: "com.apple.Safari",
			sourceAppName: "Safari",
			captureTime: base.addingTimeInterval(20),
			in: store
		)

		let access = OverlaySearchFilterTests.LockedRegisterBinAccessProvider()
		let overlay = makeOverlay(store: store, registerBinAccess: access)
		await overlay.presentForTesting()
		overlay.toggleSearch()
		await overlay.loadVisibleRegistersForTesting()
		overlay.setFilterPopoverPresented(true)
		overlay.setSearchRegisterBinSelected(boardA.id, true)
		overlay.setSearchRegisterBinSelected(boardB.id, true)
		await overlay.updateSearchForTesting("needle")
		#expect(
			overlay.visibleRegisters.map(\.id) == [a.id, b.id, history.id]
		)
		#expect(
			overlay.searchSourceAppOptions.map(\.displayName) == [
				"Notes", "Safari", "Terminal",
			]
		)

		access.lockedIDs = [boardA.id]
		overlay.refreshAccessibleRegisterBins()
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.isFilterPopoverPresented)
		#expect(
			overlay.searchableRegisterBins.map(\.id) == [
				historyID, boardB.id,
			]
		)
		#expect(
			overlay.searchFilters.registerBinIDs == [historyID, boardB.id]
		)
		#expect(!overlay.isSearchRegisterBinSelected(boardA.id))
		#expect(
			overlay.selectedSearchRegisterBins.map(\.id) == [
				historyID, boardB.id,
			]
		)
		#expect(
			overlay.searchSourceAppOptions.map(\.displayName) == [
				"Notes", "Terminal",
			]
		)
		#expect(overlay.visibleRegisters.map(\.id) == [b.id, history.id])
		#expect(!overlay.visibleRegisters.contains { $0.id == a.id })
		#expect(
			!overlay.searchFilterChips.contains {
				$0.value == .bin(boardA.id)
			}
		)

		overlay.setSearchRegisterBinSelected(boardA.id, true)
		#expect(
			overlay.searchFilters.registerBinIDs == [historyID, boardB.id]
		)
	}
}
