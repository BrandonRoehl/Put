import Foundation

@testable import Put

/// `@unchecked Sendable`: events, inputs, gates, and flags are guarded by `lock`.
/// The base preparer is installed once before transactions and only read under the lock.
nonisolated final class RegisterPersistencePreparationWitness:
	RegisterPersistencePreparing, @unchecked Sendable
{
	enum Boundary: String, Equatable, Sendable {
		case entry
		case exit
	}

	struct Event: Equatable, Sendable {
		var boundary: Boundary
		var isMainActor: Bool
	}

	private let lock = NSLock()
	private var baseStorage: (any RegisterPersistencePreparing)?
	private var events: [Event] = []
	private var recordedInputs: [RegisterPersistencePreparationInput] = []
	private var gated = false
	private var requestCount = 0
	private var pending: [Int: CheckedContinuation<Void, Never>] = [:]
	private var waiters: [Int: [CheckedContinuation<Void, Never>]] = [:]
	private var released: Set<Int> = []
	private var cancelAfterPrepareFlag = false

	func install(_ base: any RegisterPersistencePreparing) {
		lock.withLock { baseStorage = base }
	}

	func setGate(_ enabled: Bool) {
		lock.withLock { gated = enabled }
	}

	func setCancelAfterPrepare(_ enabled: Bool) {
		lock.withLock { cancelAfterPrepareFlag = enabled }
	}

	var recorded: [Event] {
		lock.withLock { events }
	}

	var inputs: [RegisterPersistencePreparationInput] {
		lock.withLock { recordedInputs }
	}

	var entryCount: Int {
		recorded.filter { $0.boundary == .entry }.count
	}

	var enteredOnMainActor: [Bool] {
		recorded.filter { $0.boundary == .entry }.map(\.isMainActor)
	}

	var exitedOnMainActor: [Bool] {
		recorded.filter { $0.boundary == .exit }.map(\.isMainActor)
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
	func prepare(
		_ input: RegisterPersistencePreparationInput
	) async throws -> PreparedRegisterWrite {
		let entryIsMainActor = #isolation is MainActor
		let index: Int = lock.withLock {
			let index = requestCount
			requestCount += 1
			recordedInputs.append(input)
			events.append(
				Event(boundary: .entry, isMainActor: entryIsMainActor)
			)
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
			let result = try await base().prepare(input)
			if lock.withLock({ cancelAfterPrepareFlag }) {
				withUnsafeCurrentTask { $0?.cancel() }
			}
			let exitIsMainActor = #isolation is MainActor
			lock.withLock {
				events.append(
					Event(boundary: .exit, isMainActor: exitIsMainActor)
				)
			}
			return result
		} catch {
			let exitIsMainActor = #isolation is MainActor
			lock.withLock {
				events.append(
					Event(boundary: .exit, isMainActor: exitIsMainActor)
				)
			}
			throw error
		}
	}

	private func base() -> any RegisterPersistencePreparing {
		lock.withLock {
			guard let baseStorage else {
				fatalError(
					"Persistence preparation witness base was not installed"
				)
			}
			return baseStorage
		}
	}
}
