import AppKit
import Foundation

/// Codable rich-text payload stored with a rich pasteboard item.
struct RichTextSnapshot: Codable, Equatable, Sendable {
    var attributedStringData: Data?
    var rtfData: Data?
    var htmlData: Data?
    var plainText: String
    var hasInlineAttachments: Bool

    init(
        attributedStringData: Data? = nil,
        rtfData: Data? = nil,
        htmlData: Data? = nil,
        plainText: String = "",
        hasInlineAttachments: Bool = false
    ) {
        self.attributedStringData = attributedStringData
        self.rtfData = rtfData
        self.htmlData = htmlData
        self.plainText = plainText
        self.hasInlineAttachments = hasInlineAttachments
    }

    var decodedAttributedString: NSAttributedString? {
        guard let attributedStringData else { return nil }
        return RichTextCodec.decodeAttributedString(from: attributedStringData)
    }
}

/// Encodes, decodes, and inspects attributed strings without touching the pasteboard.
enum RichTextCodec {
    static func snapshot(for item: PasteboardItemSnapshot) -> RichTextSnapshot? {
        guard let representation = richestRepresentation(in: item) else { return nil }
        let rawPlainText = item.plainTextRepresentationString
        let parsed = decode(representation.data, kind: representation.kind)
        let fallback = rawPlainText ?? parsed?.string ?? ""
        let attributed = parsed ?? NSAttributedString(string: fallback)
        let hasAttachments = containsInlineAttachments(in: attributed)
        let attributedData = encodeAttributed(attributed, hasAttachments: hasAttachments)
        let rawRTF = item.data(forTypes: PasteboardTypeName.rtfTypes)
        let rawHTML = item.data(forTypes: PasteboardTypeName.htmlTypes)
        return RichTextSnapshot(
            attributedStringData: attributedData,
            rtfData: rawRTF ?? encode(attributed, type: .rtf),
            htmlData: rawHTML ?? encode(attributed, type: .html),
            plainText: fallback,
            hasInlineAttachments: hasAttachments
        )
    }

    static func plainTextFallback(for item: PasteboardItemSnapshot) -> String? {
        guard let representation = richestRepresentation(in: item) else { return nil }
        return decode(representation.data, kind: representation.kind)?.string
    }

    static func containsInlineAttachments(in item: PasteboardItemSnapshot) -> Bool {
        if let richText = item.richText {
            return richText.hasInlineAttachments
        }
        guard let representation = richestRepresentation(in: item),
            let attributed = decode(representation.data, kind: representation.kind)
        else {
            return false
        }
        return containsInlineAttachments(in: attributed)
    }

    static func containsInlineAttachments(in attributed: NSAttributedString) -> Bool {
        var found = false
        attributed.enumerateAttribute(
            .attachment,
            in: NSRange(location: 0, length: attributed.length)
        ) { value, _, stop in
            guard value is NSTextAttachment else { return }
            found = true
            stop.pointee = true
        }
        return found
    }

    static func decodeAttributedString(from data: Data) -> NSAttributedString? {
        for kind in RichTextKind.allCases {
            if let decoded = decode(data, kind: kind) {
                return decoded
            }
        }
        return nil
    }

    static func encodeAttributed(
        _ attributed: NSAttributedString,
        hasAttachments: Bool
    ) -> Data? {
        encode(attributed, type: hasAttachments ? .rtfd : .rtf)
    }

    static func encode(
        _ attributed: NSAttributedString,
        type: NSAttributedString.DocumentType
    ) -> Data? {
        let range = NSRange(location: 0, length: attributed.length)
        return try? attributed.data(
            from: range,
            documentAttributes: [.documentType: type]
        )
    }

    private static func richestRepresentation(
        in item: PasteboardItemSnapshot
    ) -> (data: Data, kind: RichTextKind)? {
        for kind in RichTextKind.allCases {
            let types = types(for: kind)
            if let data = item.data(forTypes: types) {
                return (data, kind)
            }
        }
        return nil
    }

    private static func decode(_ data: Data, kind: RichTextKind) -> NSAttributedString? {
        let documentType = kind.documentType
        var options: [NSAttributedString.DocumentReadingOptionKey: Any] = [
            .documentType: documentType
        ]
        if kind == .html {
            options[.characterEncoding] = String.Encoding.utf8.rawValue
        }
        if let decoded = try? NSAttributedString(
            data: data,
            options: options,
            documentAttributes: nil
        ) {
            return decoded
        }
        if kind == .rtfd {
            return try? NSAttributedString(
                data: data,
                options: [.documentType: NSAttributedString.DocumentType.rtf],
                documentAttributes: nil
            )
        }
        return nil
    }

    private static func types(for kind: RichTextKind) -> [String] {
        switch kind {
        case .rtfd: PasteboardTypeName.rtfdTypes
        case .rtf: PasteboardTypeName.rtfTypes
        case .html: PasteboardTypeName.htmlTypes
        }
    }
}

private enum RichTextKind: CaseIterable {
    case rtfd
    case rtf
    case html

    var documentType: NSAttributedString.DocumentType {
        switch self {
        case .rtfd: .rtfd
        case .rtf: .rtf
        case .html: .html
        }
    }
}
