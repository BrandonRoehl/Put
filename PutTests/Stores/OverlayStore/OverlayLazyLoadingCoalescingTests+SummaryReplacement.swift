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
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()

		let rangeTask = Task { await overlay.setVisibleRange(0..<2) }
		await batchGate.waitUntilHeld(1)
		overlay.reloadRegisters()
		await summaryGate.waitUntilHeld(2)
		await summaryGate.release(2)
		await waitUntil { !overlay.isLoadingSummaries }
		await batchGate.release(1)
		await rangeTask.value
		await overlay.waitForPendingSummaryLoad()

		#expect(await loader.batchRequests == [[a, b], [a, b]])
		#expect(await loader.batchCancellationStates[1] == true)
		#expect(overlay.loadedRegister(for: a)?.snapshot.text == "A")
		#expect(overlay.loadedRegister(for: b)?.snapshot.text == "B")
	}

	@Test
	func replacementKeepsQuickPasteOnDisplayedRevisionUntilVisibleLoadSettles()
		async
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
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		await overlay.setVisibleRange(0..<1)

		overlay.searchQuery = "b"
		await gate.waitUntilHeld(2)
		#expect(overlay.visibleRegisterSummaries.first?.id == a)
		#expect(overlay.selectedRegisterID == a)
		#expect(overlay.displayedRegister(for: b) == nil)
		#expect(await overlay.quickPasteLazily(slot: 1)?.id == a)

		overlay.searchQuery = "c"
		await gate.waitUntilCancelled(2)
		await overlay.waitForPendingSummaryLoad()
		#expect(overlay.visibleRegisterSummaries.map(\.id) == [c, overscan])
		#expect(overlay.selectedRegisterID == c)
		#expect(await overlay.quickPasteLazily(slot: 1)?.id == c)
		#expect(overlay.displayedRegister(for: c) != nil)
		#expect(overlay.displayedRegister(for: overscan) == nil)
		#expect(overlay.displayedRegister(for: a) == nil)

		await gate.release(2)
		await settleMainActorTasks()
		#expect(overlay.selectedRegisterID == c)
		#expect(overlay.displayedRegister(for: b) == nil)
	}

	@Test func failedVisibleBatchPublishesReplacementWithPlaceholder() async {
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
		await overlay.setVisibleRange(0..<1)
		overlay.searchQuery = "b"
		await overlay.waitForPendingSummaryLoad()

		#expect(overlay.visibleRegisterSummaries.map(\.id) == [b])
		#expect(overlay.selectedRegisterID == b)
		#expect(overlay.displayedRegister(for: a) == nil)
		#expect(overlay.displayedRegister(for: b) == nil)
		#expect(await loader.batchRequests.count == 2)
	}

	@Test func rapidQueryReplacementOnlyNewestSummaryUpdatesState() async throws
	{
		let (a, b) = (UUID(), UUID())
		let summaryGate = RegisterGenerationGate(holding: [2, 3])
		let loader = FakeRegisterLoader(
			active: [summary(a), summary(b)],
			searchResults: ["a": [summary(a)], "ab": [summary(b)]],
			loaded: [
				a: loadedRegister(id: a, text: "A"),
				b: loadedRegister(id: b, text: "B"),
			],
			summaryGate: summaryGate
		)
		let overlay = OverlayStore(loader: loader)
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		#expect(overlay.selectedRegisterID == a)

		overlay.searchQuery = "a"
		await summaryGate.waitUntilHeld(2)
		overlay.searchQuery = "ab"
		await summaryGate.waitUntilHeld(3)
		await summaryGate.waitUntilCancelled(2)

		await summaryGate.release(3)
		await overlay.waitForPendingSummaryLoad()
		#expect(overlay.visibleRegisterSummaries.map(\.id) == [b])
		#expect(overlay.selectedRegisterID == b)
		await overlay.setVisibleRange(0..<1)
		#expect(overlay.loadedRegister(for: b)?.snapshot.text == "B")

		await summaryGate.release(2)
		await settleMainActorTasks()

		#expect(await loader.summaryRequests.map(\.query) == ["", "a", "ab"])
		#expect(await loader.summaryCancellationStates[2] == true)
		#expect(overlay.visibleRegisterSummaries.map(\.id) == [b])
		#expect(overlay.activeRegisterSummaries.map(\.id) == [a, b])
		#expect(overlay.loadedRegister(for: b)?.snapshot.text == "B")
		#expect(overlay.loadedRegister(for: a) == nil)
	}
}
