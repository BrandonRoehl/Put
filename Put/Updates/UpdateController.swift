#if PUT_SPARKLE_SUPPORTED
import Foundation
import Observation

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

    init(adapter: any UpdateAdapting) {
        self.adapter = adapter
        self.unavailableReason = nil
        self.canCheckForUpdates = adapter.canCheckForUpdates
        self.sessionInProgress = adapter.sessionInProgress
        self.lastUpdateCheckDate = adapter.lastUpdateCheckDate
        adapter.onStateChange = { [weak self] in
            self?.refresh()
        }
    }

    init(unavailableReason: String) {
        self.adapter = nil
        self.unavailableReason = unavailableReason
        self.canCheckForUpdates = false
        self.sessionInProgress = false
        self.lastUpdateCheckDate = nil
    }

    var isAvailable: Bool {
        adapter != nil
    }

    var canCheck: Bool {
        isAvailable && canCheckForUpdates
    }

    var menuTitle: String {
        "Check for Updates…"
    }

    /// Starts the injected adapter at most once.
    func start() {
        guard let adapter, !didStart else { return }
        didStart = true
        adapter.start()
        refresh()
    }

    /// Revalidates Sparkle's current permission before invoking an explicit check.
    func checkForUpdates() {
        guard let adapter else { return }
        guard adapter.canCheckForUpdates else {
            refresh()
            return
        }
        adapter.checkForUpdates()
        refresh()
    }

    func refresh() {
        canCheckForUpdates = adapter?.canCheckForUpdates ?? false
        sessionInProgress = adapter?.sessionInProgress ?? false
        lastUpdateCheckDate = adapter?.lastUpdateCheckDate
    }

    func tearDown() {
        adapter?.tearDown()
        adapter = nil
        didStart = false
        refresh()
    }
}
#endif
