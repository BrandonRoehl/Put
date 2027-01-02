import Foundation

extension GeneralSettingsModel {
	/// Stages a proposed capacity change and asks for confirmation only when it is destructive.
	@discardableResult
	func requestHistoryCapacityChange(
		to count: Int,
		syncEnabled: Bool
	) -> HistoryCapacityApplyResult {
		guard HistoryCapacity.allowedCounts.contains(count) else {
			return .failed
		}
		let committed = refreshCommittedHistoryCapacity()
		guard count != committed else { return .unchanged }
		guard
			let localCount = try? store.registerCount(
				onRegisterBin: RegisterBinIdentifiers.clipboardHistory
			)
		else {
			return .failed
		}
		let confirmation = HistoryCapacityConfirmation(
			proposedCount: count,
			committedCount: committed,
			localCount: localCount,
			syncEnabled: syncEnabled
		)
		if confirmation.isDestructive {
			return .confirmationRequired(confirmation)
		}
		return setHistoryCapacity(count)
	}

	/// Rechecks live capacity, local count, and Sync state before committing once.
	@discardableResult
	func confirmHistoryCapacityChange(
		_ confirmation: HistoryCapacityConfirmation,
		syncEnabled: Bool
	) -> HistoryCapacityApplyResult {
		guard
			HistoryCapacity.allowedCounts.contains(confirmation.proposedCount)
		else {
			return .failed
		}
		let committed = refreshCommittedHistoryCapacity()
		guard committed == confirmation.committedCount else {
			return .staleProposal
		}
		guard confirmation.proposedCount != committed else {
			return .unchanged
		}
		guard
			let localCount = try? store.registerCount(
				onRegisterBin: RegisterBinIdentifiers.clipboardHistory
			)
		else {
			return .failed
		}
		let fresh = HistoryCapacityConfirmation(
			proposedCount: confirmation.proposedCount,
			committedCount: committed,
			localCount: localCount,
			syncEnabled: syncEnabled
		)
		if fresh != confirmation, fresh.isDestructive {
			return .confirmationRequired(fresh)
		}
		return setHistoryCapacity(confirmation.proposedCount)
	}

	/// Commits one atomic capacity change and reports whether it saved.
	@discardableResult
	func setHistoryCapacity(_ count: Int) -> HistoryCapacityApplyResult {
		guard HistoryCapacity.allowedCounts.contains(count) else {
			return .failed
		}
		do {
			try store.setHistoryCapacity(count)
			historyCapacity = count
			onDataChange()
			return .committed
		} catch {
			let loaded = (try? store.historyCapacity()) ?? historyCapacity
			if HistoryCapacity.allowedCounts.contains(loaded) {
				historyCapacity = loaded
			}
			return .failed
		}
	}

	private func refreshCommittedHistoryCapacity() -> Int {
		let loaded =
			(try? store.historyCapacity()) ?? HistoryCapacity.defaultCount
		let resolved =
			HistoryCapacity.allowedCounts.contains(loaded)
			? loaded : HistoryCapacity.defaultCount
		if historyCapacity != resolved {
			historyCapacity = resolved
		}
		return resolved
	}
}
