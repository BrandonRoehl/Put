#if PUT_SPARKLE_SUPPORTED
	/// Stage Sparkle reports for an offered update.
	enum UpdateOfferStage: Equatable, Sendable {
		case notDownloaded
		case downloaded
		case installing
	}
#endif
