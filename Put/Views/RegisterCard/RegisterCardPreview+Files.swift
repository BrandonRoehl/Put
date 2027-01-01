import SwiftUI

extension RegisterCardPreview {
    var filesPreview: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 6) {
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
    }

    var mixedPreview: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(presentation.mixedItems.enumerated()), id: \.offset) { index, item in
                RegisterCardCompactPreview(
                        item: item,
                        onLocate: onLocate,
                        highlightQuery: highlightQuery,
                        highlightRevision: presentation.revision
                    )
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

    private func fileRow(
        name: String,
        isZip: Bool,
        isMissing: Bool,
        missingReferenceIndex: Int?
    ) -> some View {
        RegisterFileRow(
            name: name,
            isZip: isZip,
            isMissing: isMissing,
            missingReferenceIndex: missingReferenceIndex,
            onLocate: onLocate,
            highlightQuery: highlightQuery,
            highlightRevision: presentation.revision
        )
    }
}

struct LocateButton: View {
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button("Locate…", action: action)
            .buttonStyle(PressFeedbackButtonStyle(reduceMotion: reduceMotion))
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Color.black.opacity(0.9))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Color.orange, in: Capsule())
            .contentShape(Capsule())
            .help("Locate missing file")
    }
}
