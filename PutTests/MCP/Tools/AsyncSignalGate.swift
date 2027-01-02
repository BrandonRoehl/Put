import Foundation
import Testing

@testable import Put

@MainActor
final class AsyncSignalGate {
	private var continuation: CheckedContinuation<Void, Never>?
	private var isOpen = false

	func wait() async {
		if isOpen { return }
		await withCheckedContinuation { continuation in
			self.continuation = continuation
		}
	}

	func open() {
		isOpen = true
		continuation?.resume()
		continuation = nil
	}
}
