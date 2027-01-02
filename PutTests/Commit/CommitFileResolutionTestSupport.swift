import Foundation
import Testing

@testable import Put

/// Sendable test adapter for the nonisolated commit file-resolution seam.
///
/// `@unchecked Sendable` invariant: all mutable state (requests, executor
/// records, gated continuations, and the configured result) is guarded by
/// `lock`. The resolver never touches MainActor UI or stores.
nonisolated final class FakeCommitFileResolver: CommitFileResolving,
	@unchecked Sendable
{
	private let lock = NSLock()
	private var result: PasteboardSnapshot?
	private var gatesRequests: Bool
	private var pending:
		[Int: CheckedContinuation<PasteboardSnapshot?, Never>] = [:]
	private var waiters: [Int: [CheckedContinuation<Void, Never>]] = [:]
	private var recordedRequests: [RegisterSnapshot] = []
	private var entryWasMainThread: [Bool] = []

	init(result: PasteboardSnapshot? = nil, gate: Bool = false) {
		self.result = result
		self.gatesRequests = gate
	}

	func setResult(_ snapshot: PasteboardSnapshot?) {
		lock.withLock { result = snapshot }
	}

	func setGate(_ enabled: Bool) {
		lock.withLock { gatesRequests = enabled }
	}

	@concurrent
	func resolvedCommitSnapshot(for register: RegisterSnapshot) async
		-> PasteboardSnapshot?
	{
		let (index, shouldGate, immediate): (Int, Bool, PasteboardSnapshot?) =
			lock.withLock {
				let index = recordedRequests.count
				recordedRequests.append(register)
				entryWasMainThread.append(testIsMainThread())
				return (index, gatesRequests, result)
			}
		guard shouldGate else { return immediate }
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

	func finish(_ index: Int = 0, with snapshot: PasteboardSnapshot?) {
		let continuation: CheckedContinuation<PasteboardSnapshot?, Never>? =
			lock.withLock {
				pending.removeValue(forKey: index)
			}
		guard let continuation else {
			Issue.record("No file resolution is pending at index \(index)")
			return
		}
		continuation.resume(returning: snapshot)
	}

	var requests: [RegisterSnapshot] {
		lock.withLock { recordedRequests }
	}

	var enteredOnMainThread: [Bool] {
		lock.withLock { entryWasMainThread }
	}
}
