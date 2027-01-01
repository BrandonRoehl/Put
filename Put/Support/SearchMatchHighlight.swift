import Foundation
import SwiftUI

/// Sendable text supplied to Search presentation without a snapshot or view.
nonisolated enum RegisterSearchText: Sendable {
    case plain(String)
    case rich(AttributedString)

    var string: String {
        switch self {
        case .plain(let text): text
        case .rich(let text): String(text.characters)
        }
    }

    var attributed: AttributedString {
        switch self {
        case .plain(let text): AttributedString(text)
        case .rich(let text): text
        }
    }

    func excerpt(in range: Range<String.Index>) -> AttributedString {
        switch self {
        case .plain(let text):
            return AttributedString(text[range])
        case .rich(let text):
            guard let attributedRange = Range(range, in: text) else { return AttributedString() }
            return AttributedString(text[attributedRange])
        }
    }

    func prefix(_ count: Int) -> AttributedString {
        switch self {
        case .plain(let text):
            return AttributedString(text.prefix(count))
        case .rich(let text):
            let prefix = text.characters.prefix(count)
            return AttributedString(text[prefix.startIndex..<prefix.endIndex])
        }
    }
}

/// The source surrounding one displayed slice of a long preview line.
nonisolated struct RegisterSearchTextContext: Sendable {
    let source: String
    let visibleRange: Range<String.Index>

    func window(for query: String) throws -> (
        text: String, searchRange: Range<String.Index>, visibleRange: Range<String.Index>
    ) {
        var lower = visibleRange.lowerBound
        var upper = visibleRange.upperBound
        // Keep enough context for a match crossing the display wrap, stopping
        // at the original line break. Only the visible slice will be styled.
        for step in 0..<query.utf8.count {
            if step.isMultiple(of: 256) { try Task.checkCancellation() }
            let previous = lower > source.startIndex ? source.index(before: lower) : lower
            let extendLeading = previous != lower && !source[previous].isNewline
            let extendTrailing = upper < source.endIndex && !source[upper].isNewline
            guard extendLeading || extendTrailing else { break }
            if extendLeading { lower = previous }
            if extendTrailing { source.formIndex(after: &upper) }
        }
        try Task.checkCancellation()
        // Searching a short String avoids bridging the whole source for each
        // match. An unusually large query borrows the source instead of copying it.
        if source.utf8.distance(from: lower, to: upper) <= 16_384 {
            let text = String(source[lower..<upper])
            let visible = visibleRange.relative(to: lower, in: source, excerpt: text)
            return (text, text.startIndex..<text.endIndex, visible)
        }
        return (source, lower..<upper, visibleRange)
    }
}

/// Finds Search query matches without measuring offsets from the beginning for each one.
nonisolated enum SearchMatchHighlight {
    private static let options: String.CompareOptions = [
        .caseInsensitive, .diacriticInsensitive, .widthInsensitive,
    ]

    static func firstMatch(
        of query: String,
        in text: String,
        from start: String.Index? = nil,
        until end: String.Index? = nil,
        locale: Locale = .current
    ) -> Range<String.Index>? {
        guard !query.isEmpty, !text.isEmpty else { return nil }
        guard let match = text.range(
            of: query,
            options: options,
            range: (start ?? text.startIndex)..<(end ?? text.endIndex),
            locale: locale
        ), !match.isEmpty else { return nil }

        // Foundation can find a scalar inside an extended grapheme cluster.
        // Excerpts and highlight runs keep that visible character intact.
        var lower = match.lowerBound
        while lower.samePosition(in: text) == nil {
            lower = text.unicodeScalars.index(before: lower)
        }
        var upper = match.upperBound
        while upper.samePosition(in: text) == nil {
            upper = text.unicodeScalars.index(after: upper)
        }
        return lower..<upper
    }

    /// Only the excerpt is formatted. Finding a late first match may still read the full text.
    @concurrent
    static func prepareCard(
        _ input: RegisterSearchText,
        query: String,
        locale: Locale,
        leadInCharacters: Int,
        characterLimit: Int
    ) async throws -> AttributedString {
        try Task.checkCancellation()
        guard !query.isEmpty else { return input.prefix(characterLimit) }
        let text = input.string
        let match = firstMatch(of: query, in: text, locale: locale)
        try Task.checkCancellation()

        // Keep up to one line of context, capped in characters. A long match is
        // clipped like any other card text.
        var start = match?.lowerBound ?? text.startIndex
        for _ in 0..<leadInCharacters where start > text.startIndex {
            let previous = text.index(before: start)
            guard !text[previous].isNewline else { break }
            start = previous
        }
        let end = text.index(start, offsetBy: characterLimit, limitedBy: text.endIndex)
            ?? text.endIndex
        let excerptText = String(text[start..<end])
        var result = try highlighted(
            input.excerpt(in: start..<end),
            text: excerptText,
            query: query,
            locale: locale,
            first: match?.clamped(to: start..<end).relative(to: start, in: text, excerpt: excerptText)
        )
        if start > text.startIndex {
            result = AttributedString("…") + result
        }
        if end < text.endIndex {
            result += AttributedString("…")
        }
        return result
    }

    @concurrent
    static func prepareText(
        _ input: RegisterSearchText,
        query: String,
        locale: Locale,
        context: RegisterSearchTextContext? = nil
    ) async throws -> AttributedString {
        try Task.checkCancellation()
        guard !query.isEmpty else { return input.attributed }
        let window = try context?.window(for: query)
        let text = window?.text ?? input.string
        let searchRange = window?.searchRange
        return try highlighted(
            input.attributed,
            text: text,
            query: query,
            locale: locale,
            first: firstMatch(
                of: query, in: text, from: searchRange?.lowerBound,
                until: searchRange?.upperBound, locale: locale
            ),
            visibleRange: window?.visibleRange,
            searchEnd: searchRange?.upperBound
        )
    }

    private static func highlighted(
        _ input: AttributedString,
        text: String,
        query: String,
        locale: Locale,
        first: Range<String.Index>?,
        visibleRange: Range<String.Index>? = nil,
        searchEnd: String.Index? = nil
    ) throws -> AttributedString {
        var result = input
        var match = first
        let color = Color.accentColor.opacity(0.3)
        let visibleText = visibleRange.map { String(text[$0]) }
        while let current = match, !current.isEmpty {
            try Task.checkCancellation()
            let displayMatch: Range<String.Index>
            if let visibleRange, let visibleText {
                guard current.lowerBound < visibleRange.upperBound else { break }
                displayMatch = current.clamped(to: visibleRange).relative(
                    to: visibleRange.lowerBound, in: text, excerpt: visibleText
                )
            } else {
                displayMatch = current
            }
            if !displayMatch.isEmpty, let range = Range(displayMatch, in: result) {
                result[range].backgroundColor = color
            }
            match = firstMatch(
                of: query, in: text, from: current.upperBound, until: searchEnd, locale: locale
            )
        }
        try Task.checkCancellation()
        return result
    }
}

private extension Range where Bound == String.Index {
    nonisolated func relative(to start: String.Index, in source: String, excerpt: String) -> Self {
        let lower = source.utf8.distance(from: start, to: lowerBound)
        let upper = source.utf8.distance(from: start, to: upperBound)
        let lowerIndex = excerpt.utf8.index(excerpt.startIndex, offsetBy: lower)
        let upperIndex = excerpt.utf8.index(excerpt.startIndex, offsetBy: upper)
        return lowerIndex..<upperIndex
    }
}
