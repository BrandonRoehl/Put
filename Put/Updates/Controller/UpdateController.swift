#if PUT_SPARKLE_SUPPORTED
	import Foundation
	import Observation

	/// One app-lifetime MainActor controller owning the observable update presentation.
	@MainActor
	@Observable
	final class UpdateController {
		enum ReconciliationReason {
			case activation
			case stateChange
			case invalidateAll
		}

		struct NotificationCandidate {
			let buildVersion: String
			let identifier: String
			let request: UpdateNotificationRequest?
		}

		@ObservationIgnored var adapter: (any UpdateAdapting)?
		@ObservationIgnored var didStart = false
		@ObservationIgnored var lastOfferAction:
			(offer: UpdateOffer, time: ContinuousClock.Instant)?
		@ObservationIgnored var notificationService:
			(any UpdateNotificationServicing)?
		@ObservationIgnored let notificationLedger: UpdateNotificationLedger
		@ObservationIgnored let notificationDefaults: UserDefaults
		@ObservationIgnored var notificationWorkTail: Task<Void, Never>?
		@ObservationIgnored var notificationWorkVersion = 0
		@ObservationIgnored var notificationGeneration = 0
		@ObservationIgnored var activationRefreshQueued = false
		@ObservationIgnored var retryNotificationOnActivation = false
		@ObservationIgnored var requestOwners: [String: Int] = [:]
		@ObservationIgnored var teardownGeneration = 0
		@ObservationIgnored var pendingNotificationClickBuild: String?
		@ObservationIgnored var didRequestNotificationAuthorization = false
		@ObservationIgnored var isTornDown = false

		let unavailableReason: String?
		let installedVersion: UpdateInstalledVersion
		var canCheckForUpdates: Bool
		var sessionInProgress: Bool
		var lastUpdateCheckDate: Date?
		var offer: UpdateOffer?
		var isChecking = false
		var isUpToDate = false
		var lastCheckFailed = false
		var skippedDisplayVersion: String?
		var automaticallyChecksForUpdates: Bool
		var updateCheckInterval: TimeInterval
		var automaticallyDownloadsUpdates: Bool
		var allowsAutomaticUpdates: Bool
		var updateRemindersEnabled: Bool
		var notificationAuthorization: UpdateNotificationAuthorization =
			.notDetermined

		init(
			adapter: any UpdateAdapting,
			installedVersion: UpdateInstalledVersion = .current(),
			notificationService: (any UpdateNotificationServicing)? = nil,
			defaults: UserDefaults = .standard
		) {
			self.adapter = adapter
			self.installedVersion = installedVersion
			self.notificationService = notificationService
			self.notificationDefaults = defaults
			self.notificationLedger = UpdateNotificationLedger(
				defaults: defaults
			)
			self.unavailableReason = nil
			self.canCheckForUpdates = adapter.canCheckForUpdates
			self.sessionInProgress = adapter.sessionInProgress
			self.lastUpdateCheckDate = adapter.lastUpdateCheckDate
			self.offer = nil
			self.automaticallyChecksForUpdates =
				adapter.automaticallyChecksForUpdates
			self.updateCheckInterval = adapter.updateCheckInterval
			self.automaticallyDownloadsUpdates =
				adapter.automaticallyDownloadsUpdates
			self.allowsAutomaticUpdates = adapter.allowsAutomaticUpdates
			self.updateRemindersEnabled =
				(defaults.object(
					forKey: UpdateNotificationPresentation
						.remindersEnabledDefaultsKey
				) as? Bool) ?? true
			adapter.onStateChange = { [weak self] in
				self?.refresh()
			}
			adapter.onEvent = { [weak self] event in
				self?.handle(event)
			}
			notificationService?.installDelegate { [weak self] identifier in
				self?.handleNotificationClick(identifier: identifier)
			}
		}

		init(
			unavailableReason: String,
			installedVersion: UpdateInstalledVersion = .current(),
			notificationService: (any UpdateNotificationServicing)? = nil,
			defaults: UserDefaults = .standard
		) {
			self.adapter = nil
			self.installedVersion = installedVersion
			self.notificationService = notificationService
			self.notificationDefaults = defaults
			self.notificationLedger = UpdateNotificationLedger(
				defaults: defaults
			)
			self.unavailableReason = unavailableReason
			self.canCheckForUpdates = false
			self.sessionInProgress = false
			self.lastUpdateCheckDate = nil
			self.offer = nil
			self.automaticallyChecksForUpdates = false
			self.updateCheckInterval = UpdatePresentation.defaultInterval
			self.automaticallyDownloadsUpdates = false
			self.allowsAutomaticUpdates = false
			self.updateRemindersEnabled =
				(defaults.object(
					forKey: UpdateNotificationPresentation
						.remindersEnabledDefaultsKey
				) as? Bool) ?? true
			notificationService?.installDelegate { [weak self] identifier in
				self?.handleNotificationClick(identifier: identifier)
			}
		}
	}
#endif
