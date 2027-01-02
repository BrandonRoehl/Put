#if PUT_SPARKLE_SUPPORTED
	import Foundation
	import Sparkle

	extension SparkleUpdaterAdapter {
		// MARK: - SPUStandardUserDriverDelegate

		var supportsGentleScheduledUpdateReminders: Bool {
			true
		}

		/// Put owns ordinary scheduled offers even near launch so it can keep them quiet.
		func standardUserDriverShouldHandleShowingScheduledUpdate(
			_ update: SUAppcastItem,
			andInImmediateFocus immediateFocus: Bool
		) -> Bool {
			false
		}

		func standardUserDriverWillHandleShowingUpdate(
			_ handleShowingUpdate: Bool,
			forUpdate update: SUAppcastItem,
			state: SPUUserUpdateState
		) {
			let offer = makeOffer(from: update, state: state)
			lastOffer = offer
			onEvent?(
				.willHandleUpdate(
					offer,
					handleShowingUpdate: handleShowingUpdate
				)
			)
			onStateChange?()
		}

		func standardUserDriverDidReceiveUserAttention(
			forUpdate update: SUAppcastItem
		) {
			let offer =
				lastOffer?.buildVersion == update.versionString
				? lastOffer!
				: UpdateOffer(
					displayVersion: update.displayVersionString,
					buildVersion: update.versionString,
					stage: .notDownloaded,
					userInitiated: false
				)
			onEvent?(.didReceiveUserAttention(offer))
		}

		func standardUserDriverWillFinishUpdateSession() {
			onEvent?(.willFinishSession)
			onStateChange?()
		}
	}
#endif
