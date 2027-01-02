import SwiftUI

extension RegisterCardView {
	var header: some View {
		HStack(alignment: .center, spacing: 8) {
			VStack(alignment: .leading, spacing: 4) {
				HStack(spacing: 5) {
					Image(systemName: metadata.symbolName)
						.font(.subheadline.weight(.semibold))
						.frame(width: 16, height: 16)
						.contentShape(Rectangle())
						.help(metadata.kindLabel)
						.accessibilityHidden(true)
					Text(presentation.sourceAppName)
						.font(.body.weight(.semibold))
						.lineLimit(1)
						.truncationMode(.tail)
				}
				Text(presentation.captureTimeText)
					.font(.caption.weight(.medium))
			}
			.foregroundStyle(headerTint.foregroundColor(in: colorScheme))
			Spacer(minLength: 0)
			VStack(alignment: .trailing, spacing: 5) {
				Image(nsImage: sourceAppIcon)
					.resizable()
					.interpolation(.high)
					.frame(
						width: registerBinContext == nil ? 44 : 32,
						height: registerBinContext == nil ? 44 : 32
					)
					.accessibilityHidden(true)
				if let registerBinContext {
					registerBinChip(registerBinContext)
				}
			}
		}
		.padding(.horizontal, 12)
		.padding(.vertical, 9)
		.frame(maxWidth: .infinity, minHeight: 62, alignment: .center)
		.background(headerTint.color(in: colorScheme))
	}

	private func registerBinChip(_ context: RegisterCardRegisterBinContext)
		-> some View
	{
		let tint =
			context.palette?.color
			?? RegisterBinPalette.clipboardHistoryColor
		return HStack(spacing: 3) {
			Image(systemName: "clipboard.fill")
				.font(.caption2.weight(.semibold))
				.symbolRenderingMode(.hierarchical)
				.foregroundStyle(tint)
			Text(context.name)
				.font(.caption2.weight(.semibold))
				.foregroundStyle(headerTint.foregroundColor(in: colorScheme))
				.lineLimit(1)
				.truncationMode(.tail)
		}
		.padding(.horizontal, 5)
		.padding(.vertical, 2)
		.frame(maxWidth: 96, alignment: .leading)
		.background(
			headerTint.foregroundColor(in: colorScheme).opacity(0.15),
			in: Capsule()
		)
		.accessibilityHidden(true)
	}
}
