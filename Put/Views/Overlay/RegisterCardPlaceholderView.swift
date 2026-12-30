import SwiftUI

/// Fixed-size static skeleton shown while a visible Register loads off-main.
struct RegisterCardPlaceholderView: View {
    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
    }

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(height: 62)
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
                    .frame(height: 12)
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
                    .frame(height: 12)
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
                    .frame(width: 120, height: 12)
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(CardPalette.surface)
            Rectangle()
                .fill(Color.primary.opacity(0.05))
                .frame(height: 28)
        }
        .background(CardPalette.surface)
        .clipShape(cardShape)
        .overlay {
            cardShape.strokeBorder(Color.primary.opacity(0.16), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.16), radius: 6, y: 2)
        .accessibilityHidden(true)
    }
}
