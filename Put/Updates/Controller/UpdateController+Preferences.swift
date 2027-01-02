#if PUT_SPARKLE_SUPPORTED
	import Foundation

	extension UpdateController {
		func setAutomaticallyChecksForUpdates(_ enabled: Bool) {
			guard let adapter else { return }
			adapter.automaticallyChecksForUpdates = enabled
			if !enabled {
				adapter.automaticallyDownloadsUpdates = false
			}
			refresh()
			if enabled {
				requestNotificationAuthorizationIfNeeded()
			} else {
				reconcileNotifications(invalidateAll: true)
			}
		}

		func setUpdateCheckInterval(_ interval: TimeInterval) {
			guard let adapter else { return }
			adapter.updateCheckInterval = interval
			refresh()
		}

		func setAutomaticallyDownloadsUpdates(_ enabled: Bool) {
			guard let adapter, adapter.automaticallyChecksForUpdates else {
				refresh()
				return
			}
			adapter.automaticallyDownloadsUpdates = enabled
			refresh()
			reconcileNotifications()
		}

		func setUpdateRemindersEnabled(_ enabled: Bool) {
			updateRemindersEnabled = enabled
			notificationDefaults.set(
				enabled,
				forKey: UpdateNotificationPresentation
					.remindersEnabledDefaultsKey
			)
			if enabled {
				requestNotificationAuthorizationIfNeeded()
				reconcileNotifications()
			} else {
				reconcileNotifications(invalidateAll: true)
			}
		}
	}
#endif
