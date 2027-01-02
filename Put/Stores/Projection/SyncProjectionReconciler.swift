import Foundation

/// Merges canonical local state with the projection store before uploading.
/// Local-only data stays canonical; remote changes apply by stable ID.
struct SyncProjectionReconciler {
	let store: any PutStore
	let transport: any ProjectionTransport
	let converter: any ProjectionConverting

	init(
		store: any PutStore,
		transport: any ProjectionTransport,
		converter: any ProjectionConverting = ProjectionConverter()
	) {
		self.store = store
		self.transport = transport
		self.converter = converter
	}

	@discardableResult
	func sync(
		isCurrent: @escaping @MainActor () -> Bool = { true }
	) async throws -> SyncReconciliationOutcome {
		// A local edit during conversion or planning can invalidate a remote
		// deletion. Replan before touching canonical data, not just before upload.
		let local: ProjectionSnapshot
		let plan: ProjectionReconciliationPlan
		while true {
			guard isCurrent() else { return .superseded }
			try Task.checkCancellation()
			let sourceRevision = store.projectionRevision
			let source = try store.canonicalProjectionSource()
			let remote = try transport.currentSnapshot()
			let baseline =
				try store.projectionBaseline() ?? ProjectionSyncBaseline()
			try Task.checkCancellation()
			let candidate = try await converter.convert(source)
			guard isCurrent() else { return .superseded }
			try Task.checkCancellation()
			let proposed = try await ProjectionReconciliationPlanner.plan(
				local: candidate,
				remote: remote,
				baseline: baseline
			)
			guard isCurrent() else { return .superseded }
			try Task.checkCancellation()

			guard store.projectionRevision == sourceRevision else { continue }
			local = candidate
			plan = proposed
			break
		}
		try apply(plan)

		let final: ProjectionSnapshot
		if plan.isEmpty {
			final = local
		} else {
			guard
				let rebuilt = try await convertStableProjection(
					isCurrent: isCurrent
				)
			else { return .superseded }
			final = rebuilt
		}
		guard isCurrent() else { return .superseded }
		try Task.checkCancellation()
		try transport.upload(final)
		try store.setProjectionBaseline(ProjectionSyncBaseline(snapshot: final))
		return .completed
	}

	/// Rebuilds the local projection until one conversion completes without a
	/// projection-affecting local mutation, so upload never uses a stale source.
	private func convertStableProjection(
		isCurrent: @escaping @MainActor () -> Bool
	) async throws -> ProjectionSnapshot? {
		while true {
			guard isCurrent() else { return nil }
			try Task.checkCancellation()
			let revision = store.projectionRevision
			let source = try store.canonicalProjectionSource()
			try Task.checkCancellation()
			let converted = try await converter.convert(source)
			guard isCurrent() else { return nil }
			try Task.checkCancellation()
			if store.projectionRevision == revision {
				return converted
			}
		}
	}
}

extension SyncProjectionReconciler {
	fileprivate func apply(_ plan: ProjectionReconciliationPlan) throws {
		try Task.checkCancellation()
		guard !plan.registerBinsToApply.isEmpty else {
			return try applyRemainingPlanPhases(plan)
		}
		for board in plan.registerBinsToApply {
			try store.applyRemoteRegisterBin(board)
		}
		try Task.checkCancellation()
		try applyRemainingPlanPhases(plan)
	}

	private func applyRemainingPlanPhases(_ plan: ProjectionReconciliationPlan)
		throws
	{
		try Task.checkCancellation()
		for id in plan.registerBinIDsToDelete {
			try store.deleteCustomRegisterBin(id: id, at: Date())
		}
		try Task.checkCancellation()
		for register in plan.registersToApply {
			try store.applyRemoteRegister(register)
		}
		try Task.checkCancellation()
		for id in plan.registerIDsToDelete {
			try store.deleteRegister(id: id)
		}
		try Task.checkCancellation()
		if let capacity = plan.historyCapacityUpdate {
			try store.applyRemoteHistoryCapacity(
				capacity.count,
				updatedAt: capacity.updatedAt
			)
		}
		try Task.checkCancellation()
		_ = try store.trimClipboardHistory()
	}
}
