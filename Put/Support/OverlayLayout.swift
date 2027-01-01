import CoreGraphics

/// Geometry for the bottom-anchored RegisterBin overlay.
nonisolated enum OverlayLayout {
    static let minimumHeight: CGFloat = 300
    static let maximumHeight: CGFloat = 420
    static let cornerRadius: CGFloat = 20
    static let slideDistance: CGFloat = 24
    static let topBarHeight: CGFloat = 52

    static let registerCardWidth: CGFloat = 232
    static let registerCardSpacing: CGFloat = 14
    static let registerStripHorizontalPadding: CGFloat = 20
    static let registerStripVerticalPadding: CGFloat = 12
    /// Shifts the top bar row down slightly. Leaves a bit more raw space below
    /// the row than above it, balancing the selected card's focus ring.
    static let topBarContentOffset: CGFloat = registerStripVerticalPadding / 4
    static let minimumRegisterCardHeight: CGFloat = 150

    static func registerCardHeight(forStripHeight stripHeight: CGFloat) -> CGFloat {
        max(minimumRegisterCardHeight, stripHeight - registerStripVerticalPadding * 2)
    }

    static func height(forScreenHeight screenHeight: CGFloat) -> CGFloat {
        min(max(screenHeight / 3, minimumHeight), maximumHeight)
    }

    static func frame(forScreenFrame screenFrame: CGRect) -> CGRect {
        CGRect(
            x: screenFrame.minX,
            y: screenFrame.minY,
            width: screenFrame.width,
            height: height(forScreenHeight: screenFrame.height)
        )
    }
}
