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

/// Ruled-paper metrics derived from the current scaled preview font size.
struct RuledPaperMetrics {
    static let horizontalPadding: CGFloat = 12
    static let verticalPadding: CGFloat = PreviewTextMetrics.verticalPadding

    /// Small gap so text sits just above each rule instead of touching it.
    static let baselineClearance: CGFloat = 1.5

    let fontSize: CGFloat
    let lineHeight: CGFloat
    let firstBaselineY: CGFloat
    let firstRuleY: CGFloat

    init(fontSize: CGFloat) {
        self.fontSize = fontSize
        let font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        let lineHeight = NSLayoutManager().defaultLineHeight(for: font)
        self.lineHeight = lineHeight
        let contentHeight = font.ascender - font.descender
        let leading = (lineHeight - contentHeight) / 2
        firstBaselineY = Self.verticalPadding + font.ascender + leading
        firstRuleY = firstBaselineY + Self.baselineClearance
    }

    func linePositions(height: CGFloat) -> [CGFloat] {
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

    private var previewFontSize: CGFloat {
        PreviewTextMetrics.baseFontSize * SystemTextSize.shared.scale
    }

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
            let metrics = RuledPaperMetrics(fontSize: previewFontSize)
            let maxLines = PreviewTextMetrics.maxLineCount(
                height: geometry.size.height,
                lineHeight: metrics.lineHeight
            )
            ZStack(alignment: .topLeading) {
                CardPalette.ruledPaper
                Path { path in
                    for y in metrics.linePositions(height: geometry.size.height) {
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: geometry.size.width, y: y))
                    }
                }
                .stroke(Color.blue.opacity(0.13), lineWidth: 1)
                .clipped()
                Text(plainPreviewText)
                    .font(
                        .system(
                            size: metrics.fontSize,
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
                .font(.system(size: previewFontSize))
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
                .font(.system(size: previewFontSize, weight: .medium))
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
        let lineHeight = PreviewTextMetrics.lineHeight(forFontSize: previewFontSize)
        return GeometryReader { geometry in
            content(
                PreviewTextMetrics.maxLineCount(
                    height: geometry.size.height,
                    lineHeight: lineHeight
                )
            )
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
