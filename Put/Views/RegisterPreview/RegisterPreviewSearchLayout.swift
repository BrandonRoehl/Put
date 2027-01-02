import Foundation

/// Sparse checkpoints let the lazy stack request nearby slices without
/// retaining each line's range or formatting the full preview.
nonisolated struct RegisterPreviewSearchLayout: Sendable {
	enum Row: Sendable {
		case line(
			RegisterSearchText,
			isMonospaced: Bool,
			startsItem: Bool,
			context: RegisterSearchTextContext?
		)
		case item(RegisterPreviewContentItem)
	}

	struct Item: Sendable {
		let firstRow: Int
		let content: RegisterPreviewContentItem
		var lines: Lines?

		var rowCount: Int { lines?.rowCount ?? 1 }
	}

	private let items: [Item]
	let rows: Range<Int>

	var retainedCheckpointCount: Int {
		items.reduce(0) { $0 + ($1.lines?.checkpointCount ?? 0) }
	}

	@concurrent
	static func prepare(_ content: [RegisterPreviewContentItem]) async throws
		-> Self
	{
		var items: [Item] = []
		var nextRow = 0
		for item in content {
			try Task.checkCancellation()
			let lines: Lines?
			switch item {
			case .text(let text):
				lines = try Lines(.plain(text), isMonospaced: true)
			case .richText(let text, _):
				lines = try Lines(.rich(text), isMonospaced: false)
			default:
				lines = nil
			}
			let indexed = Item(firstRow: nextRow, content: item, lines: lines)
			items.append(indexed)
			nextRow += indexed.rowCount
		}
		try Task.checkCancellation()
		return Self(items: items, rows: 0..<nextRow)
	}

	/// Called only when the lazy stack requests this row's visual content.
	func row(at row: Int) -> Row {
		var lower = 0
		var upper = items.count - 1
		while lower < upper {
			let middle = lower + (upper - lower + 1) / 2
			if items[middle].firstRow <= row {
				lower = middle
			} else {
				upper = middle - 1
			}
		}
		let item = items[lower]
		let offset = row - item.firstRow
		guard let lines = item.lines else { return .item(item.content) }
		let slice = lines.slice(at: offset)
		let range = slice.range
		let input: RegisterSearchText
		if range.isEmpty {
			input = .plain(" ")
		} else if lines.isMonospaced {
			input = .plain(String(lines.string[range]))
		} else {
			input = .rich(lines.text.excerpt(in: range))
		}
		return .line(
			input,
			isMonospaced: lines.isMonospaced,
			startsItem: offset == 0,
			context: lines.searchContext(for: slice)
		)
	}

	@concurrent
	func firstMatchRow(query: String, locale: Locale) async throws -> Int? {
		guard !query.isEmpty else { return nil }
		for item in items {
			try Task.checkCancellation()
			if let lines = item.lines {
				if let row = lines.matchRow(query, locale: locale) {
					try Task.checkCancellation()
					return item.firstRow + row
				}
			} else {
				let text: String
				switch item.content {
				case .link(let value), .file(let value, _, _, _): text = value
				default: continue
				}
				if SearchMatchHighlight.firstMatch(
					of: query,
					in: text,
					locale: locale
				) != nil {
					try Task.checkCancellation()
					return item.firstRow
				}
			}
		}
		try Task.checkCancellation()
		return nil
	}
}
