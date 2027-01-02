import Foundation

@testable import Put

/// Records the overlay's viewport-request reuse decisions through an
/// actor-isolated continuation registered before the coalescing call launches.
@MainActor
final class ViewportRequestReuseRecorder {
	private var events: [OverlayStore.ViewportRequestReuse] = []
	private var waiter:
		CheckedContinuation<
			OverlayStore.ViewportRequestReuse?, Never
		>?
	private var finished = false

	func observe(_ overlay: OverlayStore) {
		overlay.viewportRequestReuseObserver = { [weak self] event in
			self?.record(event)
		}
	}

	func next() async -> OverlayStore.ViewportRequestReuse? {
		if !events.isEmpty {
			return events.removeFirst()
		}
		if finished { return nil }
		return await withCheckedContinuation { continuation in
			waiter = continuation
		}
	}

	func finish() {
		finished = true
		guard let waiter else { return }
		self.waiter = nil
		waiter.resume(returning: nil)
	}

	private func record(_ event: OverlayStore.ViewportRequestReuse) {
		if let waiter {
			self.waiter = nil
			waiter.resume(returning: event)
		} else {
			events.append(event)
		}
	}
}
