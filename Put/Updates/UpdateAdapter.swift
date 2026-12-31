#if PUT_SPARKLE_SUPPORTED
import Foundation
import Sparkle

/// Boundary between Put's observable update controller and Sparkle's standard updater.
@MainActor
protocol UpdateAdapting: AnyObject {
    var canCheckForUpdates: Bool { get }
    var sessionInProgress: Bool { get }
    var lastUpdateCheckDate: Date? { get }
    var onStateChange: (() -> Void)? { get set }
    func start()
    func checkForUpdates()
    func tearDown()
}

/// Links and embeds Sparkle only in the Direct build via its standard updater controller.
@MainActor
final class SparkleUpdaterAdapter: NSObject, UpdateAdapting, SPUUpdaterDelegate {
    var onStateChange: (() -> Void)?
    private let testFeedURL: URL?
    private var controller: SPUStandardUpdaterController?
    private var canCheckObservation: NSKeyValueObservation?
    private var hasStarted = false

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

    /// Creates the standard controller with its delegates before starting Sparkle exactly once.
    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        let controller = SPUStandardUpdaterController(
            startingUpdater: false,
            updaterDelegate: self,
            userDriverDelegate: nil
        )
        self.controller = controller
        controller.updater.clearFeedURLFromUserDefaults()
        canCheckObservation = controller.updater.observe(
            \.canCheckForUpdates,
            options: [.initial, .new]
        ) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.onStateChange?()
            }
        }
        controller.startUpdater()
        onStateChange?()
    }

    func checkForUpdates() {
        guard let controller else { return }
        controller.checkForUpdates(nil)
    }

    func tearDown() {
        canCheckObservation?.invalidate()
        canCheckObservation = nil
        controller = nil
        onStateChange = nil
    }

    func feedURLString(for updater: SPUUpdater) -> String? {
        testFeedURL?.absoluteString
    }
}
#endif
