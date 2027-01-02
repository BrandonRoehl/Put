import Foundation
import Testing

@testable import Put

@MainActor
final class AsyncSignalGate {
	private var continuations: [CheckedContinuation<Void, Never>] = []
	private var isOpen = false

	func wait() async {
		if isOpen { return }
		await withCheckedContinuation { continuation in
			self.continuations.append(continuation)
		}
	}

	func open() {
		isOpen = true
		let waiters = continuations
		continuations.removeAll()
		for waiter in waiters {
			waiter.resume()
		}
	}
}
