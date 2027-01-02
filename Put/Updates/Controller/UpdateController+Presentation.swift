#if PUT_SPARKLE_SUPPORTED
	import Foundation

	extension UpdateController {
		var isAvailable: Bool {
			adapter != nil
		}

		/// Sparkle's current permission to start or resume an update check.
		var canCheck: Bool {
			isAvailable && canCheckForUpdates
		}

		/// Whether the current primary menu/Settings action can be invoked.
		var canPerformPrimaryAction: Bool {
			guard isAvailable else { return false }
			if offer != nil {
				return canCheckForUpdates
			}
			if isChecking {
				return false
			}
			return canCheckForUpdates
		}

		/// Current menu/Settings action title according to the feature precedence table.
		var menuTitle: String {
			guard isAvailable else { return "Check for Updates…" }
			if let offer {
				if offer.isReadyToRestart {
					return "Restart to Update to \(offer.displayVersion)…"
				}
				return "Update to \(offer.displayVersion)…"
			}
			if isChecking {
				return "Checking for Updates…"
			}
			return "Check for Updates…"
		}

		/// Truthful status for the Updates tab; never claims current before a successful check.
		var statusText: String {
			if let unavailableReason {
				return unavailableReason
			}
			if isChecking {
				return "Checking for updates…"
			}
			if let offer {
				if offer.isReadyToRestart {
					return "Update \(offer.displayVersion) is ready to restart."
				}
				return "Update \(offer.displayVersion) is available."
			}
			if lastCheckFailed {
				return
					"The last update check failed. Check your connection and try again."
			}
			if isUpToDate {
				return "Put is up to date."
			}
			if let skippedDisplayVersion {
				return "Update \(skippedDisplayVersion) was skipped."
			}
			// Sparkle persists the attempt date, which alone doesn't establish success.
			if lastUpdateCheckDate != nil {
				return "Last check result unavailable."
			}
			return "Updates have not been checked yet."
		}

		/// Localized last-check date, or Never before Sparkle has checked.
		var lastCheckText: String {
			guard let lastUpdateCheckDate else {
				return UpdatePresentation.neverChecked
			}
			return lastUpdateCheckDate.formatted(
				date: .abbreviated,
				time: .shortened
			)
		}

		/// Automatic install cannot be effective while scheduled checking is off.
		var effectiveAutomaticallyDownloadsUpdates: Bool {
			automaticallyChecksForUpdates && automaticallyDownloadsUpdates
		}
	}
#endif
