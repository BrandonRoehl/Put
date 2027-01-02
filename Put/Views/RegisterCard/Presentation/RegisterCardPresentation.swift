import Foundation

/// Everything a Register card renders, derived off the main actor.
nonisolated struct RegisterCardPresentation: Sendable {
	let revision = UUID()
	var metadata: RegisterCardMetadata
	var missingReferences: [MissingFileReference]
	var sourceAppTint: SourceAppTint
	var sourceAppIcon: SendableSourceAppIcon
	var sourceAppName: String
	var captureTimeText: String
	var plainPreviewText: String
	var richText: AttributedString?
	var image: DecodedRegisterImage?
	var mixedItems: [RegisterCardDecodedPreviewItem]
	var previewItems: [RegisterPreviewContentItem]
}
