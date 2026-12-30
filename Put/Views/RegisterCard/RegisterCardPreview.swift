import AppKit
import SwiftUI

/// Shared text metrics for how many preview lines fit in the card body.
enum PreviewTextMetrics {
    static let fontSize: CGFloat = 12
    static let verticalPadding: CGFloat = 10

    private static let font = NSFont.systemFont(ofSize: fontSize)
    static let lineHeight: CGFloat = NSLayoutManager().defaultLineHeight(for: font)

    static func maxLineCount(height: CGFloat) -> Int {
        // Use the bottom padding for one more line when it fits, so text reaches the last row.
        let availableHeight = height - verticalPadding
        guard availableHeight > 0 else { return 1 }
        return max(1, Int(floor(availableHeight / lineHeight)))
    }
}

/// Shared ruled-paper metrics so horizontal rules match the text line height.
enum RuledPaperMetrics {
    static let fontSize: CGFloat = 12
    static let horizontalPadding: CGFloat = 12
    static let verticalPadding: CGFloat = 10

    private static let font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)

    static let lineHeight: CGFloat = NSLayoutManager().defaultLineHeight(for: font)

    static let firstBaselineY: CGFloat = {
        let contentHeight = font.ascender - font.descender
        let leading = (lineHeight - contentHeight) / 2
        return verticalPadding + font.ascender + leading
    }()

    /// Small gap so text sits just above each rule instead of touching it.
    static let baselineClearance: CGFloat = 1.5

    static let firstRuleY: CGFloat = firstBaselineY + baselineClearance

    static func linePositions(height: CGFloat) -> [CGFloat] {
        var positions: [CGFloat] = []
        var y = firstRuleY
        while y < height + lineHeight {
            positions.append(y)
            y += lineHeight
        }
        return positions
    }
}

/// Body templates for the five Register kinds and mixed previews.
struct RegisterCardPreview: View {
    let register: RegisterSnapshot
    let metadata: RegisterCardMetadata
    var onLocate: ((Int) -> Void)?

    @ViewBuilder var body: some View {
        switch metadata.template {
        case .ruledPaper:
            ruledPaperPreview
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

    private var ruledPaperPreview: some View {
        GeometryReader { geometry in
            let maxLines = PreviewTextMetrics.maxLineCount(height: geometry.size.height)
            ZStack(alignment: .topLeading) {
                CardPalette.ruledPaper
                Path { path in
                    for y in RuledPaperMetrics.linePositions(height: geometry.size.height) {
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: geometry.size.width, y: y))
                    }
                }
                .stroke(Color.blue.opacity(0.13), lineWidth: 1)
                .clipped()
                Text(plainPreviewText)
                    .font(
                        .system(
                            size: RuledPaperMetrics.fontSize,
                            weight: .regular,
                            design: .monospaced
                        )
                    )
                    .foregroundStyle(Color.primary.opacity(0.82))
                    .lineLimit(maxLines)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.horizontal, RuledPaperMetrics.horizontalPadding)
                    .padding(.vertical, RuledPaperMetrics.verticalPadding)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var richTextPreview: some View {
        let preview = firstPreviewItem
        let data: Data?
        let fallback: String
        if case .richText(let richData, let plainText) = preview {
            data = richData
            fallback = plainText
        } else {
            data = nil
            fallback = plainPreviewText
        }
        return cleanBody { maxLines in
            Text(RegisterCardAttributedText.make(data: data, plainText: fallback))
                .font(.system(size: PreviewTextMetrics.fontSize))
                .foregroundStyle(Color.primary.opacity(0.84))
                .lineLimit(maxLines)
                .multilineTextAlignment(.leading)
        }
    }

    private var linkPreview: some View {
        let preview = firstPreviewItem
        let text: String
        if case .link(let linkText) = preview {
            text = linkText
        } else {
            text = plainPreviewText
        }
        return cleanBody { maxLines in
            Text(text)
                .font(.system(size: PreviewTextMetrics.fontSize, weight: .medium))
                .foregroundStyle(Color.primary.opacity(0.84))
                .lineLimit(maxLines)
                .multilineTextAlignment(.leading)
                .textSelection(.disabled)
        }
    }

    private var imagePreview: some View {
        let preview = firstPreviewItem
        var data: Data?
        if case .image(let imageData) = preview {
            data = imageData
        }
        return GeometryReader { geometry in
            ZStack {
                CardPalette.imageBackground
                if let data, let image = NSImage(data: data) {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                } else {
                    Image(systemName: "photo")
                        .font(.system(size: 28))
                        .foregroundStyle(Color.secondary.opacity(0.65))
                }
            }
        }
    }

    private func cleanBody<Content: View>(
        @ViewBuilder content: @escaping (Int) -> Content
    ) -> some View {
        GeometryReader { geometry in
            content(PreviewTextMetrics.maxLineCount(height: geometry.size.height))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.horizontal, RuledPaperMetrics.horizontalPadding)
                .padding(.vertical, PreviewTextMetrics.verticalPadding)
                .background(CardPalette.surface)
        }
    }

    private var firstPreviewItem: RegisterCardPreviewItem? {
        metadata.items.first
    }

    private var plainPreviewText: String {
        guard let first = metadata.items.first else { return register.text ?? "" }
        switch first {
        case .text(let text): return text
        case .richText(_, let plainText): return plainText
        case .link(let text): return text
        case .image, .file: return register.text ?? ""
        }
    }
}
