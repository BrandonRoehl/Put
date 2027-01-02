#if PUT_SPARKLE_SUPPORTED
	/// Result of resolving whether this launch may construct and start Sparkle.
	enum UpdateStartupDecision: Equatable, Sendable {
		case active(UpdateFeedSource)
		case inactive(reason: String)
	}
#endif
