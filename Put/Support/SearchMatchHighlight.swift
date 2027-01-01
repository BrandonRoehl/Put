import Foundation
import SwiftUI

/// Finds Search query matches in visible text and builds highlighted excerpts.
nonisolated enum SearchMatchHighlight {
    static let highlightOpacity = 0.3

    static var color: Color {
        Color.accentColor.opacity(highlightOpacity)
    }

    /// All case-, diacritic-, and width-insensitive match ranges as character offsets.
    static func characterOffsets(of query: String, in text: String) -> [Range<Int>] {
        guard !query.isEmpty, !text.isEmpty else { return [] }
        var result: [Range<Int>] = []
        var searchStart = text.startIndex
        while searchStart < text.endIndex {
            guard
                let match = text.range(
                    of: query,
                    options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                    range: searchStart..<text.endIndex,
                    locale: .current
                )
            else { break }
            guard !match.isEmpty else { break }
            let start = text.distance(from: text.startIndex, to: match.lowerBound)
            let end = text.distance(from: text.startIndex, to: match.upperBound)
            result.append(start..<end)
            searchStart = match.upperBound
        }
        return result
    }

    static func firstMatchOffset(of query: String, in text: String) -> Int? {
        characterOffsets(of: query, in: text).first?.lowerBound
    }

    /// Text starting one line of context before the first match, marked with `…`
    /// when leading text was skipped. Returns the original text when no match.
    static func excerpt(
        _ text: String,
        query: String,
        leadInCharacters: Int
    ) -> String {
        guard let first = firstMatchOffset(of: query, in: text), first > 0 else {
            return text
        }
        let startOffset = max(0, first - leadInCharacters)
        guard startOffset > 0 else { return text }
        let start = text.index(text.startIndex, offsetBy: startOffset)
        return "…" + text[start...]
    }

    /// Highlighted excerpt for card previews.
    static func highlightedExcerpt(
        _ text: String,
        query: String,
        leadInCharacters: Int,
        color: Color = SearchMatchHighlight.color
    ) -> AttributedString {
        let excerptText = excerpt(
            text,
            query: query,
            leadInCharacters: leadInCharacters
        )
        return highlighted(excerptText, query: query, color: color)
    }

    /// Highlights every match in a plain string.
    static func highlighted(
        _ text: String,
        query: String,
        color: Color = SearchMatchHighlight.color
    ) -> AttributedString {
        var attributed = AttributedString(text)
        applyHighlight(to: &attributed, text: text, query: query, color: color)
        return attributed
    }

    /// Highlights matches in rich text, optionally slicing from one line before
    /// the first match when `leadInCharacters` is provided.
    static func highlightedRichText(
        _ attributed: AttributedString,
        query: String,
        leadInCharacters: Int?,
        color: Color = SearchMatchHighlight.color
    ) -> AttributedString {
        let plainText = String(attributed.characters)
        if let leadInCharacters,
            let first = firstMatchOffset(of: query, in: plainText),
            first > 0
        {
            let startOffset = max(0, first - leadInCharacters)
            if startOffset > 0 {
                let start = attributed.characters.index(
                    attributed.startIndex,
                    offsetBy: startOffset
                )
                var sliced = AttributedString("…")
                sliced.append(AttributedString(attributed[start...]))
                applyHighlight(
                    to: &sliced,
                    text: String(sliced.characters),
                    query: query,
                    color: color
                )
                return sliced
            }
        }
        var result = attributed
        applyHighlight(to: &result, text: plainText, query: query, color: color)
        return result
    }

    /// Splits rich text into lines, preserving attributes, without trailing newlines.
    static func attributedLines(_ attributed: AttributedString) -> [AttributedString] {
        let plainText = String(attributed.characters)
        var lines: [AttributedString] = []
        var lineStartOffset = 0
        for (offset, character) in plainText.enumerated() where character == "\n" {
            lines.append(
                attributedSlice(
                    attributed,
                    from: lineStartOffset,
                    to: offset
                )
            )
            lineStartOffset = offset + 1
        }
        if lineStartOffset < plainText.count || lines.isEmpty {
            lines.append(
                attributedSlice(
                    attributed,
                    from: lineStartOffset,
                    to: plainText.count
                )
            )
        }
        return lines
    }

    private static func attributedSlice(
        _ attributed: AttributedString,
        from startOffset: Int,
        to endOffset: Int
    ) -> AttributedString {
        let start = attributed.characters.index(
            attributed.startIndex,
            offsetBy: startOffset
        )
        let end = attributed.characters.index(
            attributed.startIndex,
            offsetBy: endOffset
        )
        return AttributedString(attributed[start..<end])
    }

    private static func applyHighlight(
        to attributed: inout AttributedString,
        text: String,
        query: String,
        color: Color
    ) {
        for offsetRange in characterOffsets(of: query, in: text) {
            let start = attributed.characters.index(
                attributed.startIndex,
                offsetBy: offsetRange.lowerBound
            )
            let end = attributed.characters.index(
                attributed.startIndex,
                offsetBy: offsetRange.upperBound
            )
            attributed[start..<end].backgroundColor = color
        }
    }
}
