import Foundation

/// Full accessible label and help text for one Search filter row. Identical
/// display names get an ordinal disambiguator so long or duplicate rows stay
/// distinguishable by keyboard and VoiceOver.
nonisolated struct SearchFilterOptionLabel: Equatable, Sendable {
	let name: String
	let duplicatePosition: Int?
	let duplicateCount: Int?

	init(
		name: String,
		duplicatePosition: Int? = nil,
		duplicateCount: Int? = nil
	) {
		self.name = name
		self.duplicatePosition = duplicatePosition
		self.duplicateCount = duplicateCount
	}

	var accessibilityLabel: String {
		guard let duplicatePosition, let duplicateCount else { return name }
		return "\(name), \(duplicatePosition) of \(duplicateCount)"
	}

	var helpText: String {
		guard let duplicatePosition, let duplicateCount else { return name }
		return "\(name) (\(duplicatePosition) of \(duplicateCount))"
	}
}
