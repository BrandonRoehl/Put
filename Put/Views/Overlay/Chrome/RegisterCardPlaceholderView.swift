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
			.frame(
				maxWidth: .infinity,
				maxHeight: .infinity,
				alignment: .topLeading
			)
			Rectangle()
				.fill(Color.clear)
				.frame(height: 28)
		}
		.background(CardPalette.surface)
		.clipShape(cardShape)
		.contentShape(cardShape)
		.glassEffect(.regular.interactive(), in: cardShape)
		.accessibilityHidden(true)
	}
}
