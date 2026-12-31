#if PUT_SPARKLE_SUPPORTED
import Foundation
import Sparkle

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

/// Links and embeds Sparkle only in the Direct build via its standard updater controller.
@MainActor
final class SparkleUpdaterAdapter: NSObject, UpdateAdapting, SPUUpdaterDelegate,
    SPUStandardUserDriverDelegate
{
    var onStateChange: (() -> Void)?
    var onEvent: ((UpdateAdapterEvent) -> Void)?
    private let testFeedURL: URL?
    private var controller: SPUStandardUpdaterController?
    private var observations: [NSKeyValueObservation] = []
    private var hasStarted = false
    private var lastOffer: UpdateOffer?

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
        get { controller?.updater.updateCheckInterval ?? UpdatePresentation.defaultInterval }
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
        let observation = updater.observe(keyPath, options: [.new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.onStateChange?()
            }
        }
        observations.append(observation)
    }

    // MARK: - SPUStandardUserDriverDelegate

    var supportsGentleScheduledUpdateReminders: Bool {
        true
    }

    /// Put owns ordinary scheduled offers even near launch so it can keep them quiet.
    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem,
        andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        false
    }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool,
        forUpdate update: SUAppcastItem,
        state: SPUUserUpdateState
    ) {
        let offer = makeOffer(from: update, state: state)
        lastOffer = offer
        onEvent?(.willHandleUpdate(offer, handleShowingUpdate: handleShowingUpdate))
        onStateChange?()
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        let offer =
            lastOffer?.buildVersion == update.versionString
            ? lastOffer!
            : UpdateOffer(
                displayVersion: update.displayVersionString,
                buildVersion: update.versionString,
                stage: .notDownloaded,
                userInitiated: false
            )
        onEvent?(.didReceiveUserAttention(offer))
    }

    func standardUserDriverWillFinishUpdateSession() {
        onEvent?(.willFinishSession)
        onStateChange?()
    }

    // MARK: - SPUUpdaterDelegate

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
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

    func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
        onEvent?(.didFinishUpdateCheck(noUpdate: false, failed: true))
        onStateChange?()
    }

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
                && code != Int(SUError.installationAuthorizeLaterError.rawValue)
        } else {
            failed = false
        }
        onEvent?(.didFinishUpdateCheck(noUpdate: false, failed: failed))
        onStateChange?()
    }

    private func makeOffer(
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
