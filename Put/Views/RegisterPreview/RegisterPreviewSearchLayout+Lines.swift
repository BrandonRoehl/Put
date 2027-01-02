import Foundation

nonisolated extension RegisterPreviewSearchLayout {
	struct Lines: Sendable {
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
					|| charactersSinceCheckpoint
						>= Self.checkpointCharacterInterval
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
				guard let next = Self.slice(in: string, from: start).nextStart
				else { break }
				start = next
			}
			return Self.slice(in: string, from: start)
		}

		func searchContext(for slice: Slice) -> RegisterSearchTextContext? {
			guard
				slice.continuesLine
					|| isContinuation(at: slice.range.lowerBound)
			else {
				return nil
			}
			return RegisterSearchTextContext(
				source: string,
				visibleRange: slice.range
			)
		}

		private func isContinuation(at start: String.Index) -> Bool {
			start > string.startIndex
				&& !string[string.index(before: start)].isNewline
		}

		func matchRow(_ query: String, locale: Locale) -> Int? {
			guard
				let match = SearchMatchHighlight.firstMatch(
					of: query,
					in: string,
					locale: locale
				)
			else { return nil }

			let checkpoint = checkpoint { $0.index <= match.lowerBound }
			var start = checkpoint.index
			var row = checkpoint.row
			while true {
				let slice = Self.slice(in: string, from: start)
				guard let next = slice.nextStart, next <= match.lowerBound
				else {
					// A long line's row is its scroll target. Ordinary lines keep
					// one preceding row of context.
					return isContinuation(at: start) || slice.continuesLine
						? row : max(0, row - 1)
				}
				start = next
				row += 1
			}
		}

		private func checkpoint(beforeOrAtTarget: (Checkpoint) -> Bool)
			-> Checkpoint
		{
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

		private static func slice(in string: String, from start: String.Index)
			-> Slice
		{
			var end = start
			var characterCount = 0
			while end < string.endIndex,
				characterCount < maximumCharactersPerRow,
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
			return Slice(
				range: start..<end,
				nextStart: nextStart,
				characterCount: characterCount
			)
		}
	}
}
