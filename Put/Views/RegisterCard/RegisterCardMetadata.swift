import Foundation

/// Optional RegisterBin context shown on a card when Search results span more
/// than one RegisterBin. Supplied by the overlay; card rendering never reads
/// RegisterBin data itself.
nonisolated struct RegisterCardRegisterBinContext: Equatable, Sendable {
    var registerBinID: UUID
    var name: String
    var colorName: String?

    var palette: RegisterBinPalette? {
        colorName.flatMap(RegisterBinPalette.init(rawValue:))
    }
}

/// Pure card presentation metadata derived from a Register and its snapshot.
nonisolated struct RegisterCardMetadata: Equatable, Sendable {
    var kind: RegisterKind
    var template: RegisterCardTemplate
    var kindLabel: String
    var symbolName: String
    var footerText: String
    var items: [RegisterCardPreviewItem]
    var quickPasteBadge: String?
    var plainTextModifierGlyph: String?
    var plainProjectionCharacterCount: Int?
    var accessibilityLabel: String
    var isMultiItem: Bool
    var missingReferences: [MissingFileReference]
    var hasMissingReference: Bool
    var registerBinContext: RegisterCardRegisterBinContext?

    static func make(
        for register: RegisterSnapshot,
        quickPasteBadge: String? = nil,
        plainTextModifierGlyph: String? = nil,
        missingFileNames: [String] = [],
        missingReferences: [MissingFileReference] = [],
        registerBinContext: RegisterCardRegisterBinContext? = nil
    ) -> RegisterCardMetadata {
        let snapshot = register.capturedSnapshot
        let snapshotItems = snapshot?.items ?? []
        let itemCount = snapshot.map(\.items.count) ?? (register.text == nil ? 0 : 1)
        let kind = snapshot?.registerKind ?? register.kind
        let isMultiItem = itemCount > 1
        let allFiles = snapshot?.allItemsAreFiles == true
        let allImages = snapshot?.allItemsAreImages == true
        let metadata = register.localMetadata
        let fileCount = snapshot?.fileCount ?? 0
        let imageCount = snapshot?.imageCount ?? 0
        let firstFileName =
            metadata?.files.first?.displayName
            ?? snapshotItems.first?.firstFileURL?.lastPathComponent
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
            let multipleFiles = fileCount > 1
            baseLabel = multipleFiles ? "Files" : "File"
            if multipleFiles {
                baseSymbol = "book.pages"
            } else {
                baseSymbol = isZip ? "zipper.page" : "text.rectangle.page"
            }
        }

        let hasMissing = !missingFileNames.isEmpty || !missingReferences.isEmpty
        let kindLabel = hasMissing ? "Missing File" : baseLabel
        let symbolName = hasMissing ? "questionmark.text.page" : baseSymbol
        let projection = snapshot?.plainTextProjection ?? register.text
        let characterCount = projection?.count
        let footerText = Self.footerText(
            kind: kind,
            itemCount: itemCount,
            snapshot: snapshot,
            fileCount: fileCount,
            imageCount: imageCount,
            characterCount: characterCount ?? 0
        )

        let template: RegisterCardTemplate
        if allFiles, isMultiItem {
            template = .files
        } else if isMultiItem {
            template = .mixed
        } else {
            switch kind {
            case .text: template = .plainText
            case .richText: template = .richText
            case .link: template = .link
            case .image: template = .image
            case .files: template = .files
            }
        }

        let items = RegisterCardPreviewItemBuilder.make(
            snapshotItems: snapshotItems,
            metadata: metadata,
            missingReferences: missingReferences,
            missingFileNames: missingFileNames,
            fallbackText: register.text
        )
        let appName = register.sourceAppName ?? "Unknown app"
        let baseAccessibilityLabel = "\(kindLabel), \(footerText), \(appName)"
        let accessibilityLabel = registerBinContext.map {
            "\(baseAccessibilityLabel), \($0.name)"
        } ?? baseAccessibilityLabel
        return RegisterCardMetadata(
            kind: kind,
            template: template,
            kindLabel: kindLabel,
            symbolName: symbolName,
            footerText: footerText,
            items: items,
            quickPasteBadge: quickPasteBadge,
            plainTextModifierGlyph: kind == .text ? nil : plainTextModifierGlyph,
            plainProjectionCharacterCount: characterCount,
            accessibilityLabel: accessibilityLabel,
            isMultiItem: isMultiItem,
            missingReferences: missingReferences,
            hasMissingReference: hasMissing,
            registerBinContext: registerBinContext
        )
    }

    private static func footerText(
        kind: RegisterKind,
        itemCount: Int,
        snapshot: PasteboardSnapshot?,
        fileCount: Int,
        imageCount: Int,
        characterCount: Int
    ) -> String {
        if itemCount == 0 {
            return "\(characterCount) characters"
        }
        let allFiles = snapshot?.allItemsAreFiles == true
        let allImages = snapshot?.allItemsAreImages == true
        if allFiles {
            let count = max(fileCount, 1)
            return count == 1 ? "1 file" : "\(count) files"
        }
        if allImages {
            let count = max(imageCount, 1)
            return count == 1 ? "1 image" : "\(count) images"
        }
        if itemCount == 1 {
            switch kind {
            case .files:
                let count = max(fileCount, 1)
                return count == 1 ? "1 file" : "\(count) files"
            case .image:
                return "1 image"
            case .text, .richText, .link:
                return "\(characterCount) characters"
            }
        }
        return "\(itemCount) items"
    }
}
