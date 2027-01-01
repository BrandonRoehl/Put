import SwiftUI

/// One full-size item inside the Register preview popover.
struct RegisterPreviewItemView: View {
    let item: RegisterPreviewContentItem
    let fontScale: CGFloat
    let onLocate: ((Int) -> Void)?
    var highlightQuery: String = ""
    var highlightRevision: UUID? = nil

    private var fontSize: CGFloat {
        14 * fontScale
    }

    var body: some View {
        switch item {
        case .text(let text):
            RegisterPreviewTextLine(
                text: .plain(text.isEmpty ? " " : text),
                fontSize: fontSize,
                isMonospaced: true
            )
        case .richText(let attributed, _):
            RegisterPreviewTextLine(
                text: .rich(attributed),
                fontSize: fontSize,
                isMonospaced: false
            )
        case .link(let urlText):
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "link")
                    .font(.system(size: 13 * fontScale, weight: .semibold))
                    .padding(.top, 2)
                Group {
                    if let highlightRevision {
                        RegisterSearchHighlightText(
                            input: .plain(urlText),
                            query: highlightQuery,
                            revision: highlightRevision
                        )
                    } else {
                        Text(verbatim: urlText)
                    }
                }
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
                highlightQuery: highlightQuery,
                highlightRevision: highlightRevision
            )
        }
    }
}

/// A whole unsearched text item or one visible line in a searched preview.
struct RegisterPreviewTextLine: View {
    let text: RegisterSearchText
    let fontSize: CGFloat
    let isMonospaced: Bool
    var highlightQuery: String = ""
    var highlightRevision: UUID? = nil
    var highlightContext: RegisterSearchTextContext? = nil

    var body: some View {
        Group {
            if let highlightRevision {
                RegisterSearchHighlightText(
                    input: text,
                    query: highlightQuery,
                    revision: highlightRevision,
                    textContext: highlightContext
                )
            } else {
                switch text {
                case .plain(let value): Text(verbatim: value)
                case .rich(let value): Text(value)
                }
            }
        }
        .font(.system(size: fontSize, design: isMonospaced ? .monospaced : .default))
        .foregroundStyle(Color.primary.opacity(0.86))
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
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
