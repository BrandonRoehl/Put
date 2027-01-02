import SwiftUI

/// Softens Register cards as they scroll past the overlay boundary.
struct StripEdge: View {
	let isLeading: Bool

	@Environment(\.accessibilityReduceTransparency) private
		var reduceTransparency
	@Environment(\.colorScheme) private var colorScheme

	private var edge: UnitPoint { isLeading ? .leading : .trailing }

	var body: some View {
		Rectangle()
			.fill(
				reduceTransparency
					? AnyShapeStyle(Color(nsColor: .windowBackgroundColor))
					: AnyShapeStyle(.ultraThinMaterial)
			)
			.frame(width: 32)
			.mask {
				// Stretch the outer half of the ellipse across the full edge width.
				EllipticalGradient(
					colors: [.black, .black.opacity(0.8), .clear],
					center: edge
				)
				.scaleEffect(x: 2, y: 1, anchor: edge)
			}
			.allowsHitTesting(false)
			.accessibilityHidden(true)
	}
}
