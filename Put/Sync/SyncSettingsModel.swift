import Foundation
import Observation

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
    @ObservationIgnored private var restoreTask: Task<Void, Never>?
    @ObservationIgnored private var toggleGeneration = 0

    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var refreshNeedsTrailing = false
    @ObservationIgnored private var refreshRequestVersion = 0
    @ObservationIgnored private var refreshWaiters: [CheckedContinuation<Void, Never>] = []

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
        if let restoreTask {
            await restoreTask.value
            return
        }
        guard !didRestore else { return }
        didRestore = true
        guard storedEnabled else { return }
        let task = Task(priority: .utility) { @MainActor [weak self] in
            guard let self else { return }
            await self.setEnabled(true)
        }
        restoreTask = task
        await task.value
        restoreTask = nil
    }

    func setEnabled(_ enabled: Bool) async {
        guard enabled else {
            toggleGeneration += 1
            isBusy = false
            cancelRefreshesForDisable()
            disable()
            return
        }
        guard !isBusy else { return }
        guard !isEnabled else {
            await refresh()
            return
        }
        isBusy = true
        let generation = toggleGeneration
        defer {
            if generation == toggleGeneration { isBusy = false }
        }

        let availability = await accountChecker.checkAvailability()
        guard generation == toggleGeneration, !Task.isCancelled else { return }
        guard availability == .available else {
            fail(with: availability == .missingEntitlement ? .setupFailed : .iCloudUnavailable)
            return
        }
        do {
            try await controller.setEnabled(true)
            guard generation == toggleGeneration, !Task.isCancelled else { return }
            try? store.setICloudSyncEnabled(true)
            storedEnabled = true
            isEnabled = true
            status = .on
            onRemoteChange()
            if refreshNeedsTrailing {
                startRefreshLoopIfNeeded()
                await waitForRefresh()
            }
        } catch is CancellationError {
            return
        } catch {
            guard generation == toggleGeneration else { return }
            fail(with: .setupFailed)
        }
    }

    /// Requests a coalesced refresh and awaits completion of all queued passes.
    func refresh() async {
        guard isEnabled, !isBusy else { return }
        requestRefresh()
        await waitForRefresh()
    }

    /// Requests a refresh without blocking; bursts coalesce into one trailing pass.
    /// Requests during enable reconciliation queue a trailing pass after enable.
    func requestRefresh() {
        guard isEnabled || isBusy else { return }
        refreshRequestVersion += 1
        refreshNeedsTrailing = true
        if isEnabled {
            startRefreshLoopIfNeeded()
        }
    }

    /// Awaits completion of the active and any trailing refresh pass.
    func waitForRefresh() async {
        guard refreshTask != nil else { return }
        await withCheckedContinuation { continuation in
            refreshWaiters.append(continuation)
        }
    }

    private func startRefreshLoopIfNeeded() {
        guard refreshTask == nil else { return }
        refreshTask = Task(priority: .utility) { @MainActor [weak self] in
            await self?.drainRefreshes()
        }
    }

    private func drainRefreshes() async {
        defer { finishRefreshLoop() }
        while refreshNeedsTrailing, isEnabled {
            refreshNeedsTrailing = false
            let version = refreshRequestVersion
            let isCurrent: @MainActor @Sendable () -> Bool = { [weak self] in
                guard let self else { return false }
                return self.isEnabled && self.refreshRequestVersion == version
                    && !Task.isCancelled
            }
            do {
                let outcome = try await controller.refreshFromStore(isCurrent: isCurrent)
                if outcome == .completed, isCurrent() {
                    status = .on
                    onRemoteChange()
                }
            } catch is CancellationError {
                continue
            } catch {
                guard isCurrent() else { continue }
                status = .setupFailed
            }
        }
    }

    private func finishRefreshLoop() {
        refreshTask = nil
        if refreshNeedsTrailing, isEnabled {
            startRefreshLoopIfNeeded()
        } else {
            if !isEnabled { refreshNeedsTrailing = false }
            let waiters = refreshWaiters
            refreshWaiters.removeAll()
            for waiter in waiters {
                waiter.resume()
            }
        }
    }

    private func cancelRefreshesForDisable() {
        refreshRequestVersion += 1
        refreshNeedsTrailing = false
        refreshTask?.cancel()
    }

    private func disable() {
        controller.disable()
        try? store.setICloudSyncEnabled(false)
        storedEnabled = false
        isEnabled = false
        status = .off
    }

    private func fail(with status: SyncStatus) {
        refreshRequestVersion += 1
        refreshNeedsTrailing = false
        refreshTask?.cancel()
        controller.disable()
        try? store.setICloudSyncEnabled(false)
        storedEnabled = false
        isEnabled = false
        self.status = status
    }
}
