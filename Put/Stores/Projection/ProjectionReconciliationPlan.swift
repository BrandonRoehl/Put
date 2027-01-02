import Foundation

/// Pure merge plan over Sendable snapshots, applied by the owning MainActor store.
nonisolated struct ProjectionReconciliationPlan: Equatable, Sendable {
	var registerBinsToApply: [RegisterBinSnapshot] = []
	var registerBinIDsToDelete: [UUID] = []
	var registersToApply: [ProjectedRegisterSnapshot] = []
	var registerIDsToDelete: [UUID] = []
	var historyCapacityUpdate: ProjectionHistoryCapacityUpdate?
}
