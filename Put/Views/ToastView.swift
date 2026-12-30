import SwiftUI

/// Liquid Glass toast with a sentence-case message and optional keycap hint.
struct ToastView: View {
    let spec: ToastSpec

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
    }

    var body: some View {
        content
            .padding(.horizontal, ToastLayout.horizontalPadding)
            .padding(.vertical, ToastLayout.verticalPadding)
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
        VStack(spacing: ToastLayout.contentSpacing) {
            Text(spec.message)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)
            if let keycap = spec.keycap {
                Text(keycap)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, ToastLayout.keycapHorizontalPadding)
                    .padding(.vertical, ToastLayout.keycapVerticalPadding)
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
