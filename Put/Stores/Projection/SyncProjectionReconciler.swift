import Foundation

enum ProjectionSyncError: Error, Equatable {
    case duplicatePutboardIdentity(UUID)
    case duplicateRegisterIdentity(UUID)
}

/// Merges canonical local state with the projection store before uploading.
/// Local-only data stays canonical; remote changes apply by stable ID.
struct SyncProjectionReconciler {
    let store: any PutStore
    let transport: any ProjectionTransport

    func sync() throws {
        let local = try store.projectionSnapshot()
        let remote = try transport.currentSnapshot()
        let baseline = try store.projectionBaseline() ?? ProjectionSyncBaseline()
        let localRegistersByID = try indexedRegisters(local.registers)
        let remoteRegistersByID = try indexedRegisters(remote.registers)
        let localBoardsByID = try indexedBoards(local.putboards)
        let remoteBoardsByID = try indexedBoards(remote.putboards)
        let baselineRegistersByID = try indexedBaselineEntries(baseline.registers, kind: .register)
        let baselineBoardsByID = try indexedBaselineEntries(baseline.putboards, kind: .putboard)
        let hasRemoteBoards = !remote.putboards.isEmpty

        try mergeBoards(
            local: local,
            remote: remote,
            baseline: baselineBoardsByID,
            localByID: localBoardsByID,
            remoteByID: remoteBoardsByID,
            deletesMissing: hasRemoteBoards
        )
        try mergeRegisters(
            local: local,
            remote: remote,
            baseline: baselineRegistersByID,
            localByID: localRegistersByID,
            remoteByID: remoteRegistersByID,
            deletesMissing: hasRemoteBoards
        )
        try mergeCapacity(local: local, remote: remote)
        _ = try store.trimClipboardHistory()

        let final = try store.projectionSnapshot()
        try transport.upload(final)
        try store.setProjectionBaseline(ProjectionSyncBaseline(snapshot: final))
    }
}

private extension SyncProjectionReconciler {
    enum BaselineIdentityKind {
        case putboard
        case register
    }

    func indexedRegisters(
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

    func indexedBoards(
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

    func indexedBaselineEntries(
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

    func mergeRegisters(
        local: ProjectionSnapshot,
        remote: ProjectionSnapshot,
        baseline: [UUID: ProjectionSyncBaseline.Entry],
        localByID: [UUID: ProjectedRegisterSnapshot],
        remoteByID: [UUID: ProjectedRegisterSnapshot],
        deletesMissing: Bool
    ) throws {
        for remoteRegister in remote.registers {
            if let localRegister = localByID[remoteRegister.id] {
                let entry = baseline[remoteRegister.id]
                if shouldApplyRemote(
                    localDate: localRegister.updatedAt,
                    remoteDate: remoteRegister.updatedAt,
                    baseline: entry
                ) {
                    try store.applyRemoteRegister(remoteRegister)
                }
            } else if baseline[remoteRegister.id] == nil {
                try store.applyRemoteRegister(remoteRegister)
            }
        }
        guard deletesMissing else { return }
        for localRegister in local.registers where remoteByID[localRegister.id] == nil {
            guard let entry = baseline[localRegister.id] else { continue }
            if !isLocalChange(localRegister.updatedAt, baseline: entry) {
                try store.deleteRegister(id: localRegister.id)
            }
        }
    }

    func mergeBoards(
        local: ProjectionSnapshot,
        remote: ProjectionSnapshot,
        baseline: [UUID: ProjectionSyncBaseline.Entry],
        localByID: [UUID: PutboardSnapshot],
        remoteByID: [UUID: PutboardSnapshot],
        deletesMissing: Bool
    ) throws {
        for remoteBoard in remote.putboards {
            if let localBoard = localByID[remoteBoard.id] {
                let entry = baseline[remoteBoard.id]
                if shouldApplyRemote(
                    localDate: localBoard.updatedAt,
                    remoteDate: remoteBoard.updatedAt,
                    baseline: entry
                ) {
                    try store.applyRemotePutboard(remoteBoard)
                }
            } else if baseline[remoteBoard.id] == nil {
                try store.applyRemotePutboard(remoteBoard)
            }
        }
        guard deletesMissing else { return }
        for localBoard in local.putboards where localBoard.isCustom {
            guard remoteByID[localBoard.id] == nil,
                let entry = baseline[localBoard.id]
            else {
                continue
            }
            if !isLocalChange(localBoard.updatedAt, baseline: entry) {
                try store.deleteCustomPutboard(id: localBoard.id, at: Date())
            }
        }
    }

    func mergeCapacity(local: ProjectionSnapshot, remote: ProjectionSnapshot) throws {
        guard let remoteDate = remote.historyCapacityUpdatedAt else { return }
        let localDate = local.historyCapacityUpdatedAt
        if localDate == nil || remoteDate > localDate! {
            try store.applyRemoteHistoryCapacity(
                remote.historyCapacity,
                updatedAt: remoteDate
            )
        }
    }

    func shouldApplyRemote(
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

    func isLocalChange(_ localDate: Date?, baseline: ProjectionSyncBaseline.Entry?) -> Bool {
        guard let baseline else { return true }
        return (localDate ?? .distantPast) > (baseline.updatedAt ?? .distantPast)
    }
}
