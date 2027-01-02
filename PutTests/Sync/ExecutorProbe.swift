import Foundation

@testable import Put

nonisolated final class ExecutorProbe: @unchecked Sendable {
	private let lock = NSLock()
	private var values: [Bool] = []

	func record(isMainThread: Bool) {
		lock.lock()
		defer { lock.unlock() }
		values.append(isMainThread)
	}

	var recorded: [Bool] {
		lock.lock()
		defer { lock.unlock() }
		return values
	}
}
