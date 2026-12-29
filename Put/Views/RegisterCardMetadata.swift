import Foundation

enum RegisterCardTemplate: Equatable, Sendable {
    case ruledPaper
    case richText
    case link
    case image
    case files
    case mixed
}

enum RegisterCardPreviewItem: Equatable, Sendable {
    case text(String)
    case richText(Data?, plainText: String)
    case link(String)
    case image(Data?)
    case file(name: String, isZip: Bool)
}

/// Pure card presentation metadata derived from a Register and its snapshot.
struct RegisterCardMetadata: Equatable, Sendable {
    var kind: RegisterKind
    var template: RegisterCardTemplate
    var kindLabel: String
    var symbolName: String
    var footerText: String
    var items: [RegisterCardPreviewItem]
    var plainTextModifierGlyph: String?
    var plainProjectionCharacterCount: Int?
    var accessibilityLabel: String
    var isMultiItem: Bool

    static func make(
        for register: RegisterSnapshot,
        plainTextModifierGlyph: String? = nil,
        missingFileNames: [String] = []
    ) -> RegisterCardMetadata {
        let snapshot = register.capturedSnapshot
        let snapshotItems = snapshot?.items ?? []
        let itemCount = snapshot.map(\.items.count) ?? (register.text == nil ? 0 : 1)
        let kind = snapshot?.registerKind ?? register.kind
        let isMultiItem = itemCount > 1
        let allFiles = snapshot?.allItemsAreFiles == true
        let allImages = snapshot?.allItemsAreImages == true
        let firstFileName = snapshotItems.first?.firstFileURL?.lastPathComponent
        let isZip = firstFileName?.lowercased().hasSuffix(".zip") == true

        let baseLabel: String
        let baseSymbol: String
        switch kind {
        case .text:
            baseLabel = "Text"
            baseSymbol = "text.page"
        case .richText:
            baseLabel = "Rich Text"
            baseSymbol = "richtext.page"
        case .link:
            baseLabel = "Link"
            baseSymbol = "link"
        case .image:
            baseLabel = "Image"
            baseSymbol = "photo"
        case .files:
            baseLabel = isMultiItem ? "Files" : "File"
            if isMultiItem {
                baseSymbol = "book.pages"
            } else {
                baseSymbol = isZip ? "zipper.page" : "text.rectangle.page"
            }
        }

        let hasMissing = !missingFileNames.isEmpty
        let kindLabel = hasMissing ? "Missing File" : baseLabel
        let symbolName = hasMissing ? "questionmark.text.page" : baseSymbol
        let projection = snapshot?.plainTextProjection ?? register.text
        let characterCount = projection?.count
        let footerText = Self.footerText(
            kind: kind,
            itemCount: itemCount,
            snapshot: snapshot,
            allFiles: allFiles,
            allImages: allImages,
            characterCount: characterCount ?? 0
        )

        let template: RegisterCardTemplate
        if allFiles, isMultiItem {
            template = .files
        } else if isMultiItem {
            template = .mixed
        } else {
            switch kind {
            case .text: template = .ruledPaper
            case .richText: template = .richText
            case .link: template = .link
            case .image: template = .image
            case .files: template = .files
            }
        }

        let items = previewItems(
            snapshotItems: snapshotItems,
            fallbackText: register.text
        )
        let appName = register.sourceAppName ?? "Unknown app"
        return RegisterCardMetadata(
            kind: kind,
            template: template,
            kindLabel: kindLabel,
            symbolName: symbolName,
            footerText: footerText,
            items: items,
            plainTextModifierGlyph: plainTextModifierGlyph,
            plainProjectionCharacterCount: characterCount,
            accessibilityLabel: "\(kindLabel), \(footerText), \(appName)",
            isMultiItem: isMultiItem
        )
    }

    private static func footerText(
        kind: RegisterKind,
        itemCount: Int,
        snapshot: PasteboardSnapshot?,
        allFiles: Bool,
        allImages: Bool,
        characterCount: Int
    ) -> String {
        if itemCount == 0 {
            return "\(characterCount) characters"
        }
        if itemCount == 1 {
            switch kind {
            case .files:
                return "1 file"
            case .image:
                return "1 image"
            case .text, .richText, .link:
                return "\(characterCount) characters"
            }
        }
        if allFiles {
            return "\(max(snapshot?.fileCount ?? 0, itemCount)) files"
        }
        if allImages {
            return "\(max(snapshot?.imageCount ?? 0, itemCount)) images"
        }
        return "\(itemCount) items"
    }

    private static func previewItems(
        snapshotItems: [PasteboardItemSnapshot],
        fallbackText: String?
    ) -> [RegisterCardPreviewItem] {
        guard !snapshotItems.isEmpty else {
            return fallbackText.map { [.text($0)] } ?? []
        }
        return snapshotItems.map { item in
            switch RegisterKindClassifier.kind(for: item) {
            case .text, nil:
                return .text(item.plainTextFallback ?? "")
            case .richText:
                let richText = item.richText ?? RichTextCodec.snapshot(for: item)
                return .richText(
                    richText?.attributedStringData,
                    plainText: richText?.plainText ?? item.plainTextFallback ?? ""
                )
            case .link:
                let urlText =
                    item.firstNonFileURL?.absoluteString
                    ?? item.plainTextFallback?.trimmingCharacters(in: .whitespacesAndNewlines)
                    ?? ""
                return .link(urlText)
            case .image:
                return .image(item.data(forTypes: PasteboardTypeName.imageTypes))
            case .files:
                let name = item.firstFileURL?.lastPathComponent ?? "File"
                return .file(name: name, isZip: name.lowercased().hasSuffix(".zip"))
            }
        }
    }
}
