import SwiftUI

/// One full-size item inside the Register preview popover.
struct RegisterPreviewItemView: View {
    let item: RegisterCardPreviewItem
    let onLocate: ((Int) -> Void)?

    var body: some View {
        switch item {
        case .text(let text):
            Text(text.isEmpty ? " " : text)
                .font(.system(size: 14, design: .monospaced))
                .foregroundStyle(Color.primary.opacity(0.86))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .richText(let data, let plainText):
            Text(RegisterCardAttributedText.make(data: data, plainText: plainText))
                .font(.system(size: 14))
                .foregroundStyle(Color.primary.opacity(0.86))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .link(let urlText):
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "link")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.top, 2)
                Text(urlText)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.primary.opacity(0.86))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .image(let data):
            RegisterPreviewImageView(data: data)
        case .file(let name, let isZip, let isMissing, let missingReferenceIndex):
            fileRow(
                name: name,
                isZip: isZip,
                isMissing: isMissing,
                missingReferenceIndex: missingReferenceIndex
            )
        }
    }

    private func fileRow(
        name: String,
        isZip: Bool,
        isMissing: Bool,
        missingReferenceIndex: Int?
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(
                systemName: isMissing
                    ? "exclamationmark.triangle.fill"
                    : (isZip ? "zipper.page" : "text.rectangle.page")
            )
            .font(.system(size: 14, weight: .medium))
            Text(name)
                .font(.system(size: 14, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if isMissing, let missingReferenceIndex, let onLocate {
                LocateButton { onLocate(missingReferenceIndex) }
            }
        }
        .foregroundStyle(isMissing ? Color.orange : Color.primary.opacity(0.82))
        .padding(.horizontal, isMissing ? 8 : 0)
        .padding(.vertical, isMissing ? 6 : 0)
        .background(
            isMissing ? Color.orange.opacity(0.12) : Color.clear,
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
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
