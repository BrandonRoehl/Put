import Foundation

enum ProjectionSyncError: Error, Equatable {
    case duplicatePutboardIdentity(UUID)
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
    var putboardsToApply: [PutboardSnapshot] = []
    var putboardIDsToDelete: [UUID] = []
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
        for board in plan.putboardsToApply {
            try store.applyRemotePutboard(board)
        }
        for id in plan.putboardIDsToDelete {
            try store.deleteCustomPutboard(id: id, at: Date())
        }
        for register in plan.registersToApply {
            try store.applyRemoteRegister(register)
        }
        for id in plan.registerIDsToDelete {
            try store.deleteRegister(id: id)
        }
        if let capacity = plan.historyCapacityUpdate {
            try store.applyRemoteHistoryCapacity(capacity.count, updatedAt: capacity.updatedAt)
        }
        _ = try store.trimClipboardHistory()
    }
}

/// Pure identity-indexed merge computation that runs off MainActor.
nonisolated enum ProjectionReconciliationPlanner {
    private enum BaselineIdentityKind {
        case putboard
        case register
    }

    @concurrent
    static func plan(
        local: ProjectionSnapshot,
        remote: ProjectionSnapshot,
        baseline: ProjectionSyncBaseline
    ) async throws -> ProjectionReconciliationPlan {
        try Task.checkCancellation()
        let localRegistersByID = try indexedRegisters(local.registers)
        let remoteRegistersByID = try indexedRegisters(remote.registers)
        let localBoardsByID = try indexedBoards(local.putboards)
        let remoteBoardsByID = try indexedBoards(remote.putboards)
        let baselineRegistersByID = try indexedBaselineEntries(
            baseline.registers,
            kind: .register
        )
        let baselineBoardsByID = try indexedBaselineEntries(
            baseline.putboards,
            kind: .putboard
        )
        let hasRemoteBoards = !remote.putboards.isEmpty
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

    private static func indexedRegisters(
        _ registers: [ProjectedRegisterSnapshot]
    ) throws -> [UUID: ProjectedRegisterSnapshot] {
        var indexed: [UUID: ProjectedRegisterSnapshot] = [:]
        indexed.reserveCapacity(registers.count)
        for register in registers {
            guard indexed[register.id] == nil else {
                throw ProjectionSyncError.duplicateRegisterIdentity(register.id)
            }
            indexed[register.id] = register
        }
        return indexed
    }

    private static func indexedBoards(
        _ boards: [PutboardSnapshot]
    ) throws -> [UUID: PutboardSnapshot] {
        var indexed: [UUID: PutboardSnapshot] = [:]
        indexed.reserveCapacity(boards.count)
        for board in boards {
            guard indexed[board.id] == nil else {
                throw ProjectionSyncError.duplicatePutboardIdentity(board.id)
            }
            indexed[board.id] = board
        }
        return indexed
    }

    private static func indexedBaselineEntries(
        _ entries: [ProjectionSyncBaseline.Entry],
        kind: BaselineIdentityKind
    ) throws -> [UUID: ProjectionSyncBaseline.Entry] {
        var indexed: [UUID: ProjectionSyncBaseline.Entry] = [:]
        indexed.reserveCapacity(entries.count)
        for entry in entries {
            guard indexed[entry.id] == nil else {
                switch kind {
                case .putboard:
                    throw ProjectionSyncError.duplicatePutboardIdentity(entry.id)
                case .register:
                    throw ProjectionSyncError.duplicateRegisterIdentity(entry.id)
                }
            }
            indexed[entry.id] = entry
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
        localByID: [UUID: PutboardSnapshot],
        remoteByID: [UUID: PutboardSnapshot],
        deletesMissing: Bool,
        into plan: inout ProjectionReconciliationPlan
    ) throws {
        for remoteBoard in remote.putboards {
            try Task.checkCancellation()
            if let localBoard = localByID[remoteBoard.id] {
                let entry = baseline[remoteBoard.id]
                if shouldApplyRemote(
                    localDate: localBoard.updatedAt,
                    remoteDate: remoteBoard.updatedAt,
                    baseline: entry
                ) {
                    plan.putboardsToApply.append(remoteBoard)
                }
            } else if baseline[remoteBoard.id] == nil {
                plan.putboardsToApply.append(remoteBoard)
            }
        }
        guard deletesMissing else { return }
        for localBoard in local.putboards
        where !localBoard.isClipboardHistory
            && localBoard.id != PutboardIdentifiers.clipboardHistory
        {
            try Task.checkCancellation()
            guard remoteByID[localBoard.id] == nil,
                let entry = baseline[localBoard.id]
            else {
                continue
            }
            if !isLocalChange(localBoard.updatedAt, baseline: entry) {
                plan.putboardIDsToDelete.append(localBoard.id)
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
