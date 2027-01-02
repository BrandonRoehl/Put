import Foundation

nonisolated extension LocalFileReferenceService {
	/// Nonisolated, Sendable commit-planning seam. Marked `@concurrent` so
	/// bookmark resolution, security-scoped access checks, managed-copy
	/// existence checks, and snapshot construction never run on MainActor.
	@concurrent
	func resolvedCommitSnapshot(for register: RegisterSnapshot) async
		-> PasteboardSnapshot?
	{
		guard !Task.isCancelled else { return nil }
		return resolvedSnapshot(for: register)
	}

	/// Any unresolved, deleted, or missing managed-copy reference.
	func missingReferences(for register: RegisterSnapshot)
		-> [MissingFileReference]
	{
		guard let metadata = register.localMetadata else { return [] }
		return metadata.files.enumerated().compactMap { index, file in
			guard resolvedURL(for: file) == nil else { return nil }
			return MissingFileReference(
				index: index,
				displayName: file.displayName
			)
		}
	}

	/// Builds the restored snapshot with resolved URLs; nil when any reference is missing.
	func resolvedSnapshot(for register: RegisterSnapshot) -> PasteboardSnapshot?
	{
		guard let snapshot = register.capturedSnapshot else { return nil }
		guard let metadata = register.localMetadata, !metadata.files.isEmpty
		else {
			return snapshot
		}
		let resolvedURLs = metadata.files.map { resolvedURL(for: $0) }
		guard !resolvedURLs.contains(where: { $0 == nil }) else { return nil }
		var replacements: [RepresentationKey: [Int: URL]] = [:]
		for (index, file) in metadata.files.enumerated() {
			guard let url = resolvedURLs[index] else { return nil }
			let key = RepresentationKey(
				itemIndex: file.itemIndex,
				representationIndex: file.representationIndex
			)
			replacements[key, default: [:]][file.elementIndex] = url
		}
		var resolved = snapshot
		for (key, urls) in replacements {
			guard resolved.items.indices.contains(key.itemIndex),
				resolved.items[key.itemIndex].representations.indices.contains(
					key.representationIndex
				)
			else {
				continue
			}
			let representation =
				resolved.items[key.itemIndex].representations[
					key.representationIndex
				]
			resolved.items[key.itemIndex].representations[
				key.representationIndex
			] =
				PasteboardItemSnapshot.replacingFileURLs(
					in: representation,
					elementURLs: urls
				)
		}
		return resolved
	}

	/// Resolves one file reference without changing metadata.
	func resolvedURL(for file: FileReferenceMetadata) -> URL? {
		switch file.kind {
		case .securityScopedBookmark(let bookmark):
			guard let resolution = try? bookmarks.resolve(bookmark) else {
				return nil
			}
			let started = bookmarks.startAccessing(resolution.url)
			defer {
				if started { bookmarks.stopAccessing(resolution.url) }
			}
			guard fileManager.fileExists(atPath: resolution.url.path) else {
				return nil
			}
			return resolution.url
		case .managedCopy(let relativePath):
			let url = managed.url(forRelativePath: relativePath)
			guard fileManager.fileExists(atPath: url.path) else { return nil }
			return url
		}
	}
}

extension LocalFileReferenceService {
	fileprivate struct RepresentationKey: Hashable {
		var itemIndex: Int
		var representationIndex: Int
	}
}
