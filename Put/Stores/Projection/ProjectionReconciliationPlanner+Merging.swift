import Foundation

nonisolated extension ProjectionReconciliationPlanner {
	static func mergeRegisters(
		local: ProjectionSnapshot,
		remote: ProjectionSnapshot,
		baseline: [UUID: ProjectionSyncBaseline.Entry],
		localByID: [UUID: ProjectedRegisterSnapshot],
		remoteByID: [UUID: ProjectedRegisterSnapshot],
		deletesMissing: Bool,
		into plan: inout ProjectionReconciliationPlan
	) throws {
		for remoteRegister in remote.registers {
			try Task.checkCancellation()
			if let localRegister = localByID[remoteRegister.id] {
				let entry = baseline[remoteRegister.id]
				if shouldApplyRemote(
					localDate: localRegister.updatedAt,
					remoteDate: remoteRegister.updatedAt,
					baseline: entry
				) {
					plan.registersToApply.append(remoteRegister)
				}
			} else if baseline[remoteRegister.id] == nil {
				plan.registersToApply.append(remoteRegister)
			}
		}
		guard deletesMissing else { return }
		for localRegister in local.registers
		where remoteByID[localRegister.id] == nil {
			try Task.checkCancellation()
			guard let entry = baseline[localRegister.id] else { continue }
			if !isLocalChange(localRegister.updatedAt, baseline: entry) {
				plan.registerIDsToDelete.append(localRegister.id)
			}
		}
	}

	static func mergeBoards(
		local: ProjectionSnapshot,
		remote: ProjectionSnapshot,
		baseline: [UUID: ProjectionSyncBaseline.Entry],
		localByID: [UUID: RegisterBinSnapshot],
		remoteByID: [UUID: RegisterBinSnapshot],
		deletesMissing: Bool,
		into plan: inout ProjectionReconciliationPlan
	) throws {
		for remoteBoard in remote.registerBins {
			try Task.checkCancellation()
			if let localBoard = localByID[remoteBoard.id] {
				let entry = baseline[remoteBoard.id]
				if shouldApplyRemote(
					localDate: localBoard.updatedAt,
					remoteDate: remoteBoard.updatedAt,
					baseline: entry
				) {
					plan.registerBinsToApply.append(remoteBoard)
				}
			} else if baseline[remoteBoard.id] == nil {
				plan.registerBinsToApply.append(remoteBoard)
			}
		}
		guard deletesMissing else { return }
		for localBoard in local.registerBins
		where !localBoard.isClipboardHistory
			&& localBoard.id != RegisterBinIdentifiers.clipboardHistory
		{
			try Task.checkCancellation()
			guard remoteByID[localBoard.id] == nil,
				let entry = baseline[localBoard.id]
			else {
				continue
			}
			if !isLocalChange(localBoard.updatedAt, baseline: entry) {
				plan.registerBinIDsToDelete.append(localBoard.id)
			}
		}
	}

	static func mergeCapacity(
		local: ProjectionSnapshot,
		remote: ProjectionSnapshot,
		into plan: inout ProjectionReconciliationPlan
	) {
		guard let remoteDate = remote.historyCapacityUpdatedAt else { return }
		let localDate = local.historyCapacityUpdatedAt
		if localDate == nil || remoteDate > localDate! {
			plan.historyCapacityUpdate = ProjectionHistoryCapacityUpdate(
				count: remote.historyCapacity,
				updatedAt: remoteDate
			)
		}
	}

	static func shouldApplyRemote(
		localDate: Date?,
		remoteDate: Date?,
		baseline: ProjectionSyncBaseline.Entry?
	) -> Bool {
		let localChanged = isLocalChange(localDate, baseline: baseline)
		let remoteChanged: Bool
		if let baseline {
			remoteChanged =
				(remoteDate ?? .distantPast)
				> (baseline.updatedAt ?? .distantPast)
		} else {
			remoteChanged = true
		}
		if remoteChanged && !localChanged { return true }
		if localChanged && !remoteChanged { return false }
		if !localChanged && !remoteChanged { return false }
		return (remoteDate ?? .distantPast) >= (localDate ?? .distantPast)
	}

	static func isLocalChange(
		_ localDate: Date?,
		baseline: ProjectionSyncBaseline.Entry?
	) -> Bool {
		guard let baseline else { return true }
		return (localDate ?? .distantPast)
			> (baseline.updatedAt ?? .distantPast)
	}
}
