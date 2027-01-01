import AppKit
import CoreGraphics
import Foundation
import ImageIO
import SwiftUI

/// Decoded bitmap ready for SwiftUI rendering without doing image I/O in a view body.
///
/// `@unchecked Sendable` invariant: `CGImage` is immutable after creation and is
/// only read for rendering.
nonisolated struct DecodedRegisterImage: @unchecked Sendable {
    let cgImage: CGImage
}

/// App icon resolved off-main for SwiftUI rendering.
///
/// `@unchecked Sendable` invariant: the wrapped `NSImage` is immutable after
/// resolution. Source app lookup and tint drawing are serialized through
/// `SourceAppAppearanceResolver`, cache entries are lock-guarded, and consumers
/// only read the image for rendering. The icon is never resized or reconfigured.
nonisolated struct SendableSourceAppIcon: @unchecked Sendable {
    let image: NSImage
}

/// Pre-decoded compact preview item used by mixed Register cards.
nonisolated enum RegisterCardDecodedPreviewItem: Sendable {
    case text(String)
    case richText(AttributedString, plainText: String)
    case link(String)
    case image(DecodedRegisterImage?)
    case file(
        name: String,
        isZip: Bool,
        isMissing: Bool,
        missingReferenceIndex: Int?
    )
}

/// One full-size preview item with rich text already decoded off the main actor.
nonisolated enum RegisterPreviewContentItem: Sendable {
    case text(String)
    case richText(AttributedString, plainText: String)
    case link(String)
    case image(Data?)
    case file(
        name: String,
        isZip: Bool,
        isMissing: Bool,
        missingReferenceIndex: Int?
    )
}

/// Everything a Register card renders, derived off the main actor.
nonisolated struct RegisterCardPresentation: Sendable {
    let revision = UUID()
    var metadata: RegisterCardMetadata
    var missingReferences: [MissingFileReference]
    var sourceAppTint: SourceAppTint
    var sourceAppIcon: SendableSourceAppIcon
    var sourceAppName: String
    var captureTimeText: String
    var plainPreviewText: String
    var richText: AttributedString?
    var image: DecodedRegisterImage?
    var mixedItems: [RegisterCardDecodedPreviewItem]
    var previewItems: [RegisterPreviewContentItem]
}

/// A full Register snapshot paired with its derived card presentation.
nonisolated struct LoadedRegister: Sendable {
    var snapshot: RegisterSnapshot
    var presentation: RegisterCardPresentation
}

/// Builds card presentation data from a Register snapshot without touching UI state.
nonisolated enum RegisterCardPresentationBuilder {
    static let imageThumbnailMaxPixelSize = 512

    static func make(
        register: RegisterSnapshot,
        missingReferences: [MissingFileReference],
        now: Date = Date()
    ) -> LoadedRegister {
        buildPresentation(
            register: register,
            missingReferences: missingReferences,
            now: now,
            checkCancellation: {}
        )
    }

    static func makeCancellable(
        register: RegisterSnapshot,
        missingReferences: [MissingFileReference],
        now: Date = Date()
    ) throws -> LoadedRegister {
        try buildPresentation(
            register: register,
            missingReferences: missingReferences,
            now: now,
            checkCancellation: { try Task.checkCancellation() }
        )
    }

    private static func buildPresentation(
        register: RegisterSnapshot,
        missingReferences: [MissingFileReference],
        now: Date,
        checkCancellation: () throws -> Void
    ) rethrows -> LoadedRegister {
        try checkCancellation()
        let metadata = RegisterCardMetadata.make(
            for: register,
            missingReferences: missingReferences
        )
        try checkCancellation()
        let richText = decodedRichText(register: register, metadata: metadata)
        try checkCancellation()
        let image = decodedImage(metadata: metadata)
        try checkCancellation()
        let mixedItems = decodedMixedItems(metadata: metadata)
        try checkCancellation()
        let previewItems = decodedPreviewItems(
            metadata: metadata,
            singleRichText: richText
        )
        try checkCancellation()
        let sourceAppAppearance = SourceAppAppearanceResolver.resolve(
            forBundleID: register.sourceAppBundleID
        )
        let sourceAppName = register.sourceAppName ?? "Unknown app"
        try checkCancellation()
        return LoadedRegister(
            snapshot: register,
            presentation: RegisterCardPresentation(
                metadata: metadata,
                missingReferences: missingReferences,
                sourceAppTint: sourceAppAppearance.tint,
                sourceAppIcon: sourceAppAppearance.icon,
                sourceAppName: sourceAppName,
                captureTimeText: RelativeCaptureTime.text(
                    for: register.captureTime,
                    relativeTo: now
                ),
                plainPreviewText: plainPreviewText(register: register, metadata: metadata),
                richText: richText,
                image: image,
                mixedItems: mixedItems,
                previewItems: previewItems
            )
        )
    }

    private static func decodedPreviewItems(
        metadata: RegisterCardMetadata,
        singleRichText: AttributedString?
    ) -> [RegisterPreviewContentItem] {
        metadata.items.map { item in
            switch item {
            case .text(let text):
                return .text(text)
            case .richText(let data, let plainText):
                let attributed =
                    singleRichText
                    ?? RegisterCardAttributedText.make(data: data, plainText: plainText)
                return .richText(attributed, plainText: plainText)
            case .link(let text):
                return .link(text)
            case .image(let data):
                return .image(data)
            case .file(let name, let isZip, let isMissing, let missingReferenceIndex):
                return .file(
                    name: name,
                    isZip: isZip,
                    isMissing: isMissing,
                    missingReferenceIndex: missingReferenceIndex
                )
            }
        }
    }

    private static func decodedRichText(
        register: RegisterSnapshot,
        metadata: RegisterCardMetadata
    ) -> AttributedString? {
        guard metadata.template == .richText else { return nil }
        guard case .richText(let data, let plainText) = metadata.items.first else {
            return AttributedString(plainPreviewText(register: register, metadata: metadata))
        }
        return RegisterCardAttributedText.make(data: data, plainText: plainText)
    }

    static func plainPreviewText(
        register: RegisterSnapshot,
        metadata: RegisterCardMetadata
    ) -> String {
        guard let first = metadata.items.first else { return register.text ?? "" }
        switch first {
        case .text(let text): return text
        case .richText(_, let plainText): return plainText
        case .link(let text): return text
        case .image, .file: return register.text ?? ""
        }
    }

    private static func decodedImage(metadata: RegisterCardMetadata) -> DecodedRegisterImage? {
        guard metadata.template == .image else { return nil }
        guard case .image(let data) = metadata.items.first else { return nil }
        return decodeImage(data)
    }

    private static func decodedMixedItems(
        metadata: RegisterCardMetadata
    ) -> [RegisterCardDecodedPreviewItem] {
        guard metadata.template == .mixed else { return [] }
        return mixedSourceItems(metadata: metadata).map { item in
            switch item {
            case .text(let text):
                return .text(text)
            case .richText(let data, let plainText):
                return .richText(
                    RegisterCardAttributedText.make(data: data, plainText: plainText),
                    plainText: plainText
                )
            case .link(let text):
                return .link(text)
            case .image(let data):
                return .image(decodeImage(data))
            case .file(let name, let isZip, let isMissing, let missingReferenceIndex):
                return .file(
                    name: name,
                    isZip: isZip,
                    isMissing: isMissing,
                    missingReferenceIndex: missingReferenceIndex
                )
            }
        }
    }

    static func mixedSourceItems(
        metadata: RegisterCardMetadata
    ) -> [RegisterCardPreviewItem] {
        guard metadata.hasMissingReference else {
            return Array(metadata.items.prefix(2))
        }
        let missing = metadata.items.filter { item in
            if case .file(_, _, true, _) = item { return true }
            return false
        }
        guard !missing.isEmpty else { return Array(metadata.items.prefix(2)) }
        return Array((missing + metadata.items.filter { !missing.contains($0) }).prefix(2))
    }

    static func decodeImage(
        _ data: Data?,
        maxPixelSize: Int = imageThumbnailMaxPixelSize
    ) -> DecodedRegisterImage? {
        guard let data, let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        if let image = CGImageSourceCreateThumbnailAtIndex(
            source,
            0,
            options as CFDictionary
        ) {
            return DecodedRegisterImage(cgImage: image)
        }
        if let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            return DecodedRegisterImage(cgImage: image)
        }
        return nil
    }

    /// Structured off-MainActor image decode for view-owned tasks. The caller
    /// remains responsible for cancelling its SwiftUI `.task(id:)` lifecycle.
    @concurrent
    static func decodeImageAsync(
        _ data: Data?,
        maxPixelSize: Int = imageThumbnailMaxPixelSize
    ) async -> DecodedRegisterImage? {
        guard !Task.isCancelled else { return nil }
        let decoded = decodeImage(data, maxPixelSize: maxPixelSize)
        return Task.isCancelled ? nil : decoded
    }
}
