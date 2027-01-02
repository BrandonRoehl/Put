import Foundation

/// Snapshot of the live state shown before a destructive capacity reduction.
struct HistoryCapacityConfirmation: Equatable, Sendable {
	let proposedCount: Int
	let committedCount: Int
	let localCount: Int
	let syncEnabled: Bool

	var localRemovalCount: Int {
		max(0, localCount - proposedCount)
	}

	var removesLocalRegisters: Bool {
		localRemovalCount > 0
	}

	var isDestructive: Bool {
		removesLocalRegisters
			|| (syncEnabled && proposedCount < committedCount)
	}
}

/// Result of staging or confirming a History capacity change.
enum HistoryCapacityApplyResult: Equatable, Sendable {
	case unchanged
	case committed
	case confirmationRequired(HistoryCapacityConfirmation)
	case staleProposal
	case failed
}

/// Copy for applying and confirming destructive History capacity reductions.
enum HistoryCapacityCopy {
	static let applyTitle = "Apply"
	static let cancelTitle = "Cancel"
	static let title = "Reduce Clipboard History?"
	static let dismissTitle = "Dismiss"
	static let failureMessage =
		"History capacity wasn't saved. The previous limit is still active."

	static func confirmTitle(for count: Int) -> String {
		"Reduce to \(HistoryCapacity.label(for: count))"
	}

	static func message(for confirmation: HistoryCapacityConfirmation) -> String
	{
		let target = HistoryCapacity.label(for: confirmation.proposedCount)
		if confirmation.removesLocalRegisters {
			let removed = confirmation.localRemovalCount
			let noun = removed == 1 ? "1 Register" : "\(removed) Registers"
			let local =
				"Reducing Clipboard History to \(target) removes the oldest "
				+ "\(noun) on this Mac first."
			if confirmation.syncEnabled
				&& confirmation.proposedCount < confirmation.committedCount
			{
				return local
					+ " History capacity is shared through iCloud Sync, so the "
					+ "reduction also applies to other Macs and may remove their "
					+ "oldest sync-eligible Registers. Custom Bins are untouched."
			}
			return local + " Custom Bins are untouched."
		}
		if confirmation.syncEnabled
			&& confirmation.proposedCount < confirmation.committedCount
		{
			return
				"Reducing Clipboard History to \(target) changes the shared "
				+ "History capacity through iCloud Sync and may remove the "
				+ "oldest sync-eligible Registers on other Macs. No Clipboard "
				+ "History Registers are removed on this Mac. Custom Bins are "
				+ "untouched."
		}
		return
			"Reducing Clipboard History to \(target) removes no Clipboard "
			+ "History Registers on this Mac. Custom Bins are untouched."
	}
}
