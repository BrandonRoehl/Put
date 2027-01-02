import Foundation

@testable import Put

enum CaptureTestSupport {
	nonisolated static let baseTime = Date(timeIntervalSince1970: 1_700_000_000)
	nonisolated static let safari = SourceApp(
		bundleID: "com.apple.Safari",
		name: "Safari"
	)
	nonisolated static let notes = SourceApp(
		bundleID: "com.apple.Notes",
		name: "Notes"
	)

	static func snapshot(
		text: String,
		type: String = PasteboardTypeName.utf8PlainText,
		extraRepresentations: [PasteboardRepresentationSnapshot] = []
	) -> PasteboardSnapshot {
		PasteboardSnapshot(
			items: [
				PasteboardItemSnapshot(
					representations: [
						PasteboardRepresentationSnapshot(
							type: type,
							data: Data(text.utf8)
						)
					] + extraRepresentations
				)
			]
		)
	}

	static func markerSnapshot(
		text: String,
		marker: String
	) -> PasteboardSnapshot {
		snapshot(
			text: text,
			extraRepresentations: [
				PasteboardRepresentationSnapshot(
					type: marker,
					data: Data("1".utf8)
				)
			]
		)
	}
}
