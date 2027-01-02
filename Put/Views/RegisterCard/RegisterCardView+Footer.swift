import SwiftUI

extension RegisterCardView {
	var preview: some View {
		RegisterCardPreview(
			presentation: presentation,
			onLocate: onLocate,
			highlightQuery: searchHighlightQuery
		)
	}

	var footer: some View {
		ZStack {
			Text(metadata.footerText)
				.font(.caption.weight(.medium))
			HStack(spacing: 0) {
				if let quickPasteBadge {
					Text(quickPasteBadge)
						.font(.caption.weight(.semibold))
						.accessibilityHidden(true)
				}
				Spacer(minLength: 0)
				if let plainTextModifierGlyph, metadata.kind != .text {
					Image(systemName: plainTextModifierGlyph)
						.font(.subheadline.weight(.semibold))
						.accessibilityHidden(true)
				}
			}
			.padding(.horizontal, 10)
		}
		.frame(maxWidth: .infinity)
		.frame(height: 28)
		.foregroundStyle(.secondary)
	}
}
