import Foundation
import Observation

/// Drives the active Sync tab toggle, persistence, availability check, and status.
@Observable
final class SyncSettingsModel {
	private(set) var isEnabled = false
	var status: SyncStatus = .off
	private(set) var isBusy = false

	@ObservationIgnored private let store: any PutStore
	@ObservationIgnored let controller: SyncProjectionController
	@ObservationIgnored private let accountChecker: any CloudAccountChecking
	@ObservationIgnored let onRemoteChange: () -> Void
	@ObservationIgnored private var storedEnabled = false
	@ObservationIgnored private var didRestore = false
	@ObservationIgnored private var restoreTask: Task<Void, Never>?
	@ObservationIgnored private var toggleGeneration = 0

	@ObservationIgnored var refreshTask: Task<Void, Never>?
	@ObservationIgnored var refreshNeedsTrailing = false
	@ObservationIgnored var refreshRequestVersion = 0
	@ObservationIgnored var refreshWaiters: [CheckedContinuation<Void, Never>] =
		[]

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
			fail(
				with: availability == .missingEntitlement
					? .setupFailed : .iCloudUnavailable
			)
			return
		}
		do {
			try await controller.setEnabled(true)
			guard generation == toggleGeneration, !Task.isCancelled else {
				return
			}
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
