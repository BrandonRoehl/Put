import SwiftUI

/// Compact stacked preview row for a mixed multi-item Register.
struct RegisterCardCompactPreview: View {
    let item: RegisterCardDecodedPreviewItem
    var onLocate: ((Int) -> Void)?
    var highlightQuery: String = ""
    let highlightRevision: UUID

    private static let highlightLeadInCharacters = 18

    @ViewBuilder var body: some View {
        switch item {
        case .text(let text):
            highlight(.plain(text))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Color.primary.opacity(0.8))
                .lineLimit(2)
        case .richText(let attributed, _):
            highlight(.rich(attributed))
                .font(.system(size: 11))
                .foregroundStyle(Color.primary.opacity(0.8))
                .lineLimit(2)
        case .link(let text):
            HStack(spacing: 5) {
                Image(systemName: "link")
                    .font(.system(size: 10, weight: .semibold))
                highlight(.plain(text))
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(2)
            }
            .foregroundStyle(Color.primary.opacity(0.8))
        case .image(let image):
            if let image {
                Image(decorative: image.cgImage, scale: 1)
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
            RegisterFileRow(
                name: name,
                isZip: isZip,
                isMissing: isMissing,
                missingReferenceIndex: missingReferenceIndex,
                onLocate: onLocate,
                style: .compact,
                highlightQuery: highlightQuery,
                highlightRevision: highlightRevision
            )
        }
    }

    private func highlight(_ input: RegisterSearchText) -> RegisterSearchHighlightText {
        RegisterSearchHighlightText(
            input: input,
            query: highlightQuery,
            revision: highlightRevision,
            characterLimit: 2 * RegisterCardPreview.maximumCharactersPerLine,
            leadInCharacters: Self.highlightLeadInCharacters
        )
    }
}
