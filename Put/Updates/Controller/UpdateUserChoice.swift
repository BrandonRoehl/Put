#if PUT_SPARKLE_SUPPORTED
	/// User choice reported by Sparkle for an update offer.
	enum UpdateUserChoice: Equatable, Sendable {
		case install
		case dismiss
		case skip
	}
#endif
