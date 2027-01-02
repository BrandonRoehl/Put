import Foundation
import Testing

@testable import Put

/// `@unchecked Sendable`: recorded operations and counters are lock-guarded;
/// failure switches are configured before the single awaited relink transaction.
nonisolated final class RelinkRecordingManagedFileStore:
	ManagedFileStoring,
	@unchecked Sendable
{
	struct Observation: Equatable, Sendable {
		var operation: RelinkManagedOperation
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
		if failMakeStaging { throw RelinkTestError.failed }
		return try base.makeStagingDirectory(groupID: groupID)
	}

	func copyItem(at source: URL, to destination: URL) throws {
		let index = lock.withLock {
			let index = copyAttempts
			copyAttempts += 1
			return index
		}
		record(.copy(source: source, destination: destination))
		if failCopyIndex == index { throw RelinkTestError.failed }
		try base.copyItem(at: source, to: destination)
	}

	func byteCount(at url: URL) throws -> Int {
		let index = lock.withLock {
			let index = byteCountAttempts
			byteCountAttempts += 1
			return index
		}
		record(.byteCount(url))
		if failByteCountIndex == index { throw RelinkTestError.failed }
		return try base.byteCount(at: url)
	}

	func commit(staging: URL, groupID: UUID) throws {
		record(.commit)
		if failCommit { throw RelinkTestError.failed }
		try base.commit(staging: staging, groupID: groupID)
	}

	func delete(_ url: URL) {
		record(.delete(url))
		base.delete(url)
	}

	var recorded: [Observation] {
		lock.withLock { observations }
	}

	var operations: [RelinkManagedOperation] {
		recorded.map(\.operation)
	}

	private func record(_ operation: RelinkManagedOperation) {
		lock.withLock {
			observations.append(
				Observation(
					operation: operation,
					isMainThread: testIsMainThread()
				)
			)
		}
	}
}
