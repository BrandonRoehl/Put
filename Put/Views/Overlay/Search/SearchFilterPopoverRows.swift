import Foundation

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
