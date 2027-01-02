import AppKit
import Foundation
import Testing

@testable import Put

extension OverlayLazyLoadingCoalescingTests {
	@Test(arguments: GateReleaseOrder.allCases)
	func rapidQueryReplacementOnlyNewestSummaryUpdatesState(
		releaseOrder: GateReleaseOrder
	) async throws {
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

		try await withGateReleaseOnFailure(summaryGate) {
			overlay.markPresented()
			await overlay.waitForPendingSummaryLoad()
			try #require(overlay.selectedRegisterID == a)

			overlay.searchQuery = "a"
			await summaryGate.waitUntilHeld(2)
			let displacedSummary = try #require(
				overlay.currentSummaryLoadTask()
			)
			overlay.searchQuery = "ab"
			await summaryGate.waitUntilHeld(3)
			let currentSummary = try #require(overlay.currentSummaryLoadTask())
			await summaryGate.waitUntilCancelled(2)

			for generation in releaseOrder.ordered([2, 3]) {
				await summaryGate.release(generation)
				if generation == 2 {
					await displacedSummary.value
					if releaseOrder == .ascending {
						#expect(
							overlay.visibleRegisterSummaries.map(\.id) == [
								a, b,
							]
						)
						#expect(overlay.selectedRegisterID == a)
					} else {
						#expect(
							overlay.visibleRegisterSummaries.map(\.id) == [b]
						)
						#expect(overlay.selectedRegisterID == b)
					}
				} else {
					await currentSummary.value
					#expect(overlay.visibleRegisterSummaries.map(\.id) == [b])
					#expect(overlay.selectedRegisterID == b)
				}
			}

			await overlay.setVisibleRange(0..<1)
			#expect(await loader.batchRequests == [[b]])
			#expect(
				await loader.summaryRequests.map(\.query) == ["", "a", "ab"]
			)
			#expect(await loader.summaryCancellationStates[2] == true)
			#expect(await loader.summaryCancellationStates[3] == false)
			#expect(overlay.visibleRegisterSummaries.map(\.id) == [b])
			#expect(overlay.activeRegisterSummaries.map(\.id) == [a, b])
			#expect(overlay.selectedRegisterID == b)
			#expect(overlay.loadedRegister(for: b)?.snapshot.text == "B")
			#expect(overlay.loadedRegister(for: a) == nil)
		}
	}
}
