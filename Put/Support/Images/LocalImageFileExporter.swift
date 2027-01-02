import Foundation

/// Local managed image-export cache under a dedicated application-support directory.
///
/// `@unchecked Sendable` invariant: the root URL and `FileManager` are immutable,
/// all file work is serialized by `operationLock` so cleanup cannot race an active
/// export, and the in-use/pending cleanup state is synchronized with `lock`.
nonisolated final class LocalImageFileExporter: ImageFileExporting,
	ImageExportMaintaining,
	@unchecked Sendable
{
	let rootURL: URL
	let fileManager: FileManager
	let lock = NSLock()
	let operationLock = NSRecursiveLock()
	var inUsePaths: Set<String> = []
	var pendingCleanupDirectories: Set<URL> = []

	init(rootURL: URL, fileManager: FileManager = .default) {
		self.rootURL = rootURL
		self.fileManager = fileManager
	}

	func directoryURL(for registerID: UUID) -> URL {
		rootURL.appendingPathComponent(registerID.uuidString, isDirectory: true)
	}

	func fileURL(
		for registerID: UUID,
		itemIndex: Int,
		fileExtension: String
	) -> URL {
		directoryURL(for: registerID)
			.appendingPathComponent("\(itemIndex).\(fileExtension)")
	}

	@concurrent
	func exportImageFiles(for register: RegisterSnapshot) async throws -> [Int:
		URL]
	{
		try Task.checkCancellation()
		return try exportImageFilesSync(for: register)
	}

	private func exportImageFilesSync(for register: RegisterSnapshot) throws
		-> [Int: URL]
	{
		operationLock.lock()
		defer { operationLock.unlock() }
		try Task.checkCancellation()
		guard register.kind == .image else { return [:] }
		guard let snapshot = register.capturedSnapshot else {
			throw ImageFileExportError.missingSnapshot
		}
		var selections:
			[(index: Int, image: ImageFileExportSelection.PrimaryImage)] = []
		for (index, item) in snapshot.items.enumerated() {
			try Task.checkCancellation()
			guard let image = ImageFileExportSelection.primaryImage(in: item)
			else { continue }
			selections.append((index, image))
		}
		try Task.checkCancellation()
		guard !selections.isEmpty else {
			throw ImageFileExportError.noUsableImage
		}

		let directory = directoryURL(for: register.id)
		do {
			try fileManager.createDirectory(
				at: directory,
				withIntermediateDirectories: true
			)
		} catch {
			throw ImageFileExportError.writeFailed
		}

		var exported: [Int: URL] = [:]
		for selection in selections {
			try Task.checkCancellation()
			let url = fileURL(
				for: register.id,
				itemIndex: selection.index,
				fileExtension: selection.image.fileExtension
			)
			if let existing = try? Data(contentsOf: url),
				existing == selection.image.data
			{
				exported[selection.index] = url
				continue
			}
			try Task.checkCancellation()
			do {
				try selection.image.data.write(to: url, options: .atomic)
			} catch {
				throw ImageFileExportError.writeFailed
			}
			try Task.checkCancellation()
			exported[selection.index] = url
		}
		try Task.checkCancellation()
		return exported
	}
}
