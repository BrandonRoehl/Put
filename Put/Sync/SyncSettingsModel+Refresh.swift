import Foundation

extension SyncSettingsModel {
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

	func startRefreshLoopIfNeeded() {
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
				let outcome = try await controller.refreshFromStore(
					isCurrent: isCurrent
				)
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

	func cancelRefreshesForDisable() {
		refreshRequestVersion += 1
		refreshNeedsTrailing = false
		refreshTask?.cancel()
	}
}
