import Foundation

nonisolated extension LocalFileReferenceService {
	func prepareReferences(
		_ occurrences: [PasteboardFileOccurrence]
	) throws -> StagedFileCapture {
		var files: [FileReferenceMetadata] = []
		for occurrence in occurrences {
			try Task.checkCancellation()
			let bookmark: Data
			do {
				bookmark = try bookmarks.createBookmark(for: occurrence.url)
			} catch is CancellationError {
				throw CancellationError()
			} catch {
				throw FileReferenceError.storageFailed
			}
			files.append(
				FileReferenceMetadata(
					itemIndex: occurrence.itemIndex,
					representationIndex: occurrence.representationIndex,
					elementIndex: occurrence.elementIndex,
					displayName: displayName(for: occurrence.url),
					originalPath: occurrence.url.path,
					kind: .securityScopedBookmark(bookmark)
				)
			)
		}
		return StagedFileCapture(
			metadata: LocalRegisterMetadata(
				storageMode: .reference,
				files: files
			)
		)
	}

	func prepareManagedCopies(
		_ occurrences: [PasteboardFileOccurrence],
		groupID: UUID
	) throws -> StagedFileCapture {
		let staging: URL
		do {
			staging = try managed.makeStagingDirectory(groupID: groupID)
		} catch is CancellationError {
			managed.delete(managed.stagingURL(for: groupID))
			throw CancellationError()
		} catch {
			managed.delete(managed.stagingURL(for: groupID))
			throw FileReferenceError.storageFailed
		}
		var files: [FileReferenceMetadata] = []
		do {
			for (index, occurrence) in occurrences.enumerated() {
				try Task.checkCancellation()
				let name = displayName(for: occurrence.url)
				let relativeInGroup = "\(index)/\(name)"
				let destination = staging.appendingPathComponent(
					relativeInGroup
				)
				try managed.copyItem(at: occurrence.url, to: destination)
				try Task.checkCancellation()
				let bytes = try managed.byteCount(at: destination)
				try Task.checkCancellation()
				files.append(
					FileReferenceMetadata(
						itemIndex: occurrence.itemIndex,
						representationIndex: occurrence.representationIndex,
						elementIndex: occurrence.elementIndex,
						displayName: name,
						originalPath: occurrence.url.path,
						kind: .managedCopy(
							relativePath:
								"\(groupID.uuidString)/\(relativeInGroup)"
						),
						managedByteCount: bytes
					)
				)
			}
		} catch is CancellationError {
			managed.delete(staging)
			throw CancellationError()
		} catch {
			managed.delete(staging)
			throw FileReferenceError.storageFailed
		}
		return StagedFileCapture(
			metadata: LocalRegisterMetadata(
				storageMode: .storeCopies,
				files: files
			),
			managedGroup: StagedManagedFileGroup(
				groupID: groupID,
				stagingURL: staging,
				finalURL: managed.groupURL(for: groupID)
			)
		)
	}
}
