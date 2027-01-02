#if PUT_SPARKLE_SUPPORTED
	import Foundation

	/// Where Sparkle should read the appcast feed from for an active updater.
	enum UpdateFeedSource: Equatable, Sendable {
		case applicationInfoPlist
		case testFeed(URL)
	}
#endif
