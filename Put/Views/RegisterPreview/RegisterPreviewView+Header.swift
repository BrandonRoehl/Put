import SwiftUI

extension RegisterPreviewView {
	var header: some View {
		HStack(spacing: 10) {
			Image(systemName: metadata.symbolName)
				.font(.system(size: 16 * scale, weight: .semibold))
				.help(metadata.kindLabel)
				.accessibilityHidden(true)
			VStack(alignment: .leading, spacing: 2) {
				Text(sourceAppName)
					.font(.system(size: 14 * scale, weight: .semibold))
					.lineLimit(1)
				Text(captureDateText)
					.font(.system(size: 11 * scale, weight: .medium))
			}
			Spacer(minLength: 0)
			Image(nsImage: presentation.sourceAppIcon.image)
				.resizable()
				.interpolation(.high)
				.frame(width: 28, height: 28)
				.accessibilityHidden(true)
		}
		.foregroundStyle(
			presentation.sourceAppTint.foregroundColor(in: colorScheme)
		)
		.padding(.horizontal, 18)
		.frame(maxWidth: .infinity, alignment: .leading)
		.frame(height: RegisterPreviewLayout.headerHeight(forScale: scale))
		.background(presentation.sourceAppTint.color(in: colorScheme))
		.accessibilityElement(children: .combine)
		.accessibilityLabel(
			Text("\(metadata.kindLabel), \(sourceAppName), \(captureDateText)")
		)
	}

	private var sourceAppName: String {
		loaded.snapshot.sourceAppName ?? "Unknown app"
	}

	private var captureDateText: String {
		guard let date = loaded.snapshot.captureTime else {
			return presentation.captureTimeText
		}
		return date.formatted(date: .abbreviated, time: .shortened)
	}
}
