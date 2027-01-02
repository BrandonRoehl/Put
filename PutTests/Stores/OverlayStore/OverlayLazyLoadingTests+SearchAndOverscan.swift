import Foundation
import SwiftData
import Testing

@testable import Put

extension OverlayLazyLoadingTests {
	@Test func overscanClampsWithinSearchResultsAndRegisterBinBoundaries()
		async throws
	{
		let (a, b, c, d) = (UUID(), UUID(), UUID(), UUID())
		let otherBoardID = UUID()
		let (x, y, z) = (UUID(), UUID(), UUID())
		let loader = FakeRegisterLoader(
			active: [summary(a), summary(b), summary(c), summary(d)],
			summariesByRegisterBin: [
				otherBoardID: [summary(x), summary(y), summary(z)]
			],
			searchResults: ["bc": [summary(b), summary(c)]],
			loaded: Dictionary(
				uniqueKeysWithValues: [a, b, c, d, x, y, z].enumerated().map {
					index,
					id in
					(id, loadedRegister(id: id, text: "R\(index)"))
				}
			)
		)
		let overlay = OverlayStore(loader: loader)
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()

		overlay.searchQuery = "bc"
		await overlay.waitForPendingSummaryLoad()
		await overlay.setVisibleRange(0..<1)
		#expect(overlay.preparedRegisterIndexRange == 0..<2)
		#expect(await loader.batchRequests == [[b, c]])
		#expect(overlay.loadedRegister(for: b) != nil)
		#expect(overlay.loadedRegister(for: c) != nil)
		#expect(overlay.loadedRegister(for: a) == nil)
		#expect(overlay.loadedRegister(for: d) == nil)

		overlay.setRegisterBins([
			.clipboardHistory(),
			RegisterBinSnapshot(id: otherBoardID, name: "Other"),
		])
		overlay.selectRegisterBin(id: otherBoardID)
		await overlay.waitForPendingSummaryLoad()
		await overlay.setVisibleRange(1..<2)
		#expect(overlay.visibleRegisterSummaries.map(\.id) == [x, y, z])
		#expect(overlay.preparedRegisterIndexRange == 0..<3)
		#expect(await loader.batchRequests.last == [x, y, z])
		#expect(overlay.loadedRegister(for: b) == nil)
		#expect(overlay.loadedRegister(for: c) == nil)
	}

	@Test func searchSelectsFirstVisibleAndCollapseRestoresPriorSelection()
		async throws
	{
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

		overlay.toggleSearch()
		let startScrollToken = overlay.scrollToStartToken
		overlay.searchQuery = "beta"
		await overlay.waitForPendingSummaryLoad()
		#expect(overlay.visibleRegisterSummaries.map(\.id) == [b])
		#expect(overlay.selectedRegisterID == b)
		#expect(overlay.scrollToStartToken > startScrollToken)
		#expect(await loader.summaryRequests.last?.query == "beta")

		let selectionScrollToken = overlay.scrollToSelectionToken
		overlay.collapseSearch()
		await overlay.waitForPendingSummaryLoad()
		#expect(overlay.visibleRegisterSummaries.map(\.id) == [c, b, a])
		#expect(overlay.selectedRegisterID == c)
		#expect(overlay.scrollToSelectionToken > selectionScrollToken)
	}

	@Test
	func
		unsearchedSummariesAppearWhileLegacyBackfillIsPausedAndSearchFiltersAfter()
		async throws
	{
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(
			.clipboardHistory(updatedAt: CaptureTestSupport.baseTime)
		)
		var ids: [UUID] = []
		for index in 0..<5 {
			let id = UUID()
			ids.append(id)
			try SearchBackfillFixtures.insertLegacy(
				into: store,
				id: id,
				text: "Legacy Row \(index)",
				entryTime: CaptureTestSupport.baseTime.addingTimeInterval(
					Double(index)
				)
			)
		}
		try store.context.save()
		let gate = BackfillGate()
		let batches = BackfillBatchRecorder()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			searchTextBackfillBatchSize: 2,
			searchTextBackfillObserver: { batch in
				batches.record(batch)
				if batch.index == 1 {
					try await gate.pause()
				}
			}
		)
		let overlay = OverlayStore(store: store, loader: loader)

		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		await gate.waitUntilEntered()

		#expect(
			overlay.visibleRegisterSummaries.map(\.id) == Array(ids.reversed())
		)
		#expect(overlay.selectedRegisterID == ids.last)
		#expect(batches.batches.map(\.registerIDs.count) == [2])
		#expect(!(try SearchBackfillFixtures.hasCompletionMarker(in: store)))

		await gate.release()
		overlay.searchQuery = "legacy"
		await overlay.waitForPendingSummaryLoad()
		#expect(
			overlay.visibleRegisterSummaries.map(\.id) == Array(ids.reversed())
		)
		#expect(try SearchBackfillFixtures.hasCompletionMarker(in: store))
	}

	@Test func missingReferencesFollowViewportEvictionAndReloadKeepsSelection()
		async throws
	{
		let (a, b, c) = (UUID(), UUID(), UUID())
		let extraIDs = (0..<2).map { _ in UUID() }
		var loaded: [UUID: LoadedRegister] = [:]
		loaded[a] = loadedRegister(id: a, text: "A")
		loaded[b] = loadedRegister(
			id: b,
			text: "B",
			missingReferences: [
				MissingFileReference(index: 0, displayName: "lost.txt")
			]
		)
		loaded[c] = loadedRegister(id: c, text: "C")
		for (index, id) in extraIDs.enumerated() {
			loaded[id] = loadedRegister(id: id, text: "Extra \(index)")
		}
		let loader = FakeRegisterLoader(
			active: [summary(a), summary(b), summary(c)]
				+ extraIDs.map(summary),
			loaded: loaded
		)
		let overlay = OverlayStore(loader: loader)
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		#expect(overlay.missingReferences(for: b).isEmpty)

		await overlay.setVisibleRange(2..<3)
		#expect(overlay.preparedRegisterIndexRange == 1..<4)
		#expect(
			overlay.missingReferences(for: b).map(\.displayName) == ["lost.txt"]
		)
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
