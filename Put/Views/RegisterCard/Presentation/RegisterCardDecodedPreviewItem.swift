import Foundation

/// Pre-decoded compact preview item used by mixed Register cards.
nonisolated enum RegisterCardDecodedPreviewItem: Sendable {
	case text(String)
	case richText(AttributedString, plainText: String)
	case link(String)
	case image(DecodedRegisterImage?)
	case file(
		name: String,
		isZip: Bool,
		isMissing: Bool,
		missingReferenceIndex: Int?
	)
}
