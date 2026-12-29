import SwiftUI

extension RegisterCardPreview {
    var filesPreview: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(metadata.items.enumerated()), id: \.offset) { _, item in
                    if case .file(
                        let name,
                        let isZip,
                        let isMissing,
                        let missingReferenceIndex
                    ) = item {
                        fileRow(
                            name: name,
                            isZip: isZip,
                            isMissing: isMissing,
                            missingReferenceIndex: missingReferenceIndex
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
        }
        .background(CardPalette.surface)
    }

    var mixedPreview: some View {
        ZStack(alignment: .topLeading) {
            CardPalette.mixedBackground
            ForEach(Array(mixedItems.enumerated()), id: \.offset) { index, item in
                RegisterCardCompactPreview(item: item, onLocate: onLocate)
                    .padding(9)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(CardPalette.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .shadow(color: .black.opacity(0.08), radius: 2, y: 1)
                    .padding(.top, CGFloat(index) * 14)
                    .padding(.leading, CGFloat(index) * 12)
                    .padding(.trailing, CGFloat(index) * 4)
                    .padding(.bottom, CGFloat(index) * 4)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var mixedItems: [RegisterCardPreviewItem] {
        guard metadata.hasMissingReference else {
            return Array(metadata.items.prefix(2))
        }
        let missing = metadata.items.filter { item in
            if case .file(_, _, true, _) = item { return true }
            return false
        }
        guard !missing.isEmpty else { return Array(metadata.items.prefix(2)) }
        return Array((missing + metadata.items.filter { !missing.contains($0) }).prefix(2))
    }

    private func fileRow(
        name: String,
        isZip: Bool,
        isMissing: Bool,
        missingReferenceIndex: Int?
    ) -> some View {
        HStack(spacing: 6) {
            Image(
                systemName: isMissing
                    ? "exclamationmark.triangle.fill"
                    : (isZip ? "zipper.page" : "text.rectangle.page")
            )
            .font(.system(size: 12, weight: .medium))
            Text(name)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
            Spacer(minLength: 0)
            if isMissing, let missingReferenceIndex, let onLocate {
                LocateButton { onLocate(missingReferenceIndex) }
            }
        }
        .foregroundStyle(isMissing ? Color.orange : Color.primary.opacity(0.78))
        .padding(.horizontal, isMissing ? 6 : 0)
        .padding(.vertical, isMissing ? 4 : 0)
        .background(
            isMissing ? Color.orange.opacity(0.12) : Color.clear,
            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
        )
    }

}

struct LocateButton: View {
    let action: () -> Void

    var body: some View {
        Button("Locate…", action: action)
            .buttonStyle(.plain)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Color.orange, in: Capsule())
    }
}
