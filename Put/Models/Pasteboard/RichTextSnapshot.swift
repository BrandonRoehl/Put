import AppKit
import Foundation

/// Codable rich-text payload stored with a rich pasteboard item.
nonisolated struct RichTextSnapshot: Codable, Equatable, Sendable {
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
