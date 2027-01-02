#if PUT_SPARKLE_SUPPORTED
	import Foundation

	/// Boundary between Put's observable update controller and Sparkle's standard updater.
	@MainActor
	protocol UpdateAdapting: AnyObject {
		var canCheckForUpdates: Bool { get }
		var sessionInProgress: Bool { get }
		var lastUpdateCheckDate: Date? { get }
		var automaticallyChecksForUpdates: Bool { get set }
		var updateCheckInterval: TimeInterval { get set }
		var automaticallyDownloadsUpdates: Bool { get set }
		var allowsAutomaticUpdates: Bool { get }
		var onStateChange: (() -> Void)? { get set }
		var onEvent: ((UpdateAdapterEvent) -> Void)? { get set }
		func start()
		func checkForUpdates()
		func tearDown()
	}
#endif
