import SwiftUI

/// Soft scroll-edge shadow that fades toward the strip interior and vertically at its ends.
struct StripEdgeShadow: View {
	let color: Color
	let isLeading: Bool

	var body: some View {
		LinearGradient(
			colors: isLeading ? [color, .clear] : [.clear, color],
			startPoint: .leading,
			endPoint: .trailing
		)
		.frame(width: 36)
		.mask(
			VStack(spacing: 0) {
				LinearGradient(
					colors: [.clear, .black],
					startPoint: .top,
					endPoint: .bottom
				)
				.frame(height: 16)
				Rectangle().fill(.black)
				LinearGradient(
					colors: [.black, .clear],
					startPoint: .top,
					endPoint: .bottom
				)
				.frame(height: 16)
			}
		)
		.allowsHitTesting(false)
	}
}
