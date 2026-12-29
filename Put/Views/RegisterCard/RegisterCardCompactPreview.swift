import AppKit
import SwiftUI

/// Compact stacked preview row for a mixed multi-item Register.
struct RegisterCardCompactPreview: View {
    let item: RegisterCardPreviewItem
    var onLocate: ((Int) -> Void)?

    @ViewBuilder var body: some View {
        switch item {
        case .text(let text):
            Text(text)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Color.primary.opacity(0.8))
                .lineLimit(2)
        case .richText(let data, let plainText):
            Text(RegisterCardAttributedText.make(data: data, plainText: plainText))
                .font(.system(size: 11))
                .foregroundStyle(Color.primary.opacity(0.8))
                .lineLimit(2)
        case .link(let text):
            HStack(spacing: 5) {
                Image(systemName: "link")
                    .font(.system(size: 10, weight: .semibold))
                Text(text)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(2)
            }
            .foregroundStyle(Color.primary.opacity(0.8))
        case .image(let data):
            if let data, let image = NSImage(data: data) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 22))
                    .foregroundStyle(Color.secondary.opacity(0.65))
            }
        case .file(let name, let isZip, let isMissing, let missingReferenceIndex):
            HStack(spacing: 5) {
                Image(
                    systemName: isMissing
                        ? "exclamationmark.triangle.fill"
                        : (isZip ? "zipper.page" : "text.rectangle.page")
                )
                .font(.system(size: 10, weight: .medium))
                Text(name)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(2)
                if isMissing, let missingReferenceIndex, let onLocate {
                    LocateButton { onLocate(missingReferenceIndex) }
                }
            }
            .foregroundStyle(isMissing ? Color.orange : Color.primary.opacity(0.8))
        }
    }
}
