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

nonisolated enum SearchFilterOptionLabels {
	/// Labels a whole option list once so each row only reads its own value.
	static func labels(for names: [String]) -> [SearchFilterOptionLabel] {
		var totals: [String: Int] = [:]
		for name in names {
			totals[name, default: 0] += 1
		}
		var positions: [String: Int] = [:]
		return names.map { name in
			let total = totals[name] ?? 1
			guard total > 1 else {
				return SearchFilterOptionLabel(name: name)
			}
			let position = (positions[name] ?? 0) + 1
			positions[name] = position
			return SearchFilterOptionLabel(
				name: name,
				duplicatePosition: position,
				duplicateCount: total
			)
		}
	}
}
