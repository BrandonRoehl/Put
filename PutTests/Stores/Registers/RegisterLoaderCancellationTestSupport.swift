import Foundation
import SwiftData
import Testing

@testable import Put

final class CancellingFileReferenceChecker: MissingReferenceChecking,
	@unchecked Sendable
{
	// NSLock guards call count and cancellation target across test tasks.
	private let lock = NSLock()
	private var count = 0
	private let cancelOnCall: Int?

	init(cancelOnCall: Int? = nil) {
		self.cancelOnCall = cancelOnCall
	}

	var callCount: Int {
		lock.lock()
		defer { lock.unlock() }
		return count
	}

	func missingReferences(for register: RegisterSnapshot)
		-> [MissingFileReference]
	{
		lock.lock()
		count += 1
		let shouldCancel = cancelOnCall == count
		lock.unlock()
		if shouldCancel {
			withUnsafeCurrentTask { $0?.cancel() }
		}
		return []
	}
}

nonisolated final class PresentationBuilderRecorder: @unchecked Sendable {
	// NSLock guards call count; RegisterCardPresentationBuilder is immutable-use.
	private let lock = NSLock()
	private var count = 0
	private let cancelOnCall: Int?

	init(cancelOnCall: Int? = nil) {
		self.cancelOnCall = cancelOnCall
	}

	var callCount: Int {
		lock.lock()
		defer { lock.unlock() }
		return count
	}

	@Sendable func build(
		register: RegisterSnapshot,
		missingReferences: [MissingFileReference]
	) -> LoadedRegister {
		lock.lock()
		count += 1
		let shouldCancel = cancelOnCall == count
		lock.unlock()
		if shouldCancel {
			withUnsafeCurrentTask { $0?.cancel() }
		}
		return RegisterCardPresentationBuilder.make(
			register: register,
			missingReferences: missingReferences
		)
	}
}
