import Foundation

nonisolated enum StorageSnapshotSorting {
    static func boards(_ lhs: PutboardSnapshot, _ rhs: PutboardSnapshot) -> Bool {
        if lhs.isClipboardHistory != rhs.isClipboardHistory { return lhs.isClipboardHistory }
        if lhs.orderIndex != rhs.orderIndex { return lhs.orderIndex < rhs.orderIndex }
        return lhs.id.uuidString < rhs.id.uuidString
    }

    static func registers(_ lhs: RegisterSnapshot, _ rhs: RegisterSnapshot) -> Bool {
        registerEntryOrder(
            lhsEntry: lhs.entryTime,
            lhsID: lhs.id,
            rhsEntry: rhs.entryTime,
            rhsID: rhs.id
        )
    }

    /// Putboard order for Register identities: newest entry first, then stable UUID order.
    static func registerEntryOrder(
        lhsEntry: Date?,
        lhsID: UUID,
        rhsEntry: Date?,
        rhsID: UUID
    ) -> Bool {
        let lhsDate = lhsEntry ?? .distantPast
        let rhsDate = rhsEntry ?? .distantPast
        if lhsDate != rhsDate { return lhsDate > rhsDate }
        return lhsID.uuidString < rhsID.uuidString
    }

    /// Cross-Putboard Search order: newest entry first, then Putboard order,
    /// then stable UUID order as the deterministic tie-breaker.
    static func multiPutboardRegisterOrder(
        lhsEntry: Date?,
        lhsPutboardIndex: Int,
        lhsID: UUID,
        rhsEntry: Date?,
        rhsPutboardIndex: Int,
        rhsID: UUID
    ) -> Bool {
        let lhsDate = lhsEntry ?? .distantPast
        let rhsDate = rhsEntry ?? .distantPast
        if lhsDate != rhsDate { return lhsDate > rhsDate }
        if lhsPutboardIndex != rhsPutboardIndex {
            return lhsPutboardIndex < rhsPutboardIndex
        }
        return lhsID.uuidString < rhsID.uuidString
    }

    static func projectedRegisters(
        _ lhs: ProjectedRegisterSnapshot,
        _ rhs: ProjectedRegisterSnapshot
    ) -> Bool {
        let lhsEntry = lhs.entryTime ?? .distantPast
        let rhsEntry = rhs.entryTime ?? .distantPast
        if lhsEntry != rhsEntry { return lhsEntry > rhsEntry }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}

nonisolated extension PutboardSnapshot {
    init(model: Putboard) {
        self.init(
            id: model.id,
            isClipboardHistory: model.isClipboardHistory,
            name: model.name,
            colorName: model.colorName,
            orderIndex: model.orderIndex,
            updatedAt: model.updatedAt
        )
    }
}

nonisolated extension RegisterSnapshot {
    init(model: Register) {
        self.init(
            id: model.id,
            putboardID: model.putboardID,
            kind: RegisterKind(rawValue: model.kindRawValue) ?? .text,
            text: model.text,
            sourceAppBundleID: model.sourceAppBundleID,
            sourceAppName: model.sourceAppName,
            snapshotPayload: model.snapshotPayload,
            localPayload: model.localPayload,
            localMetadataPayload: model.localMetadataPayload,
            isSyncEligible: model.isSyncEligible,
            captureTime: model.captureTime,
            entryTime: model.entryTime,
            updatedAt: model.updatedAt
        )
    }
}

nonisolated extension ProjectedRegisterSnapshot {
    init(canonical register: RegisterSnapshot) {
        self.init(
            id: register.id,
            putboardID: register.putboardID,
            kind: register.kind,
            text: register.text,
            payloadData: register.syncSafeSnapshotPayload,
            captureTime: register.captureTime,
            entryTime: register.entryTime,
            updatedAt: register.updatedAt
        )
    }
}
