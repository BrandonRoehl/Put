import SwiftUI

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
