import Foundation

@testable import Put

nonisolated final class RegisterFetchRecorder: @unchecked Sendable {
	private let lock = NSLock()
	private var recorded: [RegisterFetchObservation] = []

	func record(_ observation: RegisterFetchObservation) {
		lock.lock()
		recorded.append(observation)
		lock.unlock()
	}

	var observations: [RegisterFetchObservation] {
		lock.lock()
		defer { lock.unlock() }
		return recorded
	}

	func observations(for purpose: RegisterFetchPurpose)
		-> [RegisterFetchObservation]
	{
		observations.filter { $0.purpose == purpose }
	}
}
