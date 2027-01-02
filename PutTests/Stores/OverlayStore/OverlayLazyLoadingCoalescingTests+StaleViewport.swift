import AppKit
import Foundation
import Testing

@testable import Put

extension OverlayLazyLoadingCoalescingTests {
	@Test(arguments: GateReleaseOrder.allCases)
	func staleViewportCompletionCannotEvictOrOverwriteCurrentRange(
		releaseOrder: GateReleaseOrder
	) async throws {
		let ids = (0..<5).map { _ in UUID() }
		let (a, b) = (ids[0], ids[1])
		let (d, e) = (ids[3], ids[4])
		let gate = RegisterGenerationGate()
		let loader = FakeRegisterLoader(
			active: ids.map(summary),
			loaded: Dictionary(
				uniqueKeysWithValues: ids.enumerated().map { index, id in
					(id, loadedRegister(id: id, text: "R\(index)"))
				}
			),
			batchGate: gate
		)
		let overlay = OverlayStore(loader: loader)

		try await withGateReleaseOnFailure(gate) {
			overlay.markPresented()
			await overlay.waitForPendingSummaryLoad()

			let rangeAB = Task { await overlay.setVisibleRange(0..<1) }
			await gate.waitUntilHeld(1)
			let rangeDE = Task { await overlay.setVisibleRange(4..<5) }
			await gate.waitUntilHeld(2)
			await gate.waitUntilCancelled(1)

			for generation in releaseOrder.ordered([1, 2]) {
				await gate.release(generation)
				if generation == 1 {
					await rangeAB.value
					#expect(overlay.loadedRegister(for: a) == nil)
					#expect(overlay.loadedRegister(for: b) == nil)
				} else {
					await rangeDE.value
					#expect(
						overlay.loadedRegister(for: d)?.snapshot.text == "R3"
					)
					#expect(
						overlay.loadedRegister(for: e)?.snapshot.text == "R4"
					)
				}
			}
			await rangeAB.value
			await rangeDE.value

			#expect(overlay.loadedRegister(for: a) == nil)
			#expect(overlay.loadedRegister(for: b) == nil)
			#expect(overlay.loadedRegister(for: d)?.snapshot.text == "R3")
			#expect(overlay.loadedRegister(for: e)?.snapshot.text == "R4")
			#expect(await loader.batchRequests == [[a, b], [d, e]])
			#expect(await loader.batchCancellationStates[1] == true)
			#expect(await loader.batchCancellationStates[2] == false)
		}
	}

}
