import Foundation

/// Builds card preview rows, including display names and missing-reference indices.
nonisolated enum RegisterCardPreviewItemBuilder {
    static func make(
        snapshotItems: [PasteboardItemSnapshot],
        metadata: LocalRegisterMetadata?,
        missingReferences: [MissingFileReference],
        missingFileNames: [String],
        fallbackText: String?
    ) -> [RegisterCardPreviewItem] {
        guard !snapshotItems.isEmpty else {
            return fallbackText.map { [.text($0)] } ?? []
        }
        let indexedFiles = (metadata?.files ?? []).enumerated().map {
            (index: $0.offset, file: $0.element)
        }
        let missingIndices = Set(missingReferences.map(\.index))
        var items: [RegisterCardPreviewItem] = []
        for (itemIndex, item) in snapshotItems.enumerated() {
            items.append(
                contentsOf: previewItems(
                    for: item,
                    itemIndex: itemIndex,
                    indexedFiles: indexedFiles,
                    missingIndices: missingIndices,
                    missingFileNames: missingFileNames
                )
            )
        }
        return items
    }

    private static func previewItems(
        for item: PasteboardItemSnapshot,
        itemIndex: Int,
        indexedFiles: [(index: Int, file: FileReferenceMetadata)],
        missingIndices: Set<Int>,
        missingFileNames: [String]
    ) -> [RegisterCardPreviewItem] {
        switch RegisterKindClassifier.kind(for: item) {
        case .text, nil:
            return [.text(item.plainTextFallback ?? "")]
        case .richText:
            let richText = item.richText ?? RichTextCodec.snapshot(for: item)
            return [
                .richText(
                    richText?.attributedStringData,
                    plainText: richText?.plainText ?? item.plainTextFallback ?? ""
                )
            ]
        case .link:
            let urlText =
                item.firstNonFileURL?.absoluteString
                ?? item.plainTextFallback?.trimmingCharacters(in: .whitespacesAndNewlines)
                ?? ""
            return [.link(urlText)]
        case .image:
            return [.image(item.data(forTypes: PasteboardTypeName.imageTypes))]
        case .files:
            return fileItems(
                for: item,
                itemIndex: itemIndex,
                indexedFiles: indexedFiles,
                missingIndices: missingIndices,
                missingFileNames: missingFileNames
            )
        }
    }

    private static func fileItems(
        for item: PasteboardItemSnapshot,
        itemIndex: Int,
        indexedFiles: [(index: Int, file: FileReferenceMetadata)],
        missingIndices: Set<Int>,
        missingFileNames: [String]
    ) -> [RegisterCardPreviewItem] {
        let occurrences = item.fileOccurrences(itemIndex: itemIndex)
        guard !occurrences.isEmpty else {
            let name = displayName(for: item.firstFileURL)
            let isMissing = missingFileNames.contains(name)
            return [
                .file(
                    name: name,
                    isZip: isZip(name),
                    isMissing: isMissing,
                    missingReferenceIndex: nil
                )
            ]
        }
        return occurrences.map { occurrence in
            let match = indexedFiles.first { indexed in
                indexed.file.itemIndex == occurrence.itemIndex
                    && indexed.file.representationIndex == occurrence.representationIndex
                    && indexed.file.elementIndex == occurrence.elementIndex
            }
            let name = match?.file.displayName ?? displayName(for: occurrence.url)
            let missingIndex = match.flatMap { indexed in
                missingIndices.contains(indexed.index) ? indexed.index : nil
            }
            let isMissing = missingIndex != nil || missingFileNames.contains(name)
            return .file(
                name: name,
                isZip: isZip(name),
                isMissing: isMissing,
                missingReferenceIndex: missingIndex
            )
        }
    }

    private static func displayName(for url: URL?) -> String {
        guard let url else { return "File" }
        let name = url.lastPathComponent
        return name.isEmpty || name == "/" ? "File" : name
    }

    private static func isZip(_ name: String) -> Bool {
        name.lowercased().hasSuffix(".zip")
    }
}
