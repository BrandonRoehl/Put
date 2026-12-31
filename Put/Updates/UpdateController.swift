#if PUT_SPARKLE_SUPPORTED
import Foundation
import Observation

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

/// One app-lifetime MainActor controller owning the observable update presentation.
@MainActor
@Observable
final class UpdateController {
    @ObservationIgnored private var adapter: (any UpdateAdapting)?
    @ObservationIgnored private var didStart = false
    let unavailableReason: String?
    private(set) var canCheckForUpdates: Bool
    private(set) var sessionInProgress: Bool
    private(set) var lastUpdateCheckDate: Date?
    private(set) var offer: UpdateOffer?
    private(set) var isChecking = false

    init(adapter: any UpdateAdapting) {
        self.adapter = adapter
        self.unavailableReason = nil
        self.canCheckForUpdates = adapter.canCheckForUpdates
        self.sessionInProgress = adapter.sessionInProgress
        self.lastUpdateCheckDate = adapter.lastUpdateCheckDate
        self.offer = nil
        adapter.onStateChange = { [weak self] in
            self?.refresh()
        }
        adapter.onEvent = { [weak self] event in
            self?.handle(event)
        }
    }

    init(unavailableReason: String) {
        self.adapter = nil
        self.unavailableReason = unavailableReason
        self.canCheckForUpdates = false
        self.sessionInProgress = false
        self.lastUpdateCheckDate = nil
        self.offer = nil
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
        }
        adapter.checkForUpdates()
        refresh()
    }

    func refresh() {
        canCheckForUpdates = adapter?.canCheckForUpdates ?? false
        sessionInProgress = adapter?.sessionInProgress ?? false
        lastUpdateCheckDate = adapter?.lastUpdateCheckDate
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
        case .didNotFindUpdate:
            offer = nil
            isChecking = false
        case .didFinishUpdateCheck(let noUpdate, _):
            if noUpdate {
                offer = nil
            }
            isChecking = false
        case .userDidMakeChoice(let choice, let updatedOffer):
            isChecking = false
            switch choice {
            case .skip, .install:
                if offer?.buildVersion == updatedOffer.buildVersion {
                    offer = nil
                }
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
