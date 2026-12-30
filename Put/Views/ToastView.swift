import SwiftUI

/// Liquid Glass toast with a sentence-case message and optional keycap hint.
struct ToastView: View {
    let spec: ToastSpec

    var body: some View {
        HStack(spacing: 10) {
            Text(spec.message)
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            if let keycap = spec.keycap {
                Text(keycap)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(maxWidth: 420)
        .glassEffect(.regular, in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(spec.accessibilityAnnouncement))
    }
}
