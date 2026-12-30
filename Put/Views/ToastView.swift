import SwiftUI

/// Liquid Glass toast with a sentence-case message and optional keycap hint.
struct ToastView: View {
    let spec: ToastSpec

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
    }

    var body: some View {
        content
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(shape)
            .background {
                shape
                    .fill(.clear)
                    .glassEffect(.regular, in: shape)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text(spec.accessibilityAnnouncement))
    }

    private var content: some View {
        VStack(spacing: 7) {
            Text(spec.message)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)
            if let keycap = spec.keycap {
                Text(keycap)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(
                        Color.primary.opacity(0.15),
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.4), lineWidth: 1)
                    )
            }
        }
    }
}
