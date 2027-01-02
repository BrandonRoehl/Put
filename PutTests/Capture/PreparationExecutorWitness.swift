import Foundation

@testable import Put

nonisolated final class PreparationExecutorWitness: @unchecked Sendable {
	private let lock = NSLock()
	private var entries:
		[(input: RegisterCapturePreparationInput, isMainActor: Bool)] = []
	private var exits: [Bool] = []

	func recordEntry(
		_ input: RegisterCapturePreparationInput,
		isMainActor: Bool
	) {
		lock.lock()
		entries.append((input, isMainActor))
		lock.unlock()
	}

	func recordExit(isMainActor: Bool) {
		lock.lock()
		exits.append(isMainActor)
		lock.unlock()
	}

	var entryCount: Int {
		lock.lock()
		defer { lock.unlock() }
		return entries.count
	}

	var inputs: [RegisterCapturePreparationInput] {
		lock.lock()
		defer { lock.unlock() }
		return entries.map(\.input)
	}

	var enteredOnMainActor: [Bool] {
		lock.lock()
		defer { lock.unlock() }
		return entries.map(\.isMainActor)
	}

	var exitedOnMainActor: [Bool] {
		lock.lock()
		defer { lock.unlock() }
		return exits
	}
}
