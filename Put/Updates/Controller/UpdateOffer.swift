#if PUT_SPARKLE_SUPPORTED
	/// Immutable presentation snapshot of one Sparkle offer.
	struct UpdateOffer: Equatable, Sendable {
		let displayVersion: String
		let buildVersion: String
		let stage: UpdateOfferStage
		let userInitiated: Bool

		var isReadyToRestart: Bool {
			stage == .installing
		}
	}
#endif
