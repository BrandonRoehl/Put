import Foundation
import Testing

@testable import Put

/// Executor and lifecycle witness around the nonisolated relink preparation seam.
///
/// `@unchecked Sendable`: events, inputs, gate continuations, and flags are guarded by `lock`.
/// The base service is installed once before any transaction and only read under the lock.
nonisolated final class RelinkPreparationWitness: FileRelinkPreparing,
	@unchecked Sendable
{
	enum Phase: String, Equatable, Sendable {
		case prepare
		case prepareRelink
		case finalize
		case discardStaged
		case discardFinalized
	}

	enum Boundary: String, Equatable, Sendable {
		case entry
		case exit
	}

	struct Event: Equatable, Sendable {
		var phase: Phase
		var boundary: Boundary
		var isMainActor: Bool
	}

	private let lock = NSLock()
	private var events: [Event] = []
	private var recordedInputs: [FileRelinkPreparationInput] = []
	private var baseStorage: (any FileRelinkPreparing)?
	private var gated = false
	private var requestCount = 0
	private var pending: [Int: CheckedContinuation<Void, Never>] = [:]
	private var waiters: [Int: [CheckedContinuation<Void, Never>]] = [:]
	private var released: Set<Int> = []
	private var cancelAfterPrepareFlag = false
	private var cancelAfterFinalizeFlag = false

	func install(_ base: any FileRelinkPreparing) {
		lock.withLock { baseStorage = base }
	}

	func setGate(_ enabled: Bool) {
		lock.withLock { gated = enabled }
	}

	func setCancelAfterPrepare(_ enabled: Bool) {
		lock.withLock { cancelAfterPrepareFlag = enabled }
	}

	func setCancelAfterFinalize(_ enabled: Bool) {
		lock.withLock { cancelAfterFinalizeFlag = enabled }
	}

	var recorded: [Event] {
		lock.withLock { events }
	}

	var inputs: [FileRelinkPreparationInput] {
		lock.withLock { recordedInputs }
	}

	func waitForRequest(_ index: Int = 0) async {
		await withCheckedContinuation { continuation in
			let isReady: Bool = lock.withLock {
				if pending[index] != nil || released.contains(index) {
					return true
				}
				waiters[index, default: []].append(continuation)
				return false
			}
			if isReady {
				continuation.resume()
			}
		}
	}

	func release(_ index: Int = 0) {
		let continuation: CheckedContinuation<Void, Never>? = lock.withLock {
			released.insert(index)
			return pending.removeValue(forKey: index)
		}
		continuation?.resume()
	}

	@concurrent
	func prepare(_ input: FileCapturePreparationInput) async throws
		-> StagedFileCapture
	{
		record(.prepare, .entry, isMainActor: #isolation is MainActor)
		do {
			let result = try await base().prepare(input)
			record(.prepare, .exit, isMainActor: #isolation is MainActor)
			return result
		} catch {
			record(.prepare, .exit, isMainActor: #isolation is MainActor)
			throw error
		}
	}

	@concurrent
	func prepareRelink(
		_ input: FileRelinkPreparationInput
	) async throws -> StagedFileCapture {
		record(.prepareRelink, .entry, isMainActor: #isolation is MainActor)
		let index: Int = lock.withLock {
			let index = requestCount
			requestCount += 1
			recordedInputs.append(input)
			return index
		}
		let shouldGate: Bool = lock.withLock {
			gated && !released.contains(index)
		}
		if shouldGate {
			await withCheckedContinuation { continuation in
				let resumeImmediately: Bool = lock.withLock {
					if released.contains(index) { return true }
					pending[index] = continuation
					let observers = waiters.removeValue(forKey: index) ?? []
					for observer in observers {
						observer.resume()
					}
					return false
				}
				if resumeImmediately {
					continuation.resume()
				}
			}
		}
		do {
			let result = try await base().prepareRelink(input)
			if lock.withLock({ cancelAfterPrepareFlag }) {
				withUnsafeCurrentTask { $0?.cancel() }
			}
			record(.prepareRelink, .exit, isMainActor: #isolation is MainActor)
			return result
		} catch {
			record(.prepareRelink, .exit, isMainActor: #isolation is MainActor)
			throw error
		}
	}

	@concurrent
	func finalize(
		_ staged: StagedFileCapture
	) async throws -> FinalizedFileCapture {
		record(.finalize, .entry, isMainActor: #isolation is MainActor)
		do {
			let result = try await base().finalize(staged)
			if lock.withLock({ cancelAfterFinalizeFlag }) {
				withUnsafeCurrentTask { $0?.cancel() }
			}
			record(.finalize, .exit, isMainActor: #isolation is MainActor)
			return result
		} catch {
			record(.finalize, .exit, isMainActor: #isolation is MainActor)
			throw error
		}
	}

	@concurrent
	func discardStaged(_ staged: StagedFileCapture) async {
		record(.discardStaged, .entry, isMainActor: #isolation is MainActor)
		await base().discardStaged(staged)
		record(.discardStaged, .exit, isMainActor: #isolation is MainActor)
	}

	@concurrent
	func discardFinalized(_ finalized: FinalizedFileCapture) async {
		record(.discardFinalized, .entry, isMainActor: #isolation is MainActor)
		await base().discardFinalized(finalized)
		record(.discardFinalized, .exit, isMainActor: #isolation is MainActor)
	}

	private func base() -> any FileRelinkPreparing {
		lock.withLock {
			guard let baseStorage else {
				fatalError("RelinkPreparationWitness base was not installed")
			}
			return baseStorage
		}
	}

	private func record(_ phase: Phase, _ boundary: Boundary, isMainActor: Bool)
	{
		lock.withLock {
			events.append(
				Event(
					phase: phase,
					boundary: boundary,
					isMainActor: isMainActor
				)
			)
		}
	}
}
