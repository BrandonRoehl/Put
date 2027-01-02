import Foundation

@testable import Put

actor PreparationGate {
	private var held = false
	private var holdWaiters: [CheckedContinuation<Void, Never>] = []
	private var releaseWaiter: CheckedContinuation<Void, Never>?

	func hold() async {
		held = true
		for waiter in holdWaiters {
			waiter.resume()
		}
		holdWaiters.removeAll()
		await withCheckedContinuation { continuation in
			releaseWaiter = continuation
		}
	}

	func waitUntilHeld() async {
		guard !held else { return }
		await withCheckedContinuation { continuation in
			holdWaiters.append(continuation)
		}
	}

	func release() {
		releaseWaiter?.resume()
		releaseWaiter = nil
	}
}
