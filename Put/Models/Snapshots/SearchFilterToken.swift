import Foundation

/// Inline Search filter prefixes typed in the Search field.
nonisolated enum SearchFilterTokenKind: String, CaseIterable, Sendable {
    case app
    case kind
    case bin

    var prefix: String { rawValue + ":" }
}

/// A filter token at the end of the Search field text while its value is typed.
nonisolated struct SearchFilterTokenInput: Equatable, Sendable {
    let kind: SearchFilterTokenKind
    let value: String
    /// Character offsets of the token word in the field text.
    let startOffset: Int
    let endOffset: Int
}


/// A trailing plain Search field word offered as a prefix-less filter suggestion.
nonisolated struct SearchFilterPlainWord: Equatable, Sendable {
    let value: String
    let startOffset: Int
    let endOffset: Int
}

/// Parses inline Search filter tokens and matches their typed value against names.
nonisolated enum SearchFilterTokenParser {
    /// The token word currently being typed at the end of the field, if any.
    ///
    /// A token starts at the beginning of the field or after whitespace. It ends
    /// at the trailing edge of the field and contains no whitespace.
    static func trailingToken(in text: String) -> SearchFilterTokenInput? {
        guard let last = text.last, !last.isWhitespace else { return nil }
        let wordStart: String.Index
        if let whitespace = text.lastIndex(where: \.isWhitespace) {
            wordStart = text.index(after: whitespace)
        } else {
            wordStart = text.startIndex
        }
        let word = text[wordStart...]
        for kind in SearchFilterTokenKind.allCases {
            let prefix = kind.prefix
            guard word.count >= prefix.count else { continue }
            let end = word.index(word.startIndex, offsetBy: prefix.count)
            guard word[..<end].lowercased() == prefix else { continue }
            return SearchFilterTokenInput(
                kind: kind,
                value: String(word[end...]),
                startOffset: text.distance(from: text.startIndex, to: wordStart),
                endOffset: text.count
            )
        }
        return nil
    }

    /// The trailing plain word when no explicit `app:` / `kind:` / `bin:` token is typed.
    static func trailingPlainWord(in text: String) -> SearchFilterPlainWord? {
        guard let last = text.last, !last.isWhitespace else { return nil }
        if trailingToken(in: text) != nil { return nil }
        let wordStart: String.Index
        if let whitespace = text.lastIndex(where: \.isWhitespace) {
            wordStart = text.index(after: whitespace)
        } else {
            wordStart = text.startIndex
        }
        let word = text[wordStart...]
        guard !word.isEmpty else { return nil }
        return SearchFilterPlainWord(
            value: String(word),
            startOffset: text.distance(from: text.startIndex, to: wordStart),
            endOffset: text.count
        )
    }

    /// Removes a committed plain word from the field text.
    static func removingPlainWord(
        _ word: SearchFilterPlainWord,
        from text: String
    ) -> String {
        var result = text
        let start = result.index(result.startIndex, offsetBy: word.startOffset)
        let end = result.index(result.startIndex, offsetBy: word.endOffset)
        result.removeSubrange(start..<end)
        return trimmingTrailingWhitespace(result)
    }

    /// Plain Search query text: the field without the active token being typed,
    /// with trailing whitespace removed. An inactive token stays plain text.
    static func queryText(
        in text: String,
        activeToken: SearchFilterTokenInput?
    ) -> String {
        var result = text
        if let activeToken {
            remove(activeToken, from: &result)
        }
        return trimmingTrailingWhitespace(result)
    }

    /// Removes a committed token from the field text.
    static func removingToken(
        _ token: SearchFilterTokenInput,
        from text: String
    ) -> String {
        var result = text
        remove(token, from: &result)
        return trimmingTrailingWhitespace(result)
    }

    private static func remove(
        _ token: SearchFilterTokenInput,
        from text: inout String
    ) {
        let start = text.index(text.startIndex, offsetBy: token.startOffset)
        let end = text.index(text.startIndex, offsetBy: token.endOffset)
        text.removeSubrange(start..<end)
    }

    /// Case- and diacritic-insensitive "starts with" match. Empty prefix matches all.
    static func nameMatches(name: String, prefix: String) -> Bool {
        guard !prefix.isEmpty else { return true }
        return name.range(
            of: prefix,
            options: [.anchored, .caseInsensitive, .diacriticInsensitive],
            range: name.startIndex..<name.endIndex,
            locale: .current
        ) != nil
    }

    private static func trimmingTrailingWhitespace(_ text: String) -> String {
        var end = text.endIndex
        while end > text.startIndex {
            let previous = text.index(before: end)
            guard text[previous].isWhitespace else { break }
            end = previous
        }
        return String(text[..<end])
    }
}

/// One filter value shown as an inline chip and set in Search filters.
nonisolated enum SearchFilterValue: Hashable, Sendable {
    case app(SourceAppFilterID)
    case kind(RegisterKind)
    case bin(UUID)

    var tokenKind: SearchFilterTokenKind {
        switch self {
        case .app: .app
        case .kind: .kind
        case .bin: .bin
        }
    }
}

/// One inline chip in the Search field, derived from active Search filters.
nonisolated struct SearchFilterChip: Equatable, Identifiable, Sendable {
    let value: SearchFilterValue
    let name: String

    var id: SearchFilterValue { value }
}

/// One inline autocomplete choice for a typed filter token.
nonisolated struct SearchFilterSuggestion: Equatable, Identifiable, Sendable {
    let value: SearchFilterValue
    let name: String

    var id: SearchFilterValue { value }
}
