import Foundation

/// Merges canonical local state with the projection store before uploading.
/// Local-only data stays canonical; remote changes apply by stable ID.
@MainActor
struct SyncProjectionReconciler {
    let store: any PutStore
    let transport: any ProjectionTransport

    func sync() throws {
        let local = try store.projectionSnapshot()
        let remote = try transport.currentSnapshot()
        let baseline = try store.projectionBaseline() ?? ProjectionSyncBaseline()
        let hasRemoteBoards = !remote.putboards.isEmpty

        try mergeRegisters(
            local: local,
            remote: remote,
            baseline: baseline,
            deletesMissing: hasRemoteBoards
        )
        try mergeBoards(
            local: local,
            remote: remote,
            baseline: baseline,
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
    func mergeRegisters(
        local: ProjectionSnapshot,
        remote: ProjectionSnapshot,
        baseline: ProjectionSyncBaseline,
        deletesMissing: Bool
    ) throws {
        let remoteByID = Dictionary(
            uniqueKeysWithValues: remote.registers.map { ($0.id, $0) }
        )
        for remoteRegister in remote.registers {
            if let localRegister = local.registers.first(where: { $0.id == remoteRegister.id }) {
                let entry = baseline.registerEntry(remoteRegister.id)
                if shouldApplyRemote(
                    localDate: localRegister.updatedAt,
                    remoteDate: remoteRegister.updatedAt,
                    baseline: entry
                ) {
                    try store.applyRemoteRegister(remoteRegister)
                }
            } else if baseline.registerEntry(remoteRegister.id) == nil {
                try store.applyRemoteRegister(remoteRegister)
            }
        }
        guard deletesMissing else { return }
        for localRegister in local.registers where remoteByID[localRegister.id] == nil {
            guard let entry = baseline.registerEntry(localRegister.id) else { continue }
            if !isLocalChange(localRegister.updatedAt, baseline: entry) {
                try store.deleteRegister(id: localRegister.id)
            }
        }
    }

    func mergeBoards(
        local: ProjectionSnapshot,
        remote: ProjectionSnapshot,
        baseline: ProjectionSyncBaseline,
        deletesMissing: Bool
    ) throws {
        let remoteByID = Dictionary(
            uniqueKeysWithValues: remote.putboards.map { ($0.id, $0) }
        )
        for remoteBoard in remote.putboards {
            if let localBoard = local.putboards.first(where: { $0.id == remoteBoard.id }) {
                let entry = baseline.putboardEntry(remoteBoard.id)
                if shouldApplyRemote(
                    localDate: localBoard.updatedAt,
                    remoteDate: remoteBoard.updatedAt,
                    baseline: entry
                ) {
                    try store.applyRemotePutboard(remoteBoard)
                }
            } else if baseline.putboardEntry(remoteBoard.id) == nil {
                try store.applyRemotePutboard(remoteBoard)
            }
        }
        guard deletesMissing else { return }
        for localBoard in local.putboards where localBoard.isCustom {
            guard remoteByID[localBoard.id] == nil,
                let entry = baseline.putboardEntry(localBoard.id)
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
