#if PUT_SPARKLE_SUPPORTED
	import Foundation

	extension UpdateController {
		func handle(_ event: UpdateAdapterEvent) {
			switch event {
			case .willHandleUpdate(let newOffer, _):
				offer = newOffer
				isChecking = false
				isUpToDate = false
				lastCheckFailed = false
				skippedDisplayVersion = nil
				reconcileNotifications()
			case .didNotFindUpdate:
				offer = nil
				isChecking = false
				isUpToDate = true
				lastCheckFailed = false
				skippedDisplayVersion = nil
				reconcileNotifications(invalidateAll: true)
			case .didFinishUpdateCheck(let noUpdate, let failed):
				if noUpdate {
					offer = nil
					isUpToDate = true
					reconcileNotifications(invalidateAll: true)
				}
				if failed {
					isUpToDate = false
					lastCheckFailed = true
				} else if !noUpdate {
					lastCheckFailed = false
				}
				isChecking = false
			case .userDidMakeChoice(let choice, let updatedOffer):
				isChecking = false
				switch choice {
				case .skip:
					if offer?.buildVersion == updatedOffer.buildVersion {
						offer = nil
					}
					skippedDisplayVersion = updatedOffer.displayVersion
					isUpToDate = false
					lastCheckFailed = false
					reconcileNotifications(invalidateAll: true)
				case .install:
					if offer?.buildVersion == updatedOffer.buildVersion {
						offer = nil
					}
					isUpToDate = false
					lastCheckFailed = false
					reconcileNotifications(invalidateAll: true)
				case .dismiss:
					if offer?.buildVersion == updatedOffer.buildVersion {
						offer = updatedOffer
					}
					reconcileNotifications()
				}
			case .didReceiveUserAttention(let notifiedOffer):
				removeNotifications(forBuild: notifiedOffer.buildVersion)
			case .willFinishSession:
				isChecking = false
			}
			refresh()
		}
	}
#endif
