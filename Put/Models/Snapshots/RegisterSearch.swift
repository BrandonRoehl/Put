import Foundation

nonisolated extension RegisterSnapshot {
    /// Searchable text for the active Putboard filter; never includes image bytes.
    ///
    /// Decodes the snapshot and file metadata at most once for the computation.
    var searchableText: String {
        searchableText(
            capturedSnapshot: capturedSnapshot,
            localMetadata: localMetadata
        )
    }

    /// Searchable text derived from already decoded payloads.
    ///
    /// Migration and backfill decode each legacy payload once and pass the
    /// values here, returning Sendable text for actor-owned persistence.
    func searchableText(
        capturedSnapshot: PasteboardSnapshot?,
        localMetadata: LocalRegisterMetadata?
    ) -> String {
        var parts: [String] = []
        func append(_ value: String?) {
            guard let value, !value.isEmpty, !parts.contains(value) else { return }
            parts.append(value)
        }

        append(text)
        let fileNames: [String]
        if let localMetadata, !localMetadata.files.isEmpty {
            fileNames = localMetadata.fileDisplayNames
        } else if let capturedSnapshot {
            fileNames = capturedSnapshot.fileOccurrences.map {
                Self.displayName(for: $0.url)
            }
        } else {
            fileNames = []
        }
        for name in fileNames {
            append(name)
        }
        append(sourceAppName)
        if let capturedSnapshot {
            for item in capturedSnapshot.items {
                append(item.firstNonFileURL?.absoluteString)
                append(item.plainTextFallback)
                append(item.richText?.plainText)
            }
        }
        return parts.joined(separator: "\n")
    }

    /// Case- and diacritic-insensitive substring match; an empty query matches all.
    ///
    /// Overlay lazy loading delegates matching to the SwiftData storage predicate
    /// over the persisted `searchableText` projection; this in-memory comparison
    /// shares those case/diacritic semantics for eager mode and snapshots.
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
