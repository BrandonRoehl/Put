#if PUT_SPARKLE_SUPPORTED
	import Foundation

	extension UpdateController {
		/// Starts the injected adapter at most once.
		func start() {
			guard let adapter, !didStart else { return }
			didStart = true
			adapter.start()
			refresh()
			reconcileNotifications()
			if let pending = pendingNotificationClickBuild {
				pendingNotificationClickBuild = nil
				processNotificationClick(build: pending)
			}
		}

		func refresh() {
			let previousChecks = automaticallyChecksForUpdates
			let previousDownloads = automaticallyDownloadsUpdates
			canCheckForUpdates = adapter?.canCheckForUpdates ?? false
			sessionInProgress = adapter?.sessionInProgress ?? false
			lastUpdateCheckDate = adapter?.lastUpdateCheckDate
			automaticallyChecksForUpdates =
				adapter?.automaticallyChecksForUpdates ?? false
			updateCheckInterval =
				adapter?.updateCheckInterval
				?? UpdatePresentation.defaultInterval
			automaticallyDownloadsUpdates =
				adapter?.automaticallyDownloadsUpdates ?? false
			allowsAutomaticUpdates = adapter?.allowsAutomaticUpdates ?? false
			if adapter == nil {
				isChecking = false
				offer = nil
			}
			if adapter != nil,
				previousChecks != automaticallyChecksForUpdates
					|| previousDownloads != automaticallyDownloadsUpdates
			{
				reconcileNotifications(
					invalidateAll: !automaticallyChecksForUpdates
				)
			}
		}

		func tearDown() {
			lastOfferAction = nil
			teardownGeneration += 1
			isTornDown = true
			notificationGeneration += 1
			adapter?.tearDown()
			adapter = nil
			notificationService = nil
			didStart = false
			offer = nil
			isChecking = false
			pendingNotificationClickBuild = nil
			refresh()
		}
	}
#endif
