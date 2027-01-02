import Foundation

/// One full-size preview item with rich text already decoded off the main actor.
nonisolated enum RegisterPreviewContentItem: Sendable {
	case text(String)
	case richText(AttributedString, plainText: String)
	case link(String)
	case image(Data?)
	case file(
		name: String,
		isZip: Bool,
		isMissing: Bool,
		missingReferenceIndex: Int?
	)
}
