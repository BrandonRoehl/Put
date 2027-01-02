import Foundation

/// Builds card presentation data from a Register snapshot without touching UI state.
nonisolated enum RegisterCardPresentationBuilder {
	static let imageThumbnailMaxPixelSize = 512

	static func make(
		register: RegisterSnapshot,
		missingReferences: [MissingFileReference],
		now: Date = Date()
	) -> LoadedRegister {
		buildPresentation(
			register: register,
			missingReferences: missingReferences,
			now: now,
			checkCancellation: {}
		)
	}

	static func makeCancellable(
		register: RegisterSnapshot,
		missingReferences: [MissingFileReference],
		now: Date = Date()
	) throws -> LoadedRegister {
		try buildPresentation(
			register: register,
			missingReferences: missingReferences,
			now: now,
			checkCancellation: { try Task.checkCancellation() }
		)
	}

	private static func buildPresentation(
		register: RegisterSnapshot,
		missingReferences: [MissingFileReference],
		now: Date,
		checkCancellation: () throws -> Void
	) rethrows -> LoadedRegister {
		try checkCancellation()
		let metadata = RegisterCardMetadata.make(
			for: register,
			missingReferences: missingReferences
		)
		try checkCancellation()
		let richText = decodedRichText(register: register, metadata: metadata)
		try checkCancellation()
		let image = decodedImage(metadata: metadata)
		try checkCancellation()
		let mixedItems = decodedMixedItems(metadata: metadata)
		try checkCancellation()
		let previewItems = decodedPreviewItems(
			metadata: metadata,
			singleRichText: richText
		)
		try checkCancellation()
		let sourceAppAppearance = SourceAppAppearanceResolver.resolve(
			forBundleID: register.sourceAppBundleID
		)
		let sourceAppName = register.sourceAppName ?? "Unknown app"
		try checkCancellation()
		return LoadedRegister(
			snapshot: register,
			presentation: RegisterCardPresentation(
				metadata: metadata,
				missingReferences: missingReferences,
				sourceAppTint: sourceAppAppearance.tint,
				sourceAppIcon: sourceAppAppearance.icon,
				sourceAppName: sourceAppName,
				captureTimeText: RelativeCaptureTime.text(
					for: register.captureTime,
					relativeTo: now
				),
				plainPreviewText: plainPreviewText(
					register: register,
					metadata: metadata
				),
				richText: richText,
				image: image,
				mixedItems: mixedItems,
				previewItems: previewItems
			)
		)
	}
}
