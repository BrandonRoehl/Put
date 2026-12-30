import SwiftUI

/// One full-size item inside the Register preview popover.
struct RegisterPreviewItemView: View {
    let item: RegisterPreviewContentItem
    let fontScale: CGFloat
    let onLocate: ((Int) -> Void)?

    private var fontSize: CGFloat {
        14 * fontScale
    }

    var body: some View {
        switch item {
        case .text(let text):
            Text(text.isEmpty ? " " : text)
                .font(.system(size: fontSize, design: .monospaced))
                .foregroundStyle(Color.primary.opacity(0.86))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .richText(let attributed, _):
            Text(attributed)
                .font(.system(size: fontSize))
                .foregroundStyle(Color.primary.opacity(0.86))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .link(let urlText):
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "link")
                    .font(.system(size: 13 * fontScale, weight: .semibold))
                    .padding(.top, 2)
                Text(urlText)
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
                fontSize: fontSize,
                iconFontSize: fontSize,
                spacing: 8,
                horizontalPadding: 8,
                verticalPadding: 6,
                cornerRadius: 8,
                lineLimit: nil,
                alignment: .firstTextBaseline,
                foregroundOpacity: 0.82,
                spacerMinLength: 8,
                isSelectable: true
            )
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
            let decoded = await Task.detached(priority: .userInitiated) {
                RegisterCardPresentationBuilder.decodeImage(
                    data,
                    maxPixelSize: RegisterPreviewLayout.maximumImagePixelSize
                )
            }.value
            guard !Task.isCancelled else { return }
            image = decoded
        }
    }
}
