import SwiftUI

/// Icon-only top bar button with hover feedback and an active state.
struct OverlayIconButton: View {
	static let width: CGFloat = 28

	let systemName: String
	let label: String
	var isActive = false
	var iconSize: CGFloat = 13
	let action: () -> Void

	@State private var isHovered = false
	@Environment(\.accessibilityReduceMotion) private var reduceMotion

	var body: some View {
		Button(action: action) {
			Image(systemName: systemName)
				.font(.system(size: iconSize, weight: .semibold))
				.foregroundStyle(.primary)
				.frame(width: OverlayIconButton.width, height: 28)
				.background(
					Color.primary.opacity(backgroundOpacity),
					in: Circle()
				)
				.contentShape(Rectangle())
		}
		.buttonStyle(PressFeedbackButtonStyle(reduceMotion: reduceMotion))
		.onHover { hovering in
			isHovered = hovering
		}
		.animation(
			reduceMotion ? nil : .easeOut(duration: 0.12),
			value: isHovered
		)
		.accessibilityLabel(label)
		.help(label)
	}

	private var backgroundOpacity: Double {
		if isActive { return 0.15 }
		return isHovered ? 0.1 : 0
	}
}
