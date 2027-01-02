import Foundation

extension OverlayStore {
	/// Autocomplete choices for the typed prefix of one inline filter token.
	func searchFilterSuggestions(
		for kind: SearchFilterTokenKind,
		prefix: String,
		limit: Int = 3
	) -> [SearchFilterSuggestion] {
		let matches: [SearchFilterSuggestion]
		switch kind {
		case .app:
			matches = searchSourceAppOptions.compactMap { option in
				guard !searchFilters.sourceAppFilterIDs.contains(option.id),
					SearchFilterTokenParser.nameMatches(
						name: option.displayName,
						prefix: prefix
					)
				else { return nil }
				return SearchFilterSuggestion(
					value: .app(option.id),
					name: option.displayName
				)
			}
		case .kind:
			matches = RegisterKind.allCases.compactMap { kind in
				guard !searchFilters.kinds.contains(kind),
					SearchFilterTokenParser.nameMatches(
						name: kind.displayName,
						prefix: prefix
					)
				else { return nil }
				return SearchFilterSuggestion(
					value: .kind(kind),
					name: kind.displayName
				)
			}
		case .bin:
			matches = searchableRegisterBins.compactMap { board in
				guard !isSearchRegisterBinSelected(board.id),
					SearchFilterTokenParser.nameMatches(
						name: board.name,
						prefix: prefix
					)
				else { return nil }
				return SearchFilterSuggestion(
					value: .bin(board.id),
					name: board.name
				)
			}
		}
		return Array(matches.prefix(max(0, limit)))
	}

	/// Prefix-less autocomplete across all Source apps, Register Bins, and kinds.
	func searchFilterSuggestions(
		prefix: String,
		limit: Int = 3
	) -> [SearchFilterSuggestion] {
		var matches: [SearchFilterSuggestion] = []
		matches.append(
			contentsOf: searchFilterSuggestions(
				for: .app,
				prefix: prefix,
				limit: Int.max
			)
		)
		matches.append(
			contentsOf: searchFilterSuggestions(
				for: .bin,
				prefix: prefix,
				limit: Int.max
			)
		)
		matches.append(
			contentsOf: searchFilterSuggestions(
				for: .kind,
				prefix: prefix,
				limit: Int.max
			)
		)
		matches.sort { lhs, rhs in
			let lhsExact = nameIsExactMatch(lhs.name, prefix: prefix)
			let rhsExact = nameIsExactMatch(rhs.name, prefix: prefix)
			if lhsExact != rhsExact { return lhsExact }
			let comparison = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
			if comparison != .orderedSame {
				return comparison == .orderedAscending
			}
			if lhs.name != rhs.name { return lhs.name < rhs.name }
			let lhsRank = suggestionTypeRank(lhs.value)
			let rhsRank = suggestionTypeRank(rhs.value)
			if lhsRank != rhsRank { return lhsRank < rhsRank }
			return suggestionSortKey(lhs.value) < suggestionSortKey(rhs.value)
		}
		return Array(matches.prefix(max(0, limit)))
	}

	private func nameIsExactMatch(_ name: String, prefix: String) -> Bool {
		name.compare(
			prefix,
			options: [.caseInsensitive, .diacriticInsensitive],
			range: nil,
			locale: .current
		) == .orderedSame
	}

	private func suggestionTypeRank(_ value: SearchFilterValue) -> Int {
		switch value {
		case .app: 0
		case .bin: 1
		case .kind: 2
		}
	}

	private func suggestionSortKey(_ value: SearchFilterValue) -> String {
		switch value {
		case .app(let id): id.rawValue
		case .bin(let id): id.uuidString
		case .kind(let kind): kind.rawValue
		}
	}
}
