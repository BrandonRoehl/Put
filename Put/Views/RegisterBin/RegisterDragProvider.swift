import Foundation

/// Off-MainActor seam that resolves external drag files through the shared image exporter.
nonisolated struct RegisterDragProvider: Sendable {
	let imageExporter: (any ImageFileExporting)?
	let fileResolver: (any CommitFileResolving)?

	init(
		imageExporter: (any ImageFileExporting)? = nil,
		fileResolver: (any CommitFileResolving)? = nil
	) {
		self.imageExporter = imageExporter
		self.fileResolver = fileResolver
	}

	/// Deterministic exported file URLs for an image Register, sorted by item index.
	/// Non-image Registers never invoke the exporter.
	@concurrent
	func exportedImageFileURLs(for register: RegisterSnapshot) async throws
		-> [URL]
	{
		guard register.kind == .image else { return [] }
		guard let imageExporter else { return [] }
		try Task.checkCancellation()
		let exported = try await imageExporter.exportImageFiles(for: register)
		try Task.checkCancellation()
		return
			exported
			.sorted { $0.key < $1.key }
			.map(\.value)
			.filter(\.isFileURL)
	}
}
