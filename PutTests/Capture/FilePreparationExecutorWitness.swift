import Foundation

@testable import Put

/// `@unchecked Sendable`: recorded executor events are lock-guarded for the witness wrapper.
nonisolated final class FilePreparationExecutorWitness:
	@unchecked Sendable
{
	enum Phase: String, Equatable, Sendable {
		case prepare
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
	private var preparationInputs: [FileCapturePreparationInput] = []

	func record(
		_ phase: Phase,
		_ boundary: Boundary,
		isMainActor: Bool,
		input: FileCapturePreparationInput? = nil
	) {
		lock.lock()
		events.append(
			Event(phase: phase, boundary: boundary, isMainActor: isMainActor)
		)
		if let input {
			preparationInputs.append(input)
		}
		lock.unlock()
	}

	var recorded: [Event] {
		lock.lock()
		defer { lock.unlock() }
		return events
	}

	var inputs: [FileCapturePreparationInput] {
		lock.lock()
		defer { lock.unlock() }
		return preparationInputs
	}
}
