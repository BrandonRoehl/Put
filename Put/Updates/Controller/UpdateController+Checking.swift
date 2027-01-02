#if PUT_SPARKLE_SUPPORTED
	import AppKit
	import Foundation

	extension UpdateController {
		/// Revalidates Sparkle's current permission before invoking the primary action.
		func checkForUpdates(at now: ContinuousClock.Instant = .now) {
			guard let adapter else { return }
			canCheckForUpdates = adapter.canCheckForUpdates
			guard canPerformPrimaryAction else { return }
			if let offer {
				// Sparkle may stay eligible while focusing a deferred offer. Treat a
				// double-click as one action, even across separate event callbacks.
				if let previous = lastOfferAction, previous.offer == offer,
					now - previous.time < .seconds(NSEvent.doubleClickInterval)
				{
					return
				}
				lastOfferAction = (offer, now)
			} else {
				lastOfferAction = nil
				isChecking = true
				lastCheckFailed = false
			}
			adapter.checkForUpdates()
			refresh()
		}
	}
#endif
