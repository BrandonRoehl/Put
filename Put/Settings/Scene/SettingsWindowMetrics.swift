import CoreGraphics

/// Size constraints shared by the Settings scene and its window.
enum SettingsWindowMetrics {
	static let minWidth: CGFloat = 520
	static let minHeight: CGFloat = 420
	/// Root content minimum below the native Settings toolbar safe area so
	/// SwiftUI derives a 420 pt window minimum without fighting its layout.
	static let rootMinHeight: CGFloat = 332
	static let initialWidth: CGFloat = 600
	static let initialHeight: CGFloat = 600
	static let minSize = CGSize(width: minWidth, height: minHeight)
	static let initialSize = CGSize(width: initialWidth, height: initialHeight)
}
