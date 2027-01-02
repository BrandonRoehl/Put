import Foundation

/// Immutable inputs for off-MainActor commit-plan preparation.
///
/// Tracked file references resolve through the narrow nonisolated, Sendable
/// `CommitFileResolving` interface rather than the MainActor file service.
nonisolated struct CommitPlanRequest: Sendable {
	var register: RegisterSnapshot
	var plainTextOnly: Bool
	var backgroundCapturePaused: Bool
	var fileResolver: (any CommitFileResolving)?
	var pasteImagesAsFiles: Bool
	var imageExporter: (any ImageFileExporting)?

	init(
		register: RegisterSnapshot,
		plainTextOnly: Bool = false,
		backgroundCapturePaused: Bool = false,
		fileResolver: (any CommitFileResolving)? = nil,
		pasteImagesAsFiles: Bool = false,
		imageExporter: (any ImageFileExporting)? = nil
	) {
		self.register = register
		self.plainTextOnly = plainTextOnly
		self.backgroundCapturePaused = backgroundCapturePaused
		self.fileResolver = fileResolver
		self.pasteImagesAsFiles = pasteImagesAsFiles
		self.imageExporter = imageExporter
	}
}

/// Nonisolated asynchronous seam for pure commit-plan preparation.
nonisolated protocol CommitPlanning: Sendable {
	@concurrent
	func prepare(_ request: CommitPlanRequest) async -> CommitPlan?
}
