import Foundation
import UniformTypeIdentifiers

extension PasteboardItemSnapshot {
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
        var urls: [URL] = []
        for representation in representations {
            if PasteboardTypeName.fileURLTypes.contains(representation.type) {
                if let url = Self.parseURL(representation.data), url.isFileURL {
                    urls.append(url)
                } else if representation.type == PasteboardTypeName.legacyFilenames,
                    let paths = Self.parseFilenameList(representation.data)
                {
                    urls.append(contentsOf: paths.map { URL(fileURLWithPath: $0) })
                } else if let text = String(data: representation.data, encoding: .utf8),
                    text.hasPrefix("/")
                {
                    urls.append(URL(fileURLWithPath: text))
                }
            } else if PasteboardTypeName.nonFileURLTypes.contains(representation.type),
                let url = Self.parseURL(representation.data), url.isFileURL
            {
                urls.append(url)
            }
        }
        return urls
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

    private static func parseURL(_ data: Data) -> URL? {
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

    private static func parseFilenameList(_ data: Data) -> [String]? {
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
