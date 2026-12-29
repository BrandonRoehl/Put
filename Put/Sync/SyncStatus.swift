import Foundation
import Observation

/// Truthful automatic iCloud Sync states Put can report.
enum SyncStatus: Equatable, Sendable {
    case off
    case on
    case iCloudUnavailable
    case setupFailed

    var label: String {
        switch self {
        case .off:
            "Off"
        case .on:
            "On"
        case .iCloudUnavailable:
            "iCloud unavailable"
        case .setupFailed:
            "CloudKit container/setup failure"
        }
    }

    var isError: Bool {
        self == .iCloudUnavailable || self == .setupFailed
    }
}

/// Drives the active Sync tab toggle, persistence, availability check, and status.
@Observable
final class SyncSettingsModel {
    private(set) var isEnabled = false
    private(set) var status: SyncStatus = .off
    private(set) var isBusy = false

    @ObservationIgnored private let store: any PutStore
    @ObservationIgnored private let controller: SyncProjectionController
    @ObservationIgnored private let accountChecker: any CloudAccountChecking
    @ObservationIgnored private let onRemoteChange: () -> Void
    @ObservationIgnored private var storedEnabled = false
    @ObservationIgnored private var didRestore = false

    init(
        store: any PutStore,
        controller: SyncProjectionController,
        accountChecker: any CloudAccountChecking,
        onRemoteChange: @escaping () -> Void = {}
    ) {
        self.store = store
        self.controller = controller
        self.accountChecker = accountChecker
        self.onRemoteChange = onRemoteChange
        storedEnabled = (try? store.iCloudSyncEnabled()) ?? false
    }

    /// Restores a persisted ON toggle once at launch, checking iCloud truthfully first.
    func restoreIfNeeded() async {
        guard !didRestore else { return }
        didRestore = true
        guard storedEnabled else { return }
        await setEnabled(true)
    }

    func setEnabled(_ enabled: Bool) async {
        guard !isBusy else { return }
        if !enabled {
            disable()
            return
        }
        guard !isEnabled else {
            await refresh()
            return
        }
        isBusy = true
        defer { isBusy = false }

        let availability = await accountChecker.checkAvailability()
        guard availability == .available else {
            fail(with: availability == .missingEntitlement ? .setupFailed : .iCloudUnavailable)
            return
        }
        do {
            try controller.setEnabled(true)
            try? store.setICloudSyncEnabled(true)
            storedEnabled = true
            isEnabled = true
            status = .on
            onRemoteChange()
        } catch {
            fail(with: .setupFailed)
        }
    }

    func refresh() async {
        guard isEnabled, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        refreshNow()
    }

    /// Synchronous refresh used after local store mutations while enabled.
    func refreshNow() {
        guard isEnabled else { return }
        do {
            try controller.refreshFromStore()
            status = .on
            onRemoteChange()
        } catch {
            status = .setupFailed
        }
    }

    private func disable() {
        try? controller.setEnabled(false)
        try? store.setICloudSyncEnabled(false)
        storedEnabled = false
        isEnabled = false
        status = .off
    }

    private func fail(with status: SyncStatus) {
        try? controller.setEnabled(false)
        try? store.setICloudSyncEnabled(false)
        storedEnabled = false
        isEnabled = false
        self.status = status
    }
}
