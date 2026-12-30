import Foundation

/// Deterministic Register kind classification.
nonisolated enum RegisterKindClassifier {
    static func kind(for item: PasteboardItemSnapshot) -> RegisterKind? {
        if !item.fileURLs.isEmpty { return .files }
        if item.firstNonFileURL != nil { return .link }
        if let text = item.plainTextFallback, isSingleAbsoluteURL(text) { return .link }
        if item.containsRichTextRepresentation { return .richText }
        if item.containsImageRepresentation { return .image }
        if item.plainTextRepresentationString != nil
            || item.types.contains(where: PasteboardTypeName.plainTextPriority.contains)
        {
            return .text
        }
        return nil
    }

    /// Mixed snapshots use the first supported item's kind.
    static func kind(for snapshot: PasteboardSnapshot) -> RegisterKind? {
        for item in snapshot.items {
            if let kind = kind(for: item) { return kind }
        }
        return nil
    }

    /// True when the entire trimmed text is exactly one absolute URL with a scheme.
    static func isSingleAbsoluteURL(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
            !trimmed.contains(where: \.isWhitespace),
            let url = URL(string: trimmed),
            let scheme = url.scheme,
            !scheme.isEmpty
        else {
            return false
        }
        let hierarchical = ["http", "https", "ftp"]
        if hierarchical.contains(scheme.lowercased()) {
            return url.host?.isEmpty == false
        }
        return url.host != nil || !url.path.isEmpty || url.query != nil
    }
}

nonisolated extension PasteboardSnapshot {
    var registerKind: RegisterKind? {
        RegisterKindClassifier.kind(for: self)
    }

    var containsLocalOnlyContent: Bool {
        for item in items {
            if item.hasFileData || item.hasImageData { return true }
            if item.containsInlineAttachments { return true }
            if item.kind == .files || item.kind == .image { return true }
        }
        return false
    }

    var fileCount: Int {
        items.reduce(0) { $0 + max($1.fileURLs.count, $1.kind == .files ? 1 : 0) }
    }

    var imageCount: Int {
        items.filter { $0.kind == .image || $0.hasImageData }.count
    }

    var allItemsAreFiles: Bool {
        !items.isEmpty && items.allSatisfy { $0.kind == .files }
    }

    var allItemsAreImages: Bool {
        !items.isEmpty && items.allSatisfy { $0.kind == .image }
    }

    /// Enriches items carrying rich-text representations with stored attribution data.
    func enrichingRichText() -> PasteboardSnapshot {
        var copy = self
        for index in copy.items.indices where copy.items[index].richText == nil {
            if let richText = RichTextCodec.snapshot(for: copy.items[index]) {
                copy.items[index].richText = richText
            }
        }
        return copy
    }
}
