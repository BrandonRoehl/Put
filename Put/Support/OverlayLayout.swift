import CoreGraphics

/// Geometry for the bottom-anchored Putboard overlay.
enum OverlayLayout {
    static let minimumHeight: CGFloat = 300
    static let maximumHeight: CGFloat = 420
    static let cornerRadius: CGFloat = 20
    static let slideDistance: CGFloat = 24
    static let topBarHeight: CGFloat = 52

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
