#if PUT_SPARKLE_SUPPORTED
	import Foundation
	import Sparkle

	extension SparkleUpdaterAdapter {
		// MARK: - SPUUpdaterDelegate

		func updater(
			_ updater: SPUUpdater,
			didFindValidUpdate item: SUAppcastItem
		) {
			let offer = UpdateOffer(
				displayVersion: item.displayVersionString,
				buildVersion: item.versionString,
				stage: .notDownloaded,
				userInitiated: false
			)
			if lastOffer?.buildVersion != offer.buildVersion {
				lastOffer = offer
			}
			onStateChange?()
		}

		func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: Error) {
			onEvent?(.didNotFindUpdate)
			onStateChange?()
		}

		func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
			onEvent?(.didNotFindUpdate)
			onStateChange?()
		}

		func updater(
			_ updater: SPUUpdater,
			userDidMake choice: SPUUserUpdateChoice,
			forUpdate item: SUAppcastItem,
			state: SPUUserUpdateState
		) {
			let offer = makeOffer(from: item, state: state)
			let mapped: UpdateUserChoice
			switch choice {
			case .install:
				mapped = .install
			case .dismiss:
				mapped = .dismiss
			case .skip:
				mapped = .skip
			@unknown default:
				mapped = .dismiss
			}
			onEvent?(.userDidMakeChoice(mapped, offer))
			onStateChange?()
		}

		// Sparkle also reports normal no-update and cancellation results as aborts.
		// Classify the outcome only once, when the cycle finishes.
		func updater(
			_ updater: SPUUpdater,
			didFinishUpdateCycleFor updateCheck: SPUUpdateCheck,
			error: Error?
		) {
			let nsError = error as NSError?
			let failed: Bool
			if let nsError, nsError.domain == SUSparkleErrorDomain {
				let code = Int(nsError.code)
				failed =
					code != Int(SUError.noUpdateError.rawValue)
					&& code != Int(SUError.installationCanceledError.rawValue)
					&& code
						!= Int(SUError.installationAuthorizeLaterError.rawValue)
			} else {
				failed = nsError != nil
			}
			onEvent?(.didFinishUpdateCheck(noUpdate: false, failed: failed))
			onStateChange?()
		}
	}
#endif
