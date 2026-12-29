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
        let uniqueRemoteRegisters = ProjectionSnapshotDeduplication.uniqueRegisters(
            remote.registers
        )
        let remoteByID = Dictionary(
            uniqueRemoteRegisters.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        for remoteRegister in uniqueRemoteRegisters {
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
        let uniqueRemoteBoards = ProjectionSnapshotDeduplication.uniquePutboards(
            remote.putboards
        )
        let remoteByID = Dictionary(
            uniqueRemoteBoards.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        for remoteBoard in uniqueRemoteBoards {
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

/// Deterministically collapses duplicate rows from CloudKit-backed projections,
/// which have no unique constraints. Newer `updatedAt` wins; nil dates lose.
/// Ties are broken by stable fields so repeated rows resolve identically.
enum ProjectionSnapshotDeduplication {
    static func uniqueRegisters(
        _ registers: [ProjectedRegisterSnapshot]
    ) -> [ProjectedRegisterSnapshot] {
        deduplicated(registers, id: \.id) { candidate, existing in
            registerPreference(candidate, existing)
        }
    }

    static func uniquePutboards(
        _ putboards: [PutboardSnapshot]
    ) -> [PutboardSnapshot] {
        deduplicated(putboards, id: \.id) { candidate, existing in
            putboardPreference(candidate, existing)
        }
    }

    private static func deduplicated<Element>(
        _ items: [Element],
        id: (Element) -> UUID,
        isPreferred: (Element, Element) -> Bool
    ) -> [Element] {
        var order: [UUID] = []
        var winners: [UUID: Element] = [:]
        winners.reserveCapacity(items.count)
        for item in items {
            let itemID = id(item)
            if let existing = winners[itemID] {
                if isPreferred(item, existing) {
                    winners[itemID] = item
                }
            } else {
                order.append(itemID)
                winners[itemID] = item
            }
        }
        return order.compactMap { winners[$0] }
    }

    private static func registerPreference(
        _ candidate: ProjectedRegisterSnapshot,
        _ existing: ProjectedRegisterSnapshot
    ) -> Bool {
        let candidateDate = candidate.updatedAt ?? .distantPast
        let existingDate = existing.updatedAt ?? .distantPast
        if candidateDate != existingDate { return candidateDate > existingDate }
        let candidateEntry = candidate.entryTime ?? .distantPast
        let existingEntry = existing.entryTime ?? .distantPast
        if candidateEntry != existingEntry { return candidateEntry > existingEntry }
        let candidateCapture = candidate.captureTime ?? .distantPast
        let existingCapture = existing.captureTime ?? .distantPast
        if candidateCapture != existingCapture { return candidateCapture > existingCapture }
        let candidateBoard = candidate.putboardID?.uuidString ?? ""
        let existingBoard = existing.putboardID?.uuidString ?? ""
        if candidateBoard != existingBoard { return candidateBoard < existingBoard }
        if candidate.kind.rawValue != existing.kind.rawValue {
            return candidate.kind.rawValue < existing.kind.rawValue
        }
        return (candidate.text ?? "") < (existing.text ?? "")
    }

    private static func putboardPreference(
        _ candidate: PutboardSnapshot,
        _ existing: PutboardSnapshot
    ) -> Bool {
        let candidateDate = candidate.updatedAt ?? .distantPast
        let existingDate = existing.updatedAt ?? .distantPast
        if candidateDate != existingDate { return candidateDate > existingDate }
        if candidate.isClipboardHistory != existing.isClipboardHistory {
            return candidate.isClipboardHistory
        }
        if candidate.orderIndex != existing.orderIndex {
            return candidate.orderIndex < existing.orderIndex
        }
        if candidate.name != existing.name { return candidate.name < existing.name }
        return (candidate.colorHex ?? "") < (existing.colorHex ?? "")
    }
}
