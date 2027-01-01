import Foundation

/// Sparse checkpoints let the lazy stack request nearby slices without
/// retaining each line's range or formatting the full preview.
nonisolated struct RegisterPreviewSearchLayout: Sendable {
    enum Row: Sendable {
        case line(RegisterSearchText, isMonospaced: Bool, startsItem: Bool, context: RegisterSearchTextContext?)
        case item(RegisterPreviewContentItem)
    }

    private struct Item: Sendable {
        let firstRow: Int
        let content: RegisterPreviewContentItem
        var lines: Lines?

        var rowCount: Int { lines?.rowCount ?? 1 }
    }

    private struct Lines: Sendable {
        private static let checkpointRowInterval = 256
        private static let checkpointCharacterInterval = 2_048
        // A late match in a very long wrapped line needs a nearby scroll target.
        private static let maximumCharactersPerRow = 160

        private struct Checkpoint: Sendable {
            let row: Int
            let index: String.Index
        }

        struct Slice {
            let range: Range<String.Index>
            let nextStart: String.Index?
            let characterCount: Int

            var continuesLine: Bool { nextStart == range.upperBound }
        }

        let text: RegisterSearchText
        let string: String
        let isMonospaced: Bool
        private let checkpoints: [Checkpoint]
        let rowCount: Int

        var checkpointCount: Int { checkpoints.count }

        init(_ text: RegisterSearchText, isMonospaced: Bool) throws {
            self.text = text
            self.isMonospaced = isMonospaced
            try Task.checkCancellation()
            let string = text.string
            self.string = string

            var checkpoints = [Checkpoint(row: 0, index: string.startIndex)]
            var previousCheckpointRow = 0
            var charactersSinceCheckpoint = 0
            var row = 0
            var start = string.startIndex
            while true {
                let slice = Self.slice(in: string, from: start)
                row += 1
                guard let next = slice.nextStart else { break }
                start = next
                charactersSinceCheckpoint += slice.characterCount
                if row - previousCheckpointRow == Self.checkpointRowInterval
                    || charactersSinceCheckpoint >= Self.checkpointCharacterInterval
                {
                    try Task.checkCancellation()
                    checkpoints.append(Checkpoint(row: row, index: start))
                    previousCheckpointRow = row
                    charactersSinceCheckpoint = 0
                }
            }
            self.checkpoints = checkpoints
            rowCount = row
        }

        func slice(at row: Int) -> Slice {
            let checkpoint = checkpoint { $0.row <= row }
            var start = checkpoint.index
            for _ in checkpoint.row..<row {
                guard let next = Self.slice(in: string, from: start).nextStart else { break }
                start = next
            }
            return Self.slice(in: string, from: start)
        }

        func searchContext(for slice: Slice) -> RegisterSearchTextContext? {
            guard slice.continuesLine || isContinuation(at: slice.range.lowerBound) else {
                return nil
            }
            return RegisterSearchTextContext(source: string, visibleRange: slice.range)
        }

        private func isContinuation(at start: String.Index) -> Bool {
            start > string.startIndex && !string[string.index(before: start)].isNewline
        }

        func matchRow(_ query: String, locale: Locale) -> Int? {
            guard let match = SearchMatchHighlight.firstMatch(
                of: query, in: string, locale: locale
            ) else { return nil }

            let checkpoint = checkpoint { $0.index <= match.lowerBound }
            var start = checkpoint.index
            var row = checkpoint.row
            while true {
                let slice = Self.slice(in: string, from: start)
                guard let next = slice.nextStart, next <= match.lowerBound else {
                    // A long line's row is its scroll target. Ordinary lines keep
                    // one preceding row of context.
                    return isContinuation(at: start) || slice.continuesLine ? row : max(0, row - 1)
                }
                start = next
                row += 1
            }
        }

        private func checkpoint(beforeOrAtTarget: (Checkpoint) -> Bool) -> Checkpoint {
            var lower = 0
            var upper = checkpoints.count - 1
            while lower < upper {
                let middle = lower + (upper - lower + 1) / 2
                if beforeOrAtTarget(checkpoints[middle]) {
                    lower = middle
                } else {
                    upper = middle - 1
                }
            }
            return checkpoints[lower]
        }

        private static func slice(in string: String, from start: String.Index) -> Slice {
            var end = start
            var characterCount = 0
            while end < string.endIndex, characterCount < maximumCharactersPerRow,
                !string[end].isNewline
            {
                string.formIndex(after: &end)
                characterCount += 1
            }

            let nextStart: String.Index?
            if end == string.endIndex {
                nextStart = nil
            } else if string[end].isNewline {
                nextStart = string.index(after: end)
            } else {
                nextStart = end
            }
            return Slice(range: start..<end, nextStart: nextStart, characterCount: characterCount)
        }
    }

    private let items: [Item]
    let rows: Range<Int>

    var retainedCheckpointCount: Int {
        items.reduce(0) { $0 + ($1.lines?.checkpointCount ?? 0) }
    }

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
