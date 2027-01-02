import Foundation
import Testing

@testable import Put

extension OverlaySearchFilterTests {
	@Test
	func sourceAppOptionsFollowAccessibleScopeAndExcludeLockedRegisterBins()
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

		let access = OverlaySearchFilterTests.LockedRegisterBinAccessProvider(
			lockedIDs: [boardB.id]
		)
		let overlay = makeOverlay(store: store, registerBinAccess: access)
		await overlay.presentForTesting()
		overlay.toggleSearch()
		await overlay.loadVisibleRegistersForTesting()
		await overlay.updateSearchForTesting("needle")
		#expect(
			overlay.searchableRegisterBins.map(\.id) == [historyID, boardA.id]
		)
		#expect(overlay.searchSourceAppOptions.map(\.displayName) == ["Notes"])

		overlay.toggleSearchRegisterBin(id: boardA.id)
		await overlay.loadVisibleRegistersForTesting()
		#expect(
			overlay.searchSourceAppOptions.map(\.displayName) == [
				"Notes", "Safari",
			]
		)
		#expect(
			!overlay.searchSourceAppOptions.contains {
				$0.displayName == "Terminal"
			}
		)
		#expect(overlay.visibleRegisters.contains { $0.id == a.id })

		// Selecting the locked RegisterBin is ignored; it never contributes choices.
		overlay.toggleSearchRegisterBin(id: boardB.id)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.searchFilters.registerBinIDs == [historyID, boardA.id])
		#expect(
			overlay.searchSourceAppOptions.map(\.displayName) == [
				"Notes", "Safari",
			]
		)
		#expect(overlay.visibleRegisters.contains { $0.id == a.id })

		// Locking a selected RegisterBin removes it from both filter choices and results.
		access.lockedIDs = [boardA.id, boardB.id]
		overlay.refreshAccessibleRegisterBins()
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.searchableRegisterBins.map(\.id) == [historyID])
		#expect(overlay.searchFilters.registerBinIDs == [historyID])
		#expect(overlay.searchSourceAppOptions.map(\.displayName) == ["Notes"])
		#expect(overlay.visibleRegisters.allSatisfy { $0.id != a.id })
		#expect(
			!overlay.searchSourceAppOptions.contains {
				$0.displayName == "Safari"
			}
		)

		// Unlocking for the overlay session makes it available again.
		access.lockedIDs = []
		overlay.refreshAccessibleRegisterBins()
		await overlay.loadVisibleRegistersForTesting()
		#expect(
			overlay.searchableRegisterBins.map(\.id) == [
				historyID, boardA.id, boardB.id,
			]
		)
		#expect(overlay.searchFilters.registerBinIDs == [historyID])
		#expect(overlay.searchSourceAppOptions.map(\.displayName) == ["Notes"])
		overlay.toggleSearchRegisterBin(id: boardA.id)
		await overlay.loadVisibleRegistersForTesting()
		#expect(
			overlay.searchSourceAppOptions.map(\.displayName) == [
				"Notes", "Safari",
			]
		)
	}

	@Test func lockedRegisterBinIsExcludedFromFilterChoicesAndSearchResults()
		async throws
	{
		let store = try makeStore()
		let boardA = try store.createRegisterBin(
			name: "A",
			color: .blue,
			at: base
		)
		let locked = try store.createRegisterBin(
			name: "Locked",
			color: .red,
			at: base
		)
		let history = try save(
			"Needle History",
			on: historyID,
			time: 10,
			in: store
		)
		let a = try save("Needle A", on: boardA.id, time: 20, in: store)
		let secret = try save(
			"Needle Secret",
			on: locked.id,
			time: 30,
			in: store
		)
		try store.setLockedRegisterBinIDs([locked.id])

		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		overlay.toggleSearch()

		#expect(
			overlay.searchableRegisterBins.map(\.id) == [historyID, boardA.id]
		)
		#expect(!overlay.isSearchRegisterBinSelected(locked.id))
		#expect(overlay.selectedSearchRegisterBins.map(\.id) == [historyID])

		overlay.toggleSearchRegisterBin(id: locked.id)
		overlay.setSearchRegisterBinSelected(locked.id, true)
		#expect(overlay.searchFilters.registerBinIDs == [historyID])
		#expect(overlay.selectedSearchRegisterBins.map(\.id) == [historyID])
		#expect(overlay.summaryRegisterBinIDs(for: "needle") == [historyID])

		overlay.toggleSearchRegisterBin(id: boardA.id)
		await overlay.updateSearchForTesting("needle")
		#expect(overlay.searchFilters.registerBinIDs == [historyID, boardA.id])
		#expect(overlay.visibleRegisters.map(\.id) == [a.id, history.id])
		#expect(!overlay.visibleRegisters.contains { $0.id == secret.id })
		#expect(
			!overlay.visibleRegisterSummaries.contains {
				$0.registerBinID == locked.id
			}
		)
		#expect(
			overlay.summaryRegisterBinIDs(for: "needle") == [
				historyID, boardA.id,
			]
		)
	}
}
