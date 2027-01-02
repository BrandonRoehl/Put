import AppKit
import Foundation
import Testing

@testable import Put

extension OverlayLazyLoadingCoalescingTests {
	@Test
	func
		summaryCompletionRacingViewportRequestCancelsStaleBatchAndReloadsFresh()
		async throws
	{
		let (a, b) = (UUID(), UUID())
		let summaryGate = RegisterGenerationGate(holding: [2])
		let batchGate = RegisterGenerationGate(holding: [1])
		let loader = FakeRegisterLoader(
			active: [summary(a), summary(b)],
			loaded: [
				a: loadedRegister(id: a, text: "A"),
				b: loadedRegister(id: b, text: "B"),
			],
			summaryGate: summaryGate,
			batchGate: batchGate
		)
		let overlay = OverlayStore(loader: loader)

		try await withGateReleaseOnFailure(summaryGate, batchGate) {
			overlay.markPresented()
			await overlay.waitForPendingSummaryLoad()

			let rangeTask = Task { await overlay.setVisibleRange(0..<2) }
			await batchGate.waitUntilHeld(1)
			#expect(await loader.batchRequests == [[a, b]])
			overlay.reloadRegisters()
			await summaryGate.waitUntilHeld(2)
			let summaryTask = try #require(overlay.currentSummaryLoadTask())
			await summaryGate.release(2)
			await summaryTask.value
			await batchGate.waitUntilCancelled(1)

			#expect(await loader.batchRequests == [[a, b], [a, b]])
			#expect(overlay.loadedRegister(for: a)?.snapshot.text == "A")
			#expect(overlay.loadedRegister(for: b)?.snapshot.text == "B")

			await batchGate.release(1)
			await rangeTask.value

			#expect(await loader.batchRequests == [[a, b], [a, b]])
			#expect(await loader.batchCancellationStates[1] == true)
			#expect(await loader.batchCancellationStates[2] == false)
			#expect(overlay.loadedRegister(for: a)?.snapshot.text == "A")
			#expect(overlay.loadedRegister(for: b)?.snapshot.text == "B")
		}
	}

	@Test
	func replacementKeepsQuickPasteOnDisplayedRevisionUntilVisibleLoadSettles()
		async throws
	{
		let (a, b, c, overscan) = (UUID(), UUID(), UUID(), UUID())
		let gate = RegisterGenerationGate(holding: [2])
		let loader = FakeRegisterLoader(
			active: [summary(a), summary(b), summary(c), summary(overscan)],
			searchResults: [
				"b": [summary(b)], "c": [summary(c), summary(overscan)],
			],
			loaded: [
				a: loadedRegister(id: a, text: "A"),
				b: loadedRegister(id: b, text: "B"),
				c: loadedRegister(id: c, text: "C"),
			],
			batchGate: gate
		)
		let overlay = OverlayStore(loader: loader)

		try await withGateReleaseOnFailure(gate) {
			overlay.markPresented()
			await overlay.waitForPendingSummaryLoad()
			await overlay.setVisibleRange(0..<1)
			#expect(await loader.batchRequests == [[a, b]])

			overlay.searchQuery = "b"
			let displacedSummary = try #require(
				overlay.currentSummaryLoadTask()
			)
			await gate.waitUntilHeld(2)
			try #require(overlay.visibleRegisterSummaries.first?.id == a)
			try #require(overlay.selectedRegisterID == a)
			#expect(overlay.displayedRegister(for: b) == nil)
			let quickPasteA = try #require(
				await overlay.quickPasteLazily(slot: 1)
			)
			#expect(quickPasteA.id == a)
			#expect(await loader.batchRequests == [[a, b], [b]])

			overlay.searchQuery = "c"
			await gate.waitUntilCancelled(2)
			await overlay.waitForPendingSummaryLoad()
			#expect(
				await loader.batchRequests == [[a, b], [b], [c], [overscan]]
			)
			#expect(
				overlay.visibleRegisterSummaries.map(\.id) == [c, overscan]
			)
			try #require(overlay.selectedRegisterID == c)
			let quickPasteC = try #require(
				await overlay.quickPasteLazily(slot: 1)
			)
			#expect(quickPasteC.id == c)
			#expect(overlay.displayedRegister(for: c) != nil)
			#expect(overlay.displayedRegister(for: overscan) == nil)
			#expect(overlay.displayedRegister(for: a) == nil)

			await gate.release(2)
			await displacedSummary.value
			#expect(await loader.batchCancellationStates[2] == true)
			#expect(overlay.selectedRegisterID == c)
			#expect(overlay.displayedRegister(for: b) == nil)
			#expect(overlay.displayedRegister(for: c) != nil)
		}
	}

	@Test func failedVisibleBatchPublishesReplacementWithPlaceholder()
		async throws
	{
		let (a, b) = (UUID(), UUID())
		let loader = FakeRegisterLoader(
			active: [summary(a), summary(b)],
			searchResults: ["b": [summary(b)]],
			loaded: [
				a: loadedRegister(id: a, text: "A"),
				b: loadedRegister(id: b, text: "B"),
			],
			failingBatches: [2]
		)
		let overlay = OverlayStore(loader: loader)
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		try #require(overlay.selectedRegisterID == a)
		await overlay.setVisibleRange(0..<1)
		overlay.searchQuery = "b"
		await overlay.waitForPendingSummaryLoad()

		#expect(await loader.batchRequests == [[a, b], [b]])
		#expect(overlay.visibleRegisterSummaries.map(\.id) == [b])
		#expect(overlay.selectedRegisterID == b)
		#expect(overlay.displayedRegister(for: a) == nil)
		#expect(overlay.displayedRegister(for: b) == nil)
	}
}
