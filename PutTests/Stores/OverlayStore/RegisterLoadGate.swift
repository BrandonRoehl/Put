import Foundation

@testable import Put

actor RegisterLoadGate {
	private var started = false
	private var startWaiters: [CheckedContinuation<Void, Never>] = []
	private var releaseWaiter: CheckedContinuation<Void, Never>?

	func hold() async {
		started = true
		for waiter in startWaiters {
			waiter.resume()
		}
		startWaiters.removeAll()
		await withCheckedContinuation { continuation in
			releaseWaiter = continuation
		}
	}

	func waitUntilHeld() async {
		guard !started else { return }
		await withCheckedContinuation { continuation in
			startWaiters.append(continuation)
		}
	}

	func release() {
		releaseWaiter?.resume()
		releaseWaiter = nil
	}
}
