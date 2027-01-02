import AppKit
import Foundation
import Testing

@testable import Put

nonisolated func testIsMainThread() -> Bool {
	Thread.isMainThread
}

nonisolated func requireSendable<T: Sendable>(_ value: T) -> T {
	value
}

/// Test planning witness that holds every preparation independently and records
/// which executor entered the nonisolated asynchronous planning interface.
nonisolated final class GatedCommitPlanner: CommitPlanning, @unchecked Sendable
{
	private let lock = NSLock()
	private var pending: [Int: CheckedContinuation<CommitPlan?, Never>] = [:]
	private var waiters: [Int: [CheckedContinuation<Void, Never>]] = [:]
	private var requests: [CommitPlanRequest] = []
	private var entryWasMainThread: [Bool] = []

	@concurrent
	func prepare(_ request: CommitPlanRequest) async -> CommitPlan? {
		let index: Int = lock.withLock {
			let index = requests.count
			requests.append(request)
			entryWasMainThread.append(testIsMainThread())
			return index
		}
		return await withCheckedContinuation { continuation in
			lock.withLock {
				pending[index] = continuation
				let observers = waiters.removeValue(forKey: index) ?? []
				for observer in observers {
					observer.resume()
				}
			}
		}
	}

	func waitForRequest(_ index: Int = 0) async {
		await withCheckedContinuation { continuation in
			let isPending: Bool = lock.withLock {
				if pending[index] != nil { return true }
				waiters[index, default: []].append(continuation)
				return false
			}
			if isPending {
				continuation.resume()
			}
		}
	}

	func finish(_ index: Int = 0, with plan: CommitPlan?) {
		let continuation: CheckedContinuation<CommitPlan?, Never>? =
			lock.withLock {
				pending.removeValue(forKey: index)
			}
		guard let continuation else {
			Issue.record("No planning preparation is pending at index \(index)")
			return
		}
		continuation.resume(returning: plan)
	}

	func request(at index: Int = 0) -> CommitPlanRequest? {
		lock.withLock {
			requests.indices.contains(index) ? requests[index] : nil
		}
	}

	func enteredOnMainThread(at index: Int = 0) -> Bool? {
		lock.withLock {
			entryWasMainThread.indices.contains(index)
				? entryWasMainThread[index] : nil
		}
	}
}
