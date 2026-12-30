import Foundation

nonisolated extension PasteboardItemSnapshot {
    /// File URLs carried by one representation, in element order.
    static func fileURLs(in representation: PasteboardRepresentationSnapshot) -> [URL] {
        if PasteboardTypeName.fileURLTypes.contains(representation.type) {
            if let url = parseURL(representation.data), url.isFileURL {
                return [url]
            }
            if representation.type == PasteboardTypeName.legacyFilenames,
                let paths = parseFilenameList(representation.data)
            {
                return paths.map { URL(fileURLWithPath: $0) }
            }
            if let text = String(data: representation.data, encoding: .utf8),
                text.hasPrefix("/")
            {
                return [URL(fileURLWithPath: text)]
            }
        } else if PasteboardTypeName.nonFileURLTypes.contains(representation.type),
            let url = parseURL(representation.data), url.isFileURL
        {
            return [url]
        }
        return []
    }

    func fileOccurrences(itemIndex: Int) -> [PasteboardFileOccurrence] {
        representations.enumerated().flatMap { representationIndex, representation in
            Self.fileURLs(in: representation).enumerated().map { elementIndex, url in
                PasteboardFileOccurrence(
                    itemIndex: itemIndex,
                    representationIndex: representationIndex,
                    elementIndex: elementIndex,
                    url: url
                )
            }
        }
    }

    /// Rebuilds a representation with its file URL elements replaced.
    static func replacingFileURLs(
        in representation: PasteboardRepresentationSnapshot,
        elementURLs: [Int: URL]
    ) -> PasteboardRepresentationSnapshot {
        let originals = fileURLs(in: representation)
        guard !originals.isEmpty else { return representation }
        let resolved = originals.enumerated().map { index, url in
            elementURLs[index] ?? url
        }
        guard resolved != originals else { return representation }
        return encodedFileRepresentation(representation, urls: resolved)
    }

    /// Rebuilds a representation with one file URL element replaced.
    static func replacingFileURL(
        in representation: PasteboardRepresentationSnapshot,
        elementIndex: Int,
        with newURL: URL
    ) -> PasteboardRepresentationSnapshot {
        let originals = fileURLs(in: representation)
        guard originals.indices.contains(elementIndex) else { return representation }
        var resolved = originals
        resolved[elementIndex] = newURL
        return encodedFileRepresentation(representation, urls: resolved)
    }

    private static func encodedFileRepresentation(
        _ representation: PasteboardRepresentationSnapshot,
        urls: [URL]
    ) -> PasteboardRepresentationSnapshot {
        if representation.type == PasteboardTypeName.legacyFilenames {
            let paths = urls.map(\.path)
            if let data = try? PropertyListSerialization.data(
                fromPropertyList: paths,
                format: .binary,
                options: 0
            ) {
                return PasteboardRepresentationSnapshot(
                    type: representation.type,
                    data: data
                )
            }
            return representation
        }
        guard let first = urls.first else { return representation }
        return PasteboardRepresentationSnapshot(
            type: representation.type,
            data: Data(first.absoluteString.utf8)
        )
    }
}

nonisolated extension PasteboardSnapshot {
    var fileOccurrences: [PasteboardFileOccurrence] {
        items.enumerated().flatMap { itemIndex, item in
            item.fileOccurrences(itemIndex: itemIndex)
        }
    }

    var containsFileReferences: Bool {
        !fileOccurrences.isEmpty
    }

    func replacingFileURL(
        occurrence: PasteboardFileOccurrence,
        with newURL: URL
    ) -> PasteboardSnapshot {
        guard items.indices.contains(occurrence.itemIndex),
            items[occurrence.itemIndex].representations.indices.contains(
                occurrence.representationIndex)
        else {
            return self
        }
        var copy = self
        let representation =
            copy.items[occurrence.itemIndex].representations[occurrence.representationIndex]
        copy.items[occurrence.itemIndex].representations[occurrence.representationIndex] =
            PasteboardItemSnapshot.replacingFileURL(
                in: representation,
                elementIndex: occurrence.elementIndex,
                with: newURL
            )
        return copy
    }
}
