import AppKit
import SwiftUI

/// Converts stored attributed data to SwiftUI text with a plain fallback.
enum RegisterCardAttributedText {
    static func make(data: Data?, plainText: String) -> AttributedString {
        if let data,
            let nsAttributed = RichTextCodec.decodeAttributedString(from: data),
            let attributed = try? AttributedString(nsAttributed, including: \.appKit)
        {
            return attributed
        }
        return AttributedString(plainText)
    }
}
