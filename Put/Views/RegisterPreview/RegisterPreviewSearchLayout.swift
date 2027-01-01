import Foundation

/// Line indexes are prepared once for the preview's content. The lazy stack asks
/// for slices by row, so indexing a long log creates no per-line Text values.
nonisolated struct RegisterPreviewSearchLayout: Sendable {
    enum Row: Sendable {
        case line(RegisterSearchText, isMonospaced: Bool, startsItem: Bool)
        case item(RegisterPreviewContentItem)
    }

    private struct Item: Sendable {
        let firstRow: Int
        let content: RegisterPreviewContentItem
        var lines: Lines?

        var rowCount: Int { lines?.ranges.count ?? 1 }
    }

    private struct Lines: Sendable {
        let text: RegisterSearchText
        let string: String
        let ranges: [Range<String.Index>]
        let isMonospaced: Bool

        init(_ text: RegisterSearchText, isMonospaced: Bool) throws {
            self.text = text
            self.isMonospaced = isMonospaced
            try Task.checkCancellation()
            let string = text.string
            self.string = string

            var ranges: [Range<String.Index>] = []
            var start = string.startIndex
            var index = start
            var charactersSinceCancellationCheck = 0
            while index < string.endIndex {
                let next = string.index(after: index)
                if string[index].isNewline {
                    ranges.append(start..<index)
                    start = next
                }
                index = next
                charactersSinceCancellationCheck += 1
                if charactersSinceCancellationCheck == 1_024 {
                    try Task.checkCancellation()
                    charactersSinceCancellationCheck = 0
                }
            }
            ranges.append(start..<string.endIndex)
            self.ranges = ranges
        }

        func matchRow(_ query: String, locale: Locale) -> Int? {
            guard let match = SearchMatchHighlight.firstMatch(
                of: query, in: string, locale: locale
            ) else { return nil }

            // Find the indexed line containing the match, including a match
            // beginning exactly at its trailing newline.
            var lower = 0
            var upper = ranges.count
            while lower < upper {
                let middle = lower + (upper - lower) / 2
                if ranges[middle].upperBound < match.lowerBound {
                    lower = middle + 1
                } else {
                    upper = middle
                }
            }
            return max(0, lower - 1)
        }
    }

    private let items: [Item]
    let rows: Range<Int>

    @concurrent
    static func prepare(_ content: [RegisterPreviewContentItem]) async throws -> Self {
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
        let range = lines.ranges[offset]
        let input: RegisterSearchText
        if range.isEmpty {
            input = .plain(" ")
        } else if lines.isMonospaced {
            input = .plain(String(lines.string[range]))
        } else {
            input = .rich(lines.text.excerpt(in: range))
        }
        return .line(input, isMonospaced: lines.isMonospaced, startsItem: offset == 0)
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
                if SearchMatchHighlight.firstMatch(of: query, in: text, locale: locale) != nil {
                    try Task.checkCancellation()
                    return item.firstRow
                }
            }
        }
        try Task.checkCancellation()
        return nil
    }
}
