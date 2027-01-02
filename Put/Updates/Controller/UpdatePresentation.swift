#if PUT_SPARKLE_SUPPORTED
	import Foundation

	/// Presentation constants for the Updates tab and release history action.
	enum UpdatePresentation {
		static let releaseHistoryURL = URL(
			string: "https://github.com/BrandonRoehl/Put/releases"
		)!
		static let neverChecked = "Never"
		static let defaultInterval = UpdateCheckFrequency.daily.seconds
	}
#endif
