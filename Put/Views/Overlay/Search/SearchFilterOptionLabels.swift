import Foundation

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
