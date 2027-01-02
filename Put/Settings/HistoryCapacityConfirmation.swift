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
