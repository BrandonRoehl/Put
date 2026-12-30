import AppKit
import SwiftUI

/// Shared text metrics for how many preview lines fit in the card body.
enum PreviewTextMetrics {
    static let baseFontSize: CGFloat = 12
    static let verticalPadding: CGFloat = 10

    static func lineHeight(forFontSize fontSize: CGFloat) -> CGFloat {
        let font = NSFont.systemFont(ofSize: fontSize)
        return NSLayoutManager().defaultLineHeight(for: font)
    }

    static func maxLineCount(height: CGFloat, lineHeight: CGFloat) -> Int {
        // Use the bottom padding for one more line when it fits, so text reaches the last row.
        let availableHeight = height - verticalPadding
        guard availableHeight > 0 else { return 1 }
        return max(1, Int(floor(availableHeight / lineHeight)))
    }
}

/// Body templates for the five Register kinds and mixed previews.
struct RegisterCardPreview: View {
    let presentation: RegisterCardPresentation
    var onLocate: ((Int) -> Void)?

    var metadata: RegisterCardMetadata {
        presentation.metadata
    }

    private var previewFontSize: CGFloat {
        PreviewTextMetrics.baseFontSize * SystemTextSize.shared.scale
    }

    @ViewBuilder var body: some View {
        switch metadata.template {
        case .plainText:
            cleanBody { maxLines in
                Text(presentation.plainPreviewText)
                    .font(.system(size: previewFontSize, design: .monospaced))
                    .lineLimit(maxLines)
            }
        case .richText:
            richTextPreview
        case .link:
            linkPreview
        case .image:
            imagePreview
        case .files:
            filesPreview
        case .mixed:
            mixedPreview
        }
    }

    private var richTextPreview: some View {
        cleanBody { maxLines in
            Text(presentation.richText ?? AttributedString(presentation.plainPreviewText))
                .font(.system(size: previewFontSize))
                .lineLimit(maxLines)
                .multilineTextAlignment(.leading)
        }
    }

    private var linkPreview: some View {
        let text: String
        if case .link(let linkText) = metadata.items.first {
            text = linkText
        } else {
            text = presentation.plainPreviewText
        }
        return cleanBody { maxLines in
            Text(text)
                .font(.system(size: previewFontSize, weight: .medium))
                .lineLimit(maxLines)
                .multilineTextAlignment(.leading)
                .textSelection(.disabled)
        }
    }

    private var imagePreview: some View {
        GeometryReader { geometry in
            ZStack {
                if let image = presentation.image {
                    Image(decorative: image.cgImage, scale: 1)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                } else {
                    Image(systemName: "photo")
                        .font(.system(size: 28))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func cleanBody<Content: View>(
        @ViewBuilder content: @escaping (Int) -> Content
    ) -> some View {
        let lineHeight = PreviewTextMetrics.lineHeight(forFontSize: previewFontSize)
        return GeometryReader { geometry in
            content(
                PreviewTextMetrics.maxLineCount(
                    height: geometry.size.height,
                    lineHeight: lineHeight
                )
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 12)
            .padding(.vertical, PreviewTextMetrics.verticalPadding)
        }
    }
}
