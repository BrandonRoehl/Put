import Foundation

nonisolated extension LocalImageFileExporter {
	func recordPasteboardSnapshot(_ snapshot: PasteboardSnapshot) {
		let paths = Set(
			snapshot.fileOccurrences.map { $0.url.standardizedFileURL.path }
		)
		let directories: [URL] = lock.withLock {
			inUsePaths = paths
			return Array(pendingCleanupDirectories)
		}
		for directory in directories {
			cleanupDirectory(directory)
		}
	}

	func removeExports(for registerIDs: [UUID]) {
		for registerID in registerIDs {
			cleanupDirectory(directoryURL(for: registerID))
		}
	}

	func sweepOrphanExports(keeping registerIDs: Set<UUID>) {
		guard fileManager.fileExists(atPath: rootURL.path) else { return }
		let entries =
			(try? fileManager.contentsOfDirectory(
				at: rootURL,
				includingPropertiesForKeys: nil
			)) ?? []
		for entry in entries {
			guard let registerID = UUID(uuidString: entry.lastPathComponent),
				!registerIDs.contains(registerID)
			else {
				continue
			}
			cleanupDirectory(entry)
		}
	}

	private func cleanupDirectory(_ directory: URL) {
		operationLock.lock()
		defer { operationLock.unlock() }
		guard fileManager.fileExists(atPath: directory.path) else {
			_ = lock.withLock { pendingCleanupDirectories.remove(directory) }
			return
		}
		let protected = lock.withLock { inUsePaths }
		let contents =
			(try? fileManager.contentsOfDirectory(
				at: directory,
				includingPropertiesForKeys: nil
			)) ?? []
		var hasProtectedFile = false
		for url in contents {
			if protected.contains(url.standardizedFileURL.path) {
				hasProtectedFile = true
				continue
			}
			try? fileManager.removeItem(at: url)
		}
		if hasProtectedFile {
			_ = lock.withLock { pendingCleanupDirectories.insert(directory) }
		} else {
			try? fileManager.removeItem(at: directory)
			_ = lock.withLock { pendingCleanupDirectories.remove(directory) }
		}
	}
}
