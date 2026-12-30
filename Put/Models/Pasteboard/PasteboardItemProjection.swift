import Foundation
import UniformTypeIdentifiers

nonisolated extension PasteboardItemSnapshot {
    var types: [String] {
        representations.map(\.type)
    }

    func data(forTypes types: [String]) -> Data? {
        for type in types {
            if let representation = representations.first(where: { $0.type == type }) {
                return representation.data
            }
        }
        return nil
    }

    var plainTextRepresentationString: String? {
        guard let data = data(forTypes: PasteboardTypeName.plainTextPriority) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    var plainTextFallback: String? {
        if let raw = plainTextRepresentationString {
            return raw
        }
        if let richText = richText {
            return richText.plainText
        }
        return RichTextCodec.plainTextFallback(for: self)
    }

    var fileURLs: [URL] {
        representations.flatMap { Self.fileURLs(in: $0) }
    }

    var firstFileURL: URL? {
        fileURLs.first
    }

    var firstNonFileURL: URL? {
        for type in PasteboardTypeName.nonFileURLTypes {
            guard let data = data(forTypes: [type]),
                let url = Self.parseURL(data),
                !url.isFileURL
            else {
                continue
            }
            return url
        }
        return nil
    }

    var kind: RegisterKind? {
        RegisterKindClassifier.kind(for: self)
    }

    var containsRichTextRepresentation: Bool {
        types.contains { PasteboardTypeName.allRichTextTypes.contains($0) }
    }

    var containsImageRepresentation: Bool {
        types.contains { type in
            PasteboardTypeName.imageTypes.contains(type)
                || UTType(type)?.conforms(to: .image) == true
        }
    }

    var hasFileData: Bool {
        types.contains { PasteboardTypeName.fileURLTypes.contains($0) }
    }

    var hasImageData: Bool {
        containsImageRepresentation
    }

    var containsInlineAttachments: Bool {
        RichTextCodec.containsInlineAttachments(in: self)
    }

    /// At most one plain string per item: file path, non-file URL, or text fallback.
    var projectedPlainText: String? {
        if let fileURL = firstFileURL {
            return fileURL.path
        }
        if let url = firstNonFileURL {
            return url.absoluteString
        }
        return plainTextFallback
    }

    static func parseURL(_ data: Data) -> URL? {
        if let raw = String(data: data, encoding: .utf8) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, let url = URL(string: trimmed) {
                return url
            }
        }
        guard
            let plist = try? PropertyListSerialization.propertyList(
                from: data,
                options: [],
                format: nil
            )
        else {
            return nil
        }
        if let raw = plist as? String {
            return URL(string: raw)
        }
        if let url = plist as? URL {
            return url
        }
        if let url = plist as? NSURL {
            return url as URL
        }
        return nil
    }

    static func parseFilenameList(_ data: Data) -> [String]? {
        guard
            let plist = try? PropertyListSerialization.propertyList(
                from: data,
                options: [],
                format: nil
            )
        else {
            return nil
        }
        return plist as? [String]
    }
}
