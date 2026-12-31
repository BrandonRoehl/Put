#if PUT_SPARKLE_SUPPORTED
import Foundation
import Observation

/// Installed bundle identity shown in the Updates tab.
struct UpdateInstalledVersion: Equatable, Sendable {
    let displayVersion: String
    let buildVersion: String

    static func current(bundle: Bundle = .main) -> UpdateInstalledVersion {
        let info = bundle.infoDictionary ?? [:]
        let display = (info["CFBundleShortVersionString"] as? String) ?? "Unknown"
        let build = (info["CFBundleVersion"] as? String) ?? "Unknown"
        return UpdateInstalledVersion(displayVersion: display, buildVersion: build)
    }
}

/// Stage Sparkle reports for an offered update.
enum UpdateOfferStage: Equatable, Sendable {
    case notDownloaded
    case downloaded
    case installing
}

/// Immutable presentation snapshot of one Sparkle offer.
struct UpdateOffer: Equatable, Sendable {
    let displayVersion: String
    let buildVersion: String
    let stage: UpdateOfferStage
    let userInitiated: Bool

    var isReadyToRestart: Bool {
        stage == .installing
    }
}

/// User choice reported by Sparkle for an update offer.
enum UpdateUserChoice: Equatable, Sendable {
    case install
    case dismiss
    case skip
}

/// Events emitted by the Sparkle adapter on the main actor.
enum UpdateAdapterEvent: Equatable, Sendable {
    case willHandleUpdate(UpdateOffer, handleShowingUpdate: Bool)
    case didNotFindUpdate
    case didFinishUpdateCheck(noUpdate: Bool, failed: Bool)
    case userDidMakeChoice(UpdateUserChoice, UpdateOffer)
    case didReceiveUserAttention(UpdateOffer)
    case willFinishSession
}

/// Supported scheduled check intervals.
enum UpdateCheckFrequency: TimeInterval, CaseIterable, Equatable, Sendable {
    case hourly = 3600
    case daily = 86400
    case weekly = 604800
    case monthly = 2592000

    var seconds: TimeInterval { rawValue }

    var title: String {
        switch self {
        case .hourly: "Hourly"
        case .daily: "Daily"
        case .weekly: "Weekly"
        case .monthly: "Monthly"
        }
    }
}

/// Presentation constants for the Updates tab and release history action.
enum UpdatePresentation {
    static let releaseHistoryURL = URL(string: "https://github.com/BrandonRoehl/Put/releases")!
    static let neverChecked = "Never"
    static let defaultInterval = UpdateCheckFrequency.daily.seconds
}

/// One app-lifetime MainActor controller owning the observable update presentation.
@MainActor
@Observable
final class UpdateController {
    @ObservationIgnored private var adapter: (any UpdateAdapting)?
    @ObservationIgnored private var didStart = false
    let unavailableReason: String?
    let installedVersion: UpdateInstalledVersion
    private(set) var canCheckForUpdates: Bool
    private(set) var sessionInProgress: Bool
    private(set) var lastUpdateCheckDate: Date?
    private(set) var offer: UpdateOffer?
    private(set) var isChecking = false
    private(set) var isUpToDate = false
    private(set) var lastCheckFailed = false
    private(set) var skippedDisplayVersion: String?
    private(set) var automaticallyChecksForUpdates: Bool
    private(set) var updateCheckInterval: TimeInterval
    private(set) var automaticallyDownloadsUpdates: Bool
    private(set) var allowsAutomaticUpdates: Bool

    init(
        adapter: any UpdateAdapting,
        installedVersion: UpdateInstalledVersion = .current()
    ) {
        self.adapter = adapter
        self.installedVersion = installedVersion
        self.unavailableReason = nil
        self.canCheckForUpdates = adapter.canCheckForUpdates
        self.sessionInProgress = adapter.sessionInProgress
        self.lastUpdateCheckDate = adapter.lastUpdateCheckDate
        self.offer = nil
        self.automaticallyChecksForUpdates = adapter.automaticallyChecksForUpdates
        self.updateCheckInterval = adapter.updateCheckInterval
        self.automaticallyDownloadsUpdates = adapter.automaticallyDownloadsUpdates
        self.allowsAutomaticUpdates = adapter.allowsAutomaticUpdates
        adapter.onStateChange = { [weak self] in
            self?.refresh()
        }
        adapter.onEvent = { [weak self] event in
            self?.handle(event)
        }
    }

    init(
        unavailableReason: String,
        installedVersion: UpdateInstalledVersion = .current()
    ) {
        self.adapter = nil
        self.installedVersion = installedVersion
        self.unavailableReason = unavailableReason
        self.canCheckForUpdates = false
        self.sessionInProgress = false
        self.lastUpdateCheckDate = nil
        self.offer = nil
        self.automaticallyChecksForUpdates = false
        self.updateCheckInterval = UpdatePresentation.defaultInterval
        self.automaticallyDownloadsUpdates = false
        self.allowsAutomaticUpdates = false
    }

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
            return "The last update check failed. Check your connection and try again."
        }
        if isUpToDate {
            return "Put is up to date."
        }
        if let skippedDisplayVersion {
            return "Update \(skippedDisplayVersion) was skipped."
        }
        return "Updates have not been checked yet."
    }

    /// Localized last-check date, or Never before Sparkle has checked.
    var lastCheckText: String {
        guard let lastUpdateCheckDate else {
            return UpdatePresentation.neverChecked
        }
        return lastUpdateCheckDate.formatted(date: .abbreviated, time: .shortened)
    }

    /// Automatic install cannot be effective while scheduled checking is off.
    var effectiveAutomaticallyDownloadsUpdates: Bool {
        automaticallyChecksForUpdates && automaticallyDownloadsUpdates
    }

    /// Starts the injected adapter at most once.
    func start() {
        guard let adapter, !didStart else { return }
        didStart = true
        adapter.start()
        refresh()
    }

    /// Revalidates Sparkle's current permission before invoking the primary action.
    func checkForUpdates() {
        guard let adapter else { return }
        guard canPerformPrimaryAction else {
            refresh()
            return
        }
        if offer == nil {
            isChecking = true
            lastCheckFailed = false
        }
        adapter.checkForUpdates()
        refresh()
    }

    func setAutomaticallyChecksForUpdates(_ enabled: Bool) {
        guard let adapter else { return }
        adapter.automaticallyChecksForUpdates = enabled
        if !enabled {
            adapter.automaticallyDownloadsUpdates = false
        }
        refresh()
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
    }

    func refresh() {
        canCheckForUpdates = adapter?.canCheckForUpdates ?? false
        sessionInProgress = adapter?.sessionInProgress ?? false
        lastUpdateCheckDate = adapter?.lastUpdateCheckDate
        automaticallyChecksForUpdates = adapter?.automaticallyChecksForUpdates ?? false
        updateCheckInterval =
            adapter?.updateCheckInterval ?? UpdatePresentation.defaultInterval
        automaticallyDownloadsUpdates = adapter?.automaticallyDownloadsUpdates ?? false
        allowsAutomaticUpdates = adapter?.allowsAutomaticUpdates ?? false
        if adapter == nil {
            isChecking = false
            offer = nil
        }
    }

    func tearDown() {
        adapter?.tearDown()
        adapter = nil
        didStart = false
        offer = nil
        isChecking = false
        refresh()
    }

    private func handle(_ event: UpdateAdapterEvent) {
        switch event {
        case .willHandleUpdate(let newOffer, _):
            offer = newOffer
            isChecking = false
            isUpToDate = false
            lastCheckFailed = false
            skippedDisplayVersion = nil
        case .didNotFindUpdate:
            offer = nil
            isChecking = false
            isUpToDate = true
            lastCheckFailed = false
            skippedDisplayVersion = nil
        case .didFinishUpdateCheck(let noUpdate, let failed):
            if noUpdate {
                offer = nil
                isUpToDate = true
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
            case .install:
                if offer?.buildVersion == updatedOffer.buildVersion {
                    offer = nil
                }
                isUpToDate = false
                lastCheckFailed = false
            case .dismiss:
                if offer?.buildVersion == updatedOffer.buildVersion {
                    offer = updatedOffer
                }
            }
        case .didReceiveUserAttention:
            break
        case .willFinishSession:
            isChecking = false
        }
        refresh()
    }
}
#endif
