import AppKit
import SwiftUI

/// Converts stored attributed data to SwiftUI text with a plain fallback.
nonisolated enum RegisterCardAttributedText {
    static func make(data: Data?, plainText: String) -> AttributedString {
        if let data,
            let nsAttributed = RichTextCodec.decodeAttributedString(from: data)
        {
            let preview = NSMutableAttributedString(attributedString: nsAttributed)
            preview.removeAttribute(
                .foregroundColor,
                range: NSRange(location: 0, length: preview.length)
            )
            if let attributed = try? AttributedString(preview, including: \.appKit) {
                return attributed
            }
        }
        return AttributedString(plainText)
    }
}
