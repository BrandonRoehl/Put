import SwiftUI

/// Scroll anchor inside the full Register preview popover.
nonisolated struct RegisterPreviewScrollAnchor: Hashable, Sendable {
    let itemIndex: Int
    let lineIndex: Int?
}

/// One full-size item inside the Register preview popover.
struct RegisterPreviewItemView: View {
    let item: RegisterPreviewContentItem
    let fontScale: CGFloat
    let onLocate: ((Int) -> Void)?
    var highlightQuery: String = ""
    var itemIndex: Int = 0

    private var fontSize: CGFloat {
        14 * fontScale
    }

    var body: some View {
        switch item {
        case .text(let text):
            RegisterPreviewPlainTextLines(
                text: text,
                fontSize: fontSize,
                highlightQuery: highlightQuery,
                itemIndex: itemIndex
            )
        case .richText(let attributed, _):
            RegisterPreviewRichTextLines(
                attributed: attributed,
                fontSize: fontSize,
                highlightQuery: highlightQuery,
                itemIndex: itemIndex
            )
        case .link(let urlText):
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "link")
                    .font(.system(size: 13 * fontScale, weight: .semibold))
                    .padding(.top, 2)
                Text(
                    SearchMatchHighlight.highlighted(
                        urlText,
                        query: highlightQuery
                    )
                )
                .font(.system(size: fontSize, weight: .medium))
                .foregroundStyle(Color.primary.opacity(0.86))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .image(let data):
            RegisterPreviewImageView(data: data)
        case .file(let name, let isZip, let isMissing, let missingReferenceIndex):
            RegisterFileRow(
                name: name,
                isZip: isZip,
                isMissing: isMissing,
                missingReferenceIndex: missingReferenceIndex,
                onLocate: onLocate,
                style: .preview(fontSize: fontSize),
                highlightQuery: highlightQuery
            )
        }
    }
}

/// Line-by-line plain text so the preview can scroll to the first match line.
struct RegisterPreviewPlainTextLines: View {
    let text: String
    let fontSize: CGFloat
    let highlightQuery: String
    let itemIndex: Int

    var body: some View {
        if highlightQuery.isEmpty {
            Text(text.isEmpty ? " " : text)
                .font(.system(size: fontSize, design: .monospaced))
                .foregroundStyle(Color.primary.opacity(0.86))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            let lines = text.components(separatedBy: "\n")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                    Text(
                        SearchMatchHighlight.highlighted(
                            line.isEmpty ? " " : line,
                            query: highlightQuery
                        )
                    )
                    .font(.system(size: fontSize, design: .monospaced))
                    .foregroundStyle(Color.primary.opacity(0.86))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id(RegisterPreviewScrollAnchor(itemIndex: itemIndex, lineIndex: index))
                }
            }
        }
    }
}

/// Line-by-line rich text preserving attributes and highlighting Search matches.
struct RegisterPreviewRichTextLines: View {
    let attributed: AttributedString
    let fontSize: CGFloat
    let highlightQuery: String
    let itemIndex: Int

    var body: some View {
        if highlightQuery.isEmpty {
            Text(attributed)
                .font(.system(size: fontSize))
                .foregroundStyle(Color.primary.opacity(0.86))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            let lines = SearchMatchHighlight.attributedLines(attributed)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                    Text(
                        SearchMatchHighlight.highlightedRichText(
                            line,
                            query: highlightQuery,
                            leadInCharacters: nil
                        )
                    )
                    .font(.system(size: fontSize))
                    .foregroundStyle(Color.primary.opacity(0.86))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id(RegisterPreviewScrollAnchor(itemIndex: itemIndex, lineIndex: index))
                }
            }
        }
    }
}

private struct RegisterPreviewImageView: View {
    let data: Data?

    @State private var image: DecodedRegisterImage?

    var body: some View {
        Group {
            if let image {
                Image(decorative: image.cgImage, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(
                        CGSize(
                            width: image.cgImage.width,
                            height: image.cgImage.height
                        ),
                        contentMode: .fit
                    )
                    .frame(
                        maxWidth: .infinity,
                        maxHeight: RegisterPreviewLayout.maximumImageHeight
                    )
            } else if data != nil {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 40))
                    .foregroundStyle(Color.secondary.opacity(0.65))
                    .frame(maxWidth: .infinity, minHeight: 120)
            }
        }
        .frame(maxWidth: .infinity)
        .task(id: data) {
            guard let data else {
                image = nil
                return
            }
            let decoded = await RegisterCardPresentationBuilder.decodeImageAsync(
                data,
                maxPixelSize: RegisterPreviewLayout.maximumImagePixelSize
            )
            guard !Task.isCancelled else { return }
            image = decoded
        }
    }
}
