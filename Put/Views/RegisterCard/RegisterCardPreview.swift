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

/// Positions the rules just below the baselines of the monospaced preview text.
struct RuledPaperMetrics {
    let lineHeight: CGFloat
    let firstRuleY: CGFloat

    init(fontSize: CGFloat) {
        let font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        lineHeight = NSLayoutManager().defaultLineHeight(for: font)
        let leading = (lineHeight - (font.ascender - font.descender)) / 2
        firstRuleY = PreviewTextMetrics.verticalPadding + font.ascender + leading + 1.5
    }

    func linePositions(height: CGFloat) -> [CGFloat] {
        var positions: [CGFloat] = []
        var y = firstRuleY
        while y < height {
            positions.append(y)
            y += lineHeight
        }
        return positions
    }
}

/// Body templates for the five Register kinds and mixed previews.
struct RegisterCardPreview: View {
    let presentation: RegisterCardPresentation
    var onLocate: ((Int) -> Void)?
    var highlightQuery: String = ""

    /// About one monospaced line before the first match in a card preview.
    static let highlightLeadInCharacters = 26

    var metadata: RegisterCardMetadata {
        presentation.metadata
    }

    private var previewFontSize: CGFloat {
        PreviewTextMetrics.baseFontSize * SystemTextSize.shared.scale
    }

    @ViewBuilder var body: some View {
        switch metadata.template {
        case .plainText:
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
                Path { path in
                    for y in metrics.linePositions(height: geometry.size.height) {
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: geometry.size.width, y: y))
                    }
                }
                .stroke(Color.blue.opacity(0.13), lineWidth: 1)
                Text(
                    SearchMatchHighlight.highlightedExcerpt(
                        presentation.plainPreviewText,
                        query: highlightQuery,
                        leadInCharacters: Self.highlightLeadInCharacters
                    )
                )
                .font(.system(size: previewFontSize, design: .monospaced))
                .lineLimit(maxLines)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, PreviewTextMetrics.verticalPadding)
            }
        }
    }

    private var richTextPreview: some View {
        cleanBody { maxLines in
            let base = presentation.richText
                ?? AttributedString(presentation.plainPreviewText)
            Text(
                SearchMatchHighlight.highlightedRichText(
                    base,
                    query: highlightQuery,
                    leadInCharacters: Self.highlightLeadInCharacters
                )
            )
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
            Text(
                SearchMatchHighlight.highlightedExcerpt(
                    text,
                    query: highlightQuery,
                    leadInCharacters: Self.highlightLeadInCharacters
                )
            )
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
