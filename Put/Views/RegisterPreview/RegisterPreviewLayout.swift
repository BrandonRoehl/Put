import CoreGraphics

/// Layout constants for the Register preview popover.
nonisolated enum RegisterPreviewLayout {
	static let width: CGFloat = 640
	static let headerHeight: CGFloat = 64
	static let maxHeightRatio: CGFloat = 0.7
	static let minimumContentHeight: CGFloat = 56
	static let maximumImageHeight: CGFloat = 420
	static let maximumImagePixelSize = 2048

	static func headerHeight(forScale scale: CGFloat) -> CGFloat {
		max(headerHeight, headerHeight * scale)
	}

	static func maxContentHeight(screenHeight: CGFloat) -> CGFloat {
		maxContentHeight(screenHeight: screenHeight, headerHeight: headerHeight)
	}

	static func maxContentHeight(
		screenHeight: CGFloat,
		headerHeight: CGFloat
	) -> CGFloat {
		max(minimumContentHeight, screenHeight * maxHeightRatio - headerHeight)
	}

	static func clampedContentHeight(
		measured: CGFloat,
		screenHeight: CGFloat,
		headerHeight: CGFloat = RegisterPreviewLayout.headerHeight
	) -> CGFloat {
		min(
			max(measured, minimumContentHeight),
			maxContentHeight(
				screenHeight: screenHeight,
				headerHeight: headerHeight
			)
		)
	}
}
