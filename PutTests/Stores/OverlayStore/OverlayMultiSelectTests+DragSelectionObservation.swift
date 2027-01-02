import Foundation
import Observation
import Testing

@testable import Put

extension OverlayMultiSelectTests {
	@Test func cachedSelectionOrderStillObservesSourceChanges() async throws {
		let (store, ids) = try makeStore(texts: ["A", "B", "C"])
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		_ = overlay.selectedRegisterIDsInVisibleOrder
		let cachedPasses = overlay.selectionOrderingPassCount

		let selectionChange = OrderingObservationFlag()
		withObservationTracking {
			_ = overlay.selectedRegisterIDsInVisibleOrder
		} onChange: {
			selectionChange.record()
		}
		#expect(!selectionChange.didChange)
		overlay.toggleSelection(registerID: ids[1])
		#expect(selectionChange.didChange)
		#expect(overlay.selectionOrderingPassCount == cachedPasses)

		let orderChange = OrderingObservationFlag()
		withObservationTracking {
			_ = overlay.selectedRegisterIDsInVisibleOrder
		} onChange: {
			orderChange.record()
		}
		overlay.visibleRegisterSummaries.reverse()
		#expect(orderChange.didChange)
		#expect(
			overlay.selectedRegisterIDsInVisibleOrder == [ids[1], ids[0]]
		)
	}
}

private nonisolated final class OrderingObservationFlag: @unchecked Sendable {
	private let lock = NSLock()
	private var changed = false

	func record() {
		lock.lock()
		changed = true
		lock.unlock()
	}

	var didChange: Bool {
		lock.lock()
		defer { lock.unlock() }
		return changed
	}
}
