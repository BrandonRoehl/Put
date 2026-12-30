import Foundation

nonisolated extension RegisterSnapshot {
    /// Searchable text for the active Putboard filter; never includes image bytes.
    var searchableText: String {
        var parts: [String] = []
        func append(_ value: String?) {
            guard let value, !value.isEmpty, !parts.contains(value) else { return }
            parts.append(value)
        }

        append(text)
        for name in fileDisplayNames {
            append(name)
        }
        append(sourceAppName)
        if let snapshot = capturedSnapshot {
            for item in snapshot.items {
                append(item.firstNonFileURL?.absoluteString)
                append(item.plainTextFallback)
                append(item.richText?.plainText)
            }
        }
        return parts.joined(separator: "\n")
    }

    /// Case- and diacritic-insensitive substring match; an empty query matches all.
    func matchesSearch(_ query: String) -> Bool {
        Self.matches(searchableText: searchableText, query: query)
    }

    static func matches(searchableText: String, query: String) -> Bool {
        guard !query.isEmpty else { return true }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        return searchableText.range(
            of: query,
            options: options,
            range: nil,
            locale: .current
        ) != nil
    }
}
