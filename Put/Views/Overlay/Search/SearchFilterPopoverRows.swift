import Foundation

/// One Search filter row built from the store's current accessible options.
nonisolated struct SearchFilterBinRow: Identifiable, Equatable, Sendable {
	let board: RegisterBinSnapshot
	let label: SearchFilterOptionLabel

	var id: UUID { board.id }
}

nonisolated struct SearchFilterSourceAppRow: Identifiable, Equatable, Sendable {
	let option: SearchSourceAppOption
	let label: SearchFilterOptionLabel

	var id: SourceAppFilterID { option.id }
}

nonisolated enum SearchFilterPopoverRows {
	static func bins(_ boards: [RegisterBinSnapshot]) -> [SearchFilterBinRow] {
		zip(boards, SearchFilterOptionLabels.labels(for: boards.map(\.name)))
			.map { SearchFilterBinRow(board: $0, label: $1) }
	}

	static func sourceApps(_ options: [SearchSourceAppOption])
		-> [SearchFilterSourceAppRow]
	{
		zip(
			options,
			SearchFilterOptionLabels.labels(
				for: options.map(\.displayName)
			)
		)
		.map { SearchFilterSourceAppRow(option: $0, label: $1) }
	}
}
