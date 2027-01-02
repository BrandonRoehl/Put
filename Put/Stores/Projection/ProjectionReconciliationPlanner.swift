import Foundation

/// Pure identity-indexed merge computation that runs off MainActor.
nonisolated enum ProjectionReconciliationPlanner {
	@concurrent
	static func plan(
		local: ProjectionSnapshot,
		remote: ProjectionSnapshot,
		baseline: ProjectionSyncBaseline
	) async throws -> ProjectionReconciliationPlan {
		try Task.checkCancellation()
		let localRegistersByID = try indexed(
			local.registers,
			by: \.id,
			duplicateError: ProjectionSyncError.duplicateRegisterIdentity
		)
		let remoteRegistersByID = try indexed(
			remote.registers,
			by: \.id,
			duplicateError: ProjectionSyncError.duplicateRegisterIdentity
		)
		let localBoardsByID = try indexed(
			local.registerBins,
			by: \.id,
			duplicateError: ProjectionSyncError.duplicateRegisterBinIdentity
		)
		let remoteBoardsByID = try indexed(
			remote.registerBins,
			by: \.id,
			duplicateError: ProjectionSyncError.duplicateRegisterBinIdentity
		)
		let baselineRegistersByID = try indexed(
			baseline.registers,
			by: \.id,
			duplicateError: ProjectionSyncError.duplicateRegisterIdentity
		)
		let baselineBoardsByID = try indexed(
			baseline.registerBins,
			by: \.id,
			duplicateError: ProjectionSyncError.duplicateRegisterBinIdentity
		)
		let hasRemoteBoards = !remote.registerBins.isEmpty
		try Task.checkCancellation()

		var plan = ProjectionReconciliationPlan()
		try mergeBoards(
			local: local,
			remote: remote,
			baseline: baselineBoardsByID,
			localByID: localBoardsByID,
			remoteByID: remoteBoardsByID,
			deletesMissing: hasRemoteBoards,
			into: &plan
		)
		try Task.checkCancellation()
		try mergeRegisters(
			local: local,
			remote: remote,
			baseline: baselineRegistersByID,
			localByID: localRegistersByID,
			remoteByID: remoteRegistersByID,
			deletesMissing: hasRemoteBoards,
			into: &plan
		)
		try Task.checkCancellation()
		mergeCapacity(local: local, remote: remote, into: &plan)
		try Task.checkCancellation()
		return plan
	}

	private static func indexed<Value>(
		_ values: [Value],
		by identity: KeyPath<Value, UUID>,
		duplicateError: (UUID) -> ProjectionSyncError
	) throws -> [UUID: Value] {
		var indexed: [UUID: Value] = [:]
		indexed.reserveCapacity(values.count)
		for value in values {
			let id = value[keyPath: identity]
			guard indexed[id] == nil else {
				throw duplicateError(id)
			}
			indexed[id] = value
		}
		return indexed
	}
}
