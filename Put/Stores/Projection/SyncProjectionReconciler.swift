import Foundation

enum ProjectionSyncError: Error, Equatable {
    case duplicateRegisterBinIdentity(UUID)
    case duplicateRegisterIdentity(UUID)
}

nonisolated enum SyncReconciliationOutcome: Equatable, Sendable {
    case completed
    case superseded
}

nonisolated struct ProjectionHistoryCapacityUpdate: Equatable, Sendable {
    var count: Int
    var updatedAt: Date?
}

/// Pure merge plan over Sendable snapshots, applied by the owning MainActor store.
nonisolated struct ProjectionReconciliationPlan: Equatable, Sendable {
    var registerBinsToApply: [RegisterBinSnapshot] = []
    var registerBinIDsToDelete: [UUID] = []
    var registersToApply: [ProjectedRegisterSnapshot] = []
    var registerIDsToDelete: [UUID] = []
    var historyCapacityUpdate: ProjectionHistoryCapacityUpdate?
}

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
        guard isCurrent() else { return .superseded }
        try Task.checkCancellation()
        let source = try store.canonicalProjectionSource()
        let remote = try transport.currentSnapshot()
        let baseline = try store.projectionBaseline() ?? ProjectionSyncBaseline()
        try Task.checkCancellation()
        let local = try await converter.convert(source)
        guard isCurrent() else { return .superseded }
        try Task.checkCancellation()
        let plan = try await ProjectionReconciliationPlanner.plan(
            local: local,
            remote: remote,
            baseline: baseline
        )
        guard isCurrent() else { return .superseded }
        try Task.checkCancellation()

        try apply(plan)

        let finalSource = try store.canonicalProjectionSource()
        try Task.checkCancellation()
        let final = try await converter.convert(finalSource)
        guard isCurrent() else { return .superseded }
        try Task.checkCancellation()
        try transport.upload(final)
        try store.setProjectionBaseline(ProjectionSyncBaseline(snapshot: final))
        return .completed
    }
}

private extension SyncProjectionReconciler {
    func apply(_ plan: ProjectionReconciliationPlan) throws {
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

    private func applyRemainingPlanPhases(_ plan: ProjectionReconciliationPlan) throws {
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
            try store.applyRemoteHistoryCapacity(capacity.count, updatedAt: capacity.updatedAt)
        }
        try Task.checkCancellation()
        _ = try store.trimClipboardHistory()
    }
}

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

    private static func mergeRegisters(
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
        for localRegister in local.registers where remoteByID[localRegister.id] == nil {
            try Task.checkCancellation()
            guard let entry = baseline[localRegister.id] else { continue }
            if !isLocalChange(localRegister.updatedAt, baseline: entry) {
                plan.registerIDsToDelete.append(localRegister.id)
            }
        }
    }

    private static func mergeBoards(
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

    private static func mergeCapacity(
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

    private static func shouldApplyRemote(
        localDate: Date?,
        remoteDate: Date?,
        baseline: ProjectionSyncBaseline.Entry?
    ) -> Bool {
        let localChanged = isLocalChange(localDate, baseline: baseline)
        let remoteChanged: Bool
        if let baseline {
            remoteChanged = (remoteDate ?? .distantPast) > (baseline.updatedAt ?? .distantPast)
        } else {
            remoteChanged = true
        }
        if remoteChanged && !localChanged { return true }
        if localChanged && !remoteChanged { return false }
        if !localChanged && !remoteChanged { return false }
        return (remoteDate ?? .distantPast) >= (localDate ?? .distantPast)
    }

    private static func isLocalChange(
        _ localDate: Date?,
        baseline: ProjectionSyncBaseline.Entry?
    ) -> Bool {
        guard let baseline else { return true }
        return (localDate ?? .distantPast) > (baseline.updatedAt ?? .distantPast)
    }
}
