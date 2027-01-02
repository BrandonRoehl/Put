#if PUT_SPARKLE_SUPPORTED
	/// Events emitted by the Sparkle adapter on the main actor.
	enum UpdateAdapterEvent: Equatable, Sendable {
		case willHandleUpdate(UpdateOffer, handleShowingUpdate: Bool)
		case didNotFindUpdate
		case didFinishUpdateCheck(noUpdate: Bool, failed: Bool)
		case userDidMakeChoice(UpdateUserChoice, UpdateOffer)
		case didReceiveUserAttention(UpdateOffer)
		case willFinishSession
	}
#endif
