#if PUT_SPARKLE_SUPPORTED
	import Foundation
	import Sparkle

	/// Links and embeds Sparkle only in the Direct build via its standard updater controller.
	@MainActor
	final class SparkleUpdaterAdapter: NSObject, UpdateAdapting,
		SPUUpdaterDelegate,
		SPUStandardUserDriverDelegate
	{
		var onStateChange: (() -> Void)?
		var onEvent: ((UpdateAdapterEvent) -> Void)?
		private let testFeedURL: URL?
		private var controller: SPUStandardUpdaterController?
		private var observations: [NSKeyValueObservation] = []
		private var hasStarted = false
		var lastOffer: UpdateOffer?

		init(testFeedURL: URL? = nil) {
			self.testFeedURL = testFeedURL
			super.init()
		}

		var canCheckForUpdates: Bool {
			controller?.updater.canCheckForUpdates ?? false
		}

		var sessionInProgress: Bool {
			controller?.updater.sessionInProgress ?? false
		}

		var lastUpdateCheckDate: Date? {
			controller?.updater.lastUpdateCheckDate
		}

		var automaticallyChecksForUpdates: Bool {
			get { controller?.updater.automaticallyChecksForUpdates ?? false }
			set { controller?.updater.automaticallyChecksForUpdates = newValue }
		}

		var updateCheckInterval: TimeInterval {
			get {
				controller?.updater.updateCheckInterval
					?? UpdatePresentation.defaultInterval
			}
			set { controller?.updater.updateCheckInterval = newValue }
		}

		var automaticallyDownloadsUpdates: Bool {
			get { controller?.updater.automaticallyDownloadsUpdates ?? false }
			set { controller?.updater.automaticallyDownloadsUpdates = newValue }
		}

		var allowsAutomaticUpdates: Bool {
			controller?.updater.allowsAutomaticUpdates ?? false
		}

		/// Creates the standard controller with its delegates before starting Sparkle exactly once.
		func start() {
			guard !hasStarted else { return }
			hasStarted = true
			let controller = SPUStandardUpdaterController(
				startingUpdater: false,
				updaterDelegate: self,
				userDriverDelegate: self
			)
			self.controller = controller
			controller.updater.clearFeedURLFromUserDefaults()
			observe(\.canCheckForUpdates, on: controller.updater)
			observe(\.automaticallyChecksForUpdates, on: controller.updater)
			observe(\.updateCheckInterval, on: controller.updater)
			observe(\.automaticallyDownloadsUpdates, on: controller.updater)
			observe(\.allowsAutomaticUpdates, on: controller.updater)
			controller.startUpdater()
			onStateChange?()
		}

		func checkForUpdates() {
			guard let controller else { return }
			controller.checkForUpdates(nil)
		}

		func tearDown() {
			for observation in observations {
				observation.invalidate()
			}
			observations = []
			controller = nil
			lastOffer = nil
			onEvent = nil
			onStateChange = nil
		}

		func feedURLString(for updater: SPUUpdater) -> String? {
			testFeedURL?.absoluteString
		}

		private func observe<T>(
			_ keyPath: KeyPath<SPUUpdater, T>,
			on updater: SPUUpdater
		) {
			let observation = updater.observe(keyPath, options: [.new]) {
				[weak self] _, _ in
				Task { @MainActor [weak self] in
					self?.onStateChange?()
				}
			}
			observations.append(observation)
		}

		func makeOffer(
			from item: SUAppcastItem,
			state: SPUUserUpdateState
		) -> UpdateOffer {
			let stage: UpdateOfferStage
			switch state.stage {
			case .downloaded:
				stage = .downloaded
			case .installing:
				stage = .installing
			case .notDownloaded:
				stage = .notDownloaded
			@unknown default:
				stage = .notDownloaded
			}
			return UpdateOffer(
				displayVersion: item.displayVersionString,
				buildVersion: item.versionString,
				stage: stage,
				userInitiated: state.userInitiated
			)
		}
	}
#endif
