import Foundation

@testable import Put

/// `@unchecked Sendable`: observations and counters are lock-guarded; failure switches are
/// configured before capture and only read by the single awaited capture transaction.
nonisolated final class RecordingManagedFileStore: ManagedFileStoring,
	@unchecked Sendable
{
	struct Observation: Equatable, Sendable {
		var operation: RecordedManagedOperation
		var isMainThread: Bool
	}

	private let base: ManagedFileStore
	private let lock = NSLock()
	private var observations: [Observation] = []
	private var copyAttempts = 0
	private var byteCountAttempts = 0

	var failMakeStaging = false
	var failCopyIndex: Int?
	var failByteCountIndex: Int?
	var failCommit = false

	init(rootURL: URL) {
		base = ManagedFileStore(rootURL: rootURL)
	}

	var rootURL: URL { base.rootURL }

	func groupURL(for groupID: UUID) -> URL {
		base.groupURL(for: groupID)
	}

	func url(forRelativePath relativePath: String) -> URL {
		base.url(forRelativePath: relativePath)
	}

	func stagingURL(for groupID: UUID) -> URL {
		base.stagingURL(for: groupID)
	}

	func exists(relativePath: String) -> Bool {
		base.exists(relativePath: relativePath)
	}

	func makeStagingDirectory(groupID: UUID) throws -> URL {
		record(.makeStaging)
		if failMakeStaging { throw FilePreparationInjectedError.failed }
		return try base.makeStagingDirectory(groupID: groupID)
	}

	func copyItem(at source: URL, to destination: URL) throws {
		let index = nextCopyAttempt()
		record(.copy(source: source, destination: destination))
		if failCopyIndex == index { throw FilePreparationInjectedError.failed }
		try base.copyItem(at: source, to: destination)
	}

	func byteCount(at url: URL) throws -> Int {
		let index = nextByteCountAttempt()
		record(.byteCount(url))
		if failByteCountIndex == index {
			throw FilePreparationInjectedError.failed
		}
		return try base.byteCount(at: url)
	}

	func commit(staging: URL, groupID: UUID) throws {
		record(.commit)
		if failCommit { throw FilePreparationInjectedError.failed }
		try base.commit(staging: staging, groupID: groupID)
	}

	func delete(_ url: URL) {
		record(.delete(url))
		base.delete(url)
	}

	var recorded: [Observation] {
		lock.lock()
		defer { lock.unlock() }
		return observations
	}

	private func record(_ operation: RecordedManagedOperation) {
		lock.lock()
		observations.append(
			Observation(operation: operation, isMainThread: Thread.isMainThread)
		)
		lock.unlock()
	}

	private func nextCopyAttempt() -> Int {
		lock.lock()
		defer { lock.unlock() }
		let index = copyAttempts
		copyAttempts += 1
		return index
	}

	private func nextByteCountAttempt() -> Int {
		lock.lock()
		defer { lock.unlock() }
		let index = byteCountAttempts
		byteCountAttempts += 1
		return index
	}
}
